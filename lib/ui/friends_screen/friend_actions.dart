import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/cover_fetcher.dart';
import 'package:openreads/core/helpers/friends.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/core/helpers/incoming_cards.dart';
import 'package:openreads/core/helpers/sealed_card.dart';
import 'package:openreads/logic/ja/reading_log.dart';
import 'package:openreads/logic/ja/identity.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/cubit/default_book_status_cubit.dart';
import 'package:openreads/logic/cubit/default_book_tags_cubit.dart';
import 'package:openreads/logic/cubit/friends_cubit.dart';
import 'package:openreads/logic/diary/diary.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/reading_card.dart';
import 'package:openreads/ui/friends_screen/share_card_dialog.dart';
import 'package:saf_util/saf_util.dart';
import 'package:share_plus/share_plus.dart';

/// "12/5" for the date of a card or a reading
String shortDate(DateTime date) =>
    DateFormat.Md(Intl.getCurrentLocale()).format(date.toLocal());

/// "★4.5" for a rating of 45
String ratingText(int rating) {
  final stars = rating / 10;
  return '★${stars == stars.roundToDouble() ? stars.toInt() : stars}';
}

/// Asks what to share, then sends my reading card as a file with any app
Future<void> shareMyCard(BuildContext context, {Rect? origin}) async {
  final cubit = context.read<FriendsCubit>();
  final books = await bookCubit.allBooks.first;
  // the counts of what is shared are of the diary read
  await Future.wait([Diary.loaded, ReadingLog.loaded])
      .timeout(const Duration(seconds: 5), onTimeout: () => const []);
  if (!context.mounted) return;
  bool unread() {
    final scope = cubit.state.scope;
    if ((Diary.isLoaded || !scope.ofDiary) &&
        (ReadingLog.isLoaded || !scope.streak)) {
      return false;
    }
    // a card without them would take them back from friends
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(LocaleKeys.share_works_unread.tr())));
    return true;
  }

  if (unread()) return;

  // whether to seal it for the friends with a key
  final choice = await showDialog<CardToShare>(
    context: context,
    builder: (_) => ShareCardDialog(
      cubit: cubit,
      books: books,
    ),
  );
  if (choice == null || !context.mounted) return;
  // it can have been chosen only now
  if (unread()) return;

  final state = cubit.state;
  final now = DateTime.now();
  final card = choice.card.at(now);

  final name =
      state.myName.replaceAll(RegExp(r'[^\p{L}\p{N}_-]', unicode: true), '_');
  final fileName = 'openreads_${name}_${DateFormat('yyyyMMdd').format(now)}'
      '.${ReadingCard.fileExtension}';

  try {
    final Uint8List bytes;
    if (choice.seal) {
      final identity = await Identity.load();
      warnIfKeyChanged(cubit, identity);
      // the keys take a while on a phone
      bytes = await compute(
        _sealInBackground,
        _SealJob(card, identity.privateKey, state.friendKeys, now),
      );
    } else {
      bytes = card.encode();
    }

    if (Platform.isLinux) {
      // share_plus can't share files on Linux
      final saved = await FilePicker.saveFile(fileName: fileName, bytes: bytes);
      if (saved == null) return;
    } else {
      final path = '${appTempDirectory.path}/$fileName';
      await File(path).writeAsBytes(bytes);
      final result = await SharePlus.instance.share(ShareParams(
        files: [XFile(path, mimeType: 'application/json')],
        // iPad needs an anchor for the share popover
        sharePositionOrigin: origin,
      ));
      if (result.status == ShareResultStatus.dismissed) return;
    }
    cubit.markShared(now, finishedCount(books));
  } on SealedCardException {
    errorSnackBar(LocaleKeys.card_too_big.tr());
  } catch (_) {
    errorSnackBar(LocaleKeys.internal_error.tr());
  }
}

class _SealJob {
  const _SealJob(this.card, this.privateKey, this.recipients, this.now);
  final ReadingCard card;
  final String privateKey;
  final List<String> recipients;
  final DateTime now;
}

Uint8List _sealInBackground(_SealJob job) => sealedFile(sealCard(
      job.card,
      privateKey: job.privateKey,
      recipients: job.recipients,
      now: job.now,
    ));

