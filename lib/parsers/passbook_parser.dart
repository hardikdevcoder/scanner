import '../models/bank_details.dart';

/// Parses raw OCR text from a bank passbook / document into [BankDetails].
/// All parsing is done manually — no third-party parsing library used.
class PassbookParser {
  BankDetails parsePassbook(String rawText) {
    final normalized = _normalizeText(rawText);
    final lines = normalized.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();

    final accountNumber = _extractAccountNumber(lines, normalized);
    final ifscCode = _extractIfscCode(normalized);
    final accountHolderName = _extractAccountHolderName(lines);

    return BankDetails(
      accountHolderName: accountHolderName,
      accountNumber: accountNumber,
      ifscCode: ifscCode,
    );
  }

  // ─── Internal helpers ───────────────────────────────────────────────────────

  /// Fix common OCR misreads for numbers in bank documents.
  String _normalizeText(String text) {
    // Only correct digits where context clearly implies a number
    return text.replaceAll(RegExp(r'(?<=[0-9])O(?=[0-9])'), '0').replaceAll(RegExp(r'(?<=[0-9])l(?=[0-9])'), '1').replaceAll(RegExp(r'(?<=[0-9])I(?=[0-9])'), '1');
  }

  /// When OCR merges two numbers together, try to find a valid account number
  /// by splitting at known bank account number lengths (11–16 digits).
  String? _trySplitMergedNumbers(String digits) {
    // Known Indian bank account number lengths, most common first
    const knownLengths = [14, 11, 13, 12, 15, 16, 9, 10];

    for (final len in knownLengths) {
      if (digits.length <= len) continue;

      // Try taking first `len` digits
      final front = digits.substring(0, len);
      if (_isValidAccountNumber(front)) {
        // split front[len]: front
        return front;
      }

      // Try taking last `len` digits
      final back = digits.substring(digits.length - len);
      if (_isValidAccountNumber(back)) {
        // split back[len]: back
        return back;
      }
    }
    return null;
  }

  /// Extract the account number.
  /// Bank account numbers in India are typically 9–18 digits.
  /// Strategy: look for label clues first, then fall back to heuristics.
  /// Strategy: label-proximity first, then scored candidates.
  // ============================================================
  // ACCOUNT NUMBER EXTRACTION
  // ============================================================

