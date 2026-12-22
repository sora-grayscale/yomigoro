import 'dart:math';

import 'package:flutter/material.dart';
import 'package:openreads/core/themes/app_motion.dart';
import 'package:openreads/ui/diary_screen/work_screen.dart';

/// Opens the page of a work. The cover pressed is carried to it when it is
/// in a [DiaryCoverHero] tagged [from]. A work is on a page many times, so
/// each place has its own tag, not the work.
Future<void> openDiaryWork(BuildContext context, Object? id,
    {String? from}) async {
  if (id is! String) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => WorkScreen(workId: id, from: from)),
  );
}

/// A cover that is carried to the next page and back
class DiaryCoverHero extends StatelessWidget {
  const DiaryCoverHero({super.key, required this.tag, required this.child});

  final String tag;
  final Widget child;

  static Widget _flight(BuildContext context, Animation<double> animation,
      HeroFlightDirection direction, BuildContext from, BuildContext to) {
    final push = direction == HeroFlightDirection.push;
    final small = ((push ? from : to).widget as Hero).child;
    final large = ((push ? to : from).widget as Hero).child;
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value;
        // lifted on the way, as a book taken from a shelf
        final lift = sin(pi * t);
        return DecoratedBox(
          decoration: BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28 * lift),
                blurRadius: 24 * lift,
                offset: Offset(0, 10 * lift),
              ),
            ],
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              large,
              // a cover made of the title is set otherwise when small
              Opacity(
                opacity: 1 - const Interval(0, 0.4).transform(t),
                child: small,
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => HeroMode(
        enabled: !context.reduceMotion,
        child: Hero(
          tag: tag,
          transitionOnUserGestures: true,
          flightShuttleBuilder: _flight,
          // straight there and back
          createRectTween: (begin, end) => RectTween(begin: begin, end: end),
          child: child,
        ),
      );
}

/// Puts the cover of an entry just logged down in its place, once
class DiaryLanding extends StatefulWidget {
  const DiaryLanding({super.key, required this.entryId, required this.child});

  final Object? entryId;
  final Widget child;

  static Object? _logged;
  static DateTime _at = DateTime(0);
  static bool _underSheet = false;

  /// To be told before the entry is saved, as it is shown at once then
  /// [underSheet] when it was written in one, that goes down first.
  static void expect(Object? entryId, {bool underSheet = false}) {
    _logged = entryId;
    _underSheet = underSheet;
    _at = DateTime.now();
  }

  @override
  State<DiaryLanding> createState() => _DiaryLandingState();
}

class _DiaryLandingState extends State<DiaryLanding>
    with SingleTickerProviderStateMixin {
  late final _landing = AnimationController(vsync: this, value: 1);
  double _wait = 0;

  void _land() {
    _wait = DiaryLanding._underSheet ? 0.3 : 0;
    _landing.duration =
        Duration(milliseconds: DiaryLanding._underSheet ? 620 : 430);
    _landing.forward(from: 0);
  }

  bool get _new =>
      widget.entryId != null &&
      widget.entryId == DiaryLanding._logged &&
      DateTime.now().difference(DiaryLanding._at) < const Duration(seconds: 2);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) _landing.value = 1;
  }

  @override
  void initState() {
    super.initState();
    if (_new) _land();
  }

  @override
  void didUpdateWidget(DiaryLanding old) {
    super.didUpdateWidget(old);
    if (old.entryId == widget.entryId) return;
    // the rows move down by one when another comes
    if (_new && !context.reduceMotion) {
      _land();
    } else {
      _landing.value = 1;
    }
  }

  @override
  void dispose() {
    _landing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _landing.drive(CurveTween(
            curve: Interval(_wait, _wait + 0.3, curve: Curves.easeOut))),
        child: ScaleTransition(
          scale: _landing.drive(Tween(begin: 1.35, end: 1.0).chain(CurveTween(
              curve: Interval(_wait, 1, curve: Curves.easeOutCubic)))),
          child: widget.child,
        ),
      );
}
