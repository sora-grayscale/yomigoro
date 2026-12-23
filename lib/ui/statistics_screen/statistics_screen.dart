import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/challenge_bloc/challenge_bloc.dart';
import 'package:openreads/logic/bloc/stats_bloc/stats_bloc.dart';
import 'package:openreads/logic/bloc/theme_bloc/theme_bloc.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';

import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/home_screen/widgets/kept_page.dart';
import 'package:openreads/ui/statistics_screen/widgets/covers_calendar.dart';
import 'package:openreads/ui/statistics_screen/widgets/statistics.dart';

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key});

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  late FocusNode _focusNode;
  final _stats = StatsBloc();
  List<Book>? _books;

  /// The numbers of the shelf as it is now, e.g. after a book opened from
  /// here was finished
  StatsBloc _statsOf(List<Book> books) {
    if (!identical(books, _books)) {
      _books = books;
      _stats.add(StatsLoad(books));
    }
    return _stats;
  }

  void _setChallenge(int books, int pages, int year) {
    BlocProvider.of<ChallengeBloc>(context).add(
      ChangeChallengeEvent(
        books: (books == 0) ? null : books,
        pages: (pages == 0) ? null : pages,
        year: year,
      ),
    );
  }

  @override
  void initState() {
    _focusNode = FocusNode();
    super.initState();
  }

  @override
  void dispose() {
    _stats.close();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ThemeBloc, ThemeState>(
      builder: (context, state) {
        if (state is SetThemeState) {
          return Padding(
            padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top),
            child: StreamBuilder<List<Book>>(
                stream: bookCubit.allBooks,
                // counted once it's looked at, not at every change of the
                // shelf
                builder: (context, snapshot) => WhenShown(builder: (context) {
                      if (snapshot.hasData) {
                        return BlocProvider.value(
                          value: _statsOf(snapshot.data!),
                          child: SelectableRegion(
                            selectionControls: materialTextSelectionControls,
                            focusNode: _focusNode,
                            child: BlocBuilder<StatsBloc, StatsState>(
                              builder: (context, state) {
                                if (state is StatsLoaded) {
                                  return Statistics(
                                    state: state,
                                    books: snapshot.data!,
                                    setChallenge: _setChallenge,
                                  );
                                } else if (state is StatsError) {
                                  // no book finished, but others read or
                                  // works seen
                                  return SingleChildScrollView(
                                    padding: const EdgeInsets.fromLTRB(
                                        16, 0, 16, 100),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        CoversCalendar(books: snapshot.data!),
                                        const SizedBox(height: 28),
                                        Text(
                                            LocaleKeys.add_books_and_come_back
                                                .tr(),
                                            style: DiaryText(context).meta),
                                      ],
                                    ),
                                  );
                                } else {
                                  return Center(
                                    child: Platform.isIOS
                                        ? CupertinoActivityIndicator(
                                            radius: 20,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                          )
                                        : LoadingAnimationWidget
                                            .fourRotatingDots(
                                            color:
                                                Theme.of(context).primaryColor,
                                            size: 42,
                                          ),
                                  );
                                }
                              },
                            ),
                          ),
                        );
                      } else {
                        return const SizedBox();
                      }
                    })),
          );
        } else {
          return const SizedBox();
        }
      },
    );
  }
}
