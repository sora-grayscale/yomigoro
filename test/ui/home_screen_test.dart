import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/logic/bloc/challenge_bloc/challenge_bloc.dart';
import 'package:openreads/logic/bloc/theme_bloc/theme_bloc.dart';
import 'package:openreads/logic/bloc/welcome_bloc/welcome_bloc.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/logic/cubit/book_lists_order_cubit.dart';
import 'package:openreads/logic/cubit/books_tab_index_cubit.dart';
import 'package:openreads/logic/cubit/card_sync_cubit.dart';
import 'package:openreads/logic/cubit/default_book_status_cubit.dart';
import 'package:openreads/logic/cubit/edit_book_cubit.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/cubit/selected_books_cubit.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/ja/new_volumes_checker.dart';
import 'package:openreads/logic/ja/release_notes.dart';
import 'package:openreads/main.dart' show bookCubit;
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/ui/diary_screen/diary_screen.dart';
import 'package:openreads/ui/home_screen/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'harness.dart';

Book _book(int id, String title, BookStatus status) => Book(
    id: id,
    title: title,
    author: '森見 登美彦',
    status: status,
    readings: [],
    dateAdded: DateTime(2026),
    dateModified: DateTime(2026));

class _Shelf extends Fake implements BookCubit {
  _Shelf([List<Book>? books])
      : allBooksNow = books ??
            [
              _book(1, '読了の本', BookStatus.read),
              _book(4, '途中でやめた本', BookStatus.unfinished),
            ];

  @override
  final List<Book> allBooksNow;

  Stream<List<Book>> _of(BookStatus? status) =>
      Stream.multi((stream) => stream.add(allBooksNow
          .where((e) => status == null || e.status == status)
          .toList()));

  @override
  Stream<List<int>> get finishedYears => Stream.value(const [2026]);
  @override
  Stream<List<String>> get tags => Stream.value(const ['小説', 'SF']);
  @override
  Stream<List<Book>> get allBooks => _of(null);
  @override
  Stream<List<Book>> get finishedBooks => _of(BookStatus.read);
  @override
  Stream<List<Book>> get inProgressBooks => _of(BookStatus.inProgress);
  @override
  Stream<List<Book>> get toReadBooks => _of(BookStatus.forLater);
  @override
  Stream<List<Book>> get unfinishedBooks => _of(BookStatus.unfinished);
}

