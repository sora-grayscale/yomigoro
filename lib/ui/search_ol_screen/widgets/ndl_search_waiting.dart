import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/resources/ndl_search_service.dart';

/// Under the spinner of an NDL Search search: nothing for the first
/// seconds, then why it can take a minute, or a countdown when NDL Search
/// limited the requests
class NDLSearchWaiting extends StatefulWidget {
  const NDLSearchWaiting({
    super.key,
    required this.status,
    required this.onCancel,
  });

  final NDLSearchStatus status;
  final VoidCallback onCancel;

  @override
  State<NDLSearchWaiting> createState() => _NDLSearchWaitingState();
}

class _NDLSearchWaitingState extends State<NDLSearchWaiting> {
  static const _quietSeconds = 3;

  // seconds since the search started and since the status changed,
  // counted by the timer
  Timer? _timer;
  var _seconds = 0;
  var _statusSeconds = 0;

  @override
  void initState() {
    super.initState();
    _statusChanged();
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() {
        _seconds++;
        _statusSeconds++;
      }),
    );
  }

  @override
  void didUpdateWidget(NDLSearchWaiting oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status) _statusChanged();
  }

  void _statusChanged() => _statusSeconds = 0;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final retryIn = widget.status.retryIn;

    final String? text;
    if (retryIn != null) {
      final seconds = retryIn.inSeconds - _statusSeconds;
      text = LocaleKeys.ndl_busy_retrying.tr(args: [
        '${seconds.clamp(1, 999)}',
        '${widget.status.attempt}',
      ]);
    } else if (_seconds < _quietSeconds) {
      text = null;
    } else if (widget.status.byAuthor) {
      text = LocaleKeys.ndl_searching_authors.tr();
    } else {
      text = LocaleKeys.ndl_searching.tr();
    }
    if (text == null) return const SizedBox(height: 24);

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: widget.onCancel,
            child: Text(LocaleKeys.cancel.tr()),
          ),
        ],
      ),
    );
  }
}
