import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/ja/new_volumes_checker.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/ui/search_ol_screen/search_ol_screen.dart';

/// Looks for the next volumes of the series that aren't complete; what
/// was found stays until it's in the library or hidden
class NewVolumesCard extends StatelessWidget {
  const NewVolumesCard({super.key, required this.library});

  final List<Book> library;

  NewVolumesChecker get _checker => NewVolumesChecker.instance;

  // once it's in the library, the list leaves it out by itself
  Future<void> _addToWanted(BuildContext context, FoundVolume volume) =>
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => SearchOLScreen(
            status: BookStatus.forLater,
            isbn: volume.isbn!,
            wanted: true,
          ),
        ),
      );

  Future<void> _hide(FoundVolume volume) async {
    await _checker.hide(volume);
    snackbarKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        persist: false,
        content: Text(LocaleKeys.new_volume_hidden.tr()),
        action: SnackBarAction(
          label: LocaleKeys.undo.tr(),
          onPressed: () => _checker.hide(volume, hidden: false),
        ),
      ));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _checker,
      builder: (context, _) => _buildCard(context),
    );
  }

  Widget _buildCard(BuildContext context) {
    final checker = _checker;
    final textTheme = Theme.of(context).textTheme;
    final found = checker.visible(library);
    final due = checker.checking ? 0 : checker.due(library);
    final last = checker.lastChecked;
    final hidden = checker.hiddenCount;

    return Card.filled(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    checker.checking
                        ? LocaleKeys.checking_new_volumes.tr(
                            args: ['${checker.done}', '${checker.total}'],
                          )
                        : LocaleKeys.new_volumes_hint.tr(),
                    style: textTheme.bodySmall,
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: checker.checking
                      ? null
                      : () => checker.check(bookCubit.allBooks.first),
                  child: Text(LocaleKeys.check_new_volumes.tr()),
                ),
              ],
            ),
            if (checker.checking) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: checker.total > 0 ? checker.done / checker.total : null,
              ),
            ],
            if (!checker.checking && checker.stopped) ...[
              const SizedBox(height: 8),
              Text(LocaleKeys.new_volumes_failed.tr()),
            ] else if (!checker.checking && checker.failed > 0) ...[
              const SizedBox(height: 8),
              Text(LocaleKeys.new_volumes_some_failed.plural(checker.failed)),
            ],
            if (found.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                LocaleKeys.new_volumes_found.tr(),
                style: textTheme.titleSmall,
              ),
              for (final volume in found) _buildFound(context, volume),
            ] else if (last != null &&
                !checker.checking &&
                checker.failed == 0 &&
                due == 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(LocaleKeys.no_new_volumes.tr()),
              ),
            if (!checker.checking && (last != null || due > 0)) ...[
              const SizedBox(height: 6),
              Text(
                [
                  if (last != null)
                    LocaleKeys.new_volumes_last_checked
                        .tr(args: [dateFormat.format(last)]),
                  // only once something was checked: before, all are
                  if (last != null && due > 0)
                    LocaleKeys.new_volumes_left.plural(due),
                ].join('　'),
                style: textTheme.bodySmall,
              ),
            ],
            if (!checker.checking && hidden > 0)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: checker.showHidden,
                  child: Text(LocaleKeys.show_hidden_volumes.plural(hidden)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFound(BuildContext context, FoundVolume volume) {
    final textTheme = Theme.of(context).textTheme;
    final title = [volume.title, volume.subtitle]
        .whereType<String>()
        .where((e) => e.isNotEmpty)
        .join(' ');
    final date = volume.publicationDate;
    final upcoming = volume.isUpcoming(DateTime.now());

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(title),
                ),
                // the date and the button go on a line of their own, so a
                // large font doesn't squeeze the title
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    if (date != null && date.isNotEmpty)
                      Text(
                        upcoming
                            ? LocaleKeys.new_volume_upcoming.tr(args: [date])
                            : date,
                        style: textTheme.bodySmall,
                      ),
                    // NDL Search takes one request at a time: the book is
                    // looked up between the check's
                    if (volume.isbn != null)
                      TextButton(
                        onPressed: () => _addToWanted(context, volume),
                        child: Text(LocaleKeys.add_to_wanted.tr()),
                      ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: LocaleKeys.hide_new_volume.tr(),
            icon: const Icon(Icons.close, size: 20),
            onPressed: () => _hide(volume),
          ),
        ],
      ),
    );
  }
}
