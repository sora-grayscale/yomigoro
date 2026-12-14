/// A note on a book, at a page or not: a passage, a thought while reading
class BookMemo {
  const BookMemo({
    this.id,
    required this.bookId,
    this.page,
    required this.text,
    required this.created,
  });

  final int? id;
  final int bookId;
  final int? page;
  final String text;
  final DateTime created;

  BookMemo copyWith({int? id, int? bookId}) => BookMemo(
        id: id ?? this.id,
        bookId: bookId ?? this.bookId,
        page: page,
        text: text,
        created: created,
      );

  Map<String, Object?> toJSON() => {
        if (id != null) 'id': id,
        'book_id': bookId,
        'page': page,
        'text': text,
        'created': created.toIso8601String(),
      };

  /// Null for a row that can't be read
  static BookMemo? fromJSON(Map<String, Object?> json) {
    final id = json['id'];
    final bookId = json['book_id'];
    final page = json['page'];
    final text = json['text'];
    final created = json['created'];
    if (bookId is! int || text is! String || created is! String) return null;
    if (id != null && id is! int) return null;
    if (page != null && page is! int) return null;
    final date = DateTime.tryParse(created);
    if (date == null) return null;
    return BookMemo(
      id: id as int?,
      bookId: bookId,
      page: page as int?,
      text: text,
      created: date,
    );
  }

  /// By page, the ones without a page last; then as they were written
  static int compare(BookMemo a, BookMemo b) {
    final pa = a.page;
    final pb = b.page;
    if (pa != pb) {
      if (pa == null) return 1;
      if (pb == null) return -1;
      return pa.compareTo(pb);
    }
    return a.created.compareTo(b.created);
  }
}
