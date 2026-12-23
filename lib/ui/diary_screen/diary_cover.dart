import 'dart:math';
import 'dart:ui';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:openreads/core/themes/app_motion.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary_covers.dart';
import 'package:openreads/logic/diary/diary_rules.dart';
import 'package:openreads/logic/diary/diary_text.dart';
import 'package:openreads/resources/cover_finder.dart';
import 'package:openreads/ui/diary_screen/diary_motion.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:openreads/ui/diary_screen/entry_sheet.dart';
import 'package:openreads/ui/home_screen/widgets/kept_page.dart';
import 'package:url_launcher/url_launcher.dart';

/// The corners of every cover, small or large
const diaryCoverRadius = 4.0;

/// The cover of a work, 2 by 3, [width] wide: the poster when one is known,
/// else a cover made of its title. The made one is there at once, so
/// nothing moves or is empty while the poster is looked for.
class DiaryCoverImage extends StatefulWidget {
  const DiaryCoverImage(
      {super.key,
      required this.work,
      required this.width,
      this.whenNone,
      this.remembered = true});

  final DiaryRow work;
  final double width;

  /// Over the made cover once no other was found
  final Widget? whenNone;

  /// Whether it is a size worth showing elsewhere while another is read
  final bool remembered;

  /// The width in pixels each picture was last shown at. It is there at
  /// once at that width, so it doesn't give way to the made cover while it
  /// is read at another, as when a cover is carried to a larger place.
  static final _shown = <String, int>{};

  @override
  State<DiaryCoverImage> createState() => _DiaryCoverImageState();
}

