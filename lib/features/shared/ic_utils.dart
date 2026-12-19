String normalizeIc(String input) {
  // keep digits only
  return input.replaceAll(RegExp(r'[^0-9]'), '');
}

bool isValidIc(String icDigits) {
  // Simple validation for Malaysia IC: usually 12 digits
  return icDigits.length == 12;
}
