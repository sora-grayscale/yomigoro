import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/helpers/backup/backup.dart';
import 'package:openreads/logic/backup/auto_backup.dart';
import 'package:openreads/logic/bloc/challenge_bloc/challenge_bloc.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/logic/ja/book_memos.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/main.dart';

/// Backs up by itself where the user chose to: a while after the app was
/// opened or something was recorded, not to be in the way of either
class AutoBackupTrigger extends StatefulWidget {
  const AutoBackupTrigger({super.key, required this.child});

  final Widget child;

  @override
  State<AutoBackupTrigger> createState() => _AutoBackupTriggerState();
}

class _AutoBackupTriggerState extends State<AutoBackupTrigger>
    with WidgetsBindingObserver {
  StreamSubscription<void>? _books;
  Timer? _timer;

  void _after(Duration wait) {
    _timer?.cancel();
    _timer = Timer(wait, () {
      if (!mounted) return;
      AutoBackup.run(() => BackupExport.encodeAll(context));
    });
  }

  void _changed() {
    AutoBackup.changed();
    // off, there is nothing to wait for
    if (AutoBackup.state.value.on) _after(const Duration(minutes: 1));
  }

  void _onLog() {
    // read for the first time, not changed
    if (ReadingLog.isLoaded) _changed();
  }

  void _onDiary() {
    if (Diary.isLoaded) _changed();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AutoBackup.load().then((_) {
      if (mounted && AutoBackup.state.value.on) {
        _after(const Duration(seconds: 10));
      }
    });
    // the first list is the books there were
    _books = bookCubit.allBooks.skip(1).listen((_) => _changed());
    ReadingLog.entries.addListener(_onLog);
    Diary.current.addListener(_onDiary);
    BookMemos.byBook.addListener(_onLog);
    DiaryCovers.round.addListener(_onDiary);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ReadingLog.entries.removeListener(_onLog);
    Diary.current.removeListener(_onDiary);
    BookMemos.byBook.removeListener(_onLog);
    DiaryCovers.round.removeListener(_onDiary);
    _books?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && AutoBackup.state.value.on) {
      _after(const Duration(seconds: 10));
    }
  }

  @override
  Widget build(BuildContext context) =>
      BlocListener<ChallengeBloc, ChallengeState>(
        listener: (_, __) => _changed(),
        child: widget.child,
      );
}