  String? _extractAccountNumber(List<String> lines, String normalized) {
    // ── Strategy 1: Label on same line ──────────────────────────────────────
    final sameLine = RegExp(
      r'(?:acc(?:oun)?t|a[\s./\\-]*c)[.\s#:]*(?:no|num(?:ber)?|\.)?'
      r'[.:\s#-]*'
      r'(\d[\d\s.\-]{7,20}\d)'
      r'(?!\d)',
      caseSensitive: false,
    );
    for (final m in sameLine.allMatches(normalized)) {
      final raw = m.group(1)!;
      final digits = raw.replaceAll(RegExp(r'[^\d]'), '');
      if (digits.length > 18) {
        // S1 skipped (too long after strip)
        continue;
      }

      // ── NEW: Sanity check — if extracted number looks like two numbers merged,
      // try splitting it and picking the valid half ──
      if (digits.length > 16) {
        // S1 suspiciously long digits.length  — trying to split
        final split = _trySplitMergedNumbers(digits);
        if (split != null) {
          if (_isValidAccountNumber(split)) {
            return split;
          }
        }
        // S1 skipped (could not split)'
        continue;
      }

      // S1 candidate: digits len=digits.length
      if (_isValidAccountNumber(digits)) {
        // S1 same-line label: digits
        return digits;
      }
    }

    // ── Strategy 2: Label → number on next line ──────────────────────────────
    final accountLabelRe = RegExp(
      r'^\s*(?:acc(?:oun)?t|a[\s./\\-]*c)[.\s#:]*(?:no|num(?:ber)?)?\s*[.:\s]*$',
      caseSensitive: false,
    );
    for (int i = 0; i < lines.length - 1; i++) {
      final trimmed = lines[i].trim();
      if (accountLabelRe.hasMatch(trimmed)) {
        final nextDigits = lines[i + 1].trim().replaceAll(RegExp(r'[^\d]'), '');
        if (_isValidAccountNumber(nextDigits)) {
          return nextDigits;
        }
      }
    }

    // ── Strategy 3: Masked account number ────────────────────────────────────
    // Handles: XXXX1234, ****5678, XX-1234-5678, ending digits after mask
    final maskedRe = RegExp(
      r'(?:acc(?:oun)?t|a[\s./\\-]*c)[^0-9X*x\n]{0,20}'
      r'([X*x]{2,}[\s.\-]?\d[\d\s.\-]{3,17}\d)',
      caseSensitive: false,
    );
    for (final m in maskedRe.allMatches(normalized)) {
      final raw = m.group(1)!.trim();
      return raw;
    }

    // ── Strategy 3b: Document-style masked formats ────────────────────────────
    // Handles: "A/c No: **********1234" or "Account: XXXXXXXX5678"
    // Also handles dots as mask: "A/c No: ..........1234"
    final docMaskedRe = RegExp(
      r'(?:acc(?:oun)?t|a[\s./\\-]*c)[^0-9X*x.\n]{0,15}'
      r'([X*x.]{3,}[\s]?\d{4,6})',
      caseSensitive: false,
    );
    for (final m in docMaskedRe.allMatches(normalized)) {
      final raw = m.group(1)!.trim();
      // S3b (doc masked): raw
      return raw;
    }

    // ── Strategy 3c: Partial account — last N digits after label ─────────────
    // Some documents show only last 4–6 digits: "A/c ending 1234"
    final endingRe = RegExp(
      r'(?:acc(?:oun)?t|a[\s./\\-]*c)\s*(?:no\.?|number)?\s*'
      r'(?:ending|ending\s*with|ending\s*in|no\.?\s*ending)?\s*'
      r'(\d{4,6})\b',
      caseSensitive: false,
    );
    for (final m in endingRe.allMatches(normalized)) {
      final raw = m.group(1)!.trim();
      // S3c (ending digits): raw
      // Return as-is — caller knows it's partial
      return raw;
    }

    // ── Strategy 4: Score all digit-strings ──────────────────────────────────
    final scored = <_AccountCandidate>[];

    // Pre-count frequency of every digit string in full document
    final frequencyMap = <String, int>{};
    final allDigitRuns = RegExp(r'\d{9,18}').allMatches(normalized);
    for (final m in allDigitRuns) {
      final d = m.group(0)!;
      frequencyMap[d] = (frequencyMap[d] ?? 0) + 1;
    }

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final stripped = line.replaceAll(RegExp(r'[\s.\-/]'), '');
      final digitRuns = RegExp(r'\d{9,18}').allMatches(stripped);

      // Track already-scored digits to avoid duplicate entries
      final scoredOnThisLine = <String>{};

      for (final m in digitRuns) {
        final digits = m.group(0)!;
        if (!_isValidAccountNumber(digits)) continue;
        if (scoredOnThisLine.contains(digits)) continue;
        scoredOnThisLine.add(digits);

        int score = 0;

        final context = [
          if (i > 0) lines[i - 1],
          line,
          if (i < lines.length - 1) lines[i + 1],
        ].join(' ').toLowerCase();

        // ── Boost: account-related labels ──
        if (RegExp(r'acc(?:oun)?t|a[/\s]?c\b').hasMatch(context)) score += 20;
        if (RegExp(r'\bno\.?|numb').hasMatch(context)) score += 5;
        if (RegExp(r'beneficiary|payee|remitter|sender').hasMatch(context)) score += 10;
        if (RegExp(r'credit|debit|transfer').hasMatch(context)) score += 5;
        if (RegExp(r'savings|current|salary|overdraft|nre|nro|fcnr').hasMatch(context)) score += 15;
        if (RegExp(r'statement|passbook|ledger').hasMatch(context)) score += 10;
        if (RegExp(r'branch|ifsc').hasMatch(context)) score += 8;
        if (RegExp(r'ifsc\s*:\s*\w+').hasMatch(context)) score -= 5;

        // ── Penalise: non-account labels ──
        if (RegExp(r'micr').hasMatch(context)) score -= 15;
        if (RegExp(r'pan\b').hasMatch(context)) score -= 20;
        if (RegExp(r'mobile|phone|contact').hasMatch(context)) score -= 15;
        if (RegExp(r'ref(?:erence)?|txn|utr').hasMatch(context)) score -= 15;
        if (RegExp(r'pin\b|zip\b|postal').hasMatch(context)) score -= 15;
        if (RegExp(r'amount|rs\.?|inr|₹').hasMatch(context)) score -= 20;
        if (RegExp(r'nom(?:in)?|reg(?:is)?|nomination|registration').hasMatch(context)) score -= 25;
        if (RegExp(r'cif|customer\s*id|cust\s*id').hasMatch(context)) score -= 20;
        if (RegExp(r'cheque|check\s*no|chq').hasMatch(context)) score -= 20;
        if (RegExp(r'date\b').hasMatch(context)) score -= 10;

        // ── NEFT/IMPS: beneficiary account penalty ──
        // If a number appears inside a NEFT ref string like "NEFT/FSFBH.../singh/barb0jab alpi04980..."
        // it is the BENEFICIARY account, not ours — penalise
        if (RegExp(r'neft|imps|rtgs').hasMatch(context)) score -= 20;

        // ── Sibling penalty ──
        final siblingLongNums = RegExp(r'\b\d{9,18}\b').allMatches(context).length;
        if (siblingLongNums > 2) score -= 10;

        // ── NEW: Frequency boost — our account number repeats throughout document ──
        final freq = frequencyMap[digits] ?? 1;
        if (freq >= 5)
          score += 25;
        else if (freq >= 3)
          score += 15;
        else if (freq >= 2)
          score += 8;
        else
          score -= 5;
        // appears only once → likely a beneficiary/ref number

        // ── Length scoring ──
        if (digits.length == 11)
          score += 10;
        else if (digits.length == 16)
          score += 8;
        else if (digits.length == 14)
          score += 8;
        else if (digits.length == 13)
          score += 8;
        else if (digits.length == 12)
          score += 6;
        else if (digits.length == 15)
          score += 6;
        else
          score += 3;

        // ── Position boost ──
        final positionRatio = i / lines.length;
        if (positionRatio < 0.30)
          score += 8;
        else if (positionRatio < 0.50) score += 4;

        scored.add(_AccountCandidate(digits, score));
      }
    }

