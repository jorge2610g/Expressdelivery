const Map<String, String> expressPhoneDialCodes = {
  'CL': '+56',
  'BO': '+591',
  'PA': '+507',
};

String expressPhoneCountryFromNumber(String? phone) {
  final value = (phone ?? '').trim().replaceAll(RegExp(r'[\s()-]'), '');
  if (value.startsWith('+591')) return 'BO';
  if (value.startsWith('+56')) return 'CL';
  if (value.startsWith('+507')) return 'PA';
  return 'CL';
}

String expressPhoneDialCode(String countryCode) =>
    expressPhoneDialCodes[countryCode.toUpperCase()] ?? '+56';

/// Quita el código de país si el usuario lo escribió sin «+». En Panamá el número local
/// tiene 7 u 8 dígitos: con 8 o menos no se recorta, aunque empiece por 507.
String expressStripDialDigits(String dialDigits, String digits) {
  if (!digits.startsWith(dialDigits)) return digits;
  if (dialDigits == '507' && digits.length <= 8) return digits;
  return digits.substring(dialDigits.length);
}

String expressNormalizePhone(String countryCode, String raw) {
  var digits = raw.replaceAll(RegExp(r'\D'), '');
  final dialDigits =
      expressPhoneDialCode(countryCode).replaceAll(RegExp(r'\D'), '');
  digits = expressStripDialDigits(dialDigits, digits);
  while (digits.startsWith('0')) {
    digits = digits.substring(1);
  }
  return expressPhoneDialCode(countryCode) + digits;
}

String expressLocalPhone(String? phone) {
  final country = expressPhoneCountryFromNumber(phone);
  final dial = expressPhoneDialCode(country);
  final value = (phone ?? '').trim().replaceAll(RegExp(r'[\s()-]'), '');
  return value.startsWith(dial) ? value.substring(dial.length) : value;
}
