String? validateAccountName(String? input) {
  final length = input?.trim().length ?? 0;
  return length < 2 || length > 120
      ? 'Enter a name between 2 and 120 characters.'
      : null;
}

String? validateAccountEmail(String? input) {
  final email = input?.trim() ?? '';
  return email.length <= 254 &&
          RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
      ? null
      : 'Enter a valid email address.';
}

String? validateAccountPassword(String? input) {
  final password = input ?? '';
  return password.length >= 8 &&
          password.length <= 128 &&
          RegExp('[A-Z]').hasMatch(password) &&
          RegExp('[0-9]').hasMatch(password)
      ? null
      : 'Use 8–128 characters with a capital letter and a number.';
}
