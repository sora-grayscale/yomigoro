import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/ja/scan_inbox.dart';

class AddBookSheet extends StatelessWidget {
  const AddBookSheet({
    super.key,
    required this.addManually,
    required this.searchInOpenLibrary,
    required this.scanBarcode,
    this.checkLibrary,
    this.bulkScan,
    this.openInbox,
  });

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
                onTap: searchInOpenLibrary,
              ),
            ),
            const SizedBox(height: 8),
            if (mobile)
              action(Icons.qr_code_scanner_rounded, LocaleKeys.add_scan.tr(),
                  scanBarcode),
            action(Icons.edit_note_rounded, LocaleKeys.add_manually.tr(),
                addManually),
            if (mobile && bulkScan != null)
              action(Icons.library_add_rounded, LocaleKeys.bulk_scan.tr(),
                  bulkScan!),
            if (openInbox != null)
              ValueListenableBuilder<List<InboxEntry>>(
                valueListenable: ScanInbox.entries,
                builder: (context, entries, _) => entries.isEmpty
                    ? const SizedBox.shrink()
                    : action(
                        Icons.inbox_rounded,
                        LocaleKeys.scan_inbox_count
                            .tr(args: ['${entries.length}']),
                        openInbox!),
              ),
            if (mobile && checkLibrary != null)
              action(Icons.playlist_add_check_rounded,
                  LocaleKeys.check_library.tr(), checkLibrary!),
          ],
        ),
      ),
    );
  }
}
