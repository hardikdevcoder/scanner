/// Validates a credit/debit card number using the Luhn algorithm.
/// Implemented manually — no third-party library used.
class LuhnValidator {
  /// Returns true if [cardNumber] passes the Luhn check.
  static bool isValidCard(String cardNumber) {
    // Strip spaces and non-digit characters
    final digits = cardNumber.replaceAll(RegExp(r'\D'), '');

    if (digits.isEmpty || digits.length < 13 || digits.length > 19) {
      return false;
    }

    int sum = 0;
    bool alternate = false;

    // Traverse from right to left
    for (int i = digits.length - 1; i >= 0; i--) {
      int n = int.parse(digits[i]);

      if (alternate) {
        n *= 2;
        if (n > 9) {
          n -= 9; // Same as summing the two digits
        }
      }

      sum += n;
      alternate = !alternate;
    }

    return sum % 10 == 0;
  }
}
