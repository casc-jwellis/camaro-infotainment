import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:camaro_hmi/services/bluez_devices.dart';
import 'package:camaro_hmi/services/ofono_phone.dart';
import 'package:camaro_hmi/services/pbap.dart';
import 'package:camaro_hmi/services/phone.dart';
import 'package:camaro_hmi/services/vcard.dart';
import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';

// What Android sends: owner card first, vCard 2.1 quoted-printable, folded 3.0 lines, escapes,
// several numbers, fax, grouped properties.
const contactsVcf =
    'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:\r\nN:\r\nTEL;TYPE=CELL:+1 555 010 9999\r\nEND:VCARD\r\n'
    'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Mom\r\nN:;Mom;;;\r\nTEL;TYPE=CELL:(555) 010-4411\r\n'
    'TEL;TYPE=HOME:555-010-4400\r\nEND:VCARD\r\n'
    'BEGIN:VCARD\r\nVERSION:2.1\r\nN;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:Mu=C3=B1oz;Jos=C3=A9;;;\r\n'
    'FN;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:Jos=C3=A9 Mu=\r\n=C3=B1oz\r\n'
    'TEL;CELL;PREF:+15550100350\r\nTEL;FAX:5550100351\r\nEND:VCARD\r\n'
    'BEGIN:VCARD\r\nVERSION:3.0\r\nN:Shop\\; Paint;Bob;;;\r\nitem1.TEL;TYPE=WORK:555 010 2244\r\nEND:VCARD\r\n'
    'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Parts Store With A Very Long Na\r\n me\r\nTEL:5550106260\r\nEND:VCARD\r\n'
    'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:No Number\r\nEND:VCARD\r\n';

String historyVcf(DateTime base) {
  String t(Duration ago) {
    final d = base.subtract(ago);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}${two(d.month)}${two(d.day)}T${two(d.hour)}${two(d.minute)}${two(d.second)}';
  }

  return 'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:\r\nN:\r\nTEL:+15550104411\r\n'
      'X-IRMC-CALL-DATETIME;TYPE=MISSED:${t(const Duration(hours: 1))}\r\nEND:VCARD\r\n'
      'BEGIN:VCARD\r\nVERSION:2.1\r\nN:\r\nTEL:5550100350\r\n'
      'X-IRMC-CALL-DATETIME;DIALED:${t(const Duration(hours: 2))}\r\nEND:VCARD\r\n'
      'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:\r\nTEL:5550100350\r\n'
      'X-IRMC-CALL-DATETIME;TYPE=RECEIVED:${t(const Duration(days: 1))}\r\nEND:VCARD\r\n'
      'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:\r\nTEL:5559998888\r\n'
      'X-IRMC-CALL-DATETIME;TYPE=RECEIVED:${t(const Duration(days: 3))}\r\nEND:VCARD\r\n';
}

