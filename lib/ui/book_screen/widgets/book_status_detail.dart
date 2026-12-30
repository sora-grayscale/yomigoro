import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:openreads/ui/common/rating_stars.dart';
import 'package:openreads/core/themes/app_theme.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/rating_type_bloc/rating_type_bloc.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_time.dart';
import 'package:openreads/ui/book_screen/widgets/widgets.dart';

class BookStatusDetail extends StatefulWidget {
  const BookStatusDetail({
    super.key,
    required this.book,
    required this.statusIcon,
    required this.statusText,
    required this.onLikeTap,
    this.showChangeStatus = false,
    this.changeStatusText,
    this.changeStatusAction,
    this.showRatingAndLike = false,
    this.onRatingChanged,
  });

  final Book book;
  final IconData? statusIcon;
  final String statusText;
  final Function() onLikeTap;
  final bool showChangeStatus;
  final String? changeStatusText;
  final Function()? changeStatusAction;
  final bool showRatingAndLike;

  /// The rating tapped on the stars, 1-50 or null for none; the stars only
  /// show it if this is null
  final ValueChanged<int?>? onRatingChanged;

  @override
  State<BookStatusDetail> createState() => _BookStatusDetailState();
}

class _BookStatusDetailState extends State<BookStatusDetail> {
  String _generateReadingTime({
    DateTime? startDate,
    DateTime? finishDate,
    required BuildContext context,
    ReadingTime? readingTime,
  }) {
    if (readingTime != null) return '($readingTime)';

    if (startDate == null || finishDate == null) return '';

    final diff = finishDate.difference(startDate).inDays + 1;

    return '(${LocaleKeys.day.plural(diff).tr()})';
  }

