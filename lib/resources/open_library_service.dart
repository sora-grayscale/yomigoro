import 'package:flutter/services.dart';
import 'package:http/http.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/model/ol_author_result.dart';
import 'package:openreads/model/ol_edition_result.dart';
import 'package:openreads/model/ol_search_result.dart';
import 'package:openreads/model/ol_work_result.dart';
import 'package:openreads/resources/japanese_book_service.dart';
import 'package:openreads/resources/ndl_search_service.dart';

class OpenLibraryService {
  static const baseUrl = 'https://openlibrary.org';
  static const coversBaseUrl = 'https://covers.openlibrary.org';

  Future<OLSearchResult> getResults({
    required String query,
    required int offset,
    required int limit,
    required OLSearchType searchType,
  }) async {
    final searchTypeParam = searchType == OLSearchType.general
        ? 'q'
        : searchType == OLSearchType.author
            ? 'author'
            : searchType == OLSearchType.title
                ? 'title'
                : searchType == OLSearchType.isbn
                    ? 'isbn'
                    : 'q';
    const modeParam = '&mode=everything';
    const fieldsParam =
        '&fields=key,title,subtitle,author_key,author_name,editions,number_of_pages_median,first_publish_year,isbn,edition_key,cover_edition_key,cover_i';
    final offsetParam = '&offset=$offset';
    final limitParam = '&limit=$limit';

    final uri = Uri.parse(
      '$baseUrl/search.json?$searchTypeParam=${Uri.encodeQueryComponent(query)}$limitParam$offsetParam$modeParam$fieldsParam',
    );

    final response = await get(uri).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw ClientException(
          'Open Library returned ${response.statusCode}', uri);
    }
    return openLibrarySearchResultFromJson(response.body);
  }

  Future<OLEditionResult> getEdition(String edition) async {
    final uri = Uri.parse('$baseUrl/works/$edition.json');
    final response = await get(uri);
    return openLibraryEditionResultFromJson(response.body);
  }

  Future<OLWorkResult> getWork(String work) async {
    final uri = Uri.parse('$baseUrl/$work.json');
    final response = await get(uri);
    return openLibraryWorkResultFromJson(response.body);
  }

  // returns 404 instead of a blank image if there is no cover
  static String getCoverUrlByISBN(String isbn) =>
      '$coversBaseUrl/b/isbn/$isbn-L.jpg?default=false';

  Future<Uint8List?> getCover(String isbn) async {
    // Hanmoto has most covers of Japanese books, Open Library only some
    if (NDLSearchService.isJapaneseISBN(isbn)) {
      try {
        final response = await get(
          Uri.parse(OpenBDService.getHanmotoCoverUrl(isbn)),
        );

        if (response.statusCode == 200 && response.bodyBytes.length >= 500) {
          return response.bodyBytes;
        }
      } catch (e) {
        // try Open Library
      }
    }

    try {
      final response = await get(
        Uri.parse('$coversBaseUrl/b/isbn/$isbn-L.jpg'),
      );

      // If the response is less than 500 bytes,
      // probably the cover is not available
      if (response.bodyBytes.length < 500) return null;

      return response.bodyBytes;
    } catch (e) {
      return null;
    }
  }

  Future<OLEditionResult?> getEditionByISBN({
    required String isbn,
  }) async {
    final uri = Uri.parse(
      '$baseUrl/isbn/$isbn.json',
    );

    final response = await get(uri);

    if (response.statusCode == 200) {
      return openLibraryEditionResultFromJson(response.body);
    } else {
      return null;
    }
  }

  Future<OLAuthorResult?> getAuthor({
    required String key,
  }) async {
    final uri = Uri.parse(
      '$baseUrl$key.json',
    );

    final response = await get(uri);

    if (response.statusCode == 200) {
      return openLibraryAuthorResultFromJson(response.body);
    } else {
      return null;
    }
  }
}
