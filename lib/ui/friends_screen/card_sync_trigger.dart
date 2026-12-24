import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/logic/cubit/card_sync_cubit.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/ja/card_sync_state.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/reading_card.dart';

/// Starts the exchange of cards (#34): when the app opens or comes back,
/// five minutes after what friends see last changed, and when a friend was
/// added with a key
class CardSyncTrigger extends StatefulWidget {
  const CardSyncTrigger({super.key, required this.child});

  final Widget child;

  @override
  State<CardSyncTrigger> createState() => _CardSyncTriggerState();
}

/// Looks for the cards of friends, pulled to refresh: mine waits its time
Future<void> fetchCards(BuildContext context) =>
    context.read<CardSyncCubit>().sync(
          friends: context.read<FriendsCubit>(),
          books: () => bookCubit.allBooks.first,
          minInterval: const Duration(seconds: 30),
        );

/// A run now, as asked for: my card goes though it was just changed
Future<void> syncCardsNow(BuildContext context) =>
    context.read<CardSyncCubit>().sync(
          friends: context.read<FriendsCubit>(),
          books: () => bookCubit.allBooks.first,
          minInterval: Duration.zero,
          now: true,
        );

class _CardSyncTriggerState extends State<CardSyncTrigger>
    with WidgetsBindingObserver {
  StreamSubscription<void>? _books;
  Timer? _due;

  void _sync([Duration minInterval = CardSyncCubit.interval]) {
    if (!mounted) return;
    context.read<CardSyncCubit>().sync(
          friends: context.read<FriendsCubit>(),
          books: () => bookCubit.allBooks.first,
          minInterval: minInterval,
        );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<CardSyncCubit>()
        ..started()
        ..prune();
      _sync();
      // a change that waited when the app was closed
      _whenDue();
    });
    // the first list is the books there were
    _books = bookCubit.allBooks.skip(1).listen((_) {
      if (mounted) context.read<CardSyncCubit>().cardChanged();
    });
    Diary.current.addListener(_onDiary);
    ReadingLog.entries.addListener(_onStreak);
    Future.wait([ReadingLog.loaded, Diary.loaded])
        .then((_) => _streak = _streakNow());
  }

  // the streak as friends would be told of it
  SharedStreak? _streak;

  SharedStreak? _streakNow() => sharedStreak(
      ReadingLog.entries.value, Diary.current.value, DateTime.now());

  /// A day more is news, the pages of it aren't
  void _onStreak() {
    // read for the first time, not changed
    if (!ReadingLog.isLoaded || !Diary.isLoaded) return;
    final before = _streak;
    final streak = _streak = _streakNow();
    if (streak?.days == before?.days && streak?.last == before?.last) return;
    if (context.read<FriendsCubit>().state.scope.streak) {
      context.read<CardSyncCubit>().cardChanged();
    }
  }

  void _onDiary() {
    // read for the first time, not changed
    if (!Diary.isLoaded) return;
    if (context.read<FriendsCubit>().state.scope.works) {
      context.read<CardSyncCubit>().cardChanged();
    }
    _onStreak();
  }

  /// Waits for the time the changed card is sent
  void _whenDue() {
    _due?.cancel();
    final cubit = context.read<CardSyncCubit>();
    final at = cubit.dueAt;
    if (at == null || cubit.held || cubit.state.running) return;
    final wait = at.difference(DateTime.now());
    _due = Timer(
      wait.isNegative ? Duration.zero : wait,
      () => _sync(Duration.zero),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Diary.current.removeListener(_onDiary);
    ReadingLog.entries.removeListener(_onStreak);
    _books?.cancel();
    _due?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _sync();
    // timers stand still while the phone sleeps
    _whenDue();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<FriendsCubit, FriendsState>(
          listenWhen: (previous, current) =>
              previous.friendKeys.length < current.friendKeys.length,
          listener: (_, __) => _sync(const Duration(seconds: 30)),
        ),
        BlocListener<FriendsCubit, FriendsState>(
          listenWhen: (previous, current) =>
              previous.scope != current.scope ||
              previous.myName != current.myName,
          listener: (context, _) => context.read<CardSyncCubit>().cardChanged(),
        ),
        BlocListener<CardSyncCubit, CardSyncState>(
          listenWhen: (previous, current) =>
              previous.running != current.running ||
              previous.changedAt != current.changedAt ||
              previous.enabled != current.enabled,
          listener: (_, __) => _whenDue(),
        ),
        BlocListener<CardSyncCubit, CardSyncState>(
          listenWhen: (previous, current) =>
              !previous.enabled && current.enabled,
          listener: (_, __) => _sync(Duration.zero),
        ),
      ],
      child: widget.child,
    );
  }
}
