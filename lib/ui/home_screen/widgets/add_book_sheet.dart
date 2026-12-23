import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/ja/scan_inbox.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';

class AddBookSheet extends StatefulWidget {
  const AddBookSheet({
    super.key,
    required this.addManually,
    required this.searchInOpenLibrary,
    required this.scanBarcode,
    this.checkLibrary,
    this.bulkScan,
    this.openInbox,
    this.tabs = const [],
    this.tab,
    this.onTab,
  });

  /// Where a book can go, and [tab] where it goes unless another is chosen
  final List<ShelfTab> tabs;
  final ShelfTab? tab;
  final ValueChanged<ShelfTab>? onTab;

  final VoidCallback addManually;
  final VoidCallback searchInOpenLibrary;
  final VoidCallback scanBarcode;

  // scan books to see if they are in the library
  final VoidCallback? checkLibrary;

  // scan many books and add them all at once
  final VoidCallback? bulkScan;

  // the books scanned to be added later
  final VoidCallback? openInbox;

  @override
  State<AddBookSheet> createState() => _AddBookSheetState();
}

class _AddBookSheetState extends State<AddBookSheet> {
  late ShelfTab? _tab = widget.tab;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final mobile = Platform.isAndroid || Platform.isIOS;
    Widget action(IconData icon, String label, VoidCallback onTap) => ListTile(
          leading: Icon(icon, color: colors.onSurfaceVariant),
          title: Text(label),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          onTap: onTap,
        );

    return Material(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                    color: colors.outlineVariant,
                    borderRadius: BorderRadius.circular(8))),
            const SizedBox(height: 16),
            if (widget.tabs.length > 1) ...[
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(LocaleKeys.add_destination.tr(),
                    semanticsLabel:
                        '${LocaleKeys.add_destination.tr()} ${_tab?.title ?? ''}',
                    style: DiaryText(context).meta),
              ),
              const SizedBox(height: 4),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final tab in widget.tabs)
                      ChoiceChip(
                        label: Text(tab.title),
                        labelStyle: diaryChipText(context, tab == _tab),
                        selected: tab == _tab,
                        onSelected: (_) {
                          setState(() => _tab = tab);
                          widget.onTab?.call(tab);
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            Material(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                iconColor: colors.onPrimaryContainer,
                textColor: colors.onPrimaryContainer,
                leading: const Icon(Icons.search_rounded, size: 28),
                title: Text(LocaleKeys.add_search.tr(),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(LocaleKeys.book_query_hint.tr()),
                trailing: const Icon(Icons.arrow_forward_rounded),
                onTap: widget.searchInOpenLibrary,
              ),
            ),
            const SizedBox(height: 8),
            if (mobile)
              action(Icons.qr_code_scanner_rounded, LocaleKeys.add_scan.tr(),
                  widget.scanBarcode),
            action(Icons.edit_note_rounded, LocaleKeys.add_manually.tr(),
                widget.addManually),
            if (mobile && widget.bulkScan != null)
              action(Icons.library_add_rounded, LocaleKeys.bulk_scan.tr(),
                  widget.bulkScan!),
            if (mobile && widget.checkLibrary != null)
              action(Icons.playlist_add_check_rounded,
                  LocaleKeys.check_library.tr(), widget.checkLibrary!),
            if (widget.openInbox != null)
              ValueListenableBuilder<List<InboxEntry>>(
                valueListenable: ScanInbox.entries,
                builder: (context, entries, _) => entries.isEmpty
                    ? const SizedBox.shrink()
                    // apart, as where they go is asked on their page
                    : Column(children: [
                        const Divider(),
                        action(
                            Icons.inbox_rounded,
                            LocaleKeys.scan_inbox_count
                                .tr(args: ['${entries.length}']),
                            widget.openInbox!),
                      ]),
              ),
          ],
        ),
      ),
    );
  }
}
