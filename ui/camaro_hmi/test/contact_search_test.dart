import 'package:camaro_hmi/services/contact_search.dart';
import 'package:camaro_hmi/services/phone.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const contacts = [
    Contact('Bob Shop', '555 010 2244'),
    Contact('José Muñoz', '+1 555-010-0350'),
    Contact("Mc Donald's", '555 010 7777'),
    Contact('Mom', '(555) 010-4411'),
    Contact('Mom', '555-010-4400'),
    Contact('Tom Jones', '555 010 1234'),
  ];
  List<String> names(String q) => searchContacts(contacts, q).map((c) => c.name).toList();

  test('empty search lists everyone', () => expect(names('').length, contacts.length));
  test('start of any word', () {
    expect(names('mo'), ['Mom', 'Mom']);
    expect(names('jones'), ['Tom Jones']);
    expect(names('om'), isEmpty, reason: 'middle of a word does not match');
  });
  test('several words, accents ignored', () => expect(names('jo mu'), ['José Muñoz']));
  test('words run together', () => expect(names('mcdon'), ["Mc Donald's"]));
  test('digits search numbers', () {
    expect(names('4411'), ['Mom']);
    expect(names('0350'), ['José Muñoz']);
  });
}