class _DiaryCoverImageState extends State<DiaryCoverImage> {
  DiaryCover? _cover;
  int _finding = 0;
  bool _none = false;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    _cover = DiaryCovers.known(widget.work);
    DiaryCovers.enabled.addListener(_find);
    DiaryCovers.round.addListener(_find);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown = KeptPages.shownOf(context);
    if (shown == _shown) return;
    _shown = shown;
    // also when come back to: one not found is looked for again
    if (shown) {
      _cover = DiaryCovers.known(widget.work);
      _find();
    }
  }

  @override
  void didUpdateWidget(DiaryCoverImage old) {
    super.didUpdateWidget(old);
    // one of the user's own is of the work, others of its item
    if (old.work['id'] != widget.work['id'] ||
        '${old.work['external_ids']}' != '${widget.work['external_ids']}') {
      _cover = DiaryCovers.known(widget.work);
      _find();
    }
  }

  @override
  void dispose() {
    DiaryCovers.enabled.removeListener(_find);
    DiaryCovers.round.removeListener(_find);
    super.dispose();
  }

  Future<void> _find() async {
    // nothing is asked for on a page that isn't looked at
    if (!_shown) return;
    // only the latest asked for counts: a row may be of another work by now
    final finding = ++_finding;
    // one of the user's own taken away goes at once, not when another is found
    final known = DiaryCovers.known(widget.work);
    if (_cover?.source == coverOwn && known?.source != coverOwn) {
      setState(() => _cover = known);
    }
    final cover = await DiaryCovers.of(widget.work);
    if (!mounted || finding != _finding) return;
    if (cover?.file.path != _cover?.file.path ||
        cover?.found != _cover?.found ||
        _none != (cover == null)) {
      setState(() {
        _cover = cover;
        _none = cover == null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cover = _cover;
    final made = TitleCover(
      title: '${widget.work['title'] ?? ''}',
      foot: '${widget.work['year'] ?? ''}',
    );
    final still = MediaQuery.disableAnimationsOf(context);
    final pixels =
        (widget.width * MediaQuery.devicePixelRatioOf(context)).round();
    final name = cover == null ? '' : '${cover.file.path} ${cover.found}';
    final before = DiaryCoverImage._shown[name];
    // the title is beside every cover, so it isn't read twice
    return ExcludeSemantics(
      child: SizedBox(
        width: widget.width,
        height: widget.width * 1.5,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(diaryCoverRadius),
          child: Stack(
            fit: StackFit.expand,
            children: [
              made,
              if (cover != null)
                Image(
                  image: ResizeImage.resizeIfNeeded(
                      pixels, null, _CoverFile(cover)),
                  key: ValueKey(name),
                  fit: BoxFit.cover,
                  // the cache of the phone may have been emptied
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  frameBuilder: (_, child, frame, atOnce) {
                    final there = atOnce || frame != null;
                    if (there && widget.remembered) {
                      DiaryCoverImage._shown[name] = pixels;
                    }
                    if (before != null && before != pixels) {
                      // only until this one is read, not kept under it
                      return there
                          ? child
                          : Image(
                              image: ResizeImage.resizeIfNeeded(
                                  before, null, _CoverFile(cover)),
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const SizedBox.shrink(),
                            );
                    }
                    return atOnce || still
                        ? child
                        : AnimatedOpacity(
                            opacity: frame == null ? 0 : 1,
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOut,
                            child: child,
                          );
                  },
                ),
              if (cover == null && _none && widget.whenNone != null)
                widget.whenNone!,
              // a pale poster has an edge on a pale page
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(diaryCoverRadius),
                  border: Border.all(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.12),
                    width: 0.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The file of a cover as it is now: another picture under the same name
/// isn't taken for the one shown before
class _CoverFile extends FileImage {
  _CoverFile(DiaryCover cover)
      : found = cover.found,
        super(cover.file);

  final DateTime found;

  @override
  bool operator ==(Object other) =>
      other is _CoverFile && super == other && other.found == found;

  @override
  int get hashCode => Object.hash(super.hashCode, found);
}

/// The colours of covers made: indigo, moss, crimson, purple, ink, bark,
/// teal and mustard, all dark enough for the cream of the title
const _tones = [
  Color(0xFF22405F),
  Color(0xFF2F4A3C),
  Color(0xFF6B2A33),
  Color(0xFF4A3556),
  Color(0xFF34363B),
  Color(0xFF704A2D),
  Color(0xFF2F5A5E),
  Color(0xFF6F5518),
];
const _cream = Color(0xFFF7F1E3);

int _hash(String text) {
  // String.hashCode may change between runs of the app
  var hash = 7;
  for (final unit in text.codeUnits) {
    hash = (hash * 31 + unit) & 0xFFFFFF;
  }
  return hash;
}

/// The colour the cover made for a title has
Color diaryCoverTone(Object? title) => _tones[_hash(diaryFold(title)) % 8];

/// A cover made of a [title], for works and books that have none, with a
/// line at the [foot]: the year of a work, the author of a book
class TitleCover extends StatelessWidget {
  const TitleCover(
      {super.key, required this.title, this.foot = '', this.top = 0});

  final String title;
  final String foot;

  /// Room kept above the title, for marks over the cover
  final double top;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _TitlePage(title: title, foot: foot, top: top),
        child: const SizedBox.expand(),
      );
}

/// A title page: the title written down the page, as on the spine of a
/// Japanese book, or across it in Latin letters, over a large disc placed
/// by the title, with a line at the foot
class _TitlePage extends CustomPainter {
  _TitlePage({required this.title, required this.foot, this.top = 0});

  final String title;
  final String foot;
  final double top;

  static const _fonts = ['Hiragino Mincho ProN', 'Noto Serif CJK JP', 'serif'];

  TextPainter _text(String text, double size, {double? width, int? lines}) =>
      TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: _cream,
            fontSize: size,
            height: width == null ? 1 : 1.25,
            fontWeight: FontWeight.w600,
            fontFamily: _fonts.first,
            fontFamilyFallback: _fonts.sublist(1),
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: lines,
        ellipsis: lines == null ? null : '…',
      )..layout(maxWidth: width ?? double.infinity);

  static final _japanese = RegExp(r'[\u3040-\u30FF\u3400-\u9FFF]');
  // written along the line when it goes down
  static final _turned = RegExp(r'[ー〜～~…‥—–\-=:：()（）「」『』【】〈〉《》\[\]A-Za-z/／]');
  static final _corner = RegExp('[、。]');

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final hash = _hash(diaryFold(title));
    canvas.drawRect(Offset.zero & size, Paint()..color = _tones[hash % 8]);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawCircle(
      Offset(
          w * (0.1 + (hash >> 4) % 9 / 10), h * (0.45 + (hash >> 9) % 6 / 10)),
      w * (0.42 + (hash >> 13) % 4 / 10),
      Paint()..color = _cream.withValues(alpha: 0.10),
    );
    final small = w < 64;
    final margin = w * (small ? 0.14 : 0.12);
    if (foot.isNotEmpty && !small) {
      final text =
          _text(foot, max(8, w * 0.075), width: w - margin * 2, lines: 1);
      text.paint(canvas, Offset(margin, h - margin - text.height));
    }
    final room = Size(w - margin * 2,
        h - top - margin * (small ? 2 : 2.6) - (small ? 0 : max(8, w * 0.075)));
    if (_japanese.hasMatch(title)) {
      _down(canvas, Offset(margin, margin + top), room, w);
    } else {
      _across(canvas, Offset(margin, margin + top), room, w);
    }
    canvas.restore();
  }

  void _across(Canvas canvas, Offset at, Size room, double w) {
    for (var size = w * 0.19;; size *= 0.9) {
      final least = size <= max(4, w * 0.09);
      final lines = max(1, room.height ~/ (size * 1.25));
      final text = _text(title, size, width: room.width, lines: lines);
      // no word cut in two while it can be smaller
      final widest = title
          .split(RegExp(r'\s+'))
          .map((word) => _text(word, size).width)
          .fold(0.0, max);
      if (least || !text.didExceedMaxLines && widest <= room.width) {
        text.paint(canvas, at);
        return;
      }
    }
  }

  void _down(Canvas canvas, Offset at, Size room, double w) {
    // a space is where a column ends; a small gap when there are many
    var cells = title.trim().characters.toList();
    var size = w * 0.2;
    final least = max(7.5, w * 0.1);
    int rows() => max(1, room.height ~/ (size * 1.12));
    int columns() => max(1, (room.width + size * 0.3) ~/ (size * 1.3));
    while (cells.length > rows() * columns() && size > least) {
      size = max(least, size * 0.93);
    }
    final fits = rows() * columns();
    if (cells.length > fits) {
      cells = [...cells.take(fits - 1), '…'];
    }
    final perColumn = rows();
    for (var i = 0; i < cells.length; i++) {
      final cell = cells[i];
      if (cell.trim().isEmpty) continue;
      final center = at +
          Offset(room.width - size * 0.5 - (i ~/ perColumn) * size * 1.3,
              size * 0.56 + (i % perColumn) * size * 1.12);
      final text = _text(cell, size);
      canvas.save();
      canvas.translate(center.dx, center.dy);
      if (_turned.hasMatch(cell)) {
        canvas.rotate(pi / 2);
      } else if (_corner.hasMatch(cell)) {
        canvas.translate(size * 0.6, -size * 0.6);
      }
      text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_TitlePage old) =>
      old.title != title || old.foot != foot || old.top != top;
}

/// The cover, large and out of focus, behind the top of a work's screen
class DiaryCoverWash extends StatelessWidget {
  const DiaryCoverWash({super.key, required this.work});

  final DiaryRow work;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).scaffoldBackgroundColor;
    return ExcludeSemantics(
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            LayoutBuilder(
              builder: (_, box) => ImageFiltered(
                imageFilter: ImageFilter.blur(
                    sigmaX: 40, sigmaY: 40, tileMode: TileMode.clamp),
                child: OverflowBox(
                  maxHeight: double.infinity,
                  child: DiaryCoverImage(
                      work: work,
                      width: box.maxWidth + 0.01,
                      remembered: false),
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    surface.withValues(alpha: 0.62),
                    surface.withValues(alpha: 0.80),
                    surface,
                  ],
                  stops: const [0, 0.55, 1],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The names of the sites covers are from
String diaryCoverSourceName(String source) {
  switch (source) {
    case coverOwn:
      return LocaleKeys.diary_cover_own.tr();
    case coverTmdb:
      return 'TMDB';
    case coverCommons:
      return 'Wikimedia Commons';
    default:
      return 'TVmaze (CC BY-SA)';
  }
}

/// The cover as large as the screen, with where it is from under it, and
/// [onChange] to have another. The one tagged [from] is carried there.
Future<void> showDiaryCover(BuildContext context, DiaryRow work,
    {VoidCallback? onChange, required String from}) async {
  // by now it is on the screen under it, or isn't found yet
  final cover = DiaryCovers.known(work);
  final still = context.reduceMotion;
  // a page and not a dialog, as covers are carried only between pages
  await Navigator.of(context).push<void>(PageRouteBuilder(
    opaque: false,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.88),
    transitionDuration: still ? Duration.zero : AppMotion.medium,
    reverseTransitionDuration: still ? Duration.zero : AppMotion.short,
    transitionsBuilder: (_, animation, __, child) =>
        FadeTransition(opacity: animation, child: child),
    pageBuilder: (context, _, __) {
      final screen = MediaQuery.sizeOf(context);
      final width = min(screen.width - 48, (screen.height - 200) / 1.5);
      return Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.pop(context),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      image: true,
                      label: '${work['title']}',
                      child: InteractiveViewer(
                        child: DiaryCoverHero(
                          tag: from,
                          child: DiaryCoverImage(work: work, width: width),
                        ),
                      ),
                    ),
                    if (cover != null && cover.source != coverOwn)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                              foregroundColor: Colors.white),
                          icon: const Icon(Icons.open_in_new_rounded, size: 18),
                          label: Text(LocaleKeys.diary_cover_from
                              .tr(args: [diaryCoverSourceName(cover.source)])),
                          onPressed: () => launchUrl(Uri.parse(cover.page),
                              mode: LaunchMode.externalApplication),
                        ),
                      ),
                    if (onChange != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                              foregroundColor: Colors.white),
                          icon:
                              const Icon(Icons.add_a_photo_outlined, size: 18),
                          label: Text(LocaleKeys.diary_cover_change.tr()),
                          onPressed: () {
                            Navigator.pop(context);
                            onChange();
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  ));
}

/// Asks once whether to show posters, telling what is sent and to whom;
/// gone when answered
class DiaryCoverQuestion extends StatelessWidget {
  const DiaryCoverQuestion({super.key});

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    return ListenableBuilder(
      listenable: Listenable.merge([DiaryCovers.loaded, DiaryCovers.enabled]),
      builder: (context, _) {
        if (!DiaryCovers.loaded.value || DiaryCovers.enabled.value != null) {
          return const SizedBox.shrink();
        }
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          decoration: BoxDecoration(
            color: style.colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(LocaleKeys.diary_covers_ask.tr(), style: style.title),
              Padding(
                padding: const EdgeInsets.only(top: 4, right: 8),
                child:
                    Text(LocaleKeys.diary_covers_note.tr(), style: style.meta),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  children: [
                    TextButton(
                      onPressed: () => setDiaryCovers(false),
                      child: Text(LocaleKeys.diary_covers_no.tr()),
                    ),
                    TextButton(
                      onPressed: () => setDiaryCovers(true),
                      child: Text(LocaleKeys.diary_covers_yes.tr()),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Turns posters on or off, telling when that can't be kept
Future<void> setDiaryCovers(bool on) async {
  try {
    await DiaryCovers.setEnabled(on);
  } catch (_) {
    showDiarySnackBar(LocaleKeys.diary_covers_not_saved.tr());
  }
}

/// As [setDiaryCovers], for the works of friends
Future<void> setFriendPosters(bool on) async {
  try {
    await DiaryCovers.setFriends(on);
  } catch (_) {
    showDiarySnackBar(LocaleKeys.diary_covers_not_saved.tr());
  }
}
