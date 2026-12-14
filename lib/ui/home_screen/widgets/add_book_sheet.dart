import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/ja/scan_inbox.dart';

class AddBookSheet extends StatefulWidget {
  const AddBookSheet({
    super.key,
    required this.addManually,
    required this.searchInOpenLibrary,
    required this.scanBarcode,
    this.checkLibrary,
    this.bulkScan,
    this.openInbox,
  });

  final Function() addManually;
  final Function() searchInOpenLibrary;
  final Function() scanBarcode;

  // scan books to see if they are in the library
  final Function()? checkLibrary;

  // scan many books and add them all at once
  final Function()? bulkScan;

  // the books scanned to be added later
  final Function()? openInbox;

  @override
  State<AddBookSheet> createState() => _AddBookSheetState();
}

class _AddBookSheetState extends State<AddBookSheet> {
  @override
  Widget build(BuildContext context) {
    return Material(
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (Platform.isAndroid)
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
                child: Container(
                  height: 5,
                  width: 40,
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurfaceVariant
                        .withOpacity(0.4),
                    borderRadius: BorderRadius.circular(50),
                  ),
                ),
              ),
            ListTile(
              title: Text(LocaleKeys.add_manually.tr()),
              leading: FaIcon(
                FontAwesomeIcons.solidKeyboard,
                color: Theme.of(context).colorScheme.primary,
              ),
              onTap: widget.addManually,
            ),
            ListTile(
              title: Text(LocaleKeys.add_search.tr()),
              leading: FaIcon(
                FontAwesomeIcons.magnifyingGlass,
                color: Theme.of(context).colorScheme.primary,
              ),
              onTap: widget.searchInOpenLibrary,
            ),
            Opacity(
              opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
              child: ListTile(
                title: Text(LocaleKeys.add_scan.tr()),
                leading: FaIcon(
                  FontAwesomeIcons.barcode,
                  color: Theme.of(context).colorScheme.primary,
                ),
                onTap: widget.scanBarcode,
              ),
            ),
            if (widget.bulkScan != null &&
                (Platform.isAndroid || Platform.isIOS))
              ListTile(
                title: Text(LocaleKeys.bulk_scan.tr()),
                leading: FaIcon(
                  FontAwesomeIcons.layerGroup,
                  color: Theme.of(context).colorScheme.primary,
                ),
                onTap: widget.bulkScan,
              ),
            if (widget.openInbox != null)
              ValueListenableBuilder<List<InboxEntry>>(
                valueListenable: ScanInbox.entries,
                builder: (context, entries, _) => entries.isEmpty
                    ? const SizedBox()
                    : ListTile(
                        title: Text(LocaleKeys.scan_inbox_count
                            .tr(args: ['${entries.length}'])),
                        leading: FaIcon(
                          FontAwesomeIcons.inbox,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        onTap: widget.openInbox,
                      ),
              ),
            if (widget.checkLibrary != null &&
                (Platform.isAndroid || Platform.isIOS))
              ListTile(
                title: Text(LocaleKeys.check_library.tr()),
                leading: FaIcon(
                  FontAwesomeIcons.listCheck,
                  color: Theme.of(context).colorScheme.primary,
                ),
                onTap: widget.checkLibrary,
              ),
            const SizedBox(height: 10)
          ],
        ),
      ),
    );
  }
}
