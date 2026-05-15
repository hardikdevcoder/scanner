import 'package:card_scanner_temp/parsers/card_parser.dart';
import 'package:card_scanner_temp/parsers/luhn_validator.dart';
import 'package:card_scanner_temp/parsers/passbook_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // ─────────────────────────────────────────────────────────────
  // Luhn Algorithm Tests
  // ─────────────────────────────────────────────────────────────
  group('LuhnValidator', () {
    test('Valid Visa card number passes Luhn check', () {
      expect(LuhnValidator.isValidCard('4532015112830366'), isTrue);
    });

    test('Valid Mastercard number passes Luhn check', () {
      expect(LuhnValidator.isValidCard('5425233430109903'), isTrue);
    });

    test('Valid number with spaces passes Luhn check', () {
      expect(LuhnValidator.isValidCard('4532 0151 1283 0366'), isTrue);
    });

    test('Invalid number fails Luhn check', () {
      expect(LuhnValidator.isValidCard('1234567890123456'), isFalse);
    });

    test('Empty string fails Luhn check', () {
      expect(LuhnValidator.isValidCard(''), isFalse);
    });

    test('Too-short number fails Luhn check', () {
      expect(LuhnValidator.isValidCard('1234'), isFalse);
    });

    test('Altered valid card number fails Luhn check', () {
      // Change the last digit from 6 to 7
      expect(LuhnValidator.isValidCard('4532015112830367'), isFalse);
    });
  });

  // ─────────────────────────────────────────────────────────────
  // Card Parser Tests
  // ─────────────────────────────────────────────────────────────
  group('CardParser', () {
    final parser = CardParser();

    test('Extracts card number with standard spacing', () {
      const rawText = '''
SOME BANK
4532 0151 1283 0366
JOHN DOE
12/26
VISA
''';
      final details = parser.parseCard(rawText);
      expect(details.cardNumber, isNotNull);
      expect(details.cardNumber!.replaceAll(' ', ''), equals('4532015112830366'));
    });

    test('Extracts expiry date in MM/YY format', () {
      const rawText = '4532 0151 1283 0366\n12/26\nJOHN DOE';
      final details = parser.parseCard(rawText);
      expect(details.expiryDate, equals('12/26'));
    });

    test('Extracts expiry date in MM-YY format', () {
      const rawText = '4532 0151 1283 0366\n11-27\nJANE DOE';
      final details = parser.parseCard(rawText);
      expect(details.expiryDate, equals('11/27'));
    });

    test('Extracts card holder name', () {
      const rawText = '4532 0151 1283 0366\n12/26\nJOHN DOE';
      final details = parser.parseCard(rawText);
      expect(details.cardHolderName, equals('JOHN DOE'));
    });

    test('Marks Luhn-valid card as valid', () {
      const rawText = '4532 0151 1283 0366\n12/26';
      final details = parser.parseCard(rawText);
      expect(details.isValid, isTrue);
    });

    test('Masks card number correctly', () {
      const rawText = '4532 0151 1283 0366\n12/26';
      final details = parser.parseCard(rawText);
      expect(details.maskedCardNumber, equals('XXXX XXXX XXXX 0366'));
    });

    test('Returns empty details for garbage text', () {
      const rawText = 'Hello World! This is not a card.';
      final details = parser.parseCard(rawText);
      expect(details.cardNumber, isNull);
      expect(details.expiryDate, isNull);
    });

    test('Handles OCR O→0 misread in card number', () {
      // "O" in place of "0"
      const rawText = '4532 O151 1283 0366\n12/26';
      final details = parser.parseCard(rawText);
      expect(details.cardNumber, isNotNull);
    });

    test('Handles compact MMYY expiry format', () {
      const rawText = '4532 0151 1283 0366\n1227';
      final details = parser.parseCard(rawText);
      expect(details.expiryDate, equals('12/27'));
    });
  });

  // ─────────────────────────────────────────────────────────────
  // Passbook Parser Tests
  // ─────────────────────────────────────────────────────────────
  group('PassbookParser', () {
    final parser = PassbookParser();

    test('Extracts account number from labelled field', () {
      const rawText = '''
STATE BANK OF INDIA
Name: RAMESH KUMAR
Account No: 123456789012
IFSC: SBIN0001234
Branch: Mumbai Main
''';
      final details = parser.parsePassbook(rawText);
      expect(details.accountNumber, equals('123456789012'));
    });

    test('Extracts IFSC code correctly', () {
      const rawText = '''
HDFC BANK
Name: PRIYA SHARMA
A/C No: 50100123456789
IFSC: HDFC0001234
''';
      final details = parser.parsePassbook(rawText);
      expect(details.ifscCode, equals('HDFC0001234'));
    });

    test('Does not extract invalid IFSC code', () {
      const rawText = '''
Account No: 123456789012
IFSC: INVALID
''';
      final details = parser.parsePassbook(rawText);
      expect(details.ifscCode, isNull);
    });

    test('Extracts account holder name from label', () {
      const rawText = '''
Name: SUNITA DEVI
Account No: 987654321012
IFSC: ICIC0002345
''';
      final details = parser.parsePassbook(rawText);
      expect(details.accountHolderName, isNotNull);
      expect(details.accountHolderName!.toLowerCase(), contains('sunita'));
    });

    test('Returns empty details for irrelevant text', () {
      const rawText = 'The quick brown fox jumps over the lazy dog.';
      final details = parser.parsePassbook(rawText);
      expect(details.accountNumber, isNull);
      expect(details.ifscCode, isNull);
    });

    test('Skips phone number when looking for account number', () {
      const rawText = '''
Phone: 9876543210
Account No: 123456789012
''';
      final details = parser.parsePassbook(rawText);
      expect(details.accountNumber, equals('123456789012'));
    });

    test('hasData returns false when nothing extracted', () {
      final details = parser.parsePassbook('random garbage text 123');
      expect(details.hasData, isFalse);
    });
  });
}