void main() {
  setUpAll(() async {
    await setUpUi();
    // the list of the files is read once: a test can't wait for the read
    // another began
    SharedPreferences.setMockInitialValues({});
    await ReleaseNotes.load();
  });
  setUp(() {
    HydratedBloc.storage = MemoryStorage();
    NewVolumesChecker.instance.reset();
    SharedPreferences.setMockInitialValues({});
    bookCubit = _Shelf();
  });

  Widget home() => MultiBlocProvider(providers: [
        BlocProvider(create: (_) => ThemeBloc()),
        BlocProvider(create: (_) => WelcomeBloc()),
        BlocProvider(create: (_) => ChallengeBloc()),
        BlocProvider(create: (_) => SelectedBooksCubit()),
        BlocProvider(create: (_) => BookListsOrderCubit()),
        BlocProvider(create: (_) => BooksTabIndexCubit()),
        BlocProvider(create: (_) => DefaultBooksFormatCubit()),
        BlocProvider(create: (_) => EditBookCubit()),
        BlocProvider(create: (_) => FriendsCubit()),
        BlocProvider(create: (_) => CardSyncCubit()),
      ], child: const HomeScreen());

  forEachSize('books given up are gone to from the menu',
      (tester, width, scale) async {
    await pumpAt(tester, home(), width: width, scale: scale);
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    expect(find.widgetWithText(Tab, '中断'), findsNothing);

    await tester.tap(find.byType(PopupMenuButton<void>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('中断した本（1）'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(Tab, '中断'), findsOneWidget);

    // the wanted books are shown the same way as the others
    expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(Tab, 'ほしい'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'ほしい'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
    expect(find.byTooltip('ほしい本を追加'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('news from friends are marked until they were seen',
      (tester) async {
    await pumpAt(tester, home(), width: 360, scale: 1);
    final friends =
        BlocProvider.of<FriendsCubit>(tester.element(find.byType(HomeScreen)));
    // what the app does once the cards are read
    friends.see(const []);
    final mark = find.bySemanticsLabel(RegExp('友達に新しい記録'));
    await tester.pumpAndSettle();
    expect(mark, findsNothing);

    final now = DateTime.now();
    friends.emit(friends.state.copyWith(friends: [
      Friend(
          friendId: 'f',
          cardId: 'c',
          name: 'さくら',
          updatedAt: now,
          bookCount: 1),
    ], cards: {
      'f': ReadingCard(fromId: 'c', fromName: 'さくら', updatedAt: now, books: [
        CardBook(
            title: '友達の本',
            author: '著者',
            status: BookStatus.read,
            finishDate: DateTime(now.year, now.month, now.day)),
      ]),
    }));
    await tester.pumpAndSettle();
    expect(mark, findsOneWidget);
    final saved = friends.fromJson(friends.toJson(friends.state)!)!;
    expect(saved.seen, isEmpty);
    // kept by no version before: nothing is news
    expect(
        FriendsState(friends: friends.state.friends, cards: friends.state.cards)
            .news(friendEvents(friends.state.friendCards, now)),
        isEmpty);

    await tester.tap(find.text('友達'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('、新着、')), findsOneWidget);
    expect(friends.state.seen, hasLength(1));
    expect(mark, findsNothing);

    // left, what comes is not taken as seen, and what was new isn't any more
    await tester.tap(find.text('本棚').last);
    await tester.pumpAndSettle();
    final card = friends.state.cards['f']!;
    friends.emit(friends.state.copyWith(cards: {
      'f': ReadingCard(fromId: 'c', fromName: 'さくら', updatedAt: now, books: [
        ...card.books,
        CardBook(
            title: '次の本',
            author: '著者',
            status: BookStatus.read,
            finishDate: DateTime(now.year, now.month, now.day)),
      ]),
    }));
    await tester.pumpAndSettle();
    expect(mark, findsOneWidget);
    await tester.tap(find.text('友達'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('、新着、')), findsOneWidget);
  });

  testWidgets('a page is left as it was, and pressed again goes to its top',
      (tester) async {
    Diary.current.value = DiaryFile([
      for (var i = 0; i < 40; i++)
        {
          'id': '00000000-0000-4000-8000-${'$i'.padLeft(12, '0')}',
          'kind': 'movie',
          'title': '映画 $i',
          'wanted': '2026-12-02T00:00:00Z',
          'created': '2026-12-01T00:00:00Z',
          'updated': '2026-12-01T00:00:00Z',
        },
    ], const []);
    DiaryScreen.queue.value = true;
    addTearDown(() {
      DiaryScreen.queue.value = false;
      Diary.current.value = const DiaryFile([], []);
    });
    await pumpAt(tester, home(), width: 360, scale: 1);
    Future<void> go(String page) async {
      await tester.tap(find.widgetWithText(NavigationDestination, page));
      await tester.pumpAndSettle();
    }

    double place() => tester
        .state<ScrollableState>(find
            .descendant(
                of: find.byType(DiaryScreen),
                matching: find.byWidgetPredicate(
                    (e) => e is Scrollable && e.axis == Axis.vertical))
            .last)
        .position
        .pixels;

    await go('鑑賞');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();
    final left = place();
    expect(left, greaterThan(100));

    await go('友達');
    await go('鑑賞');
    expect(place(), left);
    await go('鑑賞');
    expect(place(), 0);
  });

  testWidgets('the bars stay where they are while a list is scrolled',
      (tester) async {
    bookCubit = _Shelf([
      for (var i = 0; i < 40; i++)
        _book(i, String.fromCharCode(0x4e00 + i), BookStatus.read),
    ]);
    await pumpAt(tester, home(), width: 360, scale: 1);
    final top = find.widgetWithText(AppBar, '本棚');
    final bottom = find.byType(NavigationBar);
    final before = [tester.getRect(top), tester.getRect(bottom)];
    await tester.dragFrom(const Offset(180, 500), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(
        PrimaryScrollController.of(tester.element(bottom))
            .positions
            .single
            .pixels,
        greaterThan(100));
    expect([tester.getRect(top), tester.getRect(bottom)], before);
    expect(top.hitTestable(), findsOneWidget);
    expect(bottom.hitTestable(), findsOneWidget);
  });

  testWidgets('back ends the filter of the diary before leaving it',
      (tester) async {
    const work = '00000000-0000-4000-8000-000000000001';
    const at = '2026-12-01T00:00:00Z';
    Diary.current.value = const DiaryFile([
      {
        'id': work,
        'kind': 'movie',
        'title': '怪物',
        'created': at,
        'updated': at,
      },
    ], []);
    addTearDown(() => Diary.current.value = const DiaryFile([], []));
    await pumpAt(tester, home(), width: 360, scale: 1);
    await tester.tap(find.widgetWithText(NavigationDestination, '鑑賞'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('絞り込む'));
    await tester.pumpAndSettle();
    int page() =>
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(DiaryScreen.filtering.value, isFalse);
    expect(page(), 1);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(page(), 0);
  });

  testWidgets('a tab of the shelf pressed again leaves the others',
      (tester) async {
    bookCubit = _Shelf([
      for (var i = 0; i < 40; i++)
        // no numbers, which would make a series of them
        _book(i, String.fromCharCode(0x4e00 + i),
            i.isEven ? BookStatus.read : BookStatus.forLater),
    ]);
    await pumpAt(tester, home(), width: 360, scale: 1);
    double place() =>
        PrimaryScrollController.of(tester.element(find.byType(NavigationBar)))
            .positions
            .map((e) => e.pixels)
            .reduce((a, b) => a + b);
    Future<void> down() async {
      await tester.dragFrom(const Offset(180, 500), const Offset(0, -300));
      await tester.pumpAndSettle();
    }

    await down();
    final first = place();
    expect(first, greaterThan(100));
    await tester.tap(find.widgetWithText(Tab, '積読'));
    await tester.pumpAndSettle();
    await down();
    expect(place(), greaterThan(first + 100));
    await tester.tap(find.widgetWithText(NavigationDestination, '本棚'));
    await tester.pumpAndSettle();
    expect(place(), first);
  });

  testWidgets('friends come back to with news are at their top',
      (tester) async {
    await pumpAt(tester, home(), width: 360, scale: 1);
    final friends =
        BlocProvider.of<FriendsCubit>(tester.element(find.byType(HomeScreen)));
    friends.see(const []);
    final now = DateTime.now();
    // as many friends as fill more than the screen
    void card(int books) => friends.emit(friends.state.copyWith(friends: [
          for (var f = 0; f < 5; f++)
            Friend(
                friendId: 'f$f',
                cardId: 'c$f',
                name: 'さくら$f',
                updatedAt: now,
                bookCount: books),
        ], cards: {
          for (var f = 0; f < 5; f++)
            'f$f': ReadingCard(
                fromId: 'c$f',
                fromName: 'さくら$f',
                updatedAt: now,
                books: [
                  for (var i = 0; i < books; i++)
                    CardBook(
                        title: '友達の本 $i',
                        author: '著者',
                        status: BookStatus.read,
                        finishDate: DateTime(now.year, now.month, now.day)),
                ]),
        }));
    Future<void> go(String page) async {
      await tester.tap(find.widgetWithText(NavigationDestination, page));
      await tester.pumpAndSettle();
    }

    double place() =>
        PrimaryScrollController.of(tester.element(find.byType(NavigationBar)))
            .positions
            .single
            .pixels;

    card(20);
    await go('友達');
    await tester.dragFrom(const Offset(180, 500), const Offset(0, -250));
    await tester.pumpAndSettle();
    final left = place();
    expect(left, greaterThan(100));

    await go('鑑賞');
    await go('友達');
    expect(place(), left);

    await go('鑑賞');
    card(21);
    await tester.pumpAndSettle();
    expect(friends.state.seen, hasLength(5 * 20));
    await go('友達');
    expect(place(), 0);
    expect(friends.state.seen, hasLength(5 * 21));
  });

  forEachSize('where a book goes is seen and chosen',
      (tester, width, scale) async {
    await pumpAt(tester, home(), width: width, scale: scale);
    ChoiceChip chip(String title) =>
        tester.widget(find.widgetWithText(ChoiceChip, title));
    Future<void> open() async {
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
    }

    await open();
    expect(chip('読了').selected, isTrue);
    await tester.tap(find.widgetWithText(ChoiceChip, 'ほしい'));
    await tester.pumpAndSettle();
    expect(chip('ほしい').selected, isTrue);
    expect(tester.takeException(), isNull);

    final manual = find.byIcon(Icons.edit_note_rounded);
    await tester.ensureVisible(manual);
    final edit =
        BlocProvider.of<EditBookCubit>(tester.element(find.byType(HomeScreen)));
    await tester.tap(manual);
    // the page to write it in is another test's
    expect(tester.takeException(), isNull);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.idle();
    expect(edit.state.status, BookStatus.forLater);
    expect(edit.state.tags, wantTag);
  });

  for (final from in ['読了', '積読', 'ほしい']) {
    testWidgets('books given up are gone to from $from', (tester) async {
      await pumpAt(tester, home(), width: 360, scale: 1);
      await tester.tap(find.widgetWithText(Tab, from));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(PopupMenuButton<void>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('中断した本（1）'));
      await tester.pumpAndSettle();
      expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 4);
      expect(find.text('途中でやめた本'), findsWidgets);
    });
  }

  testWidgets('the shelf goes where a book was added', (tester) async {
    await pumpAt(tester, home(), width: 360, scale: 1);
    final shelf = tester.widget<TabBar>(find.byType(TabBar)).controller!;
    expect(shelf.index, 0);
    final book = _book(9, '足した本', BookStatus.forLater);
    BookCubit.added.value = book.copyWith(tags: wantTag);
    await tester.pump();
    expect(shelf.index, 3);
    BookCubit.added.value = book;
    await tester.pump();
    expect(shelf.index, 2);
    // a tab that isn't there comes for it
    BookCubit.added.value = _book(10, 'やめた本', BookStatus.unfinished);
    await tester.pumpAndSettle();
    final now = tester.widget<TabBar>(find.byType(TabBar)).controller!;
    expect(now.length, 5);
    expect(now.index, 4);
  });

  forEachSize('what is new is told by a mark until it is opened',
      (tester, width, scale) async {
    Future<void> real() async {
      // files are read in real time, one after another
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 2)));
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pumpAndSettle();
    }

    await pumpAt(tester, home(), width: width, scale: scale);
    await tester.runAsync(ReleaseNotes.load);
    await tester.pumpAndSettle();
    // a dot on the menu, which says it in words
    final menu = find.byType(PopupMenuButton<void>);
    final mark = find.descendant(
        of: menu,
        matching:
            find.byWidgetPredicate((e) => e is Badge && e.isLabelVisible));
    expect(mark, findsOneWidget);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('新しくなったこと'));
    await real();
    expect(find.textContaining('新しくなったこと · ja.'), findsOneWidget);
    expect(mark, findsNothing);

    await tester.ensureVisible(find.text('これまでの変更をすべて見る'));
    await tester.tap(find.text('これまでの変更をすべて見る'));
    await real();
    expect(find.byType(ExpansionTile), findsWidgets);
    expect(tester.takeException(), isNull);

    // and not the next time
    await tester.runAsync(ReleaseNotes.load);
    expect(ReleaseNotes.unseen.value, isFalse);
  });
}