    if (scored.isNotEmpty) {
      // Deduplicate — keep highest score per unique digit string
      final best = <String, _AccountCandidate>{};
      for (final c in scored) {
        if (!best.containsKey(c.digits) || c.score > best[c.digits]!.score) {
          best[c.digits] = c;
        }
      }
      final sorted = best.values.toList()..sort((a, b) => b.score.compareTo(a.score));
      final winner = sorted.first;
      if (winner.score >= 0) {
        // S4 (scored): winner.digits score=winner.score
        return winner.digits;
      }
    }

    return null;
  }

  bool _isValidAccountNumber(String digits) {
    if (!RegExp(r'^\d+$').hasMatch(digits)) return false;
    if (digits.length < 9 || digits.length > 18) return false;

    // Skip phone numbers — 10 digits starting with 6-9
    if (digits.length == 10 && RegExp(r'^[6-9]').hasMatch(digits)) return false;

    // Skip toll-free numbers — exactly 11 digits starting with 1800
    // (NOT a blanket 1800 block — SBI account numbers can also start with 1800)
    if (digits.length == 11 && digits.startsWith('1800')) return false;

    // Skip all-same-digit sequences e.g. 000000000
    if (RegExp(r'^(\d)\1+$').hasMatch(digits)) return false;

    // Skip obvious ascending sequences e.g. 1234567890
    if (digits == List.generate(digits.length, (i) => '${i % 10}').join()) return false;

    return true;
  }

  /// Detect IFSC code: 4 uppercase letters + 0 + 6 alphanumeric chars.
  ///
  String? _extractIfscCode(String text) {
    final upperText = text.toUpperCase();

    // Strategy 1: Same line — extract raw value after IFSC: and clean spaces
    // Handles: "IFSC:S8 I NOO16922" → "S8INOO16922"
    final sameLine = RegExp(r'IFSC[^\n:]{0,15}:\s*([A-Z0-9][\sA-Z0-9]{8,20})');
    final s1 = sameLine.firstMatch(upperText);
    if (s1 != null) {
      // Remove spaces — OCR often inserts spaces inside the code
      final raw = s1.group(1)!.replaceAll(' ', '').trim();
      final candidate = raw.length >= 11 ? raw.substring(0, 11) : raw;
      // S1 raw after space removal: candidate
      final fixed = _fixOcrIfsc(candidate);
      if (fixed != null) {
        return fixed;
      }
    }

    // Strategy 2: IFSC label then value on next line
    final nextLine = RegExp(r'IFSC[^\n]{0,20}\n\s*:?\s*([A-Z0-9 ]{8,20})');
    final s2 = nextLine.firstMatch(upperText);
    if (s2 != null) {
      final raw = s2.group(1)!.replaceAll(' ', '').trim();
      final candidate = raw.length >= 11 ? raw.substring(0, 11) : raw;
      // S2 raw:candidate
      final fixed = _fixOcrIfsc(candidate);
      if (fixed != null) {
        return fixed;
      }
    }

    // Strategy 3: Scan all 11-char blocks that START with letters
    // Require at least 2 leading letters to avoid pure number blocks
    final blockPattern = RegExp(r'[A-Z]{2,4}[0-9A-Z]{7,9}');
    for (final m in blockPattern.allMatches(upperText)) {
      final raw = m.group(0)!;
      if (raw.length != 11) continue;
      final fixed = _fixOcrIfsc(raw);
      if (fixed != null) {
        return fixed;
      }
    }

    return null;
  }

  String? _fixOcrIfsc(String raw) {
    if (raw.length != 11) return null;
    final chars = raw.toUpperCase().split('');

    // Positions 0–3: MUST be letters
    for (int i = 0; i < 4; i++) {
      // If digit → convert to letter
      if (RegExp(r'[0-9]').hasMatch(chars[i])) {
        chars[i] = _digitToLetter(chars[i]);
      } else {
        // If letter → fix common OCR letter-to-letter swaps
        chars[i] = _fixOcrLetter(chars[i]);
      }
    }

    if (!RegExp(r'^[A-Z]{4}$').hasMatch(chars.sublist(0, 4).join())) {
      // _fixOcrIfsc: "raw" → pos 0-3 not letters
      return null;
    }

    // Position 4: MUST be digit '0'
    if (chars[4] != '0') chars[4] = _toZero(chars[4]);
    if (chars[4] != '0') {
      // _fixOcrIfsc: "raw" → pos 4 not 0
      return null;
    }

    // Positions 5–10: alphanumeric — only fix O→0
    for (int i = 5; i < 11; i++) {
      if (chars[i] == 'O') chars[i] = '0';
    }

    final fixed = chars.join();
    final valid = RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$');
    if (valid.hasMatch(fixed)) {
      // _fixOcrIfsc: "raw" → "fixed"
      return fixed;
    }
    return null;
  }