  bool _hasReadingDates() {
    return widget.book.readings.any(
      (reading) => reading.startDate != null || reading.finishDate != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildStatusAndChange(context),
        SizedBox(height: _hasReadingDates() ? 10 : 0),
        _generateHowManyTimesRead(context),
        ..._buildStartAndFinishDates(context),
        SizedBox(height: (widget.showRatingAndLike) ? 20 : 0),
        (widget.showRatingAndLike)
            ? _buildRatingAndLike(context)
            : const SizedBox(),
      ],
    );
  }

  static const _statusText =
      TextStyle(fontSize: 15, fontWeight: FontWeight.bold);

  // beside each other while there is room for the words
  Widget _buildStatusAndChange(BuildContext context) {
    final status = _buildStatusBox(context);
    if (!widget.showChangeStatus) return status;
    final button = _buildChangeStatusButton(context);
    return LayoutBuilder(
      builder: (context, box) {
        // the paddings, the icon and the gap besides the words
        final needed = _widthOf(context, widget.statusText) +
            _widthOf(context, widget.changeStatusText!) +
            20 +
            30 +
            20 +
            32;
        if (needed > box.maxWidth) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [status, const SizedBox(height: 8), button],
          );
        }
        return Row(
          children: [
            Expanded(child: status),
            const SizedBox(width: 20),
            button,
          ],
        );
      },
    );
  }

  double _widthOf(BuildContext context, String text) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(_statusText),
      ),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout();
    final width = painter.width.ceilToDouble();
    painter.dispose();
    return width;
  }

  Widget _buildStatusBox(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            widget.statusIcon,
            size: 20,
            color: colors.onPrimaryContainer,
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              widget.statusText,
              style: _statusText.copyWith(color: colors.onPrimaryContainer),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChangeStatusButton(BuildContext context) => FilledButton.tonal(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        ),
        onPressed: widget.changeStatusAction,
        // of the same style as it is measured with
        child: Text(
          widget.changeStatusText!,
          textAlign: TextAlign.center,
          style: DefaultTextStyle.of(context).style.merge(_statusText).copyWith(
              color: Theme.of(context).colorScheme.onSecondaryContainer),
        ),
      );

  Column _buildRatingAndLike(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 10),
        Row(
          children: [
            Text(
              LocaleKeys.your_rating.tr(),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                height: 0.5,
              ),
            ),
          ],
        ),
        Divider(
          color: Theme.of(context).colorScheme.onSurface.withAlpha(25),
        ),
        const SizedBox(height: 3),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildRating(context),
              ],
            ),
            LikeButton(
              isLiked: widget.book.favourite,
              onTap: widget.onLikeTap,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRating(BuildContext context) {
    return BlocBuilder<RatingTypeBloc, RatingTypeState>(
      builder: (context, state) {
        if (state is RatingTypeBar) {
          return RatingBar(
            initialRating:
                (widget.book.rating != null) ? widget.book.rating! / 10 : 0,
            allowHalfRating: true,

            glow: false,
            itemSize: 34,
            ignoreGestures: widget.onRatingChanged == null,
            // not on a finger resting on the stars before scrolling
            tapOnlyMode: true,
            itemPadding: const EdgeInsets.only(right: 3),
            ratingWidget: ratingStars(context),
            // no stars is no rating, not one of 0 in the average
            onRatingUpdate: (rating) {
              final value = (rating * 10).round();
              widget.onRatingChanged?.call(value > 0 ? value : null);
            },
          );
        } else {
          final number = Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                (widget.book.rating == null)
                    ? '0'
                    : '${(widget.book.rating! / 10)}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 8),
              FaIcon(
                FontAwesomeIcons.solidStar,
                color: Theme.of(context).colorScheme.primary,
                size: 16,
              ),
            ],
          );
          if (widget.onRatingChanged == null) return number;
          return InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _askRating(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: number,
            ),
          );
        }
      },
    );
  }

  Future<void> _askRating(BuildContext context) async {
    final rating = await showDialog<int?>(
      context: context,
      builder: (context) => const QuickRatingDialog(),
    );
    // skipping keeps the rating
    if (rating == null || rating == QuickRatingDialog.skipped) return;
    widget.onRatingChanged?.call(rating > 0 ? rating : null);
  }

  List<Widget> _buildStartAndFinishDates(BuildContext context) {
    final widgets = <Widget>[];

    for (final reading in widget.book.readings) {
      late Widget widget;
      final startDate = reading.startDate;
      final finishDate = reading.finishDate;
      final readingTime = reading.customReadingTime;

      if (startDate != null && finishDate != null) {
        widget = _buildStartAndFinishDate(
          startDate,
          finishDate,
          readingTime,
          context,
        );
      } else if (startDate == null && finishDate != null) {
        widget = _buildOnlyFinishDate(
          finishDate,
          readingTime,
          context,
        );
      } else if (startDate != null && finishDate == null) {
        widget = _buildOnlyStartDate(
          startDate,
          context,
        );
      } else {
        widget = const SizedBox();
      }

      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Row(
            children: [
              Expanded(child: widget),
            ],
          ),
        ),
      );
    }

    return widgets;
  }

  Widget _buildStartAndFinishDate(
    DateTime startDate,
    DateTime finishDate,
    ReadingTime? readingTime,
    BuildContext context,
  ) {
    final readingTimeText = ' ${_generateReadingTime(
      startDate: startDate,
      finishDate: finishDate,
      context: context,
      readingTime: readingTime,
    )}';

    return RichText(
      selectionRegistrar: SelectionContainer.maybeOf(context),
      selectionColor: ThemeGetters.getSelectionColor(context),
      text: TextSpan(
        style: TextStyle(
          fontSize: 13,
          color: Theme.of(context).colorScheme.onSurface.withAlpha(180),
        ),
        children: [
          TextSpan(
            text:
                '${dateFormat.format(startDate)} - ${dateFormat.format(finishDate)}',
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
          ),
          TextSpan(
            text: readingTimeText,
          ),
        ],
      ),
    );
  }

  Widget _buildOnlyFinishDate(
    DateTime finishDate,
    ReadingTime? readingTime,
    BuildContext context,
  ) {
    final readingTimeText = ' ${_generateReadingTime(
      startDate: null,
      finishDate: null,
      context: context,
      readingTime: readingTime,
    )}';

    return RichText(
      selectionRegistrar: SelectionContainer.maybeOf(context),
      selectionColor: ThemeGetters.getSelectionColor(context),
      text: TextSpan(
        style: TextStyle(
          fontSize: 13,
          color: Theme.of(context).colorScheme.onSurface.withAlpha(180),
        ),
        children: [
          TextSpan(
            text: '${LocaleKeys.finished_on_date.tr()} ',
          ),
          TextSpan(
            text: dateFormat.format(finishDate),
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
          ),
          TextSpan(
            text: readingTimeText,
          ),
        ],
      ),
    );
  }

  Widget _buildOnlyStartDate(
    DateTime startDate,
    BuildContext context,
  ) {
    return RichText(
      selectionRegistrar: SelectionContainer.maybeOf(context),
      selectionColor: ThemeGetters.getSelectionColor(context),
      text: TextSpan(
        style: TextStyle(
          fontSize: 13,
          color: Theme.of(context).colorScheme.onSurface.withAlpha(180),
        ),
        children: [
          TextSpan(
            text: '${LocaleKeys.started_on_date.tr()} ',
          ),
          TextSpan(
            text: dateFormat.format(startDate),
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
          ),
        ],
      ),
    );
  }

  Widget _generateHowManyTimesRead(BuildContext context) {
    int timesRead = 0;

    for (final reading in widget.book.readings) {
      if (reading.finishDate != null) {
        timesRead++;
      }
    }

    return timesRead > 1
        ? Padding(
            padding: const EdgeInsets.only(bottom: 5, top: 10),
            child: Column(
              children: [
                Row(
                  children: [
                    Text(
                      LocaleKeys.read_x_times.plural(timesRead).tr(),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withAlpha(220),
                        height: 0.5,
                      ),
                    ),
                  ],
                ),
                Divider(
                  color: Theme.of(context).colorScheme.onSurface.withAlpha(25),
                ),
              ],
            ),
          )
        : const SizedBox();
  }
}