void main() {
  group('vCard', () {
    test('contacts: QP, folding, escapes, labels, fax skipped', () {
      final cards = parseVCards(contactsVcf);
      expect(cards.length, 6);
      expect(cards[1].name, 'Mom');
      expect(cards[1].numbers, [('Mobile', '(555) 010-4411'), ('Home', '555-010-4400')]);
      expect(cards[2].name, 'José Muñoz');
      expect(cards[2].numbers, [('Mobile', '+15550100350')]);
      expect(cards[3].name, 'Bob Shop; Paint', reason: 'name from N when there is no FN');
      expect(cards[3].numbers, [('Work', '555 010 2244')]);
      expect(cards[4].name, 'Parts Store With A Very Long Name');
    });

    test('call history', () {
      final now = DateTime(2026, 12, 4, 15, 30);
      final cards = parseVCards(historyVcf(now));
      expect(cards.map((c) => c.callType), [
        CallDirection.missed,
        CallDirection.outgoing,
        CallDirection.incoming,
        CallDirection.incoming,
      ]);
      expect(cards[0].callTime, DateTime(2026, 12, 4, 14, 30));
    });

    test('escaped characters in names', () {
      expect(parseVCards('BEGIN:VCARD\r\nFN:Smith\\, John\r\nEND:VCARD').single.name, 'Smith, John');
    });

    test('number keys ignore formatting and country code', () {
      expect(numberKey('+1 (555) 010-4411'), numberKey('555.010.4411'));
    });
  });

  final hasDaemon = Process.runSync('which', ['dbus-daemon']).exitCode == 0;
  final skip = hasDaemon ? false : 'dbus-daemon not installed';

  late Process daemon;
  late String address;
  late Directory tmp;

  setUp(() async {
    if (!hasDaemon) return;
    daemon = await Process.start('dbus-daemon', ['--session', '--nofork', '--print-address']);
    address = (await daemon.stdout.transform(utf8.decoder).transform(const LineSplitter()).first).trim();
    tmp = Directory.systemTemp.createTempSync('pbap');
  });
  tearDown(() {
    if (!hasDaemon) return;
    daemon.kill();
    tmp.deleteSync(recursive: true);
  });

  Future<void> until(bool Function() cond, [String? what]) async {
    for (var i = 0; i < 150 && !cond(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(cond(), isTrue, reason: what);
  }

  test('PhoneBook: contacts, frequent favourites, history, refresh, temp files removed', () async {
    final now = DateTime.now();
    final obex = await _FakeObex.start(address, tmp, {'pb': contactsVcf, 'cch': historyVcf(now)});
    final book = PhoneBook(client: PbapClient(connect: () => DBusClient(DBusAddress(address))));
    book.setPhone('04:00:6E:89:73:26');
    expect(book.status, contains('Loading'));
    await until(() => book.history != null, 'loads');
    expect(book.status, isNull);
    expect(obex.addresses, ['04:00:6E:89:73:26']);
    expect(book.contacts.map((c) => c.name), [
      'Bob Shop; Paint',
      'José Muñoz',
      'Mom',
      'Mom',
      'Parts Store With A Very Long Name',
    ]);
    expect(book.lookup('+1 555-010-4411')!.name, 'Mom');
    // History named from contacts; unknown numbers stay numbers.
    expect(book.history!.map((r) => r.contact.name), ['Mom', 'José Muñoz', 'José Muñoz', '5559998888']);
    expect(book.history!.first.direction, CallDirection.missed);
    // No "fav" book on this phone: favourites are the most called (missed calls don't count).
    expect(book.favorites.map((c) => c.name), ['José Muñoz', '5559998888']);
    expect(tmp.listSync(), isEmpty, reason: 'temporary vCard files deleted');
    expect(obex.sessions, 0, reason: 'session closed');

    // A new call shows up after a refresh.
    obex.books['cch'] =
        'BEGIN:VCARD\r\nVERSION:3.0\r\nTEL:5550106260\r\nX-IRMC-CALL-DATETIME;TYPE=DIALED:'
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}T235959\r\n'
        'END:VCARD\r\n${obex.books['cch']}';
    book.refreshHistory();
    await until(() => book.history!.length == 5, 'refreshed');
    expect(obex.pulls.last, ['cch'], reason: 'refresh pulls only the call history');
    book.dispose();
    await obex.close();
  }, skip: skip);

  test('PhoneBook: starred contacts from the phone are the favourites', () async {
    final obex = await _FakeObex.start(address, tmp, {
      'pb': contactsVcf,
      'cch': '',
      'fav': 'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Mom\r\nTEL;TYPE=CELL:(555) 010-4411\r\nEND:VCARD\r\n',
    });
    final book = PhoneBook(client: PbapClient(connect: () => DBusClient(DBusAddress(address))));
    book.setPhone('AA');
    await until(() => book.history != null);
    expect(book.favorites.map((c) => c.name), ['Mom']);
    book.dispose();
    await obex.close();
  }, skip: skip);

  test('PhoneBook: access refused, then retried', () async {
    final obex = await _FakeObex.start(address, tmp, {'pb': contactsVcf, 'cch': ''});
    obex.refuse = true;
    final book = PhoneBook(
      client: PbapClient(connect: () => DBusClient(DBusAddress(address))),
      retryEvery: const Duration(milliseconds: 200),
    );
    book.setPhone('AA');
    await until(() => book.status?.contains('Contacts and call history') == true, 'explains');
    obex.refuse = false;
    await until(() => book.contacts.isNotEmpty, 'retries');
    book.dispose();
    await obex.close();
  }, skip: skip);

  test('PhoneBook: obexd still starting up: retried within seconds, no scary message', () async {
    final obex = await _FakeObex.start(address, tmp, {'pb': contactsVcf, 'cch': ''});
    obex.startingUp = 2; // first two requests: "no such method", like a just-launched obexd
    final book = PhoneBook(
      client: PbapClient(connect: () => DBusClient(DBusAddress(address))),
      retryEvery: const Duration(minutes: 2),
      startingRetry: const Duration(milliseconds: 100),
    );
    book.setPhone('AA');
    await until(() => obex.startingUp == 0);
    expect(book.status, contains('Loading'));
    await until(() => book.contacts.isNotEmpty, 'loads without waiting minutes');
    book.dispose();
    await obex.close();
  }, skip: skip);

  test('PhoneBook: obexd missing', () async {
    final book = PhoneBook(client: PbapClient(connect: () => DBusClient(DBusAddress(address))));
    book.setPhone('AA');
    await until(() => book.status?.contains('bluez-obexd') == true, 'explains');
    book.dispose();
  }, skip: skip);

  test('Phone service: contacts, history as recents, caller named from contacts', () async {
    final obex = await _FakeObex.start(address, tmp, {'pb': contactsVcf, 'cch': historyVcf(DateTime.now())});
    final bus = DBusClient(DBusAddress(address));
    await bus.registerObject(DBusObject(DBusObjectPath('/'), isObjectManager: true));
    await bus.registerObject(_Device());
    await bus.requestName('org.bluez');
    final phone = OfonoPhoneService(
      endpoints: const [],
      devices: BluezDevices(client: DBusClient(DBusAddress(address))),
      phoneBook: PhoneBook(client: PbapClient(connect: () => DBusClient(DBusAddress(address)))),
      setMicMute: (_) async {},
    );
    expect(phone.contactsStatus, isNull);
    await until(() => phone.contacts.isNotEmpty, 'contacts');
    expect(phone.recents.first.contact.name, 'Mom');
    expect(phone.favorites, isNotEmpty);
    phone.dispose();
    await bus.close();
    await obex.close();
  }, skip: skip);
}

class _Device extends DBusObject {
  _Device() : super(DBusObjectPath('/org/bluez/hci0/dev_04_00_6E_89_73_26'));
  @override
  Map<String, Map<String, DBusValue>> get interfacesAndProperties => {
    'org.bluez.Device1': {
      'Alias': const DBusString('jwePixel'),
      'Address': const DBusString('04:00:6E:89:73:26'),
      'Connected': const DBusBoolean(true),
      'UUIDs': DBusArray.string(['0000111f-0000-1000-8000-00805f9b34fb']),
    },
  };
}

/// obexd's PBAP client: CreateSession / Select / PullAll writing a temp file / Transfer1 status /
/// RemoveSession. Phone books not in [books] fail like a phone without them.
class _FakeObex {
  _FakeObex(this.bus, this.books);
  final DBusClient bus;
  final Map<String, String> books;
  final addresses = <String>[];
  final pulls = <List<String>>[];
  int sessions = 0;
  bool refuse = false;
  int startingUp = 0;
  int _n = 0;
  late Directory dir;

  static Future<_FakeObex> start(String address, Directory dir, Map<String, String> books) async {
    final bus = DBusClient(DBusAddress(address));
    final obex = _FakeObex(bus, books)..dir = dir;
    await bus.registerObject(_Client(obex));
    await bus.requestName('org.bluez.obex');
    return obex;
  }

  Future<void> close() => bus.close();
}

class _Client extends DBusObject {
  _Client(this.obex) : super(DBusObjectPath('/org/bluez/obex'));
  final _FakeObex obex;

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface != 'org.bluez.obex.Client1') return DBusMethodErrorResponse.unknownInterface();
    if (call.name == 'CreateSession') {
      if (obex.startingUp > 0) {
        obex.startingUp--;
        return DBusMethodErrorResponse.unknownMethod();
      }
      if (obex.refuse) return DBusMethodErrorResponse('org.bluez.obex.Error.Failed', [const DBusString('Forbidden')]);
      obex.addresses.add(call.values[0].asString());
      final s = _Session(obex, DBusObjectPath('/org/bluez/obex/client/session${obex._n++}'));
      obex.sessions++;
      obex.pulls.add([]);
      await obex.bus.registerObject(s);
      return DBusMethodSuccessResponse([s.path]);
    }
    if (call.name == 'RemoveSession') {
      obex.sessions--;
      return DBusMethodSuccessResponse();
    }
    return DBusMethodErrorResponse.unknownMethod();
  }
}

