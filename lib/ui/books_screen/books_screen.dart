import 'package:diacritic/diacritic.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/book_format.dart';
import 'package:openreads/core/constants/enums/book_grouping.dart';
import 'package:openreads/core/constants/enums/shelf_tab.dart';
import 'package:openreads/core/constants/enums/sort_type.dart';
import 'package:openreads/core/helpers/authors.dart';
import 'package:openreads/core/helpers/book_category.dart';
import 'package:openreads/core/helpers/book_sorting.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_finished_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_for_later_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_in_progress_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_state.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_unfinished_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_wanted_books_bloc.dart';
import 'package:openreads/logic/cubit/book_lists_order_cubit.dart';
import 'package:openreads/logic/cubit/books_tab_index_cubit.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/books_screen/widgets/author_shelves.dart';
import 'package:openreads/ui/books_screen/widgets/browse_row.dart';
import 'package:openreads/ui/books_screen/widgets/filters.dart';
import 'package:openreads/ui/books_screen/widgets/current_read.dart';
import 'package:openreads/ui/books_screen/widgets/widgets.dart';
import 'package:openreads/ui/home_screen/widgets/hiding_bars.dart';
import 'package:openreads/ui/wanted_screen/wanted_list.dart';

class BooksScreen extends StatefulWidget {
  const BooksScreen({super.key});

  @override
  State<BooksScreen> createState() => _BooksScreenState();
}

