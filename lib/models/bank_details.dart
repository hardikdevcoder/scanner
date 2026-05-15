class BankDetails {
  final String? accountHolderName;
  final String? accountNumber;
  final String? ifscCode;

  BankDetails({
    this.accountHolderName,
    this.accountNumber,
    this.ifscCode,
  });

  bool get hasData =>
      accountHolderName != null || accountNumber != null || ifscCode != null;

  @override
  String toString() =>
      'BankDetails(name: $accountHolderName, account: $accountNumber, ifsc: $ifscCode)';
}
