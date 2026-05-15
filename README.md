# Card & Passbook Scanner — Flutter App

A Flutter Android application that uses OCR (Google ML Kit) to scan credit/debit cards and bank passbooks, extracting structured data with manually implemented parsing algorithms.

---

## Features

| Feature | Status |
|---|---|
| Camera & Gallery image input | ✅ |
| Card number extraction + masking | ✅ |
| Expiry date extraction (multiple formats) | ✅ |
| Card holder name extraction | ✅ |
| Luhn algorithm validation (manual) | ✅ |
| Account number extraction | ✅ |
| IFSC code extraction | ✅ (most reliable field) |
| Account holder name extraction | ⚠️ Partial |
| Error states & invalid scan handling | ✅ |
| Unit tests for all parsers | ✅ |

---

## Prerequisites

Make sure these are installed on your Mac:

- Flutter SDK ≥ 3.0 → https://flutter.dev/docs/get-started/install/macos
- Android Studio (with Android SDK)
- A physical Android device **or** an Android emulator (API 21+)
- Java 17 (bundled with Android Studio is fine)

Verify Flutter is ready:
```bash
flutter doctor
```
All checks under **Android toolchain** and **Android Studio** must be green.

---

## Steps to Run

### 1. Clone / download the project
```bash
# If you have it as a zip, unzip it. Then:
cd card_scanner_app
```

### 2. Install dependencies
```bash
flutter pub get
```

### 3. Connect your Android device
Enable **Developer Options** → **USB Debugging** on your phone, then plug it in.

Or start an Android emulator from Android Studio (AVD Manager).

Confirm Flutter sees the device:
```bash
flutter devices
```

### 4. Run the app
```bash
flutter run
```

For a release build:
```bash
flutter build apk --release
# Output: build/app/outputs/flutter-apk/app-release.apk
```

### 5. Run tests
```bash
flutter test
```

---

## Project Structure

```
lib/
├── main.dart                    # App entry point
├── models/
│   ├── card_details.dart        # CardDetails data model
│   └── bank_details.dart        # BankDetails data model
├── parsers/
│   ├── luhn_validator.dart      # Luhn algorithm (manual)
│   ├── card_parser.dart         # Card OCR text parser (manual)
│   └── passbook_parser.dart     # Passbook OCR text parser (manual)
├── screens/
│   ├── home_screen.dart         # Home / launcher screen
│   ├── card_scanner_screen.dart # Card scanning UI
│   └── passbook_scanner_screen.dart # Passbook scanning UI
├── widgets/
│   ├── extracted_data_card.dart # Reusable data display card
│   └── image_preview.dart       # Scanned image preview
└── utils/
    └── ocr_service.dart         # ML Kit OCR wrapper

test/
└── parser_test.dart             # Unit tests (Luhn + Card + Passbook)
```

---

## Libraries Used

| Library | Purpose |
|---|---|
| `google_mlkit_text_recognition` | On-device OCR text extraction |
| `image_picker` | Camera & gallery image capture |
| `camera` | Low-level camera access |
| `permission_handler` | Runtime camera/storage permissions |

> **No parsing library was used.** All data extraction logic (card number, expiry, IFSC, account number, name) is hand-written using regex and string manipulation.

---

## Parsing Logic Overview

### Card Parser (`card_parser.dart`)
1. **Normalize OCR noise** — fixes common misreads (O→0, I→1, l→1, S→5, B→8)
2. **Card number** — tries 3 strategies:
   - Regex for 4×4-digit groups (most cards)
   - Regex for 13–19 consecutive digits (Amex, Maestro)
   - Line-by-line digit extraction as fallback
   - Each candidate is validated with Luhn before accepting
3. **Expiry date** — handles `MM/YY`, `MM-YY`, `MM/YYYY`, and compact `MMYY`
4. **Name** — looks for ALL-CAPS lines matching `[A-Z ]+` with 1–4 words, filtering known non-name keywords (VISA, CREDIT, VALID, etc.)

### Passbook Parser (`passbook_parser.dart`)
1. **Account number** — labelled-field lookup first ("Account No: ..."), then heuristic scan for 9–18 digit sequences, skipping phone numbers
2. **IFSC code** — strict regex `[A-Z]{4}0[A-Z0-9]{6}` per RBI format
3. **Name** — looks for "Name:" or "Account Holder:" labels; falls back to ALL-CAPS name-like lines

