import 'package:openreads/model/ndl_search_result.dart';

Iterable<String> _strings(dynamic value) => (value is List ? value : [value])
    .whereType<String>()
    .map((s) => s.trim())
    .where((s) => s.isNotEmpty);

String? _isbn(Iterable<String> raw) {
  final ids = raw.where(isISBN).map(normalizeISBN).whereType<String>().toSet();
  return ids.length == 1 && ids.single.startsWith('9784') ? ids.single : null;
}

String? _literal(dynamic field) {
  if (field is! Map) return null;
  final description = field['rdf:Description'];
  if (description is! Map) return null;
  final value = description['rdf:value-s'];
  return value is String ? value : null;
}

final _class = RegExp(r'/class/(ndc|ndlc)\d*/([^/]+)$');

String? _classification(Map book) => joinCodes([
      for (final subject in _strings(book['dcterms:subject_rdf:resource-u'])
          .map(_class.firstMatch)
          .whereType<RegExpMatch>())
        '${subject[1]}:${subject[2]}',
      if (_strings(book['dcterms:audience-s']).contains('児童')) 'for:児童',
    ]);

// Japan Search's national bibliography includes videos and recordings.
// Only the ISBN links on the bibliographic resource identify the edition.
Iterable<NDLSearchResult> japanSearchBooks(List items) sync* {
  final seen = <String>{};
  for (final item in items.whereType<Map>()) {
    final rdf = item['bibnl-rdf:RDF'];
    if (rdf is! Map) continue;
    final book = rdf['dcndl:BibResource'];
    if (book is! Map || book['dcndl:materialType_rdfs:label-s'] != '図書') {
      continue;
    }
    final links = _strings(book['rdfs:seeAlso_rdf:resource-u']);
    final isbn = _isbn(links
        .map(Uri.tryParse)
        .whereType<Uri>()
        .where((u) =>
            u.host == 'iss.ndl.go.jp' &&
            u.pathSegments.length == 2 &&
            u.pathSegments.first == 'isbn')
        .map((u) => u.pathSegments.last));
    final title = _literal(book['dc:title']);
    final authors = _strings(book['dc:creator-s']).toList();
    if (title == null ||
        title.trim().isEmpty ||
        authors.isEmpty ||
        isbn == null ||
        !seen.add(isbn)) {
      continue;
    }
    final volume = _literal(book['dcndl:volume']);
    final edition = _strings(book['dcndl:edition-s']).join(' ');
    final subtitle = [
      if (volume != null) volume,
      if (edition.isNotEmpty) edition
    ].join(' · ');
    final publisher = book['dcterms:publisher'];
    final agent = publisher is Map ? publisher['foaf:Agent'] : null;
    final date = formatPublicationDate(book['dcterms:date-s']?.toString());
    final extent = book['dcterms:extent-s']?.toString() ?? '';
    final pages = RegExp(r'^(\d+)\s*p').firstMatch(extent);
    final keys = authors.map(withoutRole).toList();
    final common = item['common'];
    yield NDLSearchResult(
      title: title,
      subtitle: subtitle.isEmpty ? null : subtitle,
      authors: authors,
      creatorKeys: keys,
      isbn: isbn,
      volume: volume,
      edition: edition.isEmpty ? null : edition,
      titleReading: formatTitleReading(
          common is Map ? common['titleYomi']?.toString() : null),
      publisher: agent is Map ? agent['foaf:name-s']?.toString() : null,
      publicationDate: date,
      publicationYear: date == null ? null : int.tryParse(date.substring(0, 4)),
      pages: pages == null ? null : int.tryParse(pages[1]!),
      series: formatLabel(_literal(book['dcndl:seriesTitle'])),
      isManga: _strings(book['dcterms:subject_rdf:resource-u'])
          .any((s) => s.endsWith('/726.1')),
      classification: _classification(book),
    );
  }
}
