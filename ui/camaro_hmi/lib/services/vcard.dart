import 'dart:convert';

import 'phone.dart';

/// One vCard from the phone (a contact, or a call-history entry).
class VCard {
  String name = '';
  final numbers = <(String label, String number)>[];
  DateTime? callTime;
  CallDirection? callType;
}

/// Parses vCard 2.1 / 3.0 text as phones send it over PBAP: folded lines, quoted-printable,
/// escapes, and the IrMC call-history timestamp.
List<VCard> parseVCards(String text) {
  final cards = <VCard>[];
  VCard? card;
  var structured = '';
  for (final line in _unfold(text)) {
    final colon = line.indexOf(':');
    if (colon < 0) continue;
    final head = line.substring(0, colon).split(';');
    final key = head.first.toUpperCase().split('.').last; // drop "item1." groups
    final params = head.skip(1).map((p) => p.toUpperCase()).toList();
    final raw = line.substring(colon + 1);
    if (key == 'BEGIN' && raw.trim().toUpperCase() == 'VCARD') {
      card = VCard();
      structured = '';
      continue;
    }
    if (card == null) continue;
    final qp = params.any((p) => p.contains('QUOTED-PRINTABLE'));
    final value = qp ? _decodeQp(raw) : raw;
    switch (key) {
      case 'END':
        if (card.name.isEmpty && structured.isNotEmpty) card.name = structured;
        cards.add(card);
        card = null;
      case 'FN':
        card.name = _unescape(value).trim();
      case 'N':
        // Last;First;Middle;Prefix;Suffix
        final parts = _splitEscaped(value).map((s) => s.trim()).toList();
        String at(int i) => i < parts.length ? parts[i] : '';
        structured = [at(3), at(1), at(2), at(0), at(4)].where((s) => s.isNotEmpty).join(' ');
      case 'TEL':
        final number = _unescape(value).trim();
        if (number.isEmpty) break;
        final types = params.expand((p) => p.replaceFirst('TYPE=', '').split(',')).toSet();
        if (types.contains('FAX')) break;
        final label = types.contains('CELL')
            ? 'Mobile'
            : types.contains('HOME')
            ? 'Home'
            : types.contains('WORK')
            ? 'Work'
            : 'Phone';
        card.numbers.add((label, number));
      case 'X-IRMC-CALL-DATETIME':
        final types = params.join(';');
        card.callType = types.contains('MISSED')
            ? CallDirection.missed
            : types.contains('RECEIVED')
            ? CallDirection.incoming
            : types.contains('DIALED')
            ? CallDirection.outgoing
            : null;
        card.callTime = _parseTime(value.trim());
    }
  }
  return cards;
}

Iterable<String> _unfold(String text) sync* {
  String? cur;
  for (final line in text.split(RegExp(r'\r?\n'))) {
    if (cur != null && (line.startsWith(' ') || line.startsWith('\t'))) {
      cur += line.substring(1); // vCard 3.0 folding
    } else if (cur != null && cur.endsWith('=') && cur.toUpperCase().contains('QUOTED-PRINTABLE')) {
      cur += '\n$line'; // quoted-printable soft line break, removed when decoding
    } else {
      if (cur != null) yield cur;
      cur = line;
    }
  }
  if (cur != null && cur.isNotEmpty) yield cur;
}

String _decodeQp(String s) {
  final bytes = <int>[];
  s = s.replaceAll(RegExp(r'=\r?\n'), '');
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (c == '=' && i + 2 < s.length) {
      final hex = int.tryParse(s.substring(i + 1, i + 3), radix: 16);
      if (hex != null) {
        bytes.add(hex);
        i += 2;
        continue;
      }
    }
    bytes.addAll(utf8.encode(c));
  }
  return utf8.decode(bytes, allowMalformed: true);
}

String _unescape(String s) => s.replaceAllMapped(RegExp(r'\\(.)'), (m) {
  final c = m[1]!;
  return c == 'n' || c == 'N' ? '\n' : c;
});

List<String> _splitEscaped(String s) {
  final out = <String>[];
  final cur = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (s[i] == '\\' && i + 1 < s.length) {
      cur.write(s[++i]);
    } else if (s[i] == ';') {
      out.add(cur.toString());
      cur.clear();
    } else {
      cur.write(s[i]);
    }
  }
  out.add(cur.toString());
  return out;
}

DateTime? _parseTime(String v) {
  final m = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z?)').firstMatch(v);
  if (m == null) return null;
  final p = [for (var i = 1; i <= 6; i++) int.parse(m[i]!)];
  return m[7] == 'Z'
      ? DateTime.utc(p[0], p[1], p[2], p[3], p[4], p[5]).toLocal()
      : DateTime(p[0], p[1], p[2], p[3], p[4], p[5]);
}

/// Digits that identify a number regardless of formatting / country code (last 10 digits).
String numberKey(String number) {
  final digits = number.replaceAll(RegExp(r'[^0-9]'), '');
  return digits.length > 10 ? digits.substring(digits.length - 10) : digits;
}
