import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:openreads/core/themes/app_motion.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';

/// What a book or a work is about: three lines and the rest when asked for,
/// or only a button while it may tell too much
class Synopsis extends StatefulWidget {
  const Synopsis({
    super.key,
    required this.title,
    required this.text,
    this.folded = false,
    this.source,
    this.onSource,
  });

  final String title;
  final String text;

  /// Whether nothing of it is shown at first
  final bool folded;

  /// The name of the site it is from, null when not known
  final String? source;
  final VoidCallback? onSource;

  static const lines = 3;

  @override
  State<Synopsis> createState() => _SynopsisState();
}

class _SynopsisState extends State<Synopsis> {
  late bool _folded = widget.folded;
  bool _open = false;

  @override
  void didUpdateWidget(Synopsis old) {
    super.didUpdateWidget(old);
    if (old.folded != widget.folded) _folded = widget.folded;
    if (old.text != widget.text) _open = false;
  }

  bool _isLong(BuildContext context, TextStyle style, double width) {
    final painter = TextPainter(
      text: TextSpan(text: widget.text, style: style),
      maxLines: Synopsis.lines,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout(maxWidth: width);
    final long = painter.didExceedMaxLines;
    painter.dispose();
    return long;
  }

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    final flat = TextButton.styleFrom(padding: EdgeInsets.zero);
    if (_folded) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          style: flat,
          onPressed: () => setState(() => _folded = false),
          icon: const Icon(Icons.expand_more_rounded),
          label: Text(LocaleKeys.synopsis_show.tr(args: [widget.title])),
        ),
      );
    }
    final body = DefaultTextStyle.of(context).style.merge(style.feeling);
    return LayoutBuilder(builder: (context, box) {
      final long = _isLong(context, body, box.maxWidth);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.title, style: style.title),
          const SizedBox(height: 4),
          AnimatedSize(
            duration: context.motion(AppMotion.medium),
            curve: AppMotion.standard,
            alignment: Alignment.topCenter,
            child: Text(
              widget.text,
              maxLines: _open ? null : Synopsis.lines,
              overflow: _open ? null : TextOverflow.ellipsis,
              style: body,
            ),
          ),
          Wrap(
            spacing: 16,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (long)
                TextButton(
                  style: flat,
                  onPressed: () => setState(() => _open = !_open),
                  child: Text((_open
                          ? LocaleKeys.synopsis_less
                          : LocaleKeys.synopsis_more)
                      .tr()),
                ),
              if (widget.source != null)
                TextButton(
                  style: flat,
                  onPressed: widget.onSource,
                  child: Text(
                    LocaleKeys.synopsis_source.tr(args: [widget.source!]),
                    style: style.meta,
                  ),
                ),
            ],
          ),
        ],
      );
    });
  }
}