class _Session extends DBusObject {
  _Session(this.obex, super.path);
  final _FakeObex obex;
  String? book;

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface != 'org.bluez.obex.PhonebookAccess1') return DBusMethodErrorResponse.unknownInterface();
    if (call.name == 'Select') {
      book = call.values[1].asString();
      return DBusMethodSuccessResponse();
    }
    if (call.name == 'PullAll') {
      final data = obex.books[book];
      if (data == null) return DBusMethodErrorResponse('org.bluez.obex.Error.Failed', [const DBusString('Not Found')]);
      obex.pulls.last.add(book!);
      final file = File('${obex.dir.path}/vcard${obex._n++}');
      final t = _Transfer(DBusObjectPath('${path.value}/transfer${obex._n++}'));
      await obex.bus.registerObject(t);
      // Written a little later, like a real transfer; then the transfer object goes away.
      unawaited(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        file.writeAsStringSync(data);
        t.status = 'complete';
        await Future<void>.delayed(const Duration(milliseconds: 200));
        await obex.bus.unregisterObject(t);
      }());
      return DBusMethodSuccessResponse([
        t.path,
        DBusDict.stringVariant({'Filename': DBusString(file.path), 'Size': const DBusUint64(0)}),
      ]);
    }
    return DBusMethodErrorResponse.unknownMethod();
  }
}

class _Transfer extends DBusObject {
  _Transfer(super.path);
  String status = 'active';

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    if (interface == 'org.bluez.obex.Transfer1' && name == 'Status') {
      return DBusGetPropertyResponse(DBusString(status));
    }
    return DBusMethodErrorResponse.unknownProperty();
  }
}
