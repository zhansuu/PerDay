const int maxExactMinorAmount = 9007199254740991;

// Current ISO 4217 codes plus historical codes retained for existing records.
const Set<String> supportedCurrencies = {
  'AED',
  'AFN',
  'ALL',
  'AMD',
  'ANG',
  'AOA',
  'ARS',
  'AUD',
  'AWG',
  'AZN',
  'BAM',
  'BBD',
  'BDT',
  'BGN',
  'BHD',
  'BIF',
  'BMD',
  'BND',
  'BOB',
  'BOV',
  'BRL',
  'BSD',
  'BTN',
  'BWP',
  'BYN',
  'BZD',
  'CAD',
  'CDF',
  'CHE',
  'CHF',
  'CHW',
  'CLF',
  'CLP',
  'CNY',
  'COP',
  'COU',
  'CRC',
  'CUC',
  'CUP',
  'CVE',
  'CZK',
  'DJF',
  'DKK',
  'DOP',
  'DZD',
  'EGP',
  'ERN',
  'ETB',
  'EUR',
  'FJD',
  'FKP',
  'GBP',
  'GEL',
  'GHS',
  'GIP',
  'GMD',
  'GNF',
  'GTQ',
  'GYD',
  'HKD',
  'HNL',
  'HRK',
  'HTG',
  'HUF',
  'IDR',
  'ILS',
  'INR',
  'IQD',
  'IRR',
  'ISK',
  'JMD',
  'JOD',
  'JPY',
  'KES',
  'KGS',
  'KHR',
  'KMF',
  'KPW',
  'KRW',
  'KWD',
  'KYD',
  'KZT',
  'LAK',
  'LBP',
  'LKR',
  'LRD',
  'LSL',
  'LYD',
  'MAD',
  'MDL',
  'MGA',
  'MKD',
  'MMK',
  'MNT',
  'MOP',
  'MRU',
  'MUR',
  'MVR',
  'MWK',
  'MXN',
  'MXV',
  'MYR',
  'MZN',
  'NAD',
  'NGN',
  'NIO',
  'NOK',
  'NPR',
  'NZD',
  'OMR',
  'PAB',
  'PEN',
  'PGK',
  'PHP',
  'PKR',
  'PLN',
  'PYG',
  'QAR',
  'RON',
  'RSD',
  'RUB',
  'RWF',
  'SAR',
  'SBD',
  'SCR',
  'SDG',
  'SEK',
  'SGD',
  'SHP',
  'SLE',
  'SLL',
  'SOS',
  'SRD',
  'SSP',
  'STN',
  'SVC',
  'SYP',
  'SZL',
  'THB',
  'TJS',
  'TMT',
  'TND',
  'TOP',
  'TRY',
  'TTD',
  'TWD',
  'TZS',
  'UAH',
  'UGX',
  'USD',
  'USN',
  'UYI',
  'UYU',
  'UYW',
  'UZS',
  'VED',
  'VES',
  'VND',
  'VUV',
  'WST',
  'XAF',
  'XAG',
  'XAU',
  'XBA',
  'XBB',
  'XBC',
  'XBD',
  'XCD',
  'XCG',
  'XDR',
  'XOF',
  'XPD',
  'XPF',
  'XPT',
  'XSU',
  'XUA',
  'XXX',
  'YER',
  'ZAR',
  'ZMW',
  'ZWG',
  'ZWL',
};

int currencyDecimals(String currency) {
  final code = currency.trim().toUpperCase();
  if (!supportedCurrencies.contains(code)) {
    throw ArgumentError.value(currency, 'currency', '货币必须是有效的 ISO 4217 代码');
  }
  const zero = {
    'BIF',
    'CLP',
    'DJF',
    'GNF',
    'ISK',
    'JPY',
    'KMF',
    'KRW',
    'PYG',
    'RWF',
    'UGX',
    'UYI',
    'VND',
    'VUV',
    'XAF',
    'XOF',
    'XPF',
  };
  const three = {'BHD', 'IQD', 'JOD', 'KWD', 'LYD', 'OMR', 'TND'};
  if (zero.contains(code)) return 0;
  if (three.contains(code)) return 3;
  if (code == 'CLF' || code == 'UYW') return 4;
  return 2;
}

/// Parse directly into minor units; no floating-point arithmetic or rounding.
int parseAmount(String input, String currency) {
  final decimals = currencyDecimals(currency);
  final text = input.trim();
  final pattern = RegExp(r'^([+-]?)(\d+|\d{1,3}(?:,\d{3})+)(?:\.(\d+))?$');
  final match = pattern.firstMatch(text);
  if (match == null) throw const FormatException('请输入有效金额');
  final fraction = match.group(3) ?? '';
  if (fraction.length > decimals) {
    throw FormatException('$currency 最多支持 $decimals 位小数');
  }
  final whole = match.group(2)!.replaceAll(',', '');
  final digits = '$whole${fraction.padRight(decimals, '0')}';
  final value = int.tryParse(digits);
  if (value == null || value > maxExactMinorAmount) {
    throw const FormatException('金额超出精确存储范围');
  }
  return match.group(1) == '-' ? -value : value;
}

/// Integer ledger amounts format exactly; fractional minor units are estimates.
String formatMoney(
  num amountMinor,
  String currency, {
  bool includeCurrency = true,
}) {
  if (!amountMinor.isFinite) {
    throw ArgumentError.value(amountMinor, 'amountMinor');
  }
  final code = currency.trim().toUpperCase();
  final decimals = currencyDecimals(code);
  String absolute;
  if (amountMinor is int) {
    final digits = amountMinor.abs().toString().padLeft(decimals + 1, '0');
    absolute = decimals == 0
        ? digits
        : '${digits.substring(0, digits.length - decimals)}.${digits.substring(digits.length - decimals)}';
  } else {
    var factor = 1;
    for (var i = 0; i < decimals; i++) {
      factor *= 10;
    }
    absolute = (amountMinor.abs() / factor).toStringAsFixed(decimals);
  }
  final parts = absolute.split('.');
  final grouped = parts.first.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (match) => '${match[1]},',
  );
  final fraction = decimals == 0 ? '' : '.${parts[1]}';
  final sign = amountMinor < 0 ? '-' : '';
  final result = '$sign$grouped$fraction';
  return includeCurrency ? '$code $result' : result;
}
