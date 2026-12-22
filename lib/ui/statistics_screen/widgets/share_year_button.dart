import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';

class ShareYearButton extends StatelessWidget {
  const ShareYearButton({
    super.key,
    required this.onPressed,
  });

  final Function() onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: LocaleKeys.share_year_in_books.tr(),
      icon: const Icon(Icons.share_outlined, size: 20),
    );
  }
}