class _OpenJob {
  const _OpenJob(this.bytes, this.privateKey);
  final List<int> bytes;
  final String privateKey;
}

// a big file isn't parsed on the main isolate either
List<OpenedCard> _openInBackground(_OpenJob job) =>
    openSealedFile(job.bytes, job.privateKey);

/// Tells that friends have to scan my QR again, e.g. after a restore
/// from a backup, which has no key
void warnIfKeyChanged(FriendsCubit cubit, Identity identity) {
  if (cubit.keyChanged(identity.publicKey)) {
    snackbarKey.currentState?.showSnackBar(SnackBar(
      content: Text(LocaleKeys.my_key_changed.tr()),
      duration: const Duration(seconds: 10),
    ));
  }
}

Future<List<int>?> _pickFile() async {
  // a big file picked by mistake isn't read, cards are small
  if (Platform.isAndroid) {
    final picked = await SafUtil().pickFile();
    if (picked == null) return null;
    if (picked.length > maxSealedBytes) throw CardFormatException();
    // read whole, as one read may stop short with files in the cloud
    return await IncomingCards.readUri(picked.uri);
  }
  final picked = await FilePicker.pickFile();
  if (picked == null) return null;
  final length = await picked.length();
  if (length != null && length > maxSealedBytes) throw CardFormatException();
  return await picked.readAsBytes();
}

/// Imports a friend's reading card from a file picked in the app
Future<void> importFriendCard(BuildContext context) async {
  List<int>? bytes;
  try {
    bytes = await _pickFile();
  } catch (_) {
    errorSnackBar(LocaleKeys.card_not_a_card.tr());
    return;
  }
  if (bytes == null || !context.mounted) return;
  await importCardBytes(context, bytes);
}

/// Imports a friend's reading card, from a file picked in the app or
/// opened from another app (#35). A sealed card of a friend with a key is
/// imported right away, a plain one after asking.
Future<void> importCardBytes(BuildContext context, List<int> bytes) async {
  final cubit = context.read<FriendsCubit>();

  ReadingCard card;
  String? sender;
  try {
    if (looksSealed(bytes)) {
      final identity = await Identity.load();
      warnIfKeyChanged(cubit, identity);
      final opened = await compute(
        _openInBackground,
        _OpenJob(bytes, identity.privateKey),
      );
      // the card of a friend with that key and id, if there is one
      final state = cubit.state;
      OpenedCard? found;
      for (final card in opened) {
        if (state.friendWithKeyAndCardId(card.sender, card.card.fromId) !=
            null) {
          found = card;
        }
      }
      found ??= opened.first;
      card = found.card;
      sender = found.sender;
    } else {
      card = ReadingCard.decode(bytes);
    }
  } on CardTooNewException {
    errorSnackBar(LocaleKeys.card_too_new.tr());
    return;
  } on SealedCardException catch (error) {
    errorSnackBar(error.reason == SealedCardProblem.notForMe
        ? LocaleKeys.card_not_for_me.tr()
        : LocaleKeys.card_not_a_card.tr());
    return;
  } catch (_) {
    errorSnackBar(LocaleKeys.card_not_a_card.tr());
    return;
  }

  final state = cubit.state;
  final existing = state.friendWithCardId(card.fromId);
  final problem =
      checkCardImport(state, card, sender: sender, now: DateTime.now());
  if (problem != null) {
    errorSnackBar(_problemText(problem, existing));
    return;
  }
  if (!context.mounted) return;

  if (sender == null) {
    // a card with the id of a friend replaces theirs, the id can be copied
    final replaces = existing == null
        ? null
        : existing.name == card.fromName
            ? LocaleKeys.card_replaces.tr(args: [existing.name])
            : LocaleKeys.card_replaces_renamed
                .tr(args: [existing.name, card.fromName]);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(LocaleKeys.import_card.tr()),
        content: Text(
          '${LocaleKeys.card_import_question.tr(args: [
                card.fromName,
                shortDate(card.updatedAt),
                '${card.books.length}',
              ])}${replaces != null ? '\n\n$replaces' : ''}'
          '\n\n${LocaleKeys.card_import_note.tr()}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(LocaleKeys.cancel.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(LocaleKeys.import.tr()),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
  }

  try {
    if (!await cubit.importCard(card)) {
      errorSnackBar(LocaleKeys.card_older.tr(args: [card.fromName]));
      return;
    }
  } catch (_) {
    errorSnackBar(LocaleKeys.card_import_failed.tr());
    return;
  }

  snackbarKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      // the action is offered for a while, not until it's swiped away
      persist: false,
      duration: const Duration(seconds: 6),
      content: Text(sender != null
          ? LocaleKeys.card_imported_signed.tr(args: [card.fromName])
          : LocaleKeys.card_imported.tr(args: [card.fromName])),
      // the page may be gone when the action is tapped
      action: SnackBarAction(
        label: LocaleKeys.send_back.tr(),
        onPressed: () {
          final context = navigatorKey.currentContext;
          if (context != null) shareMyCard(context);
        },
      ),
    ));
}

