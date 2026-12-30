import 'dart:async';
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:openreads/ui/common/rating_stars.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_lookup.dart';
import 'package:openreads/logic/diary/diary_next.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_share.dart';
import 'package:openreads/logic/diary/diary_text.dart';
import 'package:openreads/main.dart';
import 'package:openreads/resources/wikidata_search.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_motion.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';

/// Opens the sheet to log a viewing or a note. With [entry] it's edited;
/// with [work] a new entry of that work is added (seen again, a note);
/// with neither the title is typed, of a work there is or a new one. A new
/// entry is of [date], else of today.
Future<void> showEntrySheet(
  BuildContext context, {
  DiaryRow? entry,
  DiaryRow? work,
  String type = diaryViewing,
  String? date,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // a swipe down would close it past the question whether to discard
    isDismissible: false,
    enableDrag: false,
    builder: (_) => EntrySheet(
      entry: entry,
      work: work ?? Diary.work(entry?['work_id'] as String?),
      type: entry?['type'] as String? ?? type,
      date: date,
    ),
  );
}

/// Opens the sheet to put a work in the queue to see (観たい): its title is
/// typed, and one tap on a work found adds it
Future<void> showWantSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => const EntrySheet(type: diaryViewing, want: true),
  );
}

bool _changing = false;

/// Puts a work of the diary in the queue to see
Future<void> wantDiaryWork(DiaryRow work) async {
  // tapped twice
  if (_changing) return;
  _changing = true;
  final now = Diary.now();
  final id = work['id'] as String;
  // one of a friend, not in the diary yet
  final added = Diary.work(id) == null;
  try {
    await Diary.save(work: {...work, 'wanted': now, 'updated': now});
  } catch (error) {
    showDiarySnackBar(diaryErrorText(error));
    return;
  } finally {
    _changing = false;
  }
  _saidWanted(
      work,
      () => added &&
              Diary.work(id)?['updated'] == now &&
              Diary.entriesOf(id).isEmpty
          ? Diary.deleteWork(id)
          : _unwant(work));
}

/// Takes a work out of the queue to see. One with nothing written about it
/// was there only to be seen, so it goes from the diary too.
Future<void> unwantDiaryWork(DiaryRow work) async {
  if (_changing) return;
  _changing = true;
  final id = work['id'] as String;
  final gone = Diary.entriesOf(id).isEmpty;
  try {
    if (gone) {
      await Diary.deleteWork(id);
    } else {
      await _unwant({...work}..remove('wanted'));
    }
  } catch (error) {
    showDiarySnackBar(diaryErrorText(error));
    return;
  } finally {
    _changing = false;
  }
  showDiarySnackBar(
      (gone
              ? LocaleKeys.diary_want_removed_work
              : LocaleKeys.diary_want_removed)
          .tr(args: [work['title'] as String]),
      undo: () =>
          gone ? Diary.restore(DiaryFile([work], const [])) : _unwant(work));
}

/// The queue as it was with [before], whatever else was changed since
Future<void> _unwant(DiaryRow before) async {
  final now = Diary.work(before['id'] as String);
  if (now == null) return;
  final work = {...now}..remove('wanted');
  if (before['wanted'] != null) work['wanted'] = before['wanted'];
  work['updated'] = Diary.now();
  await Diary.save(work: work);
}

void _saidWanted(DiaryRow work, Future<void> Function() undo) =>
    showDiarySnackBar(
        LocaleKeys.diary_want_added.tr(args: [work['title'] as String]),
        undo: undo);

/// Shows [message] in the app's snack bar, with [undo] if given, and [more]
/// to press before it
void showDiarySnackBar(
  String message, {
  Future<void> Function()? undo,
  String? more,
  VoidCallback? onMore,
}) {
  snackbarKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      persist: false,
      duration: const Duration(seconds: 6),
      content: more == null
          ? Text(message)
          : Builder(
              builder: (context) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor:
                          Theme.of(context).colorScheme.inversePrimary,
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: () {
                      snackbarKey.currentState?.hideCurrentSnackBar();
                      onMore?.call();
                    },
                    child: Text(more),
                  ),
                ],
              ),
            ),
      action: undo == null
          ? null
          : SnackBarAction(
              label: LocaleKeys.undo.tr(),
              onPressed: () => undo().catchError(
                  (Object error) => showDiarySnackBar(diaryErrorText(error))),
            ),
    ));
}

/// What went wrong, for the user
String diaryErrorText(Object error) {
  if (error is DiaryError) {
    if (error.code == DiaryError.invalidYear) {
      return LocaleKeys.diary_invalid_year.tr();
    }
    if (error.code == DiaryError.emptyTitle) {
      return LocaleKeys.diary_empty_title.tr();
    }
    return LocaleKeys.diary_save_failed.tr(args: [error.code]);
  }
  return LocaleKeys.diary_save_failed.tr(args: ['${error.runtimeType}']);
}

class EntrySheet extends StatefulWidget {
  const EntrySheet(
      {super.key,
      this.entry,
      this.work,
      required this.type,
      this.date,
      this.want = false});

  final DiaryRow? entry;
  final DiaryRow? work;
  final String type;
  final String? date;

  /// To put a work in the queue to see, not to log it
  final bool want;

