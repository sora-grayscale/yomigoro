import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/card_sync_cubit.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/ja/card_sync_state.dart';
import 'package:openreads/ui/friends_screen/friend_actions.dart';
import 'package:openreads/ui/friends_screen/share_settings_screen.dart';

/// Sending and importing reading cards and the automatic exchange, used
/// now and then, so in a sheet from the app bar of 友達
Future<void> showReadingCardsSheet(BuildContext context, {Rect? origin}) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: BlocBuilder<CardSyncCubit, CardSyncState>(
            builder: (_, sync) => BlocBuilder<FriendsCubit, FriendsState>(
              builder: (_, friends) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                    child: Text(
                      LocaleKeys.reading_cards.tr(),
                      style: Theme.of(sheetContext).textTheme.titleLarge,
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.send_rounded),
                    title: Text(LocaleKeys.send_my_card.tr()),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      // the page stays, the sheet is gone
                      shareMyCard(context, origin: origin);
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.download_rounded),
                    title: Text(LocaleKeys.import_card.tr()),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      importFriendCard(context);
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.tune_rounded),
                    title: Text(LocaleKeys.share_settings.tr()),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      openShareSettings(context);
                    },
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  AutoExchangeSection(
                    sync: sync,
                    hasKeys: friends.friendKeys.isNotEmpty,
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );

/// The switch for the exchange over relays (#34), with what it does
class AutoExchangeSection extends StatelessWidget {
  const AutoExchangeSection(
      {super.key, required this.sync, required this.hasKeys});

  final CardSyncState sync;
  final bool hasKeys;

  Future<void> _toggle(BuildContext context, bool enabled) async {
    final cubit = context.read<CardSyncCubit>();
    if (!enabled) {
      cubit.setEnabled(false);
      return;
    }
    // chosen for a file sent once, perhaps
    final works = context.read<FriendsCubit>().state.scope.works;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: SingleChildScrollView(
          child: Text([
            LocaleKeys.auto_exchange_consent.tr(),
            if (works) LocaleKeys.auto_exchange_works.tr(),
          ].join('\n\n')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(LocaleKeys.cancel.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(LocaleKeys.auto_exchange_turn_on.tr()),
          ),
        ],
      ),
    );
    if (confirmed == true) cubit.setEnabled(true);
  }

  String? get _status {
    if (!sync.enabled) return null;
    if (sync.running) return LocaleKeys.auto_exchange_running.tr();
    if (!hasKeys) {
      // the badge on the button shows this too
      return [
        LocaleKeys.auto_exchange_no_friends.tr(),
        if (sync.lastError != null) LocaleKeys.auto_exchange_failed.tr(),
      ].join('\n');
    }
    final last = sync.lastRun;
    if (last == null) return null;
    return [
      LocaleKeys.auto_exchange_last.tr(args: [
        '${shortDate(last)} ${DateFormat.Hm().format(last.toLocal())}',
      ]),
      if (sync.lastError != null) LocaleKeys.auto_exchange_failed.tr(),
    ].join('\n');
  }

  void _showError(BuildContext context) => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          content: SelectableText(sync.lastError ?? ''),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(LocaleKeys.ok.tr()),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final status = _status;
    return Material(
      type: MaterialType.transparency,
      child: Column(
        children: [
          SwitchListTile(
            value: sync.enabled,
            onChanged: (value) => _toggle(context, value),
            title: Text(LocaleKeys.auto_exchange.tr()),
            subtitle: Text(LocaleKeys.auto_exchange_subtitle.tr()),
          ),
          if (status != null)
            ListTile(
              dense: true,
              leading: sync.running
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(sync.lastError != null
                      ? Icons.cloud_off_outlined
                      : Icons.cloud_done_outlined),
              title: Text(status),
              onTap: sync.lastError != null && !sync.running
                  ? () => _showError(context)
                  : null,
            ),
        ],
      ),
    );
  }
}
