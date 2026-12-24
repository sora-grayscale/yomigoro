import 'dart:convert';
import 'dart:io';

// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:openreads/core/themes/app_theme.dart';
import 'package:openreads/logic/bloc/rating_type_bloc/rating_type_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_finished_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_for_later_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_in_progress_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_unfinished_books_bloc.dart';
import 'package:openreads/logic/bloc/sort_bloc/sort_wanted_books_bloc.dart';
import 'package:openreads/logic/cubit/display_cubit.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/logic/diary/diary_lookup.dart';
import 'package:openreads/main.dart';

/// Layout tests of screens: real Japanese strings, the app's themes, and
/// narrow screens with large text, failing on any overflow.

class MemoryStorage implements Storage {
  final _values = <String, dynamic>{};
  @override
  dynamic read(String key) => _values[key];
  @override
  Future<void> write(String key, dynamic value) async => _values[key] = value;
  @override
  Future<void> delete(String key) async => _values.remove(key);
  @override
  Future<void> clear() async => _values.clear();
  @override
  Future<void> close() async {}
}

const ja = Locale('ja', 'JP');

/// Widths of phones in dp and text scales to try
const widths = [320.0, 360.0, 412.0];
const scales = [1.0, 1.3, 2.0];

final themes = <String, ThemeData>{
  'light': AppTheme.light(seed: const Color(0xff3548C8), locale: ja),
  'light yellow': AppTheme.light(seed: const Color(0xffFFEB3B), locale: ja),
  'dark': AppTheme.dark(seed: const Color(0xff1A237E), locale: ja),
  'amoled':
      AppTheme.dark(seed: const Color(0xff3548C8), locale: ja, amoled: true),
};

Future<void> setUpUi() async {
  await initializeDateFormatting();
  dateFormat = DateFormat.yMMMMd('ja');
  HydratedBloc.storage = MemoryStorage();
  // nothing is looked up on Wikidata unless a test asks for it
  DiaryLookup.enabled.value = false;
  // nor posters
  DiaryCovers.enabled.value = false;
  appDocumentsDirectory = Directory.systemTemp.createTempSync('openreads-ui');
  final json =
      jsonDecode(File('assets/translations/ja-JP.json').readAsStringSync())
          as Map;
  Localization.load(
    ja,
    translations: Translations(json.cast<String, dynamic>()),
  );
}

Widget testApp(
  Widget child, {
  ThemeData? theme,
  GlobalKey<ScaffoldMessengerState>? messenger,
  Widget? fab,
}) =>
    MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => DisplayCubit()),
        BlocProvider(create: (_) => RatingTypeBloc()),
        BlocProvider(create: (_) => SortFinishedBooksBloc()),
        BlocProvider(create: (_) => SortInProgressBooksBloc()),
        BlocProvider(create: (_) => SortForLaterBooksBloc()),
        BlocProvider(create: (_) => SortUnfinishedBooksBloc()),
        BlocProvider(create: (_) => SortWantedBooksBloc()),
      ],
      child: MaterialApp(
        scaffoldMessengerKey: messenger,
        debugShowCheckedModeBanner: false,
        locale: ja,
        supportedLocales: const [ja],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: theme ?? themes['light'],
        home: Scaffold(body: child, floatingActionButton: fab),
      ),
    );

/// Pumps the widget at the width and text scale, and fails on overflow
Future<void> pumpAt(
  WidgetTester tester,
  Widget child, {
  required double width,
  required double scale,
  double height = 800,
  ThemeData? theme,
  GlobalKey<ScaffoldMessengerState>? messenger,
  Widget? fab,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);

  // the details say which widget overflowed
  final errors = <FlutterErrorDetails>[];
  final previous = FlutterError.onError;
  FlutterError.onError = errors.add;
  try {
    await tester.pumpWidget(
        testApp(child, theme: theme, messenger: messenger, fab: fab));
    // spinners never settle
    await tester.pump(const Duration(milliseconds: 500));
  } finally {
    FlutterError.onError = previous;
  }
  expect(errors, isEmpty,
      reason: 'at $width dp, text ×$scale:\n'
          '${errors.map((e) => e.toString()).join('\n')}');
}

/// Runs [body] for every width and text scale
void forEachSize(
  String description,
  Future<void> Function(WidgetTester tester, double width, double scale) body,
) {
  for (final width in widths) {
    for (final scale in scales) {
      testWidgets('$description at $width dp, text ×$scale',
          (tester) => body(tester, width, scale));
    }
  }
}
