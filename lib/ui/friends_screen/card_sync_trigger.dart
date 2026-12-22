import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/logic/cubit/card_sync_cubit.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/ja/card_sync_engine.dart';
import 'package:openreads/logic/ja/card_sync_state.dart';
import 'package:openreads/main.dart';

/// Starts the exchange of cards (#34): when the app opens or comes back,
/// a while after books changed, and when a friend was added with a key
class CardSyncTrigger extends StatefulWidget {
  const CardSyncTrigger({super.key, required this.child});

  final Widget child;

  @override
  State<CardSyncTrigger> createState() => _CardSyncTriggerState();
}

/// A run now, e.g. pulled to refresh
Future<void> syncCardsNow(BuildContext context) =>
    context.read<CardSyncCubit>().sync(
          friends: context.read<FriendsCubit>(),
          books: () => bookCubit.allBooks.first,
          minInterval: const Duration(seconds: 30),
        );

class _CardSyncTriggerState extends State<CardSyncTrigger>
    with WidgetsBindingObserver {
  StreamSubscription<void>? _books;
  Timer? _debounce;
  Timer? _again;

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
      context.read<CardSyncCubit>().prune();
      _sync();
      // one that waited when the app was closed
      _whenDue(context.read<CardSyncCubit>().state);
    });
    // the first list is the books there were
    _books = bookCubit.allBooks.skip(1).listen((_) {
      if (!mounted) return;
      context.read<CardSyncCubit>().booksChanged();
      _syncLater();
    });
    Diary.current.addListener(_onDiary);
  }

  void _onDiary() {
    if (context.read<FriendsCubit>().state.scope.works) _syncLater();
  }

  void _syncLater() {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(minutes: 1),
      () => _sync(const Duration(minutes: 1)),
    );
  }

  /// A card changed soon after the last one waits for its time: then again
  void _whenDue(CardSyncState state) {
    _again?.cancel();
    if (!state.enabled) return;
    final at = state.sendAgainAt(
        context.read<FriendsCubit>().state.friendKeys, changedCardInterval);
    if (at == null) return;
    final wait = at.difference(DateTime.now());
    _again = Timer(
      // its time may have come during the run, or while the app was closed
      (wait.isNegative ? Duration.zero : wait) + const Duration(minutes: 1),
      () => _sync(const Duration(minutes: 1)),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Diary.current.removeListener(_onDiary);
    _books?.cancel();
    _debounce?.cancel();
    _again?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _sync();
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
        // what is taken back is taken back soon
        BlocListener<FriendsCubit, FriendsState>(
          listenWhen: (previous, current) =>
              previous.scope != current.scope ||
              previous.myName != current.myName,
          listener: (_, __) => _syncLater(),
        ),
        BlocListener<CardSyncCubit, CardSyncState>(
          listenWhen: (previous, current) =>
              previous.running && !current.running,
          listener: (_, state) => _whenDue(state),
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
