const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _two(int v) => v.toString().padLeft(2, '0');

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// "Today, 14:05", "Yesterday, 09:30" or "12 Nov 2026".
String formatDate(DateTime date, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final time = '${_two(date.hour)}:${_two(date.minute)}';
  if (_sameDay(date, current)) return 'Today, $time';
  if (_sameDay(date, current.subtract(const Duration(days: 1)))) {
    return 'Yesterday, $time';
  }
  return '${date.day} ${_months[date.month - 1]} ${date.year}';
}

String formatDuration(Duration d) {
  final minutes = d.inMinutes;
  final seconds = d.inSeconds % 60;
  if (minutes > 0) return '${minutes}m ${_two(seconds)}s';
  return '${d.inSeconds}s';
}

String backupStamp(DateTime d) => '${d.year}${_two(d.month)}${_two(d.day)}';

/// "12 May 2029"
String formatDay(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';
