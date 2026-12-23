import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/core/constants/enums/book_status.dart';
import 'package:openreads/generated/locale_keys.g.dart';

/// Where a book found can be added with one press: first where it was
/// chosen to go, then the other place books often go to
List<BookStatus> quickAddTargets(BookStatus status, {required bool wanted}) =>
    wanted
        ? const [BookStatus.forLater]
        : [
            status,
            status == BookStatus.forLater
                ? BookStatus.read
                : BookStatus.forLater,
          ];

IconData quickAddIcon(BookStatus status, {required bool wanted}) {
  switch (status) {
    case BookStatus.read:
      return Icons.task_alt_rounded;
    case BookStatus.inProgress:
      return Icons.auto_stories_outlined;
    case BookStatus.unfinished:
      return Icons.not_interested_rounded;
    case BookStatus.forLater:
      return wanted
          ? Icons.favorite_border_rounded
          : Icons.bookmark_add_outlined;
  }
}

String quickAddLabel(BookStatus status, {required bool wanted}) {
  switch (status) {
    case BookStatus.read:
      return LocaleKeys.add_as_read.tr();
    case BookStatus.inProgress:
      return LocaleKeys.add_in_progress.tr();
    case BookStatus.unfinished:
      return LocaleKeys.add_unfinished.tr();
    case BookStatus.forLater:
      return (wanted ? LocaleKeys.add_to_wanted : LocaleKeys.add_to_pile).tr();
  }
}

String quickAddedLabel(BookStatus status, {required bool wanted}) {
  switch (status) {
    case BookStatus.read:
      return LocaleKeys.added_as_read.tr();
    case BookStatus.inProgress:
      return LocaleKeys.added_in_progress.tr();
    case BookStatus.unfinished:
      return LocaleKeys.added_unfinished.tr();
    case BookStatus.forLater:
      return (wanted ? LocaleKeys.added_to_wanted : LocaleKeys.added_to_pile)
          .tr();
  }
}
