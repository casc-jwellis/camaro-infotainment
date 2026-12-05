import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';

import 'phone.dart';
import 'vcard.dart';

/// Phone Book Access over Bluetooth through BlueZ's obexd (org.bluez.obex, session bus).
class PbapClient {
  PbapClient({DBusClient Function()? connect, this.timeout = const Duration(seconds: 90)})
    : _connect = connect ?? DBusClient.session;

  final DBusClient Function() _connect;
  final Duration timeout;

  static const _service = 'org.bluez.obex';
  static const _pbIf = 'org.bluez.obex.PhonebookAccess1';
  static const _transferIf = 'org.bluez.obex.Transfer1';

  /// Pulls the given phone books ("pb" contacts, "fav" favourites, "cch" call history) in one
  /// session. Books the phone doesn't have come back null.
  Future<Map<String, List<VCard>?>> pull(String address, List<String> books, {int maxHistory = 100}) async {
    final bus = _connect();
    DBusObjectPath? session;
    try {
      final r = await bus.callMethod(
        destination: _service,
        path: DBusObjectPath('/org/bluez/obex'),
        interface: 'org.bluez.obex.Client1',
        name: 'CreateSession',
        values: [
          DBusString(address),
          DBusDict.stringVariant({'Target': const DBusString('pbap')}),
        ],
        replySignature: DBusSignature('o'),
      );
      session = r.returnValues[0].asObjectPath();
      final out = <String, List<VCard>?>{};
      for (final book in books) {
        try {
          await bus.callMethod(
            destination: _service,
            path: session,
            interface: _pbIf,
            name: 'Select',
            values: [const DBusString('int'), DBusString(book)],
            replySignature: DBusSignature(''),
          );
          out[book] = await _pullAll(bus, session, book == 'pb' || book == 'fav' ? null : maxHistory);
        } on DBusMethodResponseException catch (e) {
          if (book == books.first) rethrow; // the main book failing means no access at all
          debugPrint('Phonebook: no "$book" on the phone (${e.errorName})');
          out[book] = null;
        }
      }
      return out;
    } finally {
      if (session != null) {
        try {
          await bus.callMethod(
            destination: _service,
            path: DBusObjectPath('/org/bluez/obex'),
            interface: 'org.bluez.obex.Client1',
            name: 'RemoveSession',
            values: [session],
            replySignature: DBusSignature(''),
          );
        } catch (_) {}
      }
      await bus.close();
    }
  }

  Future<List<VCard>> _pullAll(DBusClient bus, DBusObjectPath session, int? maxCount) async {
    final r = await bus.callMethod(
      destination: _service,
      path: session,
      interface: _pbIf,
      name: 'PullAll',
      values: [
        const DBusString(''), // obexd picks a temporary file
        DBusDict.stringVariant({
          'Format': const DBusString('vcard30'),
          'Fields': DBusArray.string(['VERSION', 'FN', 'N', 'TEL', 'X-IRMC-CALL-DATETIME']),
          if (maxCount != null) 'MaxCount': DBusUint16(maxCount),
        }),
      ],
      replySignature: DBusSignature('oa{sv}'),
    );
    final transfer = r.returnValues[0].asObjectPath();
    final file = File(r.returnValues[1].asStringVariantDict()['Filename']!.asString());
    try {
      await _waitForTransfer(bus, transfer, file);
      return parseVCards(await file.readAsString());
    } finally {
      if (file.existsSync()) file.deleteSync();
    }
  }

  /// Waits for the transfer to finish. obexd removes the transfer object once it's done, so a
  /// vanished transfer with a file in place counts as complete.
  Future<void> _waitForTransfer(DBusClient bus, DBusObjectPath transfer, File file) async {
    final until = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(until)) {
      String? status;
      try {
        final r = await bus.callMethod(
          destination: _service,
          path: transfer,
          interface: 'org.freedesktop.DBus.Properties',
          name: 'Get',
          values: [const DBusString(_transferIf), const DBusString('Status')],
          replySignature: DBusSignature('v'),
        );
        status = r.returnValues[0].asVariant().asString();
      } on DBusMethodResponseException {
        if (file.existsSync() && file.lengthSync() > 0) return;
        throw StateError('transfer ended without data');
      }
      if (status == 'complete') return;
      if (status == 'error') throw StateError('transfer failed');
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    throw TimeoutException('phone book transfer');
  }
}

/// The connected phone's contacts and call history, kept in step with the phone.
class PhoneBook extends ChangeNotifier {
  PhoneBook({
    PbapClient? client,
    this.retryEvery = const Duration(minutes: 2),
    this.startingRetry = const Duration(seconds: 2),
  }) : _client = client ?? PbapClient();

  final PbapClient _client;

  /// Longest wait between attempts after a failure (they start at 10 s and back off to this).
  final Duration retryEvery;

  /// Wait while obexd is still starting up (it was launched by the first request).
  final Duration startingRetry;

  int _failures = 0;

  /// Every contact number, sorted by name (one entry per number).
  List<Contact> contacts = const [];

  /// Starred contacts if the phone shares them, else the most called numbers.
  List<Contact> favorites = const [];

  /// Call history from the phone, newest first; null until loaded.
  List<RecentCall>? history;

  /// When [history] was loaded.
  DateTime? historyTime;

  /// What's going on, for the Contacts tab (null once loaded).
  String? status;

