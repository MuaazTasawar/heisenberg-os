// Number, money and date formatting. Everything returns an em dash for values that cannot be
// shown, so a missing number never appears as "NaN" or "null". The same rules as the web app.

/// What is shown for a value that is missing.
const String notAvailable = '\u2014';

bool _isNumber(num? value) => value != null && value.isFinite;

// Digits grouped in threes: 1234567 -> 1,234,567. Expects only digits.
String _group(String digits) {
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

// The absolute value with exactly `digits` decimals and grouped thousands, and whether it is
// negative once rounded ("-0.4" shown with no decimals is just "0").
({String text, bool negative}) _fixed(num value, int digits) {
  final fixed = value.abs().toStringAsFixed(digits);
  final parts = fixed.split('.');
  final grouped = _group(parts[0]);
  final text = parts.length > 1 ? '$grouped.${parts[1]}' : grouped;
  final isZero = !RegExp(r'[1-9]').hasMatch(fixed);
  return (text: text, negative: value < 0 && !isZero);
}

/// $1,234 (or $1,234.50 with [cents]).
String formatMoney(num? value, {bool cents = false}) {
  if (!_isNumber(value)) return notAvailable;
  final fixed = _fixed(value!, cents ? 2 : 0);
  return '${fixed.negative ? '-' : ''}\$${fixed.text}';
}

/// $999, $1.2K, $15.6K, $1.5M, $2B: for tiles with little room.
String formatCompactMoney(num? value) {
  if (!_isNumber(value)) return notAvailable;
  final abs = value!.abs();
  if (abs < 1000) return formatMoney(value);

  const sizes = <double>[1e3, 1e6, 1e9];
  const suffixes = <String>['K', 'M', 'B'];
  var index = 0;
  for (var i = 0; i < sizes.length; i++) {
    if (abs >= sizes[i]) index = i;
  }
  var scaled = (abs / sizes[index] * 10).round() / 10;
  // 999.96K rounds to 1000K: show it as 1M instead
  if (scaled >= 1000 && index < sizes.length - 1) {
    index += 1;
    scaled = (abs / sizes[index] * 10).round() / 10;
  }
  final text = scaled == scaled.roundToDouble() ? scaled.toStringAsFixed(0) : scaled.toString();
  return '${value < 0 ? '-' : ''}\$$text${suffixes[index]}';
}

/// A plain number with thousands separators and at most [digits] decimals (no trailing zeros).
String formatNumber(num? value, [int digits = 0]) {
  if (!_isNumber(value)) return notAvailable;
  final fixed = _fixed(value!, digits);
  var text = fixed.text;
  if (text.contains('.')) text = text.replaceFirst(RegExp(r'\.?0+$'), '');
  return '${fixed.negative ? '-' : ''}$text';
}

/// 20.4 kg: up to two decimals, no trailing zeros.
String formatKg(num? value) {
  if (!_isNumber(value)) return notAvailable;
  return '${formatNumber(value, 2)} kg';
}

/// Formats a value that is already a percentage (75 -> "75%").
String formatPercent(num? value, [int digits = 0]) {
  if (!_isNumber(value)) return notAvailable;
  final fixed = _fixed(value!, digits);
  return '${fixed.negative ? '-' : ''}${fixed.text}%';
}

/// A 0-100 score with one decimal (61.5).
String formatScore(num? value) {
  if (!_isNumber(value)) return notAvailable;
  final fixed = _fixed(value!, 1);
  return '${fixed.negative ? '-' : ''}${fixed.text}';
}

/// "1 piece", "3 pieces".
String pluralize(int count, String singular, [String? plural]) {
  return '${formatNumber(count)} ${count == 1 ? singular : (plural ?? '${singular}s')}';
}

const List<String> _months = <String>['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

DateTime? _toDate(Object? value) {
  if (value is DateTime) return value;
  if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
  return null;
}

/// Nov 17, 2026 (in the phone's time zone).
String formatDate(Object? value) {
  final date = _toDate(value)?.toLocal();
  if (date == null) return notAvailable;
  return '${_months[date.month - 1]} ${date.day}, ${date.year}';
}

/// Nov 17, 2026, 3:04 PM (in the phone's time zone).
String formatDateTime(Object? value) {
  final date = _toDate(value)?.toLocal();
  if (date == null) return notAvailable;
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  final suffix = date.hour < 12 ? 'AM' : 'PM';
  return '${formatDate(date)}, $hour:$minute $suffix';
}

/// "just now", "5 min ago", "3 h ago", "2 d ago"; older than a week falls back to the date.
String formatRelative(Object? value, {DateTime? now}) {
  final date = _toDate(value);
  if (date == null) return notAvailable;
  final seconds = ((now ?? DateTime.now()).difference(date).inMilliseconds / 1000).round();
  if (seconds < -60) return formatDateTime(date); // clearly in the future
  if (seconds < 45) return 'just now';
  final minutes = (seconds / 60).round();
  if (minutes < 60) return '$minutes min ago';
  final hours = (minutes / 60).round();
  if (hours < 24) return '$hours h ago';
  final days = (hours / 24).round();
  if (days < 7) return '$days d ago';
  return formatDate(date);
}
