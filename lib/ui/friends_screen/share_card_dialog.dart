import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_share.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/ui/diary_screen/diary_dates.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';

/// My name and what to share, before my card is sent
class ShareCardDialog extends StatefulWidget {
  const ShareCardDialog({
    super.key,
    required this.cubit,
    required this.books,
    required this.diary,
    this.automatic = false,
  });

  final FriendsCubit cubit;
  final List<Book> books;
  final DiaryFile diary;

  /// Whether cards go to friends on their own too, by what is chosen here
  final bool automatic;

  @override
  State<ShareCardDialog> createState() => _ShareCardDialogState();
}

class _ShareCardDialogState extends State<ShareCardDialog> {
  late final _name = TextEditingController(text: widget.cubit.state.myName);
  late ShareScope _scope = widget.cubit.state.scope;

  // the friends added with their QR code can get a sealed card
  late final int _keys = widget.cubit.state.friendKeys.length;
  late final int _friends = widget.cubit.state.friends.length;

  // friends without a key can't read a sealed card
  late bool _seal = _keys > 0 && _keys == _friends;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  int _count({bool seen = false, bool wanted = false}) =>
      diaryShare(widget.diary, Diary.today(), seen: seen, wanted: wanted)
          .length;
  late final _seen = _count(seen: true);
  late final _wanted = _count(wanted: true);
  late final _hidden = widget.diary.works.where(diaryHidden).length;

  // the card as it would go, and the works there would be without a limit
  late ReadingCard _card = _build();
  late int _chosen = _count(seen: _scope.seenWorks, wanted: _scope.wantedWorks);

  ReadingCard _build() => buildCard(
        widget.books,
        diary: widget.diary,
        scope: _scope,
        id: widget.cubit.state.myId,
        name: widget.cubit.state.myName,
        now: DateTime.now(),
      );

  /// The works on the card, as friends are told of them
  void _showWorks(List<SharedWork> works) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (context) => ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .75),
          child: ListView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: works.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Text(LocaleKeys.share_works_hide_how.tr(),
                      style: DiaryText(context).meta),
                );
              }
              final work = works[index - 1];
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(work.title),
                subtitle: Text([
                  if (work.year != null) '${work.year}',
                  if (work.date != null) diaryDateText(context, work.date!),
                  if (work.rating != null) diaryRatingText(work.rating!),
                  if (work.wanted) LocaleKeys.diary_want.tr(),
                ].join(' · ')),
              );
            },
          ),
        ),
      );

  void _keep() {
    widget.cubit.setMyName(_name.text);
    widget.cubit.setScope(_scope);
  }

  void _send() {
    _keep();
    Navigator.pop(context, _seal && _keys > 0);
  }

  Widget _switch(String label, bool value, ShareScope Function(bool) change) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      value: value,
      onChanged: (value) => setState(() {
        _scope = change(value);
        _card = _build();
        _chosen = _count(seen: _scope.seenWorks, wanted: _scope.wantedWorks);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.books.where(_scope.includes).length;
    final scope = _scope;
    final style = DiaryText(context);
    final card = _card;
    final cut = scope.works && card.works.length < _chosen;

    return AlertDialog(
      // room for the three buttons in a line on a phone
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(LocaleKeys.my_card_title.tr()),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              maxLength: 50,
              decoration: InputDecoration(
                labelText: LocaleKeys.my_display_name.tr(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            Text(
              LocaleKeys.share_also.tr(),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            _switch(
              LocaleKeys.books_for_later.tr(),
              scope.toRead,
              (value) => scope.copyWith(toRead: value),
            ),
            _switch(
              LocaleKeys.books_unfinished.tr(),
              scope.unfinished,
              (value) => scope.copyWith(unfinished: value),
            ),
            _switch(
              LocaleKeys.wanted_books.tr(),
              scope.wanted,
              (value) => scope.copyWith(wanted: value),
            ),
            const SizedBox(height: 8),
            Text(
              LocaleKeys.share_scope_note.tr(),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(LocaleKeys.share_book_count.tr(args: ['$count']),
                style: style.caption),
            if (widget.diary.works.isNotEmpty || scope.works) ...[
              const SizedBox(height: 20),
              Text(
                LocaleKeys.share_works.tr(),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              _switch(
                LocaleKeys.share_seen_works.tr(args: [
                  '$_seen',
                ]),
                scope.seenWorks,
                (value) => scope.copyWith(seenWorks: value),
              ),
              _switch(
                LocaleKeys.share_wanted_works.tr(args: [
                  '$_wanted',
                ]),
                scope.wantedWorks,
                (value) => scope.copyWith(wantedWorks: value),
              ),
              const SizedBox(height: 8),
              Text(
                LocaleKeys.share_works_note.tr(),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (cut) ...[
                const SizedBox(height: 4),
                Text(
                    LocaleKeys.share_works_cut
                        .tr(args: ['${card.works.length}']),
                    style: style.caption),
              ],
              if (_hidden > 0) ...[
                const SizedBox(height: 4),
                Text(LocaleKeys.share_works_hidden.tr(args: ['$_hidden']),
                    style: style.caption),
              ],
              if (card.works.isNotEmpty)
                TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () => _showWorks(card.works),
                  child: Text(LocaleKeys.share_works_look.tr()),
                ),
            ],
            const SizedBox(height: 12),
            if (_keys > 0)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(LocaleKeys.share_sealed.tr()),
                subtitle: Text(
                  _seal
                      ? LocaleKeys.share_sealed_on
                          .tr(args: ['$_keys', '$_friends'])
                      : LocaleKeys.share_sealed_off.tr(),
                ),
                value: _seal,
                onChanged: (value) => setState(() => _seal = value),
              ),
            const SizedBox(height: 8),
            Text(
              [
                if (widget.automatic) LocaleKeys.share_automatic.tr(),
                LocaleKeys.share_no_recall.tr(),
              ].join('\n'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(LocaleKeys.cancel.tr()),
        ),
        // friends get it on their own, there is no file to send
        if (widget.automatic)
          TextButton(
            onPressed: _name.text.trim().isEmpty
                ? null
                : () {
                    _keep();
                    Navigator.pop(context);
                  },
            child: Text(LocaleKeys.share_keep.tr()),
          ),
        FilledButton(
          onPressed: _name.text.trim().isEmpty ? null : _send,
          child: Text(LocaleKeys.send.tr()),
        ),
      ],
    );
  }
}
