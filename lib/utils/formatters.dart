// Human-friendly byte, rate, and date/time formatting helpers.

String formatBytes(num bytes, {int decimals = 1}) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '${bytes.round()} B';

  const units = ['KiB', 'MiB', 'GiB', 'TiB', 'PiB'];
  var value = bytes.toDouble() / 1024;
  var index = 0;
  while (value >= 1024 && index < units.length - 1) {
    value /= 1024;
    index++;
  }
  return '${value.toStringAsFixed(decimals)} ${units[index]}';
}

String formatRate(num bytesPerSecond, {int decimals = 1}) =>
    '${formatBytes(bytesPerSecond, decimals: decimals)}/s';

/// Formats a megabits-per-second measurement.
String formatMbps(double mbps) {
  if (mbps >= 1000) return '${(mbps / 1000).toStringAsFixed(2)} Gbps';
  if (mbps >= 1) return '${mbps.toStringAsFixed(1)} Mbps';
  if (mbps <= 0) return '0 Kbps';
  return '${(mbps * 1000).toStringAsFixed(0)} Kbps';
}

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String formatMonthYear(DateTime date) =>
    '${_monthNames[date.month - 1]} ${date.year}';

const _monthAbbreviations = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String formatShortMonth(DateTime date) => _monthAbbreviations[date.month - 1];

String formatShortDate(DateTime date) => '${date.day}/${date.month}';

String formatIsoDate(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

String formatClock(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';