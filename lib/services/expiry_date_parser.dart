/// Finds expiry dates in text recognised from a document photo
/// (ID card, passport, licence, insurance ...). Pure logic, unit-tested.
class ExpiryDateParser {
  ExpiryDateParser._();

  static const _months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };
  static const _monthPattern = 'jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec';

  static final _numeric =
      RegExp(r'(\d{1,2})\s*[./\-]\s*(\d{1,2})\s*[./\-]\s*(\d{4})');
  static final _iso =
      RegExp(r'(\d{4})\s*[./\-]\s*(\d{1,2})\s*[./\-]\s*(\d{1,2})');
  static final _dayMonthName = RegExp(
    r'(\d{1,2})\s*(?:st|nd|rd|th)?[\s,.\-]*(' '$_monthPattern' r')[a-z]*\.?[\s,.\-]*(\d{4})',
  );
  static final _monthNameDay = RegExp(
    r'(' '$_monthPattern' r')[a-z]*\.?\s*(\d{1,2})(?:st|nd|rd|th)?\s*,?\s*(\d{4})',
  );
  static final _keyword = RegExp(
    r'(date\s*of\s*expiry|expiry|expires|expire|exp\.?|valid\s*(?:until|till|thru|through|to|upto)|good\s*thru)',
  );

  static DateTime? _make(int year, int month, int day) {
    if (year < 1990 || year > 2100) return null;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) return null;
    return date;
  }

  static List<_Found> _scan(String text) {
    final found = <_Found>[];
    void add(int index, DateTime? date) {
      if (date != null) found.add(_Found(index, date));
    }

    for (final m in _numeric.allMatches(text)) {
      var day = int.parse(m.group(1)!);
      var month = int.parse(m.group(2)!);
      if (month > 12 && day <= 12) {
        final tmp = day;
        day = month;
        month = tmp;
      }
      add(m.start, _make(int.parse(m.group(3)!), month, day));
    }
    for (final m in _iso.allMatches(text)) {
      add(m.start, _make(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!)));
    }
    for (final m in _dayMonthName.allMatches(text)) {
      add(m.start, _make(int.parse(m.group(3)!), _months[m.group(2)!]!, int.parse(m.group(1)!)));
    }
    for (final m in _monthNameDay.allMatches(text)) {
      add(m.start, _make(int.parse(m.group(3)!), _months[m.group(1)!]!, int.parse(m.group(2)!)));
    }
    return found;
  }

  /// Every plausible date in [text], oldest first, without duplicates.
  static List<DateTime> findDates(String text) {
    final dates = _scan(text.toLowerCase()).map((f) => f.date).toSet().toList()
      ..sort();
    return dates;
  }

  /// The most likely expiry date: a date right after words like "Expiry" or
  /// "Valid until" if there is one, otherwise the latest date in the text
  /// (issue and birth dates are always earlier than the expiry date).
  static DateTime? bestExpiry(String text) {
    final lower = text.toLowerCase();
    final found = _scan(lower);
    if (found.isEmpty) return null;

    final keywordEnds = _keyword.allMatches(lower).map((m) => m.end).toList();
    final keyed = found.where((f) {
      return keywordEnds.any((end) => f.index >= end - 1 && f.index - end <= 45);
    }).toList();

    final pool = keyed.isNotEmpty ? keyed : found;
    pool.sort((a, b) => a.date.compareTo(b.date));
    return pool.last.date;
  }
}

class _Found {
  const _Found(this.index, this.date);
  final int index;
  final DateTime date;
}
