import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/logic/cubit/book_cubit.dart';
import 'package:openreads/logic/cubit/default_book_tags_cubit.dart';
import 'package:openreads/logic/cubit/edit_book_cubit.dart';
import 'package:openreads/main.dart' show bookCubit;
import 'package:openreads/model/book.dart';
import 'package:openreads/resources/repository.dart';
import 'package:openreads/ui/add_book_screen/add_book_screen.dart';
import 'package:openreads/ui/add_book_screen/widgets/widgets.dart';

import 'harness.dart';

class _Books extends Fake implements Repository {
  @override
  Future<Book?> getBook(int id) async => null;
}

class _Shelf extends Fake implements BookCubit {
  Book? saved;

  @override
  Repository get repository => _Books();
  @override
  Stream<List<Book>> get allBooks => Stream.value(const []);
  @override
  Stream<List<String>> get authors => Stream.value(const []);
  @override
  Stream<List<String>> get publishers => Stream.value(const []);
  @override
  Stream<List<String>> get tags => Stream.value(const []);
  @override
  Future<void> updateBook(Book book, {cover, context}) async => saved = book;
}

void main() {
  setUpAll(setUpUi);

  final field = find.descendant(
      of: find.byType(TagsField), matching: find.byType(TextField));

  Future<_Shelf> open(WidgetTester tester) async {
    final shelf = _Shelf();
    bookCubit = shelf;
    final book = Book(
        id: 1,
        title: 'こころ',
        author: '夏目漱石',
        status: BookStatus.forLater,
        readings: const [],
        dateAdded: DateTime(2026),
        dateModified: DateTime(2026));
    final edit = EditBookCubit()..setBook(book);
    addTearDown(edit.close);
    await pumpAt(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => MultiBlocProvider(providers: [
              BlocProvider.value(value: edit),
              BlocProvider(create: (_) => EditBookCoverCubit()),
              BlocProvider(create: (_) => DefaultBookTagsCubit()),
            ], child: const AddBookScreen(editingExistingBook: true)),
          )),
          child: const Text('open'),
        ),
      ),
      width: 412,
      scale: 1,
      height: 2400,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return shelf;
  }

  testWidgets('a tag typed and not confirmed is saved', (tester) async {
    final shelf = await open(tester);
    await tester.enterText(field, ' 再読 ');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '保存'));
    await tester.pumpAndSettle();
    expect(shelf.saved?.tags, '再読');
  });

  testWidgets('leaving with a tag typed asks first', (tester) async {
    await open(tester);
    await tester.enterText(field, '再読');
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('変更を破棄しますか？'), findsOneWidget);
  });

  testWidgets('a tag is added with the button', (tester) async {
    await open(tester);
    expect(find.byTooltip('タグを追加'), findsNothing);
    await tester.enterText(field, '再読');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('タグを追加'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, '再読'), findsOneWidget);
    expect(find.byTooltip('タグを追加'), findsNothing);
  });
}
