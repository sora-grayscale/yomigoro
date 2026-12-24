import 'package:equatable/equatable.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_state.dart';

class DisplayCubit extends HydratedCubit<DisplayState> {
  DisplayCubit()
      : super(DisplayState.initial().copyWith(grouping: _groupingBefore()));

  // each tab had its own before: the one of the books read goes for all
  static BookGrouping _groupingBefore() {
    final json = HydratedBloc.storage.read('SortFinishedBooksBloc');
    try {
      if (json is Map) {
        return SortState.fromJsonWithSeriesByDefault(
                Map<String, dynamic>.from(json))
            .grouping;
      }
    } catch (_) {}
    return BookGrouping.series;
  }

  void setDisplayType(DisplayType type) {
    final other = state.copyWith(type: type).isGrid == state.isGrid
        ? state.other
        : state.type;
    emit(state.copyWith(type: type, other: other));
  }

  void setShowBookFormatOnList(bool value) {
    emit(state.copyWith(bookFormatOnList: value));
  }

  void setShowSortAttributesOnList(bool value) {
    emit(state.copyWith(sortAttributesOnList: value));
  }

  void setShowTagsOnList(bool value) {
    emit(state.copyWith(tagsOnList: value));
  }

  void setShowTitleOverCover(bool value) {
    emit(state.copyWith(showTitleOverCover: value));
  }

  void setShowNumberOfBooks(bool value) {
    emit(state.copyWith(showNumberOfBooks: value));
  }

  void setShowCurrentRead(bool value) {
    emit(state.copyWith(showCurrentRead: value));
  }

  /// The covers or a list, in the way of each that was used last
  void setGrid(bool grid) {
    if (grid == state.isGrid) return;
    emit(state.copyWith(type: state.other, other: state.type));
  }

  void setGrouping(BookGrouping grouping) =>
      emit(state.copyWith(grouping: grouping));

  /// Null for all
  void setCategory(String? category) =>
      emit(state.copyWith(category: category, resetCategory: category == null));

  void setGridSize(int value) {
    emit(state.copyWith(gridSize: value));
  }

  @override
  DisplayState? fromJson(Map<String, dynamic> json) => DisplayState.fromJson({
        ...json,
        'grouping': json['grouping'] ?? _groupingBefore().name,
      });

  @override
  Map<String, dynamic>? toJson(DisplayState state) => state.toJson();
}

class DisplayState extends Equatable {
  final DisplayType type;
  final bool bookFormatOnList;
  final bool showNumberOfBooks;
  final bool showCurrentRead;
  final bool sortAttributesOnList;
  final bool showTitleOverCover;
  final bool tagsOnList;
  final int gridSize;

  /// The type of a list while covers are shown, and of covers otherwise
  final DisplayType? _other;

  /// Of all the tabs of the shelf
  final BookGrouping grouping;

  /// The name of the one shown on all the tabs, null for all
  final String? category;

  bool get isGrid =>
      type == DisplayType.grid || type == DisplayType.detailedGrid;

  DisplayType get other =>
      _other ?? (isGrid ? DisplayType.list : DisplayType.grid);

  const DisplayState({
    required this.type,
    required this.bookFormatOnList,
    required this.showNumberOfBooks,
    this.showCurrentRead = true,
    required this.sortAttributesOnList,
    required this.showTitleOverCover,
    required this.tagsOnList,
    required this.gridSize,
    DisplayType? other,
    this.grouping = BookGrouping.series,
    this.category,
  }) : _other = other;

  factory DisplayState.initial() {
    return const DisplayState(
      type: DisplayType.list,
      bookFormatOnList: true,
      showNumberOfBooks: true,
      sortAttributesOnList: true,
      showTitleOverCover: true,
      tagsOnList: false,
      gridSize: 3,
    );
  }

  DisplayState copyWith({
    DisplayType? type,
    bool? bookFormatOnList,
    bool? showNumberOfBooks,
    bool? showCurrentRead,
    bool? sortAttributesOnList,
    bool? showTitleOverCover,
    bool? tagsOnList,
    int? gridSize,
    DisplayType? other,
    BookGrouping? grouping,
    String? category,
    bool resetCategory = false,
  }) {
    return DisplayState(
      type: type ?? this.type,
      bookFormatOnList: bookFormatOnList ?? this.bookFormatOnList,
      showNumberOfBooks: showNumberOfBooks ?? this.showNumberOfBooks,
      showCurrentRead: showCurrentRead ?? this.showCurrentRead,
      sortAttributesOnList: sortAttributesOnList ?? this.sortAttributesOnList,
      showTitleOverCover: showTitleOverCover ?? this.showTitleOverCover,
      tagsOnList: tagsOnList ?? this.tagsOnList,
      gridSize: gridSize ?? this.gridSize,
      other: other ?? _other,
      grouping: grouping ?? this.grouping,
      category: resetCategory ? null : category ?? this.category,
    );
  }

  Map<String, dynamic> toJson() => {
        'display_state': _displayTypeToString(type),
        'book_format_on_list': bookFormatOnList,
        'show_number_of_books': showNumberOfBooks,
        'show_current_read': showCurrentRead,
        'sort_attributes_on_list': sortAttributesOnList,
        'show_title_over_cover': showTitleOverCover,
        'tags_on_list': tagsOnList,
        'grid_size': gridSize,
        if (_other != null) 'other_type': _displayTypeToString(_other!),
        'grouping': grouping.name,
        if (category != null) 'category': category,
      };

  static DisplayState? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;

    final displayStateStr = json['display_state'] as String?;
    final bookFormatOnList = json['book_format_on_list'] as bool? ?? true;
    final showNumberOfBooks = json['show_number_of_books'] as bool? ?? true;
    final sortAttributesOnList =
        json['sort_attributes_on_list'] as bool? ?? true;
    final showTitleOverCover = json['show_title_over_cover'] as bool? ?? true;
    final tagsOnList = json['tags_on_list'] as bool? ?? false;
    final gridSize = json['grid_size'] as int? ?? 3;

    final type = _displayTypeFromString(displayStateStr);
    if (type == null) return null;

    return DisplayState(
      type: type,
      bookFormatOnList: bookFormatOnList,
      showNumberOfBooks: showNumberOfBooks,
      showCurrentRead: json['show_current_read'] as bool? ?? true,
      sortAttributesOnList: sortAttributesOnList,
      showTitleOverCover: showTitleOverCover,
      tagsOnList: tagsOnList,
      gridSize: gridSize,
      other: _displayTypeFromString(json['other_type'] as String?),
      grouping: BookGrouping.values.asNameMap()[json['grouping']] ??
          BookGrouping.series,
      category: json['category'] as String?,
    );
  }

  static String _displayTypeToString(DisplayType type) {
    switch (type) {
      case DisplayType.list:
        return 'list';
      case DisplayType.compactList:
        return 'list_compact';
      case DisplayType.grid:
        return 'grid';
      case DisplayType.detailedGrid:
        return 'grid_detailed';
    }
  }

  static DisplayType? _displayTypeFromString(String? string) {
    switch (string) {
      case 'list':
        return DisplayType.list;
      case 'list_compact':
        return DisplayType.compactList;
      case 'grid':
        return DisplayType.grid;
      case 'grid_detailed':
        return DisplayType.detailedGrid;
      default:
        return null;
    }
  }

  @override
  List<Object?> get props => [
        type,
        bookFormatOnList,
        showNumberOfBooks,
        showCurrentRead,
        sortAttributesOnList,
        showTitleOverCover,
        tagsOnList,
        gridSize,
        _other,
        grouping,
        category,
      ];
}
