import 'phone.dart';
import 'vcard.dart';

const _accents = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'æ': 'ae', 'ç': 'c', //
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
  'ñ': 'n', 'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o', 'ù': 'u',
  'ú': 'u', 'û': 'u', 'ü': 'u', 'ý': 'y', 'ÿ': 'y', 'ß': 'ss',
};

/// Lower case without accents, so "jose" finds "José".
String foldName(String s) => s.toLowerCase().split('').map((c) => _accents[c] ?? c).join();

/// Contacts matching what was typed. Each typed word must start a word of the name ("jo mu" finds
/// "José Muñoz", "mcd" finds "Mc Donald's"); digits alone search the numbers. Keeps the order.
List<Contact> searchContacts(List<Contact> contacts, String query) {
  final q = foldName(query).trim();
  if (q.isEmpty) return contacts;
  if (RegExp(r'^[0-9 +()\-.]+$').hasMatch(q)) {
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    return [
      for (final c in contacts)
        if (numberKey(c.number).contains(digits) || c.number.replaceAll(RegExp(r'[^0-9]'), '').contains(digits)) c,
    ];
  }
  final words = q.split(RegExp(r'\s+'));
  final out = <Contact>[];
  for (final c in contacts) {
    final name = foldName(c.name);
    final nameWords = name.split(RegExp(r'[^a-z0-9]+')).where((w) => w.isNotEmpty).toList();
    final squashed = nameWords.join();
    if (words.every((w) => nameWords.any((n) => n.startsWith(w))) || squashed.startsWith(q.replaceAll(' ', ''))) {
      out.add(c);
    }
  }
  return out;
}