// Digit in a letter-only position — convert to most likely letter
  String _digitToLetter(String c) {
    const map = {'0': 'O', '1': 'I', '2': 'Z', '5': 'S', '6': 'G', '8': 'B'};
    return map[c] ?? c;
  }

// Letter in a letter-only position — fix common OCR letter swaps
// These are visually similar characters OCR commonly confuses
  String _fixOcrLetter(String c) {
    const map = {
      'Y': 'F', // HDYC → HDFC  (curved top confused)
      'Q': 'O', // Q → O
      'V': 'U', // V → U
      'J': 'I', // J → I
      'T': 'I', // T → I (rare)
      'K': 'K', // keep — valid in some bank codes
    };
    return map[c] ?? c;
  }

// Fix common OCR mistakes for mandatory '0' at position 4
  String _toZero(String c) {
    const map = {'O': '0', 'Q': '0', 'D': '0', 'U': '0'};
    return map[c] ?? c;
  }

  /// Extract account holder name.
  /// In passbooks the name usually appears near "Name:", "Account Holder:", etc.
  ///
  // ============================================================
  // NAME EXTRACTION
  // ============================================================
  String? _extractAccountHolderName(List<String> lines) {
    // Strategy 1: Explicit label on same line — "Customer Name: John Doe"
    final labelRegex = RegExp(
      r'(?:customer[\s_]?name|account[\s_]?holder|a\/?c[\s_]?holder|holder[\s_]?name)\s*[:\-]?\s*(.+)',
      caseSensitive: false,
    );
    for (int i = 0; i < lines.length; i++) {
      final match = labelRegex.firstMatch(lines[i]);
      if (match != null) {
        final candidate = match.group(1)!.trim();
        if (_isValidName(candidate)) {
          // Strategy 1 (label same line) Line[i]: candidate
          return _toTitleCase(candidate);
        }
        // Label found but name is on next line
        if (i + 1 < lines.length) {
          final next = lines[i + 1].trim();
          if (_isValidName(next)) {
            // Strategy 1 (label next line) Line[{i + 1}]: next
            return _toTitleCase(next);
          }
        }
      }
    }

    // Strategy 2: ALL CAPS line — "KRISHNA VISHWAKARMA"
    // Most Indian bank passbooks print name in full caps
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (!RegExp(r'^[A-Z][A-Z\s\.]{4,}$').hasMatch(line)) continue;
      if (!_isValidName(line)) continue;
      // Strategy 2 (ALL CAPS) Line[i]: line
      return _toTitleCase(line);
    }

    // Strategy 3: Title Case line — "Krishna Vishwakarma"
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (!RegExp(r'^[A-Z][a-z]+(\s[A-Z][a-z]+){1,3}$').hasMatch(line)) continue;
      if (!_isValidName(line)) continue;
      // Strategy 3 (Title Case) Line[i]: line
      return line;
    }

    return null;
  }