class _BooksScreenState extends State<BooksScreen>
    with AutomaticKeepAliveClientMixin, TickerProviderStateMixin {
  // wanted books have their own tab, they aren't owned yet
  late final Stream<List<Book>> _toReadBooks = bookCubit.toReadBooks
      .map((books) => books.where((e) => !hasTag(e, wantTag)).toList());
  late final Stream<List<Book>> _wantedBooks = bookCubit.toReadBooks
      .map((books) => books.where((e) => hasTag(e, wantTag)).toList());

  late List<ShelfTab> _tabs;
  late TabController _tabController;

  List<Book> _sortReadList({
    required SortState state,
    required List<Book> list,
  }) {
    if (state.onlyFavourite) {
      list = _filterOutFav(list: list);
    }

    if (state.years != null) {
      list = _filterOutYears(list: list, years: state.years!);
    }

    if (state.tags != null) {
      list = _filterTags(
        list: list,
        tags: state.tags!,
        filterTagsAsAnd: state.filterTagsAsAnd,
        filterOutSelectedTags: state.filterOutTags,
      );
    }

    if (state.bookType != null) {
      list = _filterOutBookTypes(list, state.bookType!);
    }

    return _sort(
      list: list,
      sortType: state.sortType,
      isAsc: state.isAsc,
      ignoreArticles: state.ignoreArticles,
    );
  }

  List<Book> _sortInProgressList({
    required SortState state,
    required List<Book> list,
  }) {
    if (state.tags != null) {
      list = _filterTags(
        list: list,
        tags: state.tags!,
        filterTagsAsAnd: state.filterTagsAsAnd,
        filterOutSelectedTags: state.filterOutTags,
      );
    }

    if (state.bookType != null) {
      list = _filterOutBookTypes(list, state.bookType!);
    }

    return _sort(
      list: list,
      sortType: state.sortType,
      isAsc: state.isAsc,
      ignoreArticles: state.ignoreArticles,
    );
  }

  List<Book> _sortForLaterList({
    required SortState state,
    required List<Book> list,
  }) {
    if (state.tags != null) {
      list = _filterTags(
        list: list,
        tags: state.tags!,
        filterTagsAsAnd: state.filterTagsAsAnd,
        filterOutSelectedTags: state.filterOutTags,
      );
    }

    if (state.bookType != null) {
      list = _filterOutBookTypes(list, state.bookType!);
    }

    return _sort(
      list: list,
      sortType: state.sortType,
      isAsc: state.isAsc,
      ignoreArticles: state.ignoreArticles,
    );
  }

  List<Book> _sortUnfinishedList({
    required SortState state,
    required List<Book> list,
  }) {
    if (state.tags != null) {
      list = _filterTags(
        list: list,
        tags: state.tags!,
        filterTagsAsAnd: state.filterTagsAsAnd,
        filterOutSelectedTags: state.filterOutTags,
      );
    }

    if (state.bookType != null) {
      list = _filterOutBookTypes(list, state.bookType!);
    }

    return _sort(
      list: list,
      sortType: state.sortType,
      isAsc: state.isAsc,
      ignoreArticles: state.ignoreArticles,
    );
  }

  List<Book> _filterOutFav({required List<Book> list}) {
    final filteredOut = List<Book>.empty(growable: true);

    for (var book in list) {
      if (book.favourite) {
        filteredOut.add(book);
      }
    }

    return filteredOut;
  }

  List<Book> _filterOutYears({
    required List<Book> list,
    required String years,
  }) {
    final yearsList = years.split(('|||||'));

    final filteredOut = List<Book>.empty(growable: true);

    for (var book in list) {
      for (final reading in book.readings) {
        if (reading.finishDate != null) {
          final year = reading.finishDate!.year.toString();
          if (yearsList.contains(year)) {
            if (!filteredOut.contains(book)) {
              filteredOut.add(book);
            }
          }
        }
      }
    }

    return filteredOut;
  }

  List<Book> _filterTags({
    required List<Book> list,
    required String tags,
    required bool filterTagsAsAnd,
    required bool filterOutSelectedTags,
  }) {
    if (filterOutSelectedTags) {
      return _filterOutSelectedTags(list, tags);
    } else {
      if (filterTagsAsAnd) {
        return _filterTagsModeAnd(list, tags);
      } else {
        return _filterTagsModeOr(list, tags);
      }
    }
  }

  List<Book> _filterTagsModeOr(
    List<Book> list,
    String tags,
  ) {
    final tagsList = tags.split(('|||||'));

    final filteredOut = List<Book>.empty(growable: true);

    for (var book in list) {
      if (book.tags != null) {
        final bookTags = book.tags!.split(('|||||'));

        bool addThisBookToList = false;

        for (var bookTag in bookTags) {
          if (tagsList.contains(bookTag)) {
            addThisBookToList = true;
          }
        }

        if (addThisBookToList) {
          filteredOut.add(book);
        }
      }
    }

    return filteredOut;
  }

  List<Book> _filterOutBookTypes(
    List<Book> list,
    BookFormat bookType,
  ) {
    final filteredOut = List<Book>.empty(growable: true);

    for (var book in list) {
      if (book.bookFormat == bookType) {
        filteredOut.add(book);
      }
    }

    return filteredOut;
  }

  List<Book> _filterTagsModeAnd(
    List<Book> list,
    String tags,
  ) {
    final tagsList = tags.split(('|||||'));

    final filteredOut = List<Book>.empty(growable: true);

    for (var book in list) {
      if (book.tags != null) {
        final bookTags = book.tags!.split(('|||||'));

        bool addThisBookToList = true;

        for (var tagFromList in tagsList) {
          if (!bookTags.contains(tagFromList)) {
            addThisBookToList = false;
          }
        }

        if (addThisBookToList) {
          filteredOut.add(book);
        }
      }
    }

    return filteredOut;
  }

  // Return list of books that do not have selected tags
  List<Book> _filterOutSelectedTags(
    List<Book> list,
    String tags,
  ) {
    final tagsList = tags.split(('|||||'));

    final filteredOut = List<Book>.empty(growable: true);

    for (var book in list) {
      if (book.tags == null) {
        filteredOut.add(book);
      } else {
        final bookTags = book.tags!.split(('|||||'));

        bool addThisBookToList = true;

        for (var tagFromList in tagsList) {
          if (bookTags.contains(tagFromList)) {
            addThisBookToList = false;
          }
        }

        if (addThisBookToList) {
          filteredOut.add(book);
        }
      }
    }

    return filteredOut;
  }

  List<Book> _sort({
    required List<Book> list,
    required SortType sortType,
    required bool isAsc,
    required bool ignoreArticles,
  }) {
    switch (sortType) {
      case SortType.byTitle:
        return _sortByTitle(
          list: list,
          isAsc: isAsc,
          ignoreArticles: ignoreArticles,
        );
      case SortType.byAuthor:
        return _sortByAuthor(
          list: list,
          isAsc: isAsc,
          ignoreArticles: ignoreArticles,
        );
      case SortType.byRating:
        return _sortByRating(
          list: list,
          isAsc: isAsc,
          ignoreArticles: ignoreArticles,
        );
      case SortType.byPages:
        return _sortByPages(
          list: list,
          isAsc: isAsc,
          ignoreArticles: ignoreArticles,
        );
      case SortType.byStartDate:
        return _sortByStartDate(
          list: list,
          isAsc: isAsc,
          ignoreArticles: ignoreArticles,
        );
      case SortType.byFinishDate:
        return _sortByFinishDate(
          list: list,
          isAsc: isAsc,
          ignoreArticles: ignoreArticles,
        );
      case SortType.byPublisher:
        return _sortByPublisher(
          list: list,
          isAsc: isAsc,
          ignoreArticles: ignoreArticles,
        );
      case SortType.byPublicationYear:
        return _sortByPublicationYear(
          list: list,
          isAsc: isAsc,
          ignoreArticles: ignoreArticles,
        );
      case SortType.byDateAdded:
        return _sortByDateAdded(
          list: list,
          isAsc: isAsc,
          ignoreArticles: ignoreArticles,
        );
      case SortType.byDateModified:
        return _sortByDateModified(
          list: list,
          isAsc: isAsc,
          ignoreArticles: ignoreArticles,
        );
    }
  }

  List<Book> _sortByTitle({
    required List<Book> list,
    required bool isAsc,
    required bool ignoreArticles,
  }) {
    // volumes of a series in order, e.g. 1, 2, …, 10
    final keys = titleSortKeys(list, ignoreArticles);
    isAsc
        ? list.sort((a, b) => keys[a]!.compareTo(keys[b]!))
        : list.sort((b, a) => keys[a]!.compareTo(keys[b]!));

    return list;
  }

  List<Book> _sortByAuthor({
    required List<Book> list,
    required bool isAsc,
    required bool ignoreArticles,
  }) {
    final titleKeys = titleSortKeys(list, ignoreArticles);
    // by the reading of Japanese names (五十音順)
    final authorKeys = authorSortKeys(list);

    list.sort((a, b) {
      int authorSorting = authorKeys[a]!.compareTo(authorKeys[b]!);
      if (authorSorting == 0) {
        // secondary sorting, by title with the volumes of a series in order
        // (not by release date, which would mix series of the same author)
        authorSorting = titleKeys[a]!.compareTo(titleKeys[b]!);
      }

      return isAsc ? authorSorting : -authorSorting;
    });

    return list;
  }

  List<Book> _sortByRating({
    required List<Book> list,
    required bool isAsc,
    required bool ignoreArticles,
  }) {
    List<Book> booksNotRated = List.empty(growable: true);
    List<Book> booksRated = List.empty(growable: true);

    for (Book book in list) {
      (book.rating != null) ? booksRated.add(book) : booksNotRated.add(book);
    }

    booksRated.sort((a, b) {
      int ratingSorting = a.rating!.compareTo(b.rating!);
      if (!isAsc) {
        ratingSorting *= -1;
      } // descending
      if (ratingSorting == 0) {
        // secondary sorting, by release date
        int releaseSorting = 0;
        if ((a.publicationYear != null) && (b.publicationYear != null)) {
          releaseSorting = a.publicationYear!.compareTo(b.publicationYear!);
          if (!isAsc) {
            releaseSorting *= -1;
          }
        }
        if (releaseSorting == 0) {
          // tertiary sorting, by title
          int titleSorting = getTitleSortKey(a.title, ignoreArticles)
              .compareTo(getTitleSortKey(b.title, ignoreArticles));
          if (!isAsc) {
            titleSorting *= -1;
          }
          return titleSorting;
        }
        return releaseSorting;
      }
      return ratingSorting;
    });

    return booksRated + booksNotRated;
  }

  List<Book> _sortByPages({
    required List<Book> list,
    required bool isAsc,
    required bool ignoreArticles,
  }) {
    List<Book> booksWithoutPages = List.empty(growable: true);
    List<Book> booksWithPages = List.empty(growable: true);

    for (Book book in list) {
      (book.pages != null)
          ? booksWithPages.add(book)
          : booksWithoutPages.add(book);
    }

    booksWithPages.sort((a, b) {
      int pagesSorting = a.pages!.compareTo(b.pages!);
      if (!isAsc) {
        pagesSorting *= -1;
      } // descending
      if (pagesSorting == 0) {
        // secondary sorting, by release date
        int releaseSorting = 0;
        if ((a.publicationYear != null) && (b.publicationYear != null)) {
          releaseSorting = a.publicationYear!.compareTo(b.publicationYear!);
          if (!isAsc) {
            releaseSorting *= -1;
          }
        }
        if (releaseSorting == 0) {
          // tertiary sorting, by title
          int titleSorting = getTitleSortKey(a.title, ignoreArticles)
              .compareTo(getTitleSortKey(b.title, ignoreArticles));
          if (!isAsc) {
            titleSorting *= -1;
          }
          return titleSorting;
        }
        return releaseSorting;
      }
      return pagesSorting;
    });

    return booksWithPages + booksWithoutPages;
  }

  List<Book> _sortByDateAdded({
    required List<Book> list,
    required bool isAsc,
    required bool ignoreArticles,
  }) {
    list.sort((a, b) {
      int dateAddedSorting = a.dateAdded.millisecondsSinceEpoch
          .compareTo(b.dateAdded.millisecondsSinceEpoch);

      if (!isAsc) {
        dateAddedSorting *= -1;
      } // descending
      if (dateAddedSorting == 0) {
        // secondary sorting, by release date
        int releaseSorting = 0;
        if ((a.publicationYear != null) && (b.publicationYear != null)) {
          releaseSorting = a.publicationYear!.compareTo(b.publicationYear!);
          if (!isAsc) {
            releaseSorting *= -1;
          }
        }
        if (releaseSorting == 0) {
          // tertiary sorting, by title
          int titleSorting = getTitleSortKey(a.title, ignoreArticles)
              .compareTo(getTitleSortKey(b.title, ignoreArticles));
          if (!isAsc) {
            titleSorting *= -1;
          }
          return titleSorting;
        }
        return releaseSorting;
      }
      return dateAddedSorting;
    });

    return list;
  }

  List<Book> _sortByDateModified({
    required List<Book> list,
    required bool isAsc,
    required bool ignoreArticles,
  }) {
    list.sort((a, b) {
      int dateModifiedSorting = a.dateModified.millisecondsSinceEpoch
          .compareTo(b.dateModified.millisecondsSinceEpoch);

      if (!isAsc) {
        dateModifiedSorting *= -1;
      } // descending
      if (dateModifiedSorting == 0) {
        // secondary sorting, by release date
        int releaseSorting = 0;
        if ((a.publicationYear != null) && (b.publicationYear != null)) {
          releaseSorting = a.publicationYear!.compareTo(b.publicationYear!);
          if (!isAsc) {
            releaseSorting *= -1;
          }
        }
        if (releaseSorting == 0) {
          // tertiary sorting, by title
          int titleSorting = getTitleSortKey(a.title, ignoreArticles)
              .compareTo(getTitleSortKey(b.title, ignoreArticles));
          if (!isAsc) {
            titleSorting *= -1;
          }
          return titleSorting;
        }
        return releaseSorting;
      }
      return dateModifiedSorting;
    });

    return list;
  }

  List<Book> _sortByStartDate({
    required List<Book> list,
    required bool isAsc,
    required bool ignoreArticles,
  }) {
    List<Book> booksWithoutStartDate = List.empty(growable: true);
    List<Book> booksWithStartDate = List.empty(growable: true);

    for (Book book in list) {
      bool hasStartDate = false;

      for (final reading in book.readings) {
        if (reading.startDate != null) {
          hasStartDate = true;
        }
      }

      hasStartDate
          ? booksWithStartDate.add(book)
          : booksWithoutStartDate.add(book);
    }

    booksWithStartDate.sort((a, b) {
      final bookALatestStartDate = getLatestStartDate(a);
      final bookBLatestStartDate = getLatestStartDate(b);

      int startDateSorting = (bookALatestStartDate!.millisecondsSinceEpoch)
          .compareTo(bookBLatestStartDate!.millisecondsSinceEpoch);

      if (!isAsc) {
        startDateSorting *= -1;
      } // descending
      if (startDateSorting == 0) {
        // secondary sorting, by release date
        int releaseSorting = 0;
        if ((a.publicationYear != null) && (b.publicationYear != null)) {
          releaseSorting = a.publicationYear!.compareTo(b.publicationYear!);
          if (!isAsc) {
            releaseSorting *= -1;
          }
        }
        if (releaseSorting == 0) {
          // tertiary sorting, by title
          int titleSorting = getTitleSortKey(a.title, ignoreArticles)
              .compareTo(getTitleSortKey(b.title, ignoreArticles));
          if (!isAsc) {
            titleSorting *= -1;
          }
          return titleSorting;
        }
        return releaseSorting;
      }
      return startDateSorting;
    });

    return booksWithStartDate + booksWithoutStartDate;
  }

  List<Book> _sortByFinishDate({
    required List<Book> list,
    required bool isAsc,
    required bool ignoreArticles,
  }) {
    List<Book> booksWithoutFinishDate = List.empty(growable: true);
    List<Book> booksWithFinishDate = List.empty(growable: true);

    for (Book book in list) {
      bool hasFinishDate = false;

      for (final reading in book.readings) {
        if (reading.finishDate != null) {
          hasFinishDate = true;
        }
      }

      hasFinishDate
          ? booksWithFinishDate.add(book)
          : booksWithoutFinishDate.add(book);
    }

    booksWithFinishDate.sort((a, b) {
      final bookALatestFinishDate = getLatestFinishDate(a);
      final bookBLatestFinishDate = getLatestFinishDate(b);

      int finishDateSorting = (bookALatestFinishDate!.millisecondsSinceEpoch)
          .compareTo(bookBLatestFinishDate!.millisecondsSinceEpoch);

      if (!isAsc) {
        finishDateSorting *= -1;
      } // descending
      if (finishDateSorting == 0) {
        // secondary sorting, by release date
        int releaseSorting = 0;
        if ((a.publicationYear != null) && (b.publicationYear != null)) {
          releaseSorting = a.publicationYear!.compareTo(b.publicationYear!);
          if (!isAsc) {
            releaseSorting *= -1;
          }
        }
        if (releaseSorting == 0) {
          // tertiary sorting, by title
          int titleSorting = getTitleSortKey(a.title, ignoreArticles)
              .compareTo(getTitleSortKey(b.title, ignoreArticles));
          if (!isAsc) {
            titleSorting *= -1;
          }
          return titleSorting;
        }
        return releaseSorting;
      }
      return finishDateSorting;
    });

    return booksWithFinishDate + booksWithoutFinishDate;
  }

  List<Book> _sortByPublisher({
    required List<Book> list,
    required bool isAsc,
    required bool ignoreArticles,
  }) {
    List<Book> booksWithoutPublisher = List.empty(growable: true);
    List<Book> booksWithPublisher = List.empty(growable: true);

    for (Book book in list) {
      (book.publisher != null)
          ? booksWithPublisher.add(book)
          : booksWithoutPublisher.add(book);
    }

    booksWithPublisher.sort((a, b) {
      int publisherSorting = removeDiacritics(a.publisher!.toLowerCase())
          .compareTo(removeDiacritics(b.publisher!.toLowerCase()));
      if (!isAsc) {
        publisherSorting *= -1;
      }

      if (publisherSorting == 0) {
        int titleSorting = getTitleSortKey(a.title, ignoreArticles)
            .compareTo(getTitleSortKey(b.title, ignoreArticles));
        if (!isAsc) {
          titleSorting *= -1;
        }
        return titleSorting;
      }
      return publisherSorting;
    });

    return booksWithPublisher + booksWithoutPublisher;
  }

  List<Book> _sortByPublicationYear({
    required List<Book> list,
    required bool isAsc,
    required bool ignoreArticles,
  }) {
    List<Book> booksWithoutPublicationDate = List.empty(growable: true);
    List<Book> booksWithPublicationDate = List.empty(growable: true);

    for (Book book in list) {
      (book.publicationYear != null)
          ? booksWithPublicationDate.add(book)
          : booksWithoutPublicationDate.add(book);
    }

    // by the release date if it's known (e.g. "2024-10"), then the volume
    final titleKeys = titleSortKeys(booksWithPublicationDate, ignoreArticles);
    booksWithPublicationDate.sort((a, b) {
      int dateSorting = a.publicationYear!.compareTo(b.publicationYear!);
      if (dateSorting == 0) {
        dateSorting = releaseDateOf(a).compareTo(releaseDateOf(b));
      }
      if (dateSorting == 0) {
        dateSorting = titleKeys[a]!.compareTo(titleKeys[b]!);
      }
      return isAsc ? dateSorting : -dateSorting;
    });

    return booksWithPublicationDate + booksWithoutPublicationDate;
  }

  // a series is shown as one of its volumes with the title of the series
  // and the number of books
  List<Book> _group(
    List<Book> sorted,
    Map<int, SeriesGroup> seriesGroups, {
    required bool firstVolume,
  }) =>
      groupSeries(sorted, seriesGroups, firstVolume: firstVolume).map((book) {
        final group = seriesGroups[book.id];
        if (group == null) return book;

        return book.copyWith(
          title: group.title,
          subtitle:
              LocaleKeys.series_books_count.tr(args: ['${group.books.length}']),
          // shown pinned if a volume is
          pinned: group.books.any((e) => e.pinned),
        );
      }).toList();

  // the target index is set at once, a tap on the FAB right after a tab
  // adds to that list
  void _onTabChanged() {
    final tab = _tabs[_tabController.index];
    final cubit = context.read<BooksTabIndexCubit>();
    if (cubit.state == tab) return;
    cubit.setTab(tab);
    // nothing is selected there, and it wouldn't be seen
    if (tab == ShelfTab.wanted) {
      context.read<SelectedBooksCubit>().resetSelection();
    }
  }

  // the tab of before, as the app is opened again or as tabs come and go
  void _setTabs(List<ShelfTab> tabs) {
    _tabs = tabs;
    final index = tabs.indexOf(context.read<BooksTabIndexCubit>().state);
    _tabController = TabController(
      length: tabs.length,
      vsync: this,
      initialIndex: index < 0 ? 0 : index,
    )..addListener(_onTabChanged);
  }

  // chosen elsewhere, e.g. for a book being added
  void _goToTab(ShelfTab tab) {
    final index = _tabs.indexOf(tab);
    if (index >= 0 && index != _tabController.index) {
      _tabController.index = index;
      context.read<SelectedBooksCubit>().resetSelection();
    }
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _setTabs(context.read<BookListsOrderCubit>().state.shown);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return BlocListener<BooksTabIndexCubit, ShelfTab>(
      listener: (_, tab) => _goToTab(tab),
      child: BlocBuilder<BookListsOrderCubit, ShelfTabs>(
        builder: (context, state) {
          if (!listEquals(state.shown, _tabs)) {
            final old = _tabController;
            _setTabs(state.shown);
            // the tab bar still listens to it until it is built
            WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
          }

          // the current read and the tabs go with the app bar while the
          // list is scrolled down, so the list has the screen
          final barsHidden = BarsScope.maybeOf(context);
          final top = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CurrentRead(),
              // tabs, as they switch the list; chips are for filters
              TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [for (final tab in _tabs) Tab(text: tab.title)],
              ),
              const SizedBox(height: 4),
            ],
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: MediaQuery.of(context).padding.top),
              if (barsHidden == null)
                top
              else
                FoldingBar(hidden: barsHidden, child: top),
              Expanded(
                child: TabBarView(
                  // anew with other tabs: the pages of before end where the
                  // last of them did, and would pull it back there
                  key: ObjectKey(_tabController),
                  controller: _tabController,
                  children: [for (final tab in _tabs) _buildTab(tab)],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // books chosen can't be hidden by it, they'd be changed unseen
  Widget _whileNotSelecting(Widget child) =>
      BlocBuilder<SelectedBooksCubit, List<int>>(
        builder: (context, selected) => AbsorbPointer(
          absorbing: selected.isNotEmpty,
          child: ExcludeSemantics(
            excluding: selected.isNotEmpty,
            child: Opacity(opacity: selected.isEmpty ? 1 : 0.4, child: child),
          ),
        ),
      );

  Widget _buildTab(ShelfTab tab) {
    switch (tab) {
      case ShelfTab.read:
        return _buildFinishedBooksTabView();
      case ShelfTab.inProgress:
        return _buildInProgressBooksTabView();
      case ShelfTab.forLater:
        return _buildToReadBooksTabView();
      case ShelfTab.wanted:
        return _buildWantedBooksTabView();
      case ShelfTab.unfinished:
        return _buildUnfinishedBooksTabView();
    }
  }

  BlocBuilder<SortFinishedBooksBloc, SortState> _buildFinishedBooksTabView() {
    return BlocBuilder<SortFinishedBooksBloc, SortState>(
      builder: (context, state) {
        return _buildBooksTabView(
          listNumber: 0,
          stream: bookCubit.finishedBooks,
          sortState: state,
          sorting: _sortReadList,
        );
      },
    );
  }

  BlocBuilder<SortInProgressBooksBloc, SortState>
      _buildInProgressBooksTabView() {
    return BlocBuilder<SortInProgressBooksBloc, SortState>(
      builder: (context, state) {
        return _buildBooksTabView(
          listNumber: 1,
          stream: bookCubit.inProgressBooks,
          sortState: state,
          sorting: _sortInProgressList,
        );
      },
    );
  }

  BlocBuilder<SortForLaterBooksBloc, SortState> _buildToReadBooksTabView() {
    return BlocBuilder<SortForLaterBooksBloc, SortState>(
      builder: (context, state) {
        return _buildBooksTabView(
          listNumber: 2,
          stream: _toReadBooks,
          sortState: state,
          sorting: _sortForLaterList,
        );
      },
    );
  }

  Widget _buildWantedBooksTabView() {
    return BlocBuilder<SortWantedBooksBloc, SortState>(
      builder: (context, state) {
        return _buildBooksTabView(
          listNumber: 4,
          stream: _wantedBooks,
          sortState: state,
          sorting: _sortForLaterList,
        );
      },
    );
  }

  BlocBuilder<SortUnfinishedBooksBloc, SortState>
      _buildUnfinishedBooksTabView() {
    return BlocBuilder<SortUnfinishedBooksBloc, SortState>(
      builder: (context, state) {
        return _buildBooksTabView(
          listNumber: 3,
          stream: bookCubit.unfinishedBooks,
          sortState: state,
          sorting: _sortUnfinishedList,
        );
      },
    );
  }

  // the lists of the tabs, by their numbers
  ShelfTab _tabOfList(int listNumber) {
    switch (listNumber) {
      case 0:
        return ShelfTab.read;
      case 1:
        return ShelfTab.inProgress;
      case 2:
        return ShelfTab.forLater;
      case 4:
        return ShelfTab.wanted;
      default:
        return ShelfTab.unfinished;
    }
  }

  Widget _buildBooksTabView({
    required int listNumber,
    required Stream<List<Book>> stream,
    required SortState sortState,
    required List<Book> Function({
      required SortState state,
      required List<Book> list,
    }) sorting,
  }) =>
      StreamBuilder<List<Book>>(
        stream: stream,
        builder: (context, snapshot) {
          final all = snapshot.data;
          if (snapshot.hasError) return Text(snapshot.error.toString());
          if (all == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return BlocBuilder<DisplayCubit, DisplayState>(
            builder: (context, display) =>
                _buildBooks(listNumber, all, sortState, display, sorting),
          );
        },
      );

  Widget _buildBooks(
    int listNumber,
    List<Book> all,
    SortState sortState,
    DisplayState display,
    List<Book> Function({
      required SortState state,
      required List<Book> list,
    }) sorting,
  ) {
    final tab = _tabOfList(listNumber);
    final wanted = tab == ShelfTab.wanted;
    if (all.isEmpty) {
      final browse = BrowseRow(tab: tab, shown: 0, books: all);
      return wanted
          ? WantedList(books: all, top: browse)
          : Column(children: [
              browse,
              const Expanded(
                  child: SingleChildScrollView(child: ThisListIsEmpty())),
            ]);
    }

    final category = BookCategory.of(display.category);
    final sorted = sorting(
      state: sortState,
      list: [
        for (final book in all)
          if (category == null || categoryOf(book) == category) book,
      ],
    );
    final browse = _whileNotSelecting(
        BrowseRow(tab: tab, shown: sorted.length, books: all));
    if (sorted.isEmpty) {
      return Column(children: [
        browse,
        Expanded(child: NoBooksMatchFilters(tab: tab)),
      ]);
    }
    // what to read next, above all the books not read yet
    final header = wanted
        ? const WantedHeader()
        : tab == ShelfTab.forLater && !sortState.hasFilters && category == null
            ? const NextToReadHeader()
            : null;
    final footer = wanted ? const WantedFooter() : null;
    // the next volume to read, except in the books read
    final firstVolume = tab != ShelfTab.read;
    final seriesGroups = <int, SeriesGroup>{};
    final grouping = display.grouping;
    // each volume to buy is one to buy
    List<Book> group(List<Book> books) =>
        wanted ? books : _group(books, seriesGroups, firstVolume: firstVolume);

    if (grouping == BookGrouping.author) {
      return AuthorShelves(
        shelves: [
          for (final shelf in shelvesByAuthor(
            sorted,
            // A–Z or Z–A when the books are sorted by author
            mostFirst: sortState.sortType != SortType.byAuthor,
            isAsc: sortState.sortType != SortType.byAuthor || sortState.isAsc,
          ))
            AuthorShelf(
                shelf.name, pinnedFirst(group(shelf.books), seriesGroups)),
        ],
        seriesGroups: seriesGroups,
        status: tab.status,
        top: browse,
        header: header,
        footer: footer,
        enableSelection: !wanted,
      );
    }

    final books = pinnedFirst(
      grouping == BookGrouping.series ? group(sorted) : sorted,
      seriesGroups,
    );
    if (display.isGrid) {
      return BooksGrid(
        books: books,
        listNumber: listNumber,
        allBooksCount: all.length,
        gridType: display.type,
        gridSize: display.gridSize,
        titleOverCover: display.showTitleOverCover,
        seriesGroups: seriesGroups,
        seriesStatus: tab.status,
        top: browse,
        header: header,
        footer: footer,
        enableSelection: !wanted,
      );
    }
    if (wanted) return WantedList(books: books, top: browse);
    return BooksList(
      books: books,
      listNumber: listNumber,
      seriesGroups: seriesGroups,
      seriesStatus: tab.status,
      top: browse,
      header: header,
    );
  }
}
