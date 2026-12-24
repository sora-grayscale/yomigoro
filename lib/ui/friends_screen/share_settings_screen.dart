import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/card_sync_cubit.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_share.dart';
import 'package:openreads/logic/diary/diary_text.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/ui/diary_screen/diary_cover.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_items.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';
import 'package:openreads/ui/friends_screen/reading_cards_sheet.dart';

/// Whether [card] has fewer works than were chosen, as it has a limit
bool worksCut(ReadingCard card, DiaryFile diary, ShareScope scope) =>
    scope.works &&
    card.works.length <
        diaryShare(diary, Diary.today(),
                seen: scope.seenWorks, wanted: scope.wantedWorks)
            .length;

Future<void> openShareSettings(
  BuildContext context, {
  FriendsCubit? cubit,
  List<Book>? books,
}) async {
  final friends = cubit ?? context.read<FriendsCubit>();
  final sync = context.read<CardSyncCubit>();
  final navigator = Navigator.of(context);
  final shelf = books ?? await bookCubit.allBooks.first;
  if (!navigator.mounted) return;
  final enabled = sync.state.enabled;
  final automatic = enabled && friends.state.friendKeys.isNotEmpty;
  // nothing goes while it is being chosen
  sync.hold();
  try {
    await navigator.push(MaterialPageRoute<void>(
      builder: (_) => ShareSettingsScreen(
        cubit: friends,
        books: shelf,
        automatic: automatic,
        enabled: enabled,
      ),
    ));
  } finally {
    sync.release();
  }
}

/// What friends are told of, kept as it is chosen (友達に共有するもの)
class ShareSettingsScreen extends StatefulWidget {
  const ShareSettingsScreen({
    super.key,
    required this.cubit,
    required this.books,
    this.automatic = false,
    this.enabled = false,
  });

  final FriendsCubit cubit;
  final List<Book> books;

  /// Whether cards go to friends on their own
  final bool automatic;

  /// Whether they would once there is a friend to get them
  final bool enabled;

  @override
  State<ShareSettingsScreen> createState() => _ShareSettingsScreenState();
}

class _ShareSettingsScreenState extends State<ShareSettingsScreen> {
  late final _name = TextEditingController(text: widget.cubit.state.myName);
  late final FocusNode _nameFocus = FocusNode()
    ..addListener(() {
      if (!_nameFocus.hasFocus) _keepName();
    });

  /// Once it is typed, not each letter: a card has to be of someone
  void _keepName() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      _name.text = widget.cubit.state.myName;
    } else if (name != widget.cubit.state.myName) {
      widget.cubit.setMyName(name);
    }
  }

  @override
  void dispose() {
    _nameFocus.dispose();
    _name.dispose();
    super.dispose();
  }

  int _books(bool Function(Book book) test) => widget.books
      .where((e) => !e.deleted && !hasTag(e, privateTag) && test(e))
      .length;

  @override
  Widget build(BuildContext context) => PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _keepName();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(LocaleKeys.share_settings.tr())),
        body: BlocBuilder<FriendsCubit, FriendsState>(
          bloc: widget.cubit,
          buildWhen: (a, b) => a.scope != b.scope || a.myName != b.myName,
          builder: (context, state) => ValueListenableBuilder<DiaryFile>(
            valueListenable: Diary.current,
            builder: (context, diary, _) => _list(context, state.scope, diary),
          ),
        ),
      ));

  Widget _list(BuildContext context, ShareScope scope, DiaryFile diary) {
    final style = DiaryText(context);
    Widget note(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Text(text, style: style.meta),
        );
    Widget choice(String title, String count, bool value,
            ShareScope Function(bool) to) =>
        SwitchListTile(
          title: Text(title),
          subtitle: Text(count),
          value: value,
          onChanged: (value) => widget.cubit.setScope(to(value)),
        );
    String books(int count) =>
        LocaleKeys.share_books_count.tr(args: ['$count']);
    String works({bool seen = false, bool wanted = false}) =>
        LocaleKeys.share_works_count.tr(args: [
          '${diaryShare(diary, Diary.today(), seen: seen, wanted: wanted).length}'
        ]);

    final chosen = diaryShareable(diary, Diary.today(),
        seen: scope.seenWorks, wanted: scope.wantedWorks);
    final hidden = chosen.keys.where(diaryHidden).length;
    final card = buildCard(
      widget.books,
      diary: diary,
      log: ReadingLog.entries.value,
      scope: scope,
      id: widget.cubit.state.myId,
      name: widget.cubit.state.myName,
      now: DateTime.now(),
    );

    final streak =
        sharedStreak(ReadingLog.entries.value, diary, DateTime.now());

    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              note((widget.automatic || widget.enabled
                      ? LocaleKeys.share_settings_auto
                      : LocaleKeys.share_settings_manual)
                  .tr()),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: TextField(
                  controller: _name,
                  maxLength: 50,
                  decoration: InputDecoration(
                    labelText: LocaleKeys.my_display_name.tr(),
                  ),
                  focusNode: _nameFocus,
                  textInputAction: TextInputAction.done,
                ),
              ),
              if (widget.automatic)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: ShareNowButton(before: _keepName),
                ),
              DiaryHeading(LocaleKeys.friend_books.tr(), indent: 16),
              ListTile(
                title: Text(LocaleKeys.share_always.tr()),
                subtitle: Text([
                  books(_books((e) =>
                      e.status == BookStatus.read ||
                      e.status == BookStatus.inProgress)),
                  LocaleKeys.share_always_note.tr(),
                ].join(' · ')),
              ),
              choice(
                LocaleKeys.books_for_later.tr(),
                books(_books((e) =>
                    e.status == BookStatus.forLater && !hasTag(e, wantTag))),
                scope.toRead,
                (value) => scope.copyWith(toRead: value),
              ),
              choice(
                LocaleKeys.books_unfinished.tr(),
                books(_books((e) => e.status == BookStatus.unfinished)),
                scope.unfinished,
                (value) => scope.copyWith(unfinished: value),
              ),
              choice(
                LocaleKeys.wanted_books.tr(),
                books(_books((e) =>
                    e.status == BookStatus.forLater && hasTag(e, wantTag))),
                scope.wanted,
                (value) => scope.copyWith(wanted: value),
              ),
              note(LocaleKeys.share_books_note.tr()),
              // an empty diary isn't taken for one not read
              if (Diary.isLoaded || diary.works.isNotEmpty) ...[
                DiaryHeading(LocaleKeys.share_works.tr(), indent: 16),
                choice(
                  LocaleKeys.share_seen.tr(),
                  works(seen: true),
                  scope.seenWorks,
                  (value) => scope.copyWith(seenWorks: value),
                ),
                choice(
                  LocaleKeys.share_wanted.tr(),
                  works(wanted: true),
                  scope.wantedWorks,
                  (value) => scope.copyWith(wantedWorks: value),
                ),
                if (chosen.isNotEmpty)
                  ListTile(
                    title: Text(LocaleKeys.share_choose_works.tr()),
                    subtitle: Text(hidden == 0
                        ? LocaleKeys.share_all_shown.tr()
                        : LocaleKeys.share_some_hidden.tr(args: ['$hidden'])),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => ShareWorksScreen(scope: scope),
                      ),
                    ),
                  ),
                if (worksCut(card, diary, scope))
                  note(LocaleKeys.share_works_cut
                      .tr(args: ['${card.works.length}'])),
                note(LocaleKeys.share_works_note.tr()),
              ],
              DiaryHeading(LocaleKeys.share_days.tr(), indent: 16),
              choice(
                LocaleKeys.share_streak.tr(),
                streak == null
                    ? LocaleKeys.share_streak_none.tr()
                    : LocaleKeys.friend_streak.tr(args: ['${streak.days}']),
                scope.streak,
                (value) => scope.copyWith(streak: value),
              ),
              note(LocaleKeys.share_streak_note.tr()),
            ],
          ),
        ),
      ),
    );
  }
}

