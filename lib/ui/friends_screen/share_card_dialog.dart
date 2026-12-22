import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_share.dart';
import 'package:openreads/model/book.dart';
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
      onChanged: (value) => setState(() => _scope = change(value)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.books.where(_scope.includes).length;
    final scope = _scope;
    final style = DiaryText(context);
    int works({required bool seen, required bool wanted}) =>
        diaryShare(widget.diary, Diary.today(), seen: seen, wanted: wanted)
            .length;
    final hidden = widget.diary.works.where(diaryHidden).length;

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
                  '${works(seen: true, wanted: false)}',
                ]),
                scope.seenWorks,
                (value) => scope.copyWith(seenWorks: value),
              ),
              _switch(
                LocaleKeys.share_wanted_works.tr(args: [
                  '${works(seen: false, wanted: true)}',
                ]),
                scope.wantedWorks,
                (value) => scope.copyWith(wantedWorks: value),
              ),
              const SizedBox(height: 8),
              Text(
                LocaleKeys.share_works_note.tr(),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (hidden > 0) ...[
                const SizedBox(height: 4),
                Text(LocaleKeys.share_works_hidden.tr(args: ['$hidden']),
                    style: style.caption),
              ],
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
