/// The pages of a book read on a day: from the page it was at before the
/// first change of the day to the page of the last one
class ReadingLogEntry {
  const ReadingLogEntry({
    required this.bookId,
    required this.day,
    required this.fromPage,
    required this.toPage,
  });

  final int bookId;

  // the day, at midnight local time
  final DateTime day;
  final int fromPage;
  final int toPage;

  /// Only that the day was read on, at a page not known
  bool get isMark => fromPage == toPage;

  /// None when the page was moved back, e.g. for a re-read
  int get pages => toPage > fromPage ? toPage - fromPage : 0;

  static String dayKey(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  /// Null for what isn't a day, e.g. 2026-02-31
  static DateTime? parseDay(Object? key) {
    if (key is! String) return null;
    final parts = key.split('-');
    if (parts.length != 3) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) return null;
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    return date;
  }

  Map<String, Object?> toJSON() => {
        'book_id': bookId,
        'day': dayKey(day),
        'from_page': fromPage,
        'to_page': toPage,
      };

  /// Null for a row that can't be read
  static ReadingLogEntry? fromJSON(Map<String, Object?> json) {
    final bookId = json['book_id'];
    final day = parseDay(json['day']);
    final fromPage = json['from_page'];
    final toPage = json['to_page'];
    if (bookId is! int || day == null || fromPage is! int || toPage is! int) {
      return null;
    }
    return ReadingLogEntry(
      bookId: bookId,
      day: day,
      fromPage: fromPage,
      toPage: toPage,
    );
  }
}
