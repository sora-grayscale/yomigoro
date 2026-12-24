import 'package:flutter/material.dart';
import 'package:openreads/ui/common/surfaces.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';

/// A part of the statistics: its heading and what is under it, on a card
class StatSection extends StatelessWidget {
  const StatSection({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return GroupCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(title, style: DiaryText(context).title),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
