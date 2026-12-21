import 'dart:async';
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_lookup.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_text.dart';
import 'package:openreads/main.dart';
import 'package:openreads/resources/wikidata_search.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';

/// Opens the sheet to log a viewing or a note. With [entry] it's edited;
/// with [work] a new entry of that work is added (seen again, a note);
/// with neither the title is typed, of a work there is or a new one.
Future<void> showEntrySheet(
  BuildContext context, {
  DiaryRow? entry,
  DiaryRow? work,
  String type = diaryViewing,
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
    ),
  );
}

/// Shows [message] in the app's snack bar, with [undo] if given
void showDiarySnackBar(String message, {Future<void> Function()? undo}) {
  snackbarKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      persist: false,
      duration: const Duration(seconds: 6),
      content: Text(message),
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
  const EntrySheet({super.key, this.entry, this.work, required this.type});

  final DiaryRow? entry;
  final DiaryRow? work;
  final String type;

  @override
  State<EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<EntrySheet> {
  late final _title = TextEditingController();
  late final _text = TextEditingController(text: _old('text'));
  final _feeling = FocusNode();
  late final _year = TextEditingController();
  late final _creators = TextEditingController();
  late final _reading = TextEditingController();
  late final _original = TextEditingController();
  late final _place = TextEditingController(text: _old('place'));
  late final _withWhom = TextEditingController(text: _old('with_whom'));
  late final _part = TextEditingController(text: _old('part'));
  late String _date = widget.entry == null ? Diary.today() : _old('date');
  late int? _rating = widget.entry?['rating'] as int?;
  late DiaryRow? _work = widget.work;
  // the kind of a new work typed: that of the work made last, else a movie
  late String _kind = _lastKind();
  late final String _openKind = _kind;
  // a work found on Wikidata and picked, made when saved
  WikidataWork? _found;
  // works found on Wikidata for the title typed
  List<WikidataWork> _results = const [];
  _LookUp _lookUp = _LookUp.idle;
  // the line saying what is sent, shown till the sheet closes
  bool _explaining = false;
  // the title (folded) looked up or being looked up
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

  // a field focused or a selection moved is no change
  bool get _changed {
    if (_date != _openDate || _rating != _openRating) return true;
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
    _openDate = _date;
    _openRating = _rating;
    _openTexts = [for (final controller in _controllers) controller.text];
    for (final controller in _controllers) {
      controller.addListener(_rebuild);
    }
    if (widget.work == null) {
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
      {required bool typed}) {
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
                Text(LocaleKeys.diary_same_title.tr(args: [title.trim()])),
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
              onPressed: () {
                _kind = kind;
                Navigator.pop(context, _asNew);
              },
              child: Text(LocaleKeys.diary_new_title.tr()),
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

  Future<void> _save() async {
    if (_isNote && _text.text.trim().isEmpty && _rating == null) {
      setState(() => _error = LocaleKeys.diary_note_needs_text.tr());
      return;
    }
    var work = _work;
    final found = _found;
    final year = work == null && found == null ? diaryYear(_year.text) : null;
    if (year == invalidDiaryYear) {
      setState(() => _error = LocaleKeys.diary_invalid_year.tr());
      return;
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
        final choice = await _askSameWork(title, same, typed: found == null);
        if (!mounted) return;
        if (choice == null) {
          setState(() => _saving = false);
          return;
        }
        if (choice is DiaryRow) work = choice;
      }
    }
    final now = Diary.now();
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
      // the work made with it goes too, unless logged again since
      if (newWork != null && Diary.entriesOf(workId).isEmpty) {
        await Diary.deleteWork(workId);
      }
      if (filled != null) await Diary.save(work: before);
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
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (work != null)
                      _buildWork(work, summary!)
                    else if (found != null)
                      _buildFound(found)
                    else
                      _buildTitleField(),
                    const SizedBox(height: 12),
                    _buildDate(),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _text,
                      focusNode: _feeling,
                      minLines: 3,
                      maxLines: 8,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: LocaleKeys.diary_feeling.tr(),
                        alignLabelWithHint: true,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() => _error = null),
                    ),
                    const SizedBox(height: 8),
                    _buildRating(),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(LocaleKeys.diary_details.tr()),
                      // what's filled in shows while it's closed
                      subtitle: _detailsLine.isEmpty
                          ? null
                          : Text(_detailsLine,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                      children: [
                        if (work == null && found == null) ...[
                          _field(_year, LocaleKeys.diary_year.tr(),
                              keyboard: TextInputType.number),
                          _field(_creators, LocaleKeys.diary_creators.tr()),
                          _field(_reading, LocaleKeys.diary_title_reading.tr()),
                          _field(
                              _original, LocaleKeys.diary_original_title.tr()),
                        ],
                        _field(_place, LocaleKeys.diary_place.tr()),
                        _field(_withWhom, LocaleKeys.diary_with_whom.tr()),
                        _field(_part, LocaleKeys.diary_part.tr()),
                      ],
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
                child: FilledButton(
                  onPressed: canSave ? _save : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: Text(LocaleKeys.save.tr()),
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
          child: RatingBar.builder(
            initialRating: (_rating ?? 0) / 10,
            allowHalfRating: true,
            minRating: 0.5,
            itemSize: 32,
            unratedColor: Theme.of(context).colorScheme.outlineVariant,
            itemBuilder: (_, __) => Icon(
              Icons.star_rounded,
              color: Theme.of(context).colorScheme.primary,
            ),
            onRatingUpdate: (value) => setState(() {
              _rating = (value * 10).round();
              _error = null;
            }),
          ),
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
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _buildWork(DiaryRow work, DiarySummary summary) {
    final style = DiaryText(context);
    final line = [
      diaryWorkLine(work, kind: _kindsTold),
      // episodes aren't seeing it again
      if (widget.entry == null && !_isNote && !diaryEpisodic(work))
        LocaleKeys.diary_viewing_count.tr(args: ['${summary.times + 1}']),
    ].where((text) => text.isNotEmpty).join(' · ');
    return Row(
      children: [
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
        // a work picked from the suggestions can be changed
        if (widget.work == null)
          IconButton(
            tooltip: LocaleKeys.clear_field.tr(),
            icon: const Icon(Icons.close_rounded),
            onPressed: _unpick,
          ),
      ],
    );
  }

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
            selected: _date == today,
            onSelected: (_) => choose(today),
          ),
          ChoiceChip(
            label: Text(LocaleKeys.diary_yesterday.tr()),
            selected: _date == yesterday,
            onSelected: (_) => choose(yesterday),
          ),
        ],
        ChoiceChip(
          avatar: other ? null : const Icon(Icons.event_rounded, size: 18),
          label: Text(
              other ? _dateWithDay(_date) : LocaleKeys.diary_other_day.tr()),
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

  String get _detailsLine => [
        if (_work == null && _found == null) ...[
          _year.text,
          _creators.text,
          _reading.text,
          _original.text,
        ],
        _place.text,
        _withWhom.text,
        _part.text,
      ].map((text) => text.trim()).where((text) => text.isNotEmpty).join(' · ');

  /// The work picked, the feeling next
  void _pick(DiaryRow work) {
    _stopLookUp();
    setState(() => _work = work);
    _feeling.requestFocus();
  }

  /// A work found on Wikidata picked: the one in the diary of the same
  /// item, else a new work made of it when saved
  void _pickFound(WikidataWork found) {
    final work = _byWikidata(found);
    if (work != null) return _pick(work);
    _stopLookUp();
    setState(() => _found = found);
    _feeling.requestFocus();
  }

  /// Back to the title typed, and what was found for it
  void _unpick() {
    setState(() {
      _work = null;
      _found = null;
    });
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
    final key = diaryFold(value.text);
    final composing = _composingJapanese(value);
    // a selection moved, or the same title again
    if (key == _looked && !composing) return;
    _stopLookUp();
    final on = DiaryLookup.enabled.value == true;
    setState(() {
      _results = const [];
      _lookUp = key.runes.length < 2 || !on || composing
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

  /// A work found on Wikidata, to be made when saved
  Widget _buildFound(WikidataWork picked) {
    final found = picked.work;
    final style = DiaryText(context);
    final line = [
      diaryWorkLine(found, kind: diaryKind(found) != diaryMovie),
      if (found['original_title'] is String) found['original_title'] as String,
    ].where((text) => text.isNotEmpty).join(' · ');
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(found['title'] as String,
                  style: Theme.of(context).textTheme.titleLarge),
              if (line.isNotEmpty) Text(line, style: style.meta),
              Text(LocaleKeys.diary_wikidata_new.tr(), style: style.accent),
            ],
          ),
        ),
        TextButton(
          onPressed: _unpick,
          child: Text(LocaleKeys.diary_change.tr()),
        ),
      ],
    );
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

  /// What Wikidata gave for the title typed, but works among [shown] or
  /// with a name of one of them; while looking, a line that holds the place
  Widget _buildResults(List<DiaryRow> shown) {
    if (_lookUp == _LookUp.idle) return const SizedBox.shrink();
    final style = DiaryText(context);
    final names = {
      for (final work in shown)
        for (final key in ['title', 'title_reading', 'original_title'])
          if (work[key] is String) diaryFold(work[key]),
    };
    final ids = {
      for (final work in shown) (work['external_ids'] as Map?)?['wikidata'],
    };
    final results = [
      for (final found in _results)
        if (!ids.contains(found.id) &&
            !_namesOf(found).any((name) => names.contains(diaryFold(name))))
          found,
    ];
    final String heading;
    switch (_lookUp) {
      case _LookUp.waiting:
        heading = LocaleKeys.diary_wikidata_looking.tr();
        break;
      case _LookUp.failed:
        heading = LocaleKeys.diary_wikidata_failed.tr();
        break;
      default:
        heading = _results.isEmpty
            ? LocaleKeys.diary_wikidata_none.tr()
            : LocaleKeys.diary_from_wikidata.tr();
    }
    // all found are in the diary, and shown above
    if (_lookUp == _LookUp.done && _results.isNotEmpty && results.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(heading, style: style.meta)),
            IconButton(
              tooltip: LocaleKeys.diary_wikidata_about_title.tr(),
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              icon: const Icon(Icons.info_outline_rounded),
              onPressed: _aboutWikidata,
            ),
          ],
        ),
        if (_lookUp == _LookUp.waiting)
          const LinearProgressIndicator(minHeight: 2),
        for (final found in results)
          InkWell(
            onTap: () => _pickFound(found),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.travel_explore_rounded,
                      size: 18, color: style.colors.onSurfaceVariant),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(found.work['title'] as String, style: style.title),
                        if (_foundLine(found.work).isNotEmpty)
                          Text(_foundLine(found.work), style: style.meta),
                      ],
                    ),
                  ),
                ],
              ),
            ),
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

  Widget _buildTitleField() {
    final diary = Diary.current.value;
    final byId = {for (final work in diary.works) work['id']: work};
    // a title of only dots or spaces is nothing typed
    final typed = diaryFold(_title.text).isNotEmpty;
    final suggestions = [
      for (final id in diarySuggest(diary.works, diary.entries, _title.text, 5))
        byId[id]!,
    ];
    final style = DiaryText(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _title,
          autofocus: true,
          textInputAction: TextInputAction.next,
          // a work of this very title is picked, then the feeling;
          // saving stays the button's, so a half typed title isn't saved
          onSubmitted: (_) {
            final same = _sameTitled(_title.text);
            if (same.length == 1) {
              _pick(same.single);
            } else {
              _feeling.requestFocus();
            }
          },
          decoration: InputDecoration(
            labelText: LocaleKeys.diary_title.tr(),
            border: const OutlineInputBorder(),
          ),
        ),
        if (_explaining && DiaryLookup.enabled.value == true) _buildNotice(),
        // before typing: one tap for a work to see or seen lately
        if (!typed && suggestions.isNotEmpty)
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
        if (typed) ...[
          for (final work in suggestions)
            InkWell(
              onTap: () => _pick(work),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Icon(Icons.north_west_rounded,
                        size: 18, color: style.colors.onSurfaceVariant),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(work['title'] as String, style: style.title),
                          if (_workLine(work).isNotEmpty)
                            Text(_workLine(work), style: style.meta),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          _buildResults(suggestions),
          // what saving does when none of them is picked
          if (_sameTitled(_title.text).isEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Icon(Icons.add_rounded,
                      size: 18, color: style.colors.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      LocaleKeys.diary_new_title_named
                          .tr(args: [_title.text.trim()]),
                      style: style.accent,
                    ),
                  ),
                ],
              ),
            ),
            // what kind the new work is, under what makes it
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: DiaryKindChips(
                chosen: _kind,
                onChosen: (kind) => setState(() => _kind = kind!),
              ),
            ),
          ],
        ],
      ],
    );
  }

  String _workLine(DiaryRow work) {
    final summary = Diary.summaryOf(work['id'] as String);
    return [
      diaryWorkLine(work, kind: _kindsTold),
      if (summary.unseen)
        LocaleKeys.diary_unseen.tr()
      // episodes aren't seeing it again
      else if (diaryEpisodic(work))
        LocaleKeys.diary_count.tr(args: ['${summary.times}'])
      else
        LocaleKeys.diary_seen_times.tr(args: ['${summary.times}']),
    ].where((text) => text.isNotEmpty).join(' · ');
  }
}

enum _LookUp { idle, waiting, done, failed }