  @override
  State<EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<EntrySheet> {
  late final _title = TextEditingController();
  late final _text = TextEditingController(text: _old('text'));
  final _feeling = FocusNode();
  final _titleFocus = FocusNode();
  // the title typed before a work was picked, back when it's let go of
  String _typedBefore = '';
  late final _year = TextEditingController();
  late final _creators = TextEditingController();
  late final _reading = TextEditingController();
  late final _original = TextEditingController();
  late final _place = TextEditingController(text: _old('place'));
  late final _withWhom = TextEditingController(text: _old('with_whom'));
  late final _part = TextEditingController(text: _old('part'));
  late String _date =
      widget.entry == null ? widget.date ?? Diary.today() : _old('date');
  late int? _rating = widget.entry?['rating'] as int?;
  late DiaryRow? _work = widget.work;
  // the kind of a new work typed: that of the work made last, else a movie
  late String _kind = _lastKind();
  // whether friends aren't told of the new work
  bool _hidden = false;
  late final String _openKind = _kind;
  // a work found on Wikidata and picked, made when saved
  WikidataWork? _found;
  // works found on Wikidata for the title typed
  List<WikidataWork> _results = const [];
  _LookUp _lookUp = _LookUp.idle;
  // the line saying what is sent, shown till the sheet closes
  bool _explaining = false;
  // the title looked up or being looked up
  String? _looked;
  Timer? _wait;
  // what the sheet opened with, to tell whether anything was changed
  late final String _openDate;
  late final int? _openRating;
  late final List<String> _openTexts;
  bool _saving = false;
  String? _error;

  List<TextEditingController> get _controllers => [
        _title,
        _text,
        _year,
        _creators,
        _reading,
        _original,
        _place,
        _withWhom,
        _part,
      ];

  String _old(String key) {
    final value = widget.entry?[key];
    return value is String ? value : '';
  }

  bool get _isNote => widget.type == diaryNote;

  /// The kind of the work made last, of the larger ID when made at once;
  /// a movie when there is none, or its kind is of a later version
  static String _lastKind() {
    DiaryRow? last;
    DateTime? lastTime;
    for (final work in Diary.current.value.works) {
      final created = DateTime.tryParse('${work['created']}');
      if (created == null) continue;
      if (lastTime == null ||
          created.isAfter(lastTime) ||
          created.isAtSameMomentAs(lastTime) &&
              '${work['id']}'.compareTo('${last!['id']}') > 0) {
        last = work;
        lastTime = created;
      }
    }
    if (last == null) return diaryMovie;
    final kind = diaryKind(last);
    final stored = last['kind'];
    final known = stored is String &&
        (diaryKinds.contains(stored.trim()) || stored.trim() == diaryOldSeries);
    return known ? kind : diaryMovie;
  }

  /// Whether kinds are told: when the diary has works of more than one
  static bool get _kindsTold =>
      diaryKindsOf(Diary.current.value.works).length > 1;

  bool get _picked => _work != null || _found != null;

  /// Whether a title is being chosen: typed, in the title field, nothing
  /// picked. The list of works then has the room under the title, so what
  /// comes late is put under it and nothing moves under a finger.
  bool get _choosing =>
      widget.work == null &&
      !_picked &&
      (widget.want || _titleFocus.hasFocus) &&
      diaryFold(_title.text).isNotEmpty;

  /// Whether the sheet can put the work in the queue instead: a title is
  /// all there is, so nothing written would be lost
  bool get _canWant {
    if (widget.want) return true;
    if (widget.entry != null || widget.work != null || _isNote) return false;
    if (widget.date != null || _date != _openDate || _rating != null) {
      return false;
    }
    return [_text, _place, _withWhom, _part]
            .every((field) => field.text.trim().isEmpty) &&
        !_wanted(_work);
  }

  static bool _wanted(DiaryRow? work) =>
      work != null &&
      diaryWanted([work], Diary.entriesOf(work['id'] as String)).isNotEmpty;

  // a field focused or a selection moved is no change
  bool get _changed {
    if (_date != _openDate || _rating != _openRating || _hidden) return true;
    // the kind is of a new work only
    if (_kind != _openKind && _work == null && _found == null) return true;
    if (_work != widget.work || _found != null) return true;
    final controllers = _controllers;
    for (var i = 0; i < controllers.length; i++) {
      if (controllers[i].text != _openTexts[i]) return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    DiaryCovers.load();
    _openDate = _date;
    _openRating = _rating;
    _openTexts = [for (final controller in _controllers) controller.text];
    for (final controller in _controllers) {
      controller.addListener(_rebuild);
    }
    if (widget.work == null) {
      _titleFocus.addListener(_rebuild);
      _title.addListener(_lookUpLater);
      DiaryLookup.enabled.addListener(_lookUpAgain);
      DiaryLookup.load().then((_) {
        if (mounted) setState(() => _explaining = _explain());
      });
    }
  }

  // turned on or off
  void _lookUpAgain() {
    _looked = null;
    _lookUpLater();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    _feeling.dispose();
    _titleFocus.dispose();
    _wait?.cancel();
    if (widget.work == null) {
      DiaryLookup.enabled.removeListener(_lookUpAgain);
      DiaryLookup.search.cancel();
    }
    super.dispose();
  }

  Future<bool> _confirmDiscard() async {
    if (!_changed) return true;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            content: Text(LocaleKeys.discard_changes.tr()),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(LocaleKeys.cancel.tr()),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(LocaleKeys.discard.tr()),
              ),
            ],
          ),
        ) ??
        false;
  }

  /// The works a new work of the title typed would duplicate: of that
  /// title, reading or original title, written alike
  List<DiaryRow> _sameTitled(String title) {
    final diary = Diary.current.value;
    final byId = {for (final work in diary.works) work['id']: work};
    return [
      for (final id in diarySame(diary.works, diary.entries, title)) byId[id]!,
    ];
  }

  /// Which of [same] to log under: one of them, [_asNew] for a new work,
  /// null when the user went back to the sheet. A new work typed is of the
  /// kind chosen here, as the chips under the title weren't shown.
  Future<Object?> _askSameWork(String title, List<DiaryRow> same,
      {required bool typed, required bool want}) {
    var kind = _kind;
    return showDialog<Object>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setKind) => AlertDialog(
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text((want
                        ? LocaleKeys.diary_same_title_want
                        : LocaleKeys.diary_same_title)
                    .tr(args: [title.trim()])),
                const SizedBox(height: 8),
                for (final work in same)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(work['title'] as String),
                    subtitle:
                        _workLine(work).isEmpty ? null : Text(_workLine(work)),
                    onTap: () => Navigator.pop(context, work),
                  ),
                if (typed) ...[
                  const SizedBox(height: 16),
                  Text(LocaleKeys.diary_new_work_kind.tr(),
                      style: DiaryText(context).meta),
                  const SizedBox(height: 4),
                  DiaryKindChips(
                    chosen: kind,
                    onChosen: (chosen) => setKind(() => kind = chosen!),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(LocaleKeys.cancel.tr()),
            ),
            TextButton(
              onPressed: () {
                _kind = kind;
                Navigator.pop(context, _asNew);
              },
              child: Text((want
                      ? LocaleKeys.diary_new_title_want
                      : LocaleKeys.diary_new_title)
                  .tr()),
            ),
          ],
        ),
      ),
    );
  }

  static final _asNew = Object();

  void _set(DiaryRow row, String key, String value) {
    if (value.trim().isEmpty) {
      row.remove(key);
    } else {
      row[key] = value.trim();
    }
  }

  /// The work to save for: one of the diary, or a new one of the title. Null
  /// when it can't be told, or the user went back to the sheet.
  Future<_Resolved?> _resolve(String now, {bool want = false}) async {
    var work = _work;
    final found = _found;
    final year = work == null && found == null ? diaryYear(_year.text) : null;
    if (year == invalidDiaryYear) {
      setState(() => _error = LocaleKeys.diary_invalid_year.tr());
      return null;
    }
    setState(() => _saving = true);
    // a work found before is logged under, without asking
    if (work == null && found != null) work = _byWikidata(found);
    if (work == null) {
      final title = (found?.work['title'] ?? _title.text) as String;
      final same = found == null
          ? _sameTitled(title)
          : {for (final name in _namesOf(found)) ..._sameTitled(name)}.toList();
      if (same.isNotEmpty) {
        final choice =
            await _askSameWork(title, same, typed: found == null, want: want);
        if (!mounted) return null;
        if (choice == null) {
          setState(() => _saving = false);
          return null;
        }
        if (choice is DiaryRow) work = choice;
      }
    }
    DiaryRow? newWork;
    // a work in the diary logged under for a work found gets what it lacks
    DiaryRow? filled;
    final before = work;
    if (work == null && found != null) {
      newWork = {
        ...found.work,
        'id': Diary.newId(),
        'created': now,
        'updated': now,
      };
      // what was typed in くわしく before picking fills what Wikidata lacks
      final typedYear = diaryYear(_year.text);
      if (newWork['year'] == null && typedYear != invalidDiaryYear) {
        if (typedYear != null) newWork['year'] = typedYear;
      }
      for (final pair in [
        ['creators', _creators],
        ['title_reading', _reading],
        ['original_title', _original],
      ]) {
        final key = pair[0] as String;
        if (newWork[key] == null) {
          _set(newWork, key, (pair[1] as TextEditingController).text);
        }
      }
      work = newWork;
    } else if (work != null && found != null && before != null) {
      filled = _filledFrom(before, found, now);
    } else if (work == null) {
      newWork = {
        'id': Diary.newId(),
        'kind': _kind,
        'title': _title.text.trim(),
        'created': now,
        'updated': now,
      };
      if (year != null) newWork['year'] = year;
      _set(newWork, 'creators', _creators.text);
      _set(newWork, 'title_reading', _reading.text);
      _set(newWork, 'original_title', _original.text);
      work = newWork;
    }
    if (_hidden) {
      if (newWork != null) {
        newWork['private'] = true;
      } else if (!diaryHidden(filled ?? work)) {
        // one there already was chosen after all: it's kept from friends too
        filled = {...filled ?? work, 'private': true, 'updated': now};
      }
    }
    return _Resolved(work, newWork: newWork, filled: filled, before: before);
  }

  /// Puts the work in the queue to see, and closes
  Future<void> _want() async {
    final now = Diary.now();
    final resolved = await _resolve(now, want: true);
    if (!mounted) return;
    if (resolved == null) {
      // back to the list
      if (widget.want) setState(() => _work = _found = null);
      return;
    }
    final work = resolved.filled ?? resolved.work;
    final already = _wanted(work);
    if (!already || (_hidden && resolved.filled != null)) {
      try {
        await Diary.save(work: {
          ...work,
          if (!already) 'wanted': now,
          'updated': now,
        });
      } catch (error) {
        if (mounted) {
          setState(() {
            _saving = false;
            _error = diaryErrorText(error);
            if (widget.want) _work = _found = null;
          });
        }
        return;
      }
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    if (already) {
      showDiarySnackBar(
          LocaleKeys.diary_want_already.tr(args: [work['title'] as String]));
      return;
    }
    final id = work['id'] as String;
    _saidWanted(work, () async {
      // all is as before, unless the work was changed since: then only
      // the queue is
      final same = Diary.work(id)?['updated'] == now;
      if (same && resolved.newWork != null && Diary.entriesOf(id).isEmpty) {
        await Diary.deleteWork(id);
      } else if (same && resolved.before != null) {
        await Diary.save(work: resolved.before);
      } else {
        await _unwant(resolved.before ?? work);
      }
    });
  }

  Future<void> _save() async {
    if (_isNote && _text.text.trim().isEmpty && _rating == null) {
      setState(() => _error = LocaleKeys.diary_note_needs_text.tr());
      return;
    }
    final now = Diary.now();
    final resolved = await _resolve(now);
    if (resolved == null || !mounted) return;
    final work = resolved.work;
    final newWork = resolved.newWork;
    final filled = resolved.filled;
    final before = resolved.before;

    final old = widget.entry;
    // fields this version doesn't know are kept
    final entry = <String, Object?>{
      ...?old,
      'id': old?['id'] ?? Diary.newId(),
      'work_id': work['id'],
      'type': widget.type,
      'created': old?['created'] ?? now,
      'updated': now,
    };
    _set(entry, 'date', _date);
    _set(entry, 'text', _text.text);
    _set(entry, 'place', _place.text);
    _set(entry, 'with_whom', _withWhom.text);
    _set(entry, 'part', _part.text);
    if (_rating == null) {
      entry.remove('rating');
    } else {
      entry['rating'] = _rating;
    }

    if (old == null) DiaryLanding.expect(entry['id'], underSheet: true);
    try {
      await Diary.save(work: newWork ?? filled, entry: entry);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = diaryErrorText(error);
        });
      }
      return;
    }
    HapticFeedback.lightImpact();
    if (!mounted) return;
    Navigator.of(context).pop();

    final workId = work['id'] as String;
    final entryId = entry['id'] as String;
    showDiarySnackBar(LocaleKeys.diary_saved.tr(), undo: () async {
      if (old != null) {
        await Diary.save(entry: old);
        return;
      }
      await Diary.deleteEntry(entryId);
      // the work made with it goes too, unless logged again or edited since
      if (newWork != null &&
          Diary.work(workId)?['updated'] == now &&
          Diary.entriesOf(workId).isEmpty) {
        await Diary.deleteWork(workId);
      }
      // unless it was changed since, e.g. hidden from friends
      if (filled != null && Diary.work(workId)?['updated'] == now) {
        await Diary.save(work: before);
      }
    });
  }

  /// The names a work found may have in the diary: those Wikidata has, and
  /// its title, original title and reading
  List<String> _namesOf(WikidataWork found) => [
        ...found.names,
        for (final key in ['title', 'original_title', 'title_reading'])
          if (found.work[key] is String) found.work[key] as String,
      ];

  /// [work] with what it lacks taken from [found]: the IDs of other sites
  /// and blank fields. Null when it lacks nothing.
  DiaryRow? _filledFrom(DiaryRow work, WikidataWork found, String now) {
    final ids = work['external_ids'];
    final filled = <String, Object?>{
      ...work,
      'external_ids': {
        ...(found.work['external_ids'] as Map).cast<String, Object?>(),
        if (ids is Map) ...ids.cast<String, Object?>(),
      },
    };
    for (final key in ['year', 'creators', 'title_reading', 'original_title']) {
      if (filled[key] == null && found.work[key] != null) {
        filled[key] = found.work[key];
      }
    }
    // the original title isn't the title it is logged under
    if (diaryFold(filled['original_title']) == diaryFold(filled['title'])) {
      filled.remove('original_title');
      if (work['original_title'] != null) {
        filled['original_title'] = work['original_title'];
      }
    }
    if (jsonEncode(filled) == jsonEncode(work)) return null;
    return filled..['updated'] = now;
  }

  Future<void> _delete() async {
    setState(() => _saving = true);
    final DiaryRow? deleted;
    try {
      deleted = await Diary.deleteEntry(widget.entry!['id'] as String);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = diaryErrorText(error);
        });
      }
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    showDiarySnackBar(LocaleKeys.diary_entry_deleted.tr(),
        undo: deleted == null ? null : () => Diary.save(entry: deleted!));
  }

  @override
  Widget build(BuildContext context) {
    final work = _work;
    final summary = work == null ? null : Diary.summaryOf(work['id'] as String);
    final found = _found;
    final canSave = !_saving &&
        (work != null || found != null || _title.text.trim().isNotEmpty);
    final colors = Theme.of(context).colorScheme;
    final choosing = _choosing;

    return PopScope(
      canPop: !_changed && !_saving,
      onPopInvokedWithResult: (didPop, _) async {
        // a save under way closes the sheet itself
        if (didPop || _saving) return;
        if (await _confirmDiscard() && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        // the fields scroll, 保存 stays above the keyboard
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: LocaleKeys.cancel.tr(),
                    icon: const Icon(Icons.close_rounded),
                    onPressed: _saving
                        ? null
                        : () async {
                            if (await _confirmDiscard() && context.mounted) {
                              Navigator.of(context).pop();
                            }
                          },
                  ),
                  Expanded(
                    child: Text(
                      widget.entry != null
                          ? LocaleKeys.diary_edit_entry.tr()
                          : _isNote
                              ? LocaleKeys.diary_add_note.tr()
                              : widget.want
                                  ? LocaleKeys.diary_want_add.tr()
                                  : LocaleKeys.diary_record.tr(),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  if (widget.entry != null)
                    IconButton(
                      tooltip: LocaleKeys.diary_delete_entry.tr(),
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: _saving ? null : _delete,
                    ),
                ],
              ),
            ),
            Flexible(
              // while choosing, the sheet keeps its height as works come
              fit: choosing ? FlexFit.tight : FlexFit.loose,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.work != null)
                      _buildWork(work!, summary!)
                    else
                      _buildTitleField(),
                    // kept, so focus goes straight to the feeling and
                    // くわしく stays as it was
                    Offstage(
                      offstage: choosing || widget.want,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(height: 12),
                          _buildDate(),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _text,
                            focusNode: _feeling,
                            minLines: 3,
                            maxLines: 8,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: diaryField(context,
                                    label: LocaleKeys.diary_feeling.tr())
                                .copyWith(alignLabelWithHint: true),
                            onChanged: (_) => setState(() => _error = null),
                          ),
                          const SizedBox(height: 8),
                          _buildRating(),
                          if (_episodes) ..._buildPart(),
                          ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            title: Text(LocaleKeys.diary_details.tr()),
                            // what's filled in shows while it's closed
                            subtitle: _detailsLine.isEmpty
                                ? null
                                : Text(_detailsLine,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                            children: [
                              if (work == null && found == null) ...[
                                _field(_year, LocaleKeys.diary_year.tr(),
                                    keyboard: TextInputType.number),
                                _field(
                                    _creators, LocaleKeys.diary_creators.tr()),
                                _field(_reading,
                                    LocaleKeys.diary_title_reading.tr()),
                                _field(_original,
                                    LocaleKeys.diary_original_title.tr()),
                              ],
                              _field(_place, LocaleKeys.diary_place.tr()),
                              _field(
                                  _withWhom, LocaleKeys.diary_with_whom.tr()),
                              if (!_episodes)
                                _field(_part, LocaleKeys.diary_part.tr()),
                              // before friends are told of a new work; of
                              // one there it is where it's edited
                              if (work == null && Diary.shared.value)
                                DiaryHiddenSwitch(
                                  value: _hidden,
                                  onChanged: (hidden) =>
                                      setState(() => _hidden = hidden),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(_error!, style: TextStyle(color: colors.error)),
              ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton(
                      onPressed: !canSave
                          ? null
                          : widget.want
                              ? _want
                              : _save,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: Text(widget.want
                          ? LocaleKeys.diary_want_add.tr()
                          : LocaleKeys.save.tr()),
                    ),
                    // the button to log is where most look for this too
                    if (!widget.want && canSave && _canWant)
                      TextButton.icon(
                        onPressed: _want,
                        icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                        label: Text(LocaleKeys.diary_want_instead.tr()),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRating() {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // rebuild the stars when the rating is cleared
        KeyedSubtree(
          key: ValueKey(_rating == null),
          child: RatingBar(
            initialRating: (_rating ?? 0) / 10,
            allowHalfRating: true,
            minRating: 0.5,
            itemSize: 40,
            ratingWidget: ratingStars(context),
            onRatingUpdate: (value) {
              HapticFeedback.selectionClick();
              setState(() {
                _rating = (value * 10).round();
                _error = null;
              });
            },
          ),
        ),
        // halves are easily missed
        if (_rating != null)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Text(diaryRatingText(_rating!),
                style: DiaryText(context).accent),
          ),
        if (_rating != null)
          IconButton(
            tooltip: LocaleKeys.clear_field.tr(),
            icon: const Icon(Icons.close_rounded),
            onPressed: () => setState(() => _rating = null),
          ),
        if (_rating != null && _date.isEmpty)
          Text(
            LocaleKeys.diary_undated_rating.tr(),
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }

  Widget _field(TextEditingController controller, String label,
      {TextInputType? keyboard}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        keyboardType: keyboard,
        decoration: diaryField(context, label: label),
      ),
    );
  }

  /// The work the sheet is of: its title and one line
  Widget _buildWork(DiaryRow work, DiarySummary summary) {
    final style = DiaryText(context);
    final line = _pickedLine(work, summary);
    return Row(
      children: [
        DiaryCoverImage(work: work, width: 56),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(work['title'] as String,
                  style: Theme.of(context).textTheme.titleLarge),
              if (line.isNotEmpty) Text(line, style: style.meta),
            ],
          ),
        ),
      ],
    );
  }

  /// The year and creators of a work logged under, and how often it will
  /// have been seen
  String _pickedLine(DiaryRow work, DiarySummary summary) => [
        diaryWorkLine(work, kind: _kindsTold),
        // episodes aren't seeing it again
        if (widget.entry == null && !_isNote && !diaryEpisodic(work))
          LocaleKeys.diary_viewing_count.tr(args: ['${summary.times + 1}']),
      ].where((text) => text.isNotEmpty).join(' · ');

  /// 今日 and 昨日 at a tap, any other day, month, year or none in a sheet.
  /// An entry being edited shows its own date.
  Widget _buildDate() {
    final today = Diary.today();
    final yesterday =
        diaryDay(DateTime.now().subtract(const Duration(days: 1)));
    final editing = widget.entry != null;
    final other = editing || (_date != today && _date != yesterday);
    void choose(String date) => setState(() => _date = date);
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (!editing) ...[
          ChoiceChip(
            label: Text(LocaleKeys.diary_today.tr()),
            labelStyle: diaryChipText(context, _date == today),
            selected: _date == today,
            onSelected: (_) => choose(today),
          ),
          ChoiceChip(
            label: Text(LocaleKeys.diary_yesterday.tr()),
            labelStyle: diaryChipText(context, _date == yesterday),
            selected: _date == yesterday,
            onSelected: (_) => choose(yesterday),
          ),
        ],
        ChoiceChip(
          avatar: other ? null : const Icon(Icons.event_rounded, size: 18),
          label: Text(
              other ? _dateWithDay(_date) : LocaleKeys.diary_other_day.tr()),
          labelStyle: diaryChipText(context, other),
          selected: other,
          onSelected: (_) async {
            final date = await chooseDiaryDate(context, _date);
            if (date != null && mounted) choose(date);
          },
        ),
      ],
    );
  }

  /// 2026年12月20日(日): a day with its weekday, other dates as they are
  String _dateWithDay(String date) {
    final text = diaryDateText(context, date);
    if (date.length != 10) return text;
    final locale = Localizations.localeOf(context).toString();
    return '$text (${DateFormat.E(locale).format(DateTime.parse(date))})';
  }

  /// Whether what is logged is an episode, whose number is then asked for
  /// before the details
  bool get _episodes {
    if (_isNote) return false;
    final work = _work ?? _found?.work;
    return work != null
        ? diaryEpisodic(work)
        : _kind == diaryDrama || _kind == diaryAnime;
  }

  /// The part with what it may be: the next one, or the first of a series
  /// nothing is logged of, and the last
  List<Widget> _buildPart() {
    final typed = _part.text.trim();
    final work = _work;
    var next = '';
    if (widget.entry == null) {
      final entries = work == null
          ? const <DiaryRow>[]
          : Diary.entriesOf(work['id'] as String);
      final diary = Diary.current.value;
      if (entries.any((entry) => entry['type'] == diaryViewing)) {
        next = diaryNext(work!, entries, Diary.today());
      } else if (work != null ||
          // it may turn out to be of a work there is, far on
          diarySame(diary.works, diary.entries, _title.text).isEmpty) {
        next = LocaleKeys.diary_first_part.tr();
      }
    }
    final last = LocaleKeys.diary_last_part.tr();
    Widget chip(String label, String part) => ActionChip(
          label: Text(label),
          visualDensity: VisualDensity.compact,
          onPressed: () => _part.value = TextEditingValue(
            text: part,
            selection: TextSelection.collapsed(offset: part.length),
          ),
        );
    return [
      const SizedBox(height: 12),
      TextField(
        controller: _part,
        decoration: diaryField(context, label: LocaleKeys.diary_part.tr()),
      ),
      const SizedBox(height: 4),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          if (next.isNotEmpty && typed != next) chip(next, next),
          // the number is kept, and nothing is offered after it
          if (!typed.contains(last))
            chip(last, typed.isEmpty ? last : '$typed（$last）'),
        ],
      ),
    ];
  }

  String get _detailsLine => [
        if (_work == null && _found == null) ...[
          _year.text,
          _creators.text,
          _reading.text,
          _original.text,
        ],
        _place.text,
        _withWhom.text,
        if (!_episodes) _part.text,
      ].map((text) => text.trim()).where((text) => text.isNotEmpty).join(' · ');

  /// The work picked, the feeling next
  void _pick(DiaryRow work) {
    if (widget.want) {
      if (_saving) return;
      _work = work;
      _want();
      return;
    }
    _picking(() => _work = work, work['title']);
  }

  /// A work found on Wikidata picked: the one in the diary of the same
  /// item, else a new work made of it when saved
  void _pickFound(WikidataWork found) {
    final work = _byWikidata(found);
    if (work != null) return _pick(work);
    if (widget.want) {
      if (_saving) return;
      _found = found;
      _want();
      return;
    }
    _picking(() => _found = found, found.work['title']);
  }

  /// The title field gets the title of what is picked; what was found for
  /// the title typed is kept for when it's let go of, unless still coming
  void _picking(void Function() pick, Object? title) {
    _typedBefore = _title.text;
    if (_lookUp == _LookUp.waiting) {
      _stopLookUp();
      _lookUp = _LookUp.idle;
    }
    setState(pick);
    _title.value = TextEditingValue(
      text: '$title',
      selection: TextSelection.collapsed(offset: '$title'.length),
    );
    _toFeeling();
  }

  /// On to the feeling, which shows once the title is left
  void _toFeeling() => _feeling.requestFocus();

  /// Back to the title typed, and what was found for it
  void _unpick() {
    // the sheet is closing with it
    if (_saving) return;
    setState(() {
      _work = null;
      _found = null;
    });
    _title.value = TextEditingValue(
      text: _typedBefore,
      selection: TextSelection.collapsed(offset: _typedBefore.length),
    );
    _titleFocus.requestFocus();
    _lookUpLater();
  }

  /// The work in the diary of the item [found] is, if any
  DiaryRow? _byWikidata(WikidataWork found) {
    for (final work in Diary.current.value.works) {
      final ids = work['external_ids'];
      if (ids is Map && ids['wikidata'] == found.id) return work;
    }
    return null;
  }

  void _stopLookUp() {
    _wait?.cancel();
    DiaryLookup.search.cancel();
    _looked = null;
  }

  /// Whether text an input method is composing is in Japanese, which isn't
  /// sent till it is made. Latin words being composed are, as keyboards
  /// compose each word till a space.
  static bool _composingJapanese(TextEditingValue value) {
    if (!value.composing.isValid) return false;
    return value.composing
        .textInside(value.text)
        .runes
        .any((c) => c >= 0x3000 && c <= 0x9FFF || c >= 0xFF00 && c <= 0xFFEF);
  }

  /// Looks the title up on Wikidata when typing pauses. What was found
  /// for another title goes at once, so it can't be picked by mistake.
  void _lookUpLater() {
    if (_work != null || _found != null) return;
    final value = _title.value;
    final key = WikidataSearch.keyOf(value.text);
    final composing = _composingJapanese(value);
    // a selection moved, or the same title again
    if (key == _looked && !composing) return;
    _stopLookUp();
    final on = DiaryLookup.enabled.value == true;
    setState(() {
      _results = const [];
      _lookUp = diaryFold(key).runes.length < 2 || !on || composing
          ? _LookUp.idle
          : _LookUp.waiting;
    });
    if (_lookUp == _LookUp.idle) return;
    _looked = key;
    final text = value.text;
    _wait = Timer(const Duration(milliseconds: 500), () async {
      DiaryLookup.noticed();
      final results = await DiaryLookup.search.search(text);
      // picked meanwhile, or another title looked up by then
      if (!mounted || _looked != key || _work != null || _found != null) {
        return;
      }
      setState(() {
        _results = results ?? const [];
        _lookUp = results == null ? _LookUp.failed : _LookUp.done;
      });
    });
  }

  Future<void> _aboutWikidata() async {
    final off = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(LocaleKeys.diary_wikidata_about_title.tr()),
        content: Text(LocaleKeys.diary_wikidata_about.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(LocaleKeys.diary_wikidata_turn_off.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(LocaleKeys.ok.tr()),
          ),
        ],
      ),
    );
    if (off == true) await _turnOff();
  }

  Future<void> _turnOff() async {
    try {
      await DiaryLookup.setEnabled(false);
    } catch (_) {
      // off for now, though it may be on again when the app starts
      showDiarySnackBar(LocaleKeys.diary_wikidata_not_saved.tr());
    }
  }

  /// Whether lookups are to be explained under the title: before the
  /// first title is sent
  static bool _explain() =>
      DiaryLookup.enabled.value == true && !DiaryLookup.isNoticed;

  /// The line under the title the first time: what is sent, and a way out
  Widget _buildNotice() {
    final style = DiaryText(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Expanded(
            child:
                Text(LocaleKeys.diary_wikidata_notice.tr(), style: style.meta),
          ),
          TextButton(
            onPressed: _turnOff,
            child: Text(LocaleKeys.diary_wikidata_turn_off.tr()),
          ),
        ],
      ),
    );
  }

  /// One fixed line of how looking up on Wikidata goes, with ⓘ: looking,
  /// found, nothing more or out of reach. What is found goes under it.
  Widget _buildStatus(int fresh) {
    final style = DiaryText(context);
    final String text;
    switch (_lookUp) {
      case _LookUp.waiting:
        text = LocaleKeys.diary_wikidata_looking.tr();
        break;
      case _LookUp.failed:
        text = LocaleKeys.diary_wikidata_failed.tr();
        break;
      default:
        text = _results.isEmpty
            // readings aren't searched: きみのなは isn't 君の名は
            ? (_title.text.split(' ').every((w) => diaryKatakana(w) != null)
                    ? LocaleKeys.diary_wikidata_none_kana
                    : LocaleKeys.diary_wikidata_none)
                .tr()
            : fresh == 0
                ? LocaleKeys.diary_wikidata_no_more.tr()
                : LocaleKeys.diary_from_wikidata.tr();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // the text stays where it is, whatever comes beside it
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 12),
                child: Text(text, style: style.meta),
              ),
            ),
            if (_lookUp == _LookUp.failed)
              TextButton(
                onPressed: _lookUpAgain,
                child: Text(LocaleKeys.try_again.tr()),
              ),
            IconButton(
              tooltip: LocaleKeys.diary_wikidata_about_title.tr(),
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              icon: const Icon(Icons.info_outline_rounded),
              onPressed: _aboutWikidata,
            ),
          ],
        ),
        // the same height looking or not
        SizedBox(
          height: 2,
          child: _lookUp == _LookUp.waiting
              ? const LinearProgressIndicator(minHeight: 2)
              : null,
        ),
      ],
    );
  }

  /// アニメ · 2023 · 是枝裕和ほか2人, and the original title, which tells
  /// works of one title apart; movies aren't said to be
  String _foundLine(DiaryRow found) {
    final creators = found['creators'];
    final names = creators is String ? creators.split('、') : const <String>[];
    final kind = diaryKind(found);
    return [
      if (kind != diaryMovie) diaryKindText(kind),
      if (found['year'] != null) '${found['year']}',
      if (names.length > 1)
        LocaleKeys.diary_and_others
            .tr(args: [names.first, '${names.length - 1}'])
      else if (names.isNotEmpty)
        names.first,
      if (found['original_title'] is String) found['original_title'] as String,
    ].join(' · ');
  }

  /// A row of the list: a work of the diary or one found on Wikidata
  Widget _row(DiaryRow of, String line, VoidCallback onTap) {
    final style = DiaryText(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            DiaryCoverImage(work: of, width: 40),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(of['title'] as String, style: style.title),
                  if (line.isNotEmpty) Text(line, style: style.meta),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _workRow(DiaryRow work) =>
      _row(work, _workLine(work), () => _pick(work));

  /// What saving does with no work picked, the kind of that new work under
  /// it. Tapped, on to the feeling.
  Widget _buildNewWork() {
    final style = DiaryText(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: widget.want
              ? (_saving ? null : _want)
              : _choosing
                  ? _toFeeling
                  : null,
          child: Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Row(
              children: [
                Icon(Icons.add_rounded, size: 18, color: style.colors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    (widget.want
                            ? LocaleKeys.diary_want_named
                            : LocaleKeys.diary_new_title_named)
                        .tr(args: [_title.text.trim()]),
                    style: style.accent,
                  ),
                ),
              ],
            ),
          ),
        ),
        // what kind the new work is, under what makes it
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: DiaryKindChips(
            chosen: _kind,
            onChosen: (kind) => setState(() => _kind = kind!),
          ),
        ),
      ],
    );
  }

  /// The title field, and the one list of works for the title typed:
  /// works of the diary, what saving makes otherwise, then what Wikidata
  /// finds, which comes last as it comes late. A work picked is the title,
  /// with its line under it and a way back to the title typed.
  Widget _buildTitleField() {
    final diary = Diary.current.value;
    final byId = {for (final work in diary.works) work['id']: work};
    final picked = _picked;
    // a title of only dots or spaces is nothing typed
    final typed = !picked && diaryFold(_title.text).isNotEmpty;
    final choosing = _choosing;
    final suggestions = picked
        ? const <DiaryRow>[]
        : [
            for (final id in diarySuggest(
                diary.works, diary.entries, _title.text, typed ? 3 : 5))
              byId[id]!,
          ];
    final fresh = choosing && _lookUp == _LookUp.done
        ? diaryFresh(diary.works,
                [for (final w in suggestions) w['id'] as String], _results)
            .take(5)
            .toList()
        : const <DiaryFresh>[];
    final style = DiaryText(context);
    final work = _work;
    final found = _found;
    Widget? helper;
    if (work != null) {
      final line = _pickedLine(work, Diary.summaryOf(work['id'] as String));
      if (line.isNotEmpty) helper = Text(line, style: style.meta);
    } else if (found != null) {
      final line = _foundLine(found.work);
      helper = Text.rich(TextSpan(children: [
        if (line.isNotEmpty) TextSpan(text: '$line\n', style: style.meta),
        TextSpan(text: LocaleKeys.diary_wikidata_new.tr(), style: style.accent),
      ]));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _title,
          focusNode: _titleFocus,
          autofocus: true,
          readOnly: picked,
          // a work picked is let go of by a tap
          onTap: picked ? _unpick : null,
          textInputAction: TextInputAction.next,
          // a work of this very title is picked, then the feeling;
          // saving stays the button's, so a half typed title isn't saved
          onSubmitted: (_) {
            if (widget.want) return _titleFocus.unfocus();
            final same = _sameTitled(_title.text);
            if (same.length == 1) {
              _pick(same.single);
            } else {
              _toFeeling();
            }
          },
          style: picked ? style.title : null,
          decoration:
              diaryField(context, label: LocaleKeys.diary_title.tr()).copyWith(
            helper: helper,
            prefixIcon: picked
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child:
                        DiaryCoverImage(work: work ?? found!.work, width: 40),
                  )
                : null,
            suffixIcon: picked
                ? IconButton(
                    tooltip: LocaleKeys.diary_change.tr(),
                    icon: const Icon(Icons.close_rounded),
                    onPressed: _unpick,
                  )
                : null,
          ),
        ),
        if (_explaining && !picked && DiaryLookup.enabled.value == true)
          _buildNotice(),
        // before typing: one tap for a work to see or seen lately
        if (!widget.want && !picked && !typed && suggestions.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                for (final work in suggestions)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: Text(work['title'] as String),
                      onPressed: () => _pick(work),
                    ),
                  ),
              ],
            ),
          ),
        if (choosing) ...[
          for (final work in suggestions) _workRow(work),
          if (_sameTitled(_title.text).isEmpty) _buildNewWork(),
          if (_lookUp != _LookUp.idle) _buildStatus(fresh.length),
          for (final row in fresh)
            if (row.work != null)
              _workRow(byId[row.work]!)
            else
              _row(
                _results[row.found].work,
                _foundLine(_results[row.found].work),
                () => _pickFound(_results[row.found]),
              ),
        ] else if (typed && _sameTitled(_title.text).isEmpty)
          // left for the feeling: what saving makes
          _buildNewWork(),
      ],
    );
  }

  String _workLine(DiaryRow work) {
    final summary = Diary.summaryOf(work['id'] as String);
    return [
      diaryWorkLine(work, kind: _kindsTold),
      if (_wanted(work))
        LocaleKeys.diary_want.tr()
      else if (summary.unseen)
        LocaleKeys.diary_unseen.tr()
      // episodes aren't seeing it again
      else if (diaryEpisodic(work))
        LocaleKeys.diary_count.tr(args: ['${summary.times}'])
      else
        LocaleKeys.diary_seen_times.tr(args: ['${summary.times}']),
    ].where((text) => text.isNotEmpty).join(' · ');
  }
}

/// The work of the sheet once told: [work], which is [newWork] when it is
/// made now; [filled], it with what a work found adds, and [before] without
class _Resolved {
  const _Resolved(this.work, {this.newWork, this.filled, this.before});

  final DiaryRow work;
  final DiaryRow? newWork;
  final DiaryRow? filled;
  final DiaryRow? before;
}

enum _LookUp { idle, waiting, done, failed }