// Central validation — reused by all strategies
  bool _isValidName(String text) {
    final t = text.trim();

    // Length check
    if (t.length < 4 || t.length > 60) return false;

    // Word count: a name has 2–4 words
    final words = t.split(RegExp(r'\s+'));
    if (words.length < 2 || words.length > 4) return false;

    // Each word must be at least 2 chars and only letters/dots
    if (!words.every((w) => w.length >= 2 && RegExp(r'^[A-Za-z\.]+$').hasMatch(w))) return false;

    // Must not contain any of these — covers addresses, labels, bank info
    final upper = t.toUpperCase();
    const blocklist = [
      'BANK',
      'BRANCH',
      'IFSC',
      'ACCOUNT',
      'BALANCE',
      'STATEMENT',
      'PASSBOOK',
      'DEBIT',
      'CREDIT',
      'ADDRESS',
      'CITY',
      'STATE',
      'COUNTRY',
      'INDIA',
      'PRADESH',
      'HOLDER',
      'JOINT',
      'MOBILE',
      'PHONE',
      'NOMINEE',
      'PAYMENT',
      'INTERFACE',
      'CASHLESS',
      'REGISTERED',
      'STANDING',
      'PRODUCT',
      'CURRENCY',
      'MICR',
      'BILLPAY',
      'NONE',
      'NULL',
      'LIMITED',
      'LTD',
      'ANYTIME',
      'ANYWHERE',
      'RECEIVE',
      'MONEY',
      'SEND',
      'YOUR',
      'USE',
      'GRAM',
      'POST',
      'VILL',
      'DIST',
      'TEHSIL',
      'THANA',
      'DEORIA',
      'BARHAJ',
      'BARAMAD',
      'KHORI',
      'PAKRI',
    ];
    if (blocklist.any((w) => upper.contains(w))) return false;

    return true;
  }

  String _toTitleCase(String text) {
    return text.trim().split(RegExp(r'\s+')).map((w) {
      if (w.isEmpty) return w;
      return w[0].toUpperCase() + w.substring(1).toLowerCase();
    }).join(' ');
  }
}

class _AccountCandidate {
  final String digits;
  final int score;
  const _AccountCandidate(this.digits, this.score);
}
