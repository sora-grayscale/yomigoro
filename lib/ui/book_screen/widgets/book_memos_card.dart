import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/ja/book_memos.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/book_memo.dart';

/// 読書メモ: notes on the book, at a page or not, in the order of the pages
class BookMemosCard extends StatelessWidget {
  const BookMemosCard({super.key, required this.book});

  final Book book;

  Future<void> _edit(BuildContext context, BookMemo? memo) async {
    final id = book.id;
    if (id == null) return;
    // a new one at the page being read
    final page = memo?.page ??
        (memo == null &&
                book.status == BookStatus.inProgress &&
                (book.currentPage ?? 0) > 0
            ? book.currentPage
            : null);
    final result = await showDialog<_MemoResult>(
      context: context,
      // what's written isn't lost to a tap beside the dialog
      barrierDismissible: false,
      builder: (_) => _MemoDialog(
        page: page,
        text: memo?.text ?? '',
        canDelete: memo != null,
      ),
    );
    if (result == null) return;

    if (result.delete) {
      if (memo == null) return;
      await BookMemos.delete(memo);
      snackbarKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          persist: false,
          duration: const Duration(seconds: 6),
          content: Text(LocaleKeys.memo_deleted.tr()),
          action: SnackBarAction(
            label: LocaleKeys.undo.tr(),
            onPressed: () => BookMemos.restore(memo),
          ),
        ));
      return;
    }

    await BookMemos.save(BookMemo(
      id: memo?.id,
      bookId: id,
      page: result.page,
      text: result.text,
      created: memo?.created ?? DateTime.now(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<Map<int, List<BookMemo>>>(
      valueListenable: BookMemos.byBook,
      builder: (context, _, __) {
        final memos = BookMemos.of(book.id);
        // a book in the trash isn't changed, its memos are only shown
        final editable = !book.deleted;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    memos.isEmpty
                        ? LocaleKeys.memos.tr()
                        : '${LocaleKeys.memos.tr()} (${memos.length})',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (editable)
                  TextButton.icon(
                    onPressed: () => _edit(context, null),
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(LocaleKeys.add_memo.tr()),
                  ),
              ],
            ),
            // told only where it's useful, while reading: one line elsewhere
            if (memos.isEmpty && book.status == BookStatus.inProgress)
              Text(
                LocaleKeys.memos_hint.tr(),
                style: TextStyle(
                  fontSize: 13,
                  color: theme.colorScheme.onSurface.withAlpha(170),
                ),
              ),
            for (final memo in memos)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: editable ? () => _edit(context, memo) : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 56,
                        child: memo.page == null
                            ? const SizedBox()
                            : Text(
                                'p.${memo.page}',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              memo.text,
                              style: const TextStyle(fontSize: 14),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              dateFormat.format(memo.created),
                              style: TextStyle(
                                fontSize: 11,
                                color:
                                    theme.colorScheme.onSurface.withAlpha(140),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _MemoResult {
  const _MemoResult({this.page, this.text = '', this.delete = false});

  final int? page;
  final String text;
  final bool delete;
}

class _MemoDialog extends StatefulWidget {
  const _MemoDialog({
    required this.page,
    required this.text,
    required this.canDelete,
  });

  final int? page;
  final String text;
  final bool canDelete;

  @override
  State<_MemoDialog> createState() => _MemoDialogState();
}

class _MemoDialogState extends State<_MemoDialog> {
  late final _page = TextEditingController(text: widget.page?.toString());
  late final _text = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _page.dispose();
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    Navigator.of(context).pop(_MemoResult(
      page: int.tryParse(_page.text.trim()),
      text: text,
    ));
  }

  bool get _changed =>
      _text.text.trim() != widget.text.trim() ||
      _page.text.trim() != (widget.page?.toString() ?? '');

  // the back gesture asks before what's written is thrown away
  Future<void> _confirmLeave() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(LocaleKeys.discard_changes.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(LocaleKeys.keep_editing.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(LocaleKeys.discard.tr()),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: _buildDialog(context),
    );
  }

  Widget _buildDialog(BuildContext context) {
    return AlertDialog(
      title: Text(widget.canDelete
          ? LocaleKeys.edit_memo.tr()
          : LocaleKeys.new_memo.tr()),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _page,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(5),
            ],
            decoration: InputDecoration(
              labelText: LocaleKeys.memo_page.tr(),
              prefixText: 'p.',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            autofocus: true,
            minLines: 3,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: LocaleKeys.memo_text_hint.tr(),
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        if (widget.canDelete)
          TextButton(
            onPressed: () =>
                Navigator.of(context).pop(const _MemoResult(delete: true)),
            child: Text(LocaleKeys.delete.tr()),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(LocaleKeys.cancel.tr()),
        ),
        FilledButton(
          onPressed: _text.text.trim().isEmpty ? null : _save,
          child: Text(LocaleKeys.save.tr()),
        ),
      ],
    );
  }
}
