import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/ui/friends_screen/share_settings_screen.dart';

/// What was chosen to send: the very card that was told of
class CardToShare {
  const CardToShare(this.card, {required this.seal});

  final ReadingCard card;

  /// For the friends with a key only
  final bool seal;
}

/// My name and what goes, before my card is sent
class ShareCardDialog extends StatefulWidget {
  const ShareCardDialog({super.key, required this.cubit, required this.books});

  final FriendsCubit cubit;
  final List<Book> books;

  @override
  State<ShareCardDialog> createState() => _ShareCardDialogState();
}

class _ShareCardDialogState extends State<ShareCardDialog> {
  late final _name = TextEditingController(text: widget.cubit.state.myName);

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

  Future<void> _change() async {
    // the name typed is there too
    if (_name.text.trim().isNotEmpty) widget.cubit.setMyName(_name.text);
    await openShareSettings(context, cubit: widget.cubit, books: widget.books);
    if (mounted) setState(() => _name.text = widget.cubit.state.myName);
  }

  void _send(ReadingCard card) {
    widget.cubit.setMyName(_name.text);
    Navigator.pop(context, CardToShare(card, seal: _seal && _keys > 0));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Diary.current, ReadingLog.entries]),
        builder: (context, _) => _build(
          context,
          buildCard(
            widget.books,
            diary: Diary.current.value,
            log: ReadingLog.entries.value,
            scope: widget.cubit.state.scope,
            id: widget.cubit.state.myId,
            name: _name.text.trim(),
            now: DateTime.now(),
          ),
          Diary.current.value,
        ),
      );

  Widget _build(BuildContext context, ReadingCard card, DiaryFile diary) {
    final theme = Theme.of(context);
    final scope = widget.cubit.state.scope;
    final cut = worksCut(card, diary, scope);

    Widget row(String what, String how) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 16,
            children: [
              Text(what, style: theme.textTheme.bodyLarge),
              Text(how,
                  style: theme.textTheme.bodyLarge
                      ?.copyWith(fontWeight: FontWeight.w600)),
            ],
          ),
        );

    return AlertDialog(
      title: Text(LocaleKeys.my_card_title.tr()),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _name,
              maxLength: 50,
              decoration: InputDecoration(
                labelText: LocaleKeys.my_display_name.tr(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            row(
                LocaleKeys.friend_books.tr(),
                LocaleKeys.share_books_count
                    .tr(args: ['${card.books.length}'])),
            if (diary.works.isNotEmpty || scope.works)
              row(
                  LocaleKeys.share_works.tr(),
                  scope.works
                      ? LocaleKeys.share_works_count
                          .tr(args: ['${card.works.length}'])
                      : LocaleKeys.share_none.tr()),
            if (scope.streak)
              row(
                  LocaleKeys.share_streak.tr(),
                  card.streak == null
                      ? LocaleKeys.share_streak_none.tr()
                      : LocaleKeys.friend_streak
                          .tr(args: ['${card.streak!.days}'])),
            if (cut) ...[
              const SizedBox(height: 4),
              Text(
                  LocaleKeys.share_works_cut.tr(args: ['${card.works.length}']),
                  style: theme.textTheme.bodySmall),
            ],
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: _change,
                child: Text(LocaleKeys.share_change.tr()),
              ),
            ),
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
            Text(LocaleKeys.share_no_recall.tr(),
                style: theme.textTheme.bodySmall),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(LocaleKeys.cancel.tr()),
        ),
        FilledButton(
          onPressed: _name.text.trim().isEmpty ? null : () => _send(card),
          child: Text(LocaleKeys.send.tr()),
        ),
      ],
    );
  }
}