  String? _address;
  bool _busy = false;
  bool _again = false;
  bool _disposed = false;
  Timer? _retry;
  final _byNumber = <String, Contact>{};
  List<Contact>? _starred;

  /// Looks up a contact by phone number (any formatting).
  Contact? lookup(String number) => number.isEmpty ? null : _byNumber[numberKey(number)];

  /// Follows the connected phone: loads everything for a new phone, clears when it's gone.
  void setPhone(String? address) {
    if (address == _address) return;
    _address = address;
    _retry?.cancel();
    _failures = 0;
    contacts = const [];
    favorites = const [];
    history = null;
    historyTime = null;
    _byNumber.clear();
    _starred = null;
    status = address == null ? null : 'Loading contacts from the phone…';
    notifyListeners();
    if (address != null) unawaited(_sync(full: true));
  }

  /// Reloads the call history (after a call).
  void refreshHistory() {
    if (_address != null) unawaited(_sync(full: contacts.isEmpty));
  }

  Future<void> _sync({required bool full}) async {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    final address = _address!;
    try {
      final books = await _client.pull(address, full ? ['pb', 'cch', 'fav'] : ['cch']);
      if (_disposed || address != _address) return;
      if (full) _setContacts(books['pb'] ?? const [], books['fav']);
      _setHistory(books['cch'] ?? const []);
      status = null;
      _failures = 0;
      debugPrint('Phonebook: ${contacts.length} numbers, ${history!.length} calls');
    } catch (e) {
      if (_disposed || address != _address) return;
      debugPrint('Phonebook: $e');
      _failures++;
      // obexd is started on demand and answers before it's ready: try again shortly.
      final starting = _starting(e) && _failures <= 10;
      if (contacts.isEmpty && !starting) status = _explain(e);
      final backoff = [const Duration(seconds: 10), const Duration(seconds: 30), const Duration(minutes: 1)];
      var wait = starting ? startingRetry : (_failures <= backoff.length ? backoff[_failures - 1] : retryEvery);
      if (wait > retryEvery) wait = retryEvery;
      _retry?.cancel();
      _retry = Timer(wait, () => unawaited(_sync(full: contacts.isEmpty)));
    } finally {
      _busy = false;
    }
    notifyListeners();
    if (_again && !_disposed && _address != null) {
      _again = false;
      unawaited(_sync(full: contacts.isEmpty));
    }
  }

  static bool _starting(Object e) =>
      e is DBusMethodResponseException &&
      (e.errorName == 'org.freedesktop.DBus.Error.UnknownMethod' ||
          e.errorName == 'org.freedesktop.DBus.Error.UnknownObject');

  static String _explain(Object e) {
    final s = e.toString();
    if (s.contains('ServiceUnknown') || s.contains('org.bluez.obex was not provided')) {
      return 'Contacts need the Bluetooth file service:\nsudo apt install bluez-obexd';
    }
    return 'Couldn\'t read contacts from the phone.\n'
        'On the phone, allow "Contacts and call history" for this device in its Bluetooth settings.';
  }

  static List<Contact> _cardsToContacts(List<VCard> cards) {
    final out = <Contact>[];
    for (final c in cards) {
      if (c.name.isEmpty) continue;
      for (final (label, number) in c.numbers) {
        out.add(Contact(c.name, number, label: label));
      }
    }
    return out;
  }

  void _setContacts(List<VCard> pb, List<VCard>? fav) {
    // 0.vcf is the phone's own card ("me"), not a contact.
    final list = _cardsToContacts(pb.length > 1 ? pb.sublist(1) : pb);
    // Same number listed twice (e.g. merged contacts): keep one.
    final seen = <String>{};
    list.retainWhere((c) => seen.add('${c.name}|${numberKey(c.number)}'));
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    contacts = List.unmodifiable(list);
    _byNumber
      ..clear()
      ..addEntries(list.reversed.map((c) => MapEntry(numberKey(c.number), c)));
    final starred = fav == null ? null : _cardsToContacts(fav);
    _starred = starred == null || starred.isEmpty ? null : starred;
  }

  void _setHistory(List<VCard> cch) {
    final calls = <RecentCall>[];
    for (final c in cch) {
      if (c.callTime == null || c.callType == null) continue;
      final number = c.numbers.isEmpty ? '' : c.numbers.first.$2;
      final known = lookup(number);
      final name = known?.name ?? (c.name.isNotEmpty ? c.name : (number.isNotEmpty ? number : 'Unknown'));
      calls.add(RecentCall(Contact(name, number, label: known?.label), c.callTime!, c.callType!));
    }
    calls.sort((a, b) => b.when.compareTo(a.when));
    history = List.unmodifiable(calls);
    historyTime = DateTime.now();
    favorites = _starred ?? _frequent(calls);
  }

  /// The most called numbers (incoming and outgoing), up to 8.
  static List<Contact> _frequent(List<RecentCall> calls) {
    final count = <String, int>{};
    final contact = <String, Contact>{};
    for (final c in calls) {
      if (c.direction == CallDirection.missed || c.contact.number.isEmpty) continue;
      final k = numberKey(c.contact.number);
      count[k] = (count[k] ?? 0) + 1;
      contact.putIfAbsent(k, () => c.contact);
    }
    final keys = count.keys.toList()..sort((a, b) => count[b]!.compareTo(count[a]!));
    return [for (final k in keys.take(8)) contact[k]!];
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    super.dispose();
  }
}
