class CardDetails {
  final String? cardNumber;
  final String? expiryDate;
  final String? cardHolderName;
  final bool isValid;

  CardDetails({
    this.cardNumber,
    this.expiryDate,
    this.cardHolderName,
    this.isValid = false,
  });

  /// Masked card number e.g. XXXX XXXX XXXX 1234
  String get maskedCardNumber {
    if (cardNumber == null || cardNumber!.length < 4) return 'XXXX XXXX XXXX XXXX';
    final digits = cardNumber!.replaceAll(' ', '');
    final last4 = digits.substring(digits.length - 4);
    final masked = 'XXXX XXXX XXXX $last4';
    return masked;
  }

  bool get hasData => cardNumber != null || expiryDate != null || cardHolderName != null;

  @override
  String toString() =>
      'CardDetails(cardNumber: $cardNumber, expiry: $expiryDate, name: $cardHolderName, valid: $isValid)';
}