String _problemText(CardImportProblem problem, Friend? existing) {
  switch (problem) {
    case CardImportProblem.own:
      return LocaleKeys.card_own.tr();
    case CardImportProblem.future:
      return LocaleKeys.card_future.tr();
    case CardImportProblem.unknownKey:
      return LocaleKeys.card_unknown_key.tr();
    case CardImportProblem.wrongId:
      return LocaleKeys.card_not_a_card.tr();
    case CardImportProblem.needsSeal:
      return LocaleKeys.card_needs_seal.tr(args: [existing?.name ?? '']);
    case CardImportProblem.older:
      return LocaleKeys.card_older.tr(args: [existing?.name ?? '']);
  }
}

/// Not recommended again, unless that is undone
void hideRecommendation(BuildContext context, Recommendation recommendation) {
  final cubit = context.read<FriendsCubit>()..hide(recommendation.keys);
  _tellWithUndo(LocaleKeys.friend_recommendation_hidden.tr(),
      () => cubit.unhide(recommendation.keys));
}

void _tellWithUndo(String text, VoidCallback undo) => snackbarKey.currentState
  ?..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(
    persist: false,
    duration: const Duration(seconds: 6),
    content: Text(text),
    action: SnackBarAction(label: LocaleKeys.undo.tr(), onPressed: undo),
  ));

// books being added, not twice if tapped twice
final _adding = <CardBook>{};

/// Adds a book a friend has to my wanted books
Future<void> addFriendBookToWanted(BuildContext context, CardBook book) async {
  if (!_adding.add(book)) return;
  final int id;
  try {
    id = await _addToWanted(context, book);
  } catch (_) {
    errorSnackBar(LocaleKeys.internal_error.tr());
    return;
  } finally {
    _adding.remove(book);
  }
  _tellWithUndo(LocaleKeys.added_to_wanted.tr(), () async {
    try {
      await bookCubit.setDeleted({id}, true);
    } catch (_) {
      errorSnackBar(LocaleKeys.undo_add_failed.tr());
    }
  });

  // the book is there without a cover when there's none; checked on the
  // card, it's put in the URL of the cover
  final isbn = book.isbn;
  if (isbn != null && isbn.isNotEmpty) {
    await CoverFetcher.instance.fetch(id, CoverFetcher.urlsForISBN(isbn));
  }
}

Future<int> _addToWanted(BuildContext context, CardBook book) async {
  final defaultTags = context.read<DefaultBookTagsCubit>().state;
  final format = context.read<DefaultBooksFormatCubit>().state;
  final now = DateTime.now();

  final newBook = Book(
    title: book.title,
    subtitle: book.subtitle,
    author: book.author,
    isbn: book.isbn,
    seriesName: book.seriesName,
    seriesVolume: book.seriesVolume,
    pages: book.pages,
    status: BookStatus.forLater,
    tags: newBookTags(defaultTags, isManga: book.manga, wanted: true),
    bookFormat: format,
    readings: [],
    dateAdded: now,
    dateModified: now,
  );

  final id = await bookCubit.addBook(newBook, refreshBooks: false);
  // the lists have it before it can be added again
  await bookCubit.refreshAllBooks();
  return id;
}
