import 'package:equatable/equatable.dart';
import 'package:openreads/core/constants/enums/book_format.dart';
import 'package:openreads/core/constants/enums/book_grouping.dart';
import 'package:openreads/core/constants/enums/sort_type.dart';

class SortState extends Equatable {
  const SortState({
    required this.sortType,
    required this.isAsc,
    required this.onlyFavourite,
    this.years,
    this.tags,
    required this.filterTagsAsAnd,
    this.bookType,
    this.filterOutTags = false,
    this.ignoreArticles = false,
    this.grouping = BookGrouping.none,
    this.category,
  });

  final SortType sortType;
  final bool isAsc;
  final bool onlyFavourite;
  final String? years;
  final String? tags;
  final bool filterTagsAsAnd;
  final BookFormat? bookType;
  final bool filterOutTags;
  final bool ignoreArticles;
  final BookGrouping grouping;

  /// The name of the category shown, null for all
  final String? category;

  SortState copyWith({
    SortType? sortType,
    bool? isAsc,
    bool? onlyFavourite,
    String? years,
    bool resetYears = false,
    String? tags,
    bool resetTags = false,
    bool? filterTagsAsAnd,
    BookFormat? bookType,
    bool resetBookType = false,
    bool? filterOutTags,
    bool? ignoreArticles,
    BookGrouping? grouping,
    String? category,
    bool resetCategory = false,
  }) {
    return SortState(
      sortType: sortType ?? this.sortType,
      isAsc: isAsc ?? this.isAsc,
      onlyFavourite: onlyFavourite ?? this.onlyFavourite,
      years: resetYears ? null : years ?? this.years,
      tags: resetTags ? null : tags ?? this.tags,
      filterTagsAsAnd: filterTagsAsAnd ?? this.filterTagsAsAnd,
      bookType: resetBookType ? null : bookType ?? this.bookType,
      filterOutTags: filterOutTags ?? this.filterOutTags,
      ignoreArticles: ignoreArticles ?? this.ignoreArticles,
      grouping: grouping ?? this.grouping,
      category: resetCategory ? null : category ?? this.category,
    );
  }

  factory SortState.fromJson(Map<String, dynamic> json) {
    final sortTypeInt = json['sort_type'] as int;
    final isAsc = json['sort_order'] as bool;
    final onlyFavourite = json['only_favourite'] as bool;
    final years = json['years'] as String?;
    final tags = json['tags'] as String?;
    final filterTagsAsAnd = json['filter_tags_as_and'] as bool;
    final filterOutTags = json['filter_out_tags'] as bool;
    final bookType = json['filter_book_type'] as String?;
    final ignoreArticles = json['ignore_articles'] as bool? ?? false;
    final grouping =
        BookGrouping.values.asNameMap()[json['grouping']] ?? BookGrouping.none;

    final sortType = sortTypeInt < SortType.values.length
        ? SortType.values[sortTypeInt]
        : SortType.byTitle;

    return SortState(
      sortType: sortType,
      isAsc: isAsc,
      onlyFavourite: onlyFavourite,
      years: years,
      tags: tags,
      filterTagsAsAnd: filterTagsAsAnd,
      bookType: bookType == null ? null : BookFormat.values.byName(bookType),
      filterOutTags: filterOutTags,
      ignoreArticles: ignoreArticles,
      grouping: grouping,
      category: json['category'] as String?,
    );
  }

  // Openreads JA: series are grouped in the books to read and the books
  // read by default. Lists saved before that are changed once, unless
  // they were grouped by author.
  static const _seriesByDefaultKey = 'ja_series_by_default';

  static SortState fromJsonWithSeriesByDefault(Map<String, dynamic> json) {
    final state = SortState.fromJson(json);
    if (json[_seriesByDefaultKey] == true ||
        state.grouping != BookGrouping.none) {
      return state;
    }
    return state.copyWith(grouping: BookGrouping.series);
  }

  Map<String, dynamic>? toJsonWithSeriesByDefault() => {
        ...toJson()!,
        _seriesByDefaultKey: true,
      };

  Map<String, dynamic>? toJson() {
    return {
      'sort_type': sortType.index,
      'sort_order': isAsc,
      'only_favourite': onlyFavourite,
      'years': years,
      'tags': tags,
      'filter_tags_as_and': filterTagsAsAnd,
      'filter_book_type': bookType?.name,
      'filter_out_tags': filterOutTags,
      'ignore_articles': ignoreArticles,
      'grouping': grouping.name,
      'category': category,
    };
  }

  @override
  List<Object?> get props => [
        sortType,
        isAsc,
        onlyFavourite,
        years,
        tags,
        filterTagsAsAnd,
        bookType,
        filterOutTags,
        ignoreArticles,
        grouping,
        category,
      ];
}
