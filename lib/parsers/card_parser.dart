import '../models/card_details.dart';
import 'luhn_validator.dart';

/// Parses raw OCR text from a credit/debit card into structured [CardDetails].
/// All parsing is done manually — no third-party parsing library used.
class CardParser {
  CardDetails parseCard(String rawText) {
    final normalized = _normalizeText(rawText);
    final lines = normalized.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();

    final cardNumber = _extractCardNumber(lines, normalized);
    final expiryDate = _extractExpiryDate(normalized);
    final cardHolderName = _extractCardHolderName(lines);
    final isValid = cardNumber != null && LuhnValidator.isValidCard(cardNumber);

    return CardDetails(
      cardNumber: cardNumber,
      expiryDate: expiryDate,
      cardHolderName: cardHolderName,
      isValid: isValid,
    );
  }

  // ─── Internal helpers ───────────────────────────────────────────────────────

  /// Fix common OCR misreads: O→0, I/l→1, S→5, etc.
  String _normalizeText(String text) {
    return text
        .replaceAll('O', '0')
        .replaceAll('o', '0')
        .replaceAll('I', '1')
        .replaceAll('l', '1')
        .replaceAll('|', '1')
        .replaceAll('S', '5')
        .replaceAll('B', '8')
        .replaceAll('Z', '2');
  }

  /// Try to find a 13–19 digit card number in all lines.
  String? _extractCardNumber(List<String> lines, String normalized) {
    // Pattern 1: 4 groups of 4 digits (most common)
    final groupedPattern = RegExp(r'(\d{4}[\s\-]{0,2}){3}\d{4}');
    final groupedMatch = groupedPattern.firstMatch(normalized);
    if (groupedMatch != null) {
      final raw = groupedMatch.group(0)!;
      final digits = raw.replaceAll(RegExp(r'\D'), '');
      if (LuhnValidator.isValidCard(digits)) return _formatCardNumber(digits);
    }

    // Pattern 2: 13–19 consecutive digits (Amex, Maestro, etc.)
    final consecutivePattern = RegExp(r'\d{13,19}');
    for (final match in consecutivePattern.allMatches(normalized)) {
      final digits = match.group(0)!;
      if (LuhnValidator.isValidCard(digits)) return _formatCardNumber(digits);
    }

    // Pattern 3: Digits separated across a single line (loose spacing)
    for (final line in lines) {
      final digits = line.replaceAll(RegExp(r'\D'), '');
      if (digits.length >= 13 && digits.length <= 19) {
        if (LuhnValidator.isValidCard(digits)) return _formatCardNumber(digits);
      }
    }

    return null;
  }

  /// Format digits into groups of 4 for display.
  String _formatCardNumber(String digits) {
    final buffer = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      if (i > 0 && i % 4 == 0) buffer.write(' ');
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }

  /// Detect expiry date in formats: 12/25, 12-25, 12 25, 1225
  String? _extractExpiryDate(String text) {
    // Format: MM/YY or MM/YYYY
    final slashPattern = RegExp(r'\b(0[1-9]|1[0-2])\s?[\/\-]\s?(\d{2}|\d{4})\b');
    final slashMatch = slashPattern.firstMatch(text);
    if (slashMatch != null) {
      return '${slashMatch.group(1)}/${slashMatch.group(2)!.length == 4 ? slashMatch.group(2)!.substring(2) : slashMatch.group(2)}';
    }

    // Format: MMYY (4 digits, month valid)
    final compactPattern = RegExp(r'\b(0[1-9]|1[0-2])(\d{2})\b');
    final compactMatch = compactPattern.firstMatch(text);
    if (compactMatch != null) {
      return '${compactMatch.group(1)}/${compactMatch.group(2)}';
    }

    return null;
  }

  /// Try to extract the card holder name.
  /// Names are typically ALL CAPS and appear below the card number.
  ///
  String _normalizeOcrMistakes(String input) {
    return input.replaceAll('0', 'O').replaceAll('1', 'I').replaceAll('5', 'S').replaceAll('8', 'B').replaceAll('6', 'G').replaceAll('2', 'Z');
  }

  String? _extractCardHolderName(List<String> lines) {
    const skipKeywords = [
      'VALID',
      'THRU',
      'FROM',
      'EXPIRES',
      'EXPIRY',
      'CREDIT',
      'DEBIT',
      'CARD',
      'BANK',
      'MEMBER',
      'SINCE',
      'VISA',
      'MASTERCARD',
      'RUPAY',
      'MAESTRO',
      'GLOBAL',
      'DUAL',
      'CAMERA',
      'REDMI',
      'NOTE',
      'COMMENT',
    ];

    String? bestCandidate;
    int bestScore = -1;

    for (final line in lines) {
      final trimmed = line.trim();
      // Normalize BEFORE digit check
      final normalized = _normalizeOcrMistakes(trimmed);
      final upper = normalized.toUpperCase();

      // Now check digits on normalized version
      if (RegExp(r'\d').hasMatch(normalized)) {
        // SKIP — contains digits even after normalization
        continue;
      }

      if (normalized.length < 4 || normalized.length > 45) {
        // SKIP — length normalized.length out of range [4–45]
        continue;
      }

      if (skipKeywords.any((kw) => upper.contains(kw))) {
        final matched = skipKeywords.where((kw) => upper.contains(kw)).toList();
        // SKIP — matched skip keywords: $matched
        continue;
      }

      if (!RegExp(r"^[A-Za-z][A-Za-z\s\.\-]+$").hasMatch(normalized)) {
        // SKIP — failed regex on normalized: normalized
        continue;
      }

      final words = normalized.trim().split(RegExp(r'\s+'));

      if (words.length < 2 || words.length > 4) {
        // SKIP — word count words.length not in range [2–4]
        continue;
      }

      if (!words.every((w) => w.length > 1)) {
        final short = words.where((w) => w.length <= 1).toList();
        // SKIP — single-char words found: short
        continue;
      }

      int score = 0;
      final reasons = <String>[];

      // Check ALL CAPS on original trimmed (before normalization)
      // since normalization converts digits→letters making everything look caps
      final isAllCaps = trimmed == trimmed.toUpperCase();
      if (isAllCaps) {
        score += 3;
        reasons.add('+3 all caps');
      }

      score += words.length;
      reasons.add('+${words.length} word count');

      if (normalized.length > 8) {
        score += 2;
        reasons.add('+2 length > 8');
      }

      final allWordsCapitalized = words.every(
        (w) => w[0] == w[0].toUpperCase() && w.length > 1,
      );
      if (!allWordsCapitalized) {
        score -= 3;
        reasons.add('-3 mixed case penalty');
      }

      if (score > bestScore) {
        // NEW BEST: upper (score > bestScore)
        bestScore = score;
        bestCandidate = upper;
      } else {
        // Not better than current best: "bestCandidate" (bestScore)
      }
    }

    return bestCandidate;
  }
}