### Luhn Algorithm (`luhn_validator.dart`)
Classic right-to-left digit doubling, implemented manually without any library.

---

## Accuracy Summary

### Credit / Debit Card Scanning
Card data extraction is generally reliable for standard embossed cards:

- **Card number** — high accuracy; Luhn validation filters out most false positives
- **Expiry date** — high accuracy across all 4 supported formats
- **Card holder name** — good accuracy for embossed ALL-CAPS names; may fail on printed/flat cards with mixed casing

### Bank Passbook / Document Scanning ⚠️

Passbook scanning accuracy varies significantly across banks due to layout differences:

| Field | Accuracy | Notes |
|---|---|---|
| IFSC code | ✅ High | Strict RBI format (`[A-Z]{4}0[A-Z0-9]{6}`) makes this the most reliable field |
| Account number | ⚠️ Moderate | Works well when a label like "Account No:" is present; less reliable with unlabelled layouts |
| Account holder name | ⚠️ Low–Moderate | Highly dependent on bank layout; label-based detection works but many passbooks don't use standard labels |

**Why passbook results vary by bank:**
- No standardized layout across Indian banks — SBI, HDFC, Canara, BOB, etc. all use different field placements and label text
- Some passbooks print fields in tabular rows with no explicit labels
- Multi-language passbooks (Hindi + English) can confuse OCR line ordering
- Older passbooks have faded ink, making OCR output noisy

> The IFSC code is the most consistently extracted field because its format is strictly defined by RBI and is visually distinctive (e.g., `SBIN0001234`). Other fields depend on the passbook layout matching the parser's expected patterns.

---

## Assumptions Made

1. **Card numbers** are 13–19 digits and pass the Luhn check. Any sequence that fails Luhn is ignored.
2. **Expiry dates** have a valid month (01–12). Random 4-digit groups are not treated as expiry.
3. **IFSC codes** follow the standard Indian format: 4 alpha + `0` + 6 alphanumeric.
4. **Account numbers** in India are 9–18 digits. 10-digit sequences starting with 6–9 are treated as phone numbers and skipped.
5. **Card holder names** appear in ALL CAPS on the card (standard for embossed cards).
6. **OCR quality** is assumed to be reasonable (clear lighting, minimal blur). Severely degraded images will produce incomplete results.
7. The app processes images **on-device** — no internet connection or backend required.
8. **Passbook field labels** follow common English conventions ("Account No", "Name", "IFSC"). Non-standard or regional-language labels may not be recognized.

---

## What Was Skipped and Why

| Item | Reason |
|---|---|
| **iOS support** | Assignment states Android is mandatory; iOS optional. Skipped to stay within time limit. |
| **Live camera viewfinder for cards** | The `camera` package live preview adds complexity; `image_picker` camera mode is simpler and fully functional for this use case. |
| **Name detection for passbooks from non-labelled text** | Passbook layouts vary enormously across banks; without a label clue, false-positive rates are high. A heuristic fallback is included but noted as best-effort. |
| **Transaction history extraction** | Out of scope per assignment requirements. |
| **Duplicate scan detection** | Flagged in requirements as an edge case; basic state reset between scans is handled. |
| **Multi-bank layout templates** | Building per-bank layout configs for SBI, HDFC, Canara, etc. would significantly improve passbook accuracy but was out of scope for this assignment. |

---

## Edge Cases Handled

- OCR misreads: O/0, I/l/1, etc substitution
- Card numbers with inconsistent spacing or dashes
- Multiple number sequences — only Luhn-valid ones accepted
- Expiry in 4 different formats
- Phone numbers not confused with account numbers
- Missing fields shown as `—` with no crash
- Blurry/partial scans → friendly error message shown

---

## Known Limitations

- Passbook parsing is best-effort for banks with non-standard layouts. IFSC extraction is reliable; account number and name extraction may return incomplete results depending on the bank.
- Card scanning works well for standard embossed international cards. Non-embossed or digital card screenshots may have lower accuracy.
- OCR accuracy drops significantly in low-light conditions or with blurred/angled photos.