/// The works of [scope] one by one, with what friends are told of each: one
/// turned off is kept from them
class ShareWorksScreen extends StatefulWidget {
  const ShareWorksScreen({super.key, required this.scope});

  final ShareScope scope;

  @override
  State<ShareWorksScreen> createState() => _ShareWorksScreenState();
}

class _ShareWorksScreenState extends State<ShareWorksScreen> {
  // more than fit on a screen or two are looked for by title
  static const _many = 12;
  var _title = '';

  Future<void> _show(DiaryRow work, bool shown) async {
    // as it is now, not as it was drawn
    final row = {...Diary.work(work['id'] as String) ?? work}
      ..remove('private');
    if (!shown) row['private'] = true;
    row['updated'] = Diary.now();
    try {
      await Diary.save(work: row);
    } catch (error) {
      showDiarySnackBar(diaryErrorText(error));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(LocaleKeys.share_choose_works.tr())),
        body: SafeArea(
          child: ValueListenableBuilder<DiaryFile>(
            valueListenable: Diary.current,
            builder: (context, diary, _) {
              final all = diaryShareable(diary, Diary.today(),
                  seen: widget.scope.seenWorks,
                  wanted: widget.scope.wantedWorks);
              final typed = diaryFold(_title);
              final rows = [
                for (final each in all.entries)
                  if (typed.isEmpty ||
                      diaryFold(each.value.title).contains(typed))
                    each,
              ];
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 32),
                    itemCount: rows.length + 1,
                    itemBuilder: (context, index) => index == 0
                        ? _top(context, all.length)
                        : _tile(context, rows[index - 1]),
                  ),
                ),
              );
            },
          ),
        ),
      );

  Widget _top(BuildContext context, int count) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(LocaleKeys.share_choose_works_note.tr(),
                style: DiaryText(context).meta),
            if (count > _many) ...[
              const SizedBox(height: 12),
              TextField(
                decoration:
                    diaryField(context, label: LocaleKeys.diary_title.tr())
                        .copyWith(prefixIcon: const Icon(Icons.search_rounded)),
                onChanged: (title) => setState(() => _title = title),
              ),
            ],
          ],
        ),
      );

  Widget _tile(BuildContext context, MapEntry<DiaryRow, SharedWork> each) {
    final work = each.value;
    return SwitchListTile(
      key: ValueKey(each.key['id']),
      secondary: DiaryCoverImage(work: each.key, width: 36),
      title: Text(work.title),
      subtitle: Text([
        if (work.date != null) diaryDateText(context, work.date!),
        if (work.rating != null) diaryRatingText(work.rating!),
        if (work.wanted) LocaleKeys.diary_want.tr(),
        if (work.date == null && !work.wanted) diaryKindText(work.kind),
      ].join(' · ')),
      value: !diaryHidden(each.key),
      onChanged: (shown) => _show(each.key, shown),
    );
  }
}
