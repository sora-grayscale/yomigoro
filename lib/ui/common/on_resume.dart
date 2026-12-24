import 'package:flutter/material.dart';

/// Builds again when the app comes back, as the day can be another by then
class OnResume extends StatefulWidget {
  const OnResume({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  State<OnResume> createState() => _OnResumeState();
}

class _OnResumeState extends State<OnResume> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() {});
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
