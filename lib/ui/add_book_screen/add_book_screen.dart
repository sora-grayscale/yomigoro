import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';

import 'package:openreads/core/constants/ja_tags.dart';
import 'package:openreads/core/helpers/book_validation.dart';
import 'package:openreads/core/helpers/series_grouping.dart';
import 'package:openreads/core/helpers/series_merge.dart';
import 'package:openreads/core/constants/constants.dart';
import 'package:openreads/core/constants/enums/enums.dart';
import 'package:openreads/core/helpers/cross_platform/alert_dialog.dart';
import 'package:openreads/core/helpers/helpers.dart';
import 'package:openreads/core/helpers/library_lookup.dart';
import 'package:openreads/core/themes/app_theme.dart';
import 'package:openreads/generated/locale_keys.g.dart';
// import 'package:openreads/logic/bloc/pb_sync_bloc/pb_sync_bloc.dart';
import 'package:openreads/logic/cubit/current_book_cubit.dart';
import 'package:openreads/logic/cubit/default_book_tags_cubit.dart';
import 'package:openreads/logic/cubit/edit_book_cubit.dart';
import 'package:openreads/model/reading.dart';
import 'package:openreads/resources/open_library_service.dart';
import 'package:openreads/main.dart';
import 'package:openreads/model/book.dart';
import 'package:openreads/model/ndl_search_result.dart';
import 'package:openreads/ui/add_book_screen/widgets/cover_view_edit.dart';
import 'package:openreads/core/helpers/cover_fetcher.dart';
import 'package:openreads/ui/add_book_screen/widgets/widgets.dart';
import 'package:openreads/ui/barcode_scanner_screen/barcode_scanner_screen.dart';
import 'package:openreads/ui/book_screen/book_screen.dart';
import 'package:openreads/ui/common/keyboard_dismissable.dart';

class AddBookScreen extends StatefulWidget {
  /// How many add or edit screens are open, e.g. so a book shared from
  /// another app doesn't replace the book being edited
  static int openCount = 0;

  const AddBookScreen({
    super.key,
    this.fromOpenLibrary = false,
    this.fromOpenLibraryEdition = false,
    this.editingExistingBook = false,
    this.duplicatingBook = false,
    this.coverOpenLibraryID,
    this.coverUrls,
    this.moreDetails,
    this.editionDetails,
    this.work,
  });

  final bool fromOpenLibrary;
  final bool fromOpenLibraryEdition;
  final bool editingExistingBook;
  final bool duplicatingBook;
  final int? coverOpenLibraryID;
  // used instead of coverOpenLibraryID when the book has no Open Library ID,
  // the first one that has a cover is used
  final List<String>? coverUrls;
  // details from a slower source, used for the fields that are still empty
  final Future<NDLSearchResult?>? moreDetails;
  // The same ISBN in the still-running keyword search.
  final Future<NDLSearchResult?>? editionDetails;
  final String? work;

  @override
  State<AddBookScreen> createState() => _AddBookScreenState();
}

class _AddBookScreenState extends State<AddBookScreen> {
  final _titleCtrl = TextEditingController();
  final _subtitleCtrl = TextEditingController();
  final _authorCtrl = TextEditingController();
  final _pagesCtrl = TextEditingController();
  final _publisherCtrl = TextEditingController();
  final _seriesNameCtrl = TextEditingController();
  final _seriesVolumeCtrl = TextEditingController();

  // the names of the series in the library
  late final Stream<List<String>> _seriesNames =
      bookCubit.allBooks.map(seriesNames);
  final _pubYearCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  final _isbnCtrl = TextEditingController();
  final _olidCtrl = TextEditingController();
  final _tagsCtrl = TextEditingController();
  final _myReviewCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  final _animDuration = const Duration(milliseconds: 250);

  bool _isCoverDownloading = false;
  late bool _isLoadingMoreDetails = widget.moreDetails != null;

  // the book as it was before the user changed anything, with what's
  // filled in from the search, to ask before throwing changes away
  Map<String, dynamic>? _unchanged;
  bool _changedBeforeFill = false;

  // an empty field is saved as nothing when it's tapped
  Map<String, dynamic> _snapshot() =>
      context.read<EditBookCubit>().state.toJSON().map(
            (key, value) => MapEntry(key, value == '' ? null : value),
          );

  // the cover when the screen opened
  late final bool _originallyAnonymous;
  late final bool _hadCover;
  late final String? _blurHashAtStart;

  bool get _hasChanges => _bookChanged || _tagsCtrl.text.trim().isNotEmpty;

  bool get _bookChanged =>
      _changedBeforeFill ||
      (_unchanged != null && !mapEquals(_snapshot(), _unchanged));

  // details from the search aren't the user's changes
  void _beforeFill() {
    if (_bookChanged) _changedBeforeFill = true;
  }

  void _afterFill() => _unchanged = _snapshot();

  Future<void> _confirmLeave() async {
    if (!_hasChanges) {
      Navigator.pop(context);
      return;
    }

    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(LocaleKeys.discard_changes.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(LocaleKeys.keep_editing.tr()),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              LocaleKeys.discard.tr(),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }

  static const String coverBaseUrl = 'https://covers.openlibrary.org/';
  late final List<String> coverUrls = widget.coverUrls ??
      ['${coverBaseUrl}b/id/${widget.coverOpenLibraryID}-L.jpg'];

  List<String> bookTypes = [
    LocaleKeys.book_format_paperback.tr(),
    LocaleKeys.book_format_hardcover.tr(),
    LocaleKeys.book_format_ebook.tr(),
    LocaleKeys.book_format_audiobook.tr(),
  ];

  void _prefillBookDetails(Book book) {
    _titleCtrl.text = book.title;
    _subtitleCtrl.text = book.subtitle ?? '';
    _authorCtrl.text = book.author;
    _publisherCtrl.text = book.publisher ?? '';
    _seriesNameCtrl.text = book.seriesName ?? '';
    final seriesVolume = book.seriesVolume;
    _seriesVolumeCtrl.text =
        seriesVolume != null ? formatVolume(seriesVolume) : '';
    _pubYearCtrl.text = (book.publicationYear ?? '').toString();
    _pagesCtrl.text = (book.pages ?? '').toString();
    _descriptionCtrl.text = book.description ?? '';
    _isbnCtrl.text = book.isbn ?? '';
    _olidCtrl.text = book.olEditionId ?? '';
    _myReviewCtrl.text = book.myReview ?? '';
    _notesCtrl.text = book.notes ?? '';

    if (!widget.fromOpenLibrary && !widget.fromOpenLibraryEdition) {
      if (!widget.duplicatingBook) {
        context.read<EditBookCoverCubit>().setCover(book.getCoverBytes());
      }
    }
  }

  void _showSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
        ),
      ),
    );
  }

  bool _validate() {
    ScaffoldMessenger.of(context).removeCurrentSnackBar();

    final book = context.read<EditBookCubit>().state;

    final issue = validateBook(book, originallyAnonymous: _originallyAnonymous);
    if (issue == null) return true;
    switch (issue) {
      case BookIssue.missingTitle:
        _showSnackbar(LocaleKeys.title_cannot_be_empty.tr());
        break;
      case BookIssue.missingAuthor:
        _showSnackbar(LocaleKeys.author_cannot_be_empty.tr());
        break;
      case BookIssue.shortTotal:
        _showSnackbar(
            LocaleKeys.pages_below_progress.tr(args: ['${book.currentPage}']));
        break;
      case BookIssue.datesReversed:
        _showSnackbar(LocaleKeys.finish_date_before_start.tr());
        break;
    }
    return false;
  }

  void _saveNewBook() async {
    FocusManager.instance.primaryFocus?.unfocus();
    _addTypedTag();
    var book = context.read<EditBookCubit>().state;

    if (!_validate()) return;
    if (!await _confirmIfAlreadyInLibrary(book)) return;
    if (!mounted) return;

    // the cover can have come while the user was asked
    book = context.read<EditBookCubit>().state;

    // a cover still coming is saved with the book when it's there, the
    // book needn't wait for it
    final coverToCome = _isCoverDownloading;

    Uint8List? cover;

    book.hasCover == false || coverToCome
        ? context.read<EditBookCoverCubit>().deleteCover(book.id)
        : cover = context.read<EditBookCoverCubit>().state;

    final newBookID = await context.read<EditBookCubit>().addNewBook(cover);
    book = book.copyWith(id: newBookID);
    if (!mounted) return;

    // the book screen shows the cover when it comes (CurrentBookCubit)
    context.read<CurrentBookCubit>().setBook(book);
    if (coverToCome) CoverFetcher.instance.fetch(newBookID, coverUrls);

    // context.read<PbSyncBloc>().add(TriggerSyncEvent(booksToSync: [book]));

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (context) => const BookScreen(heroTag: ""),
      ),
      (route) => route.isFirst,
    );
  }

  void _updateBook() async {
    FocusManager.instance.primaryFocus?.unfocus();
    _addTypedTag();
    var book = context.read<EditBookCubit>().state;

    if (!_validate()) return;
    if (await _checkIfWaitForCoverDownload(context) == true) return;
    if (!mounted) return;

    // a cover got in the background while this screen was open is kept,
    // unless the cover was changed here
    if (book.id != null &&
        !book.hasCover &&
        !_hadCover &&
        book.blurHash == _blurHashAtStart) {
      final saved = await bookCubit.repository.getBook(book.id!);
      if (!mounted) return;
      if (saved != null && saved.hasCover) {
        book = book.copyWith(hasCover: true, blurHash: saved.blurHash);
      }
    }

    book = book.copyWith(dateModified: DateTime.now());
    context.read<EditBookCubit>().setBook(book);

    if (book.hasCover == false) {
      context.read<EditBookCoverCubit>().deleteCover(book.id);
      context.read<EditBookCubit>().updateBook(null, context);
    } else {
      context.read<EditBookCubit>().updateBook(
            context.read<EditBookCoverCubit>().state,
            context,
          );
    }

    // context.read<PbSyncBloc>().add(TriggerSyncEvent(booksToSync: [book]));

    Navigator.pop(context);
  }

  // the series set by hand, e.g. when the title is written differently
  Widget _buildSeriesFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: StreamBuilder<List<String>>(
                stream: _seriesNames,
                builder: (context, snapshot) {
                  return BookTextField(
                    controller: _seriesNameCtrl,
                    hint: LocaleKeys.series_name.tr(),
                    icon: Icons.collections_bookmark_outlined,
                    keyboardType: TextInputType.text,
                    maxLength: 255,
                    suggestions: snapshot.data,
                    padding: const EdgeInsets.only(left: 10),
                  );
                },
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 110,
              child: BookTextField(
                controller: _seriesVolumeCtrl,
                hint: LocaleKeys.series_volume.tr(),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  // e.g. 12 or 10.5
                  TextInputFormatter.withFunction((oldValue, newValue) =>
                      RegExp(r'^\d{0,4}(\.\d?)?$').hasMatch(newValue.text)
                          ? newValue
                          : oldValue),
                ],
                maxLength: 6,
                padding: const EdgeInsets.only(right: 10),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
          child: Text(
            LocaleKeys.series_name_hint.tr(),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  // e.g. a book bought twice, or a volume that was already added
  Future<bool> _confirmIfAlreadyInLibrary(Book book) async {
    final duplicates = findDuplicates(book, await bookCubit.allBooks.first);
    if (duplicates.isEmpty || !mounted) return true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(LocaleKeys.book_already_in_library.tr()),
        content: Text(
          duplicates
              .map((e) => [e.title, e.subtitle]
                  .whereType<String>()
                  .where((e) => e.isNotEmpty)
                  .join(' '))
              .join('\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(LocaleKeys.cancel.tr()),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(LocaleKeys.add_anyway.tr()),
          ),
        ],
      ),
    );

    return confirmed == true;
  }

  Future<bool?> _checkIfWaitForCoverDownload(BuildContext context) {
    if (_isCoverDownloading) {
      return showDialog<bool>(
        context: context,
        builder: (context) {
          return buildPlatformSpecificAlertDialog(
            title: Text(
              LocaleKeys.cover_still_downloaded.tr(),
            ),
            actionsAlignment: MainAxisAlignment.spaceBetween,
            actions: [
              Platform.isIOS
                  ? CupertinoDialogAction(
                      isDefaultAction: true,
                      child:
                          Text(LocaleKeys.wait_for_downloading_to_finish.tr()),
                      onPressed: () {
                        Navigator.of(context).pop(true);
                      },
                    )
                  : TextButton(
                      child:
                          Text(LocaleKeys.wait_for_downloading_to_finish.tr()),
                      onPressed: () {
                        Navigator.of(context).pop(true);
                      },
                    ),
              Platform.isIOS
                  ? CupertinoDialogAction(
                      isDestructiveAction: true,
                      child: Text(LocaleKeys.save_without_cover.tr()),
                      onPressed: () {
                        Navigator.of(context).pop(false);
                      },
                    )
                  : TextButton(
                      child: Text(
                        LocaleKeys.save_without_cover.tr(),
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error),
                      ),
                      onPressed: () {
                        Navigator.of(context).pop(false);
                      },
                    ),
            ],
          );
        },
      );
    } else {
      return Future.value(false);
    }
  }

  void _changeBookType(String? bookType) {
    if (bookType == null) return;

    if (bookType == bookTypes[0]) {
      context.read<EditBookCubit>().setBookFormat(BookFormat.paperback);
    } else if (bookType == bookTypes[1]) {
      context.read<EditBookCubit>().setBookFormat(BookFormat.hardcover);
    } else if (bookType == bookTypes[2]) {
      context.read<EditBookCubit>().setBookFormat(BookFormat.ebook);
    } else if (bookType == bookTypes[3]) {
      context.read<EditBookCubit>().setBookFormat(BookFormat.audiobook);
    } else {
      context.read<EditBookCubit>().setBookFormat(BookFormat.paperback);
    }

    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _downloadCover() async {
    setState(() {
      _isCoverDownloading = true;
    });

    final cover = await CoverFetcher.download(coverUrls);
    // saved with the cover still coming: it's got for the saved book
    if (!mounted) return;
    _beforeFill();

    if (cover != null) {
      await generateBlurHash(cover, context);
      if (!mounted) return;
    }

    context.read<EditBookCoverCubit>().setCover(cover);
    context.read<EditBookCubit>().setHasCover(cover != null);
    _afterFill();

    setState(() {
      _isCoverDownloading = false;
    });
  }

  void _addMoreDetails() async {
    final isbn = normalizeISBN(_isbnCtrl.text);
    await Future.wait([
      for (final source in [widget.moreDetails, widget.editionDetails])
        if (source != null)
          source.then((details) {
            if (mounted && normalizeISBN(_isbnCtrl.text) == isbn) {
              _fillDetails(details);
            }
          }),
    ]);
    if (mounted) setState(() => _isLoadingMoreDetails = false);
  }

  void _fillDetails(NDLSearchResult? details) {
    if (!mounted || details == null) return;

    _beforeFill();

    void fillIfEmpty(TextEditingController controller, Object? value) {
      if (controller.text.trim().isEmpty && value != null) {
        controller.text = value.toString();
      }
    }

    // the user may have typed something in the meantime, which is kept
    // openBD titles can already have the volume, e.g. "One piece 巻1"
    final subtitle = details.subtitle;
    if (subtitle != null && !_titleCtrl.text.contains(subtitle)) {
      fillIfEmpty(_subtitleCtrl, subtitle);
    }
    fillIfEmpty(_pagesCtrl, details.pages);
    fillIfEmpty(_publisherCtrl, details.publisher);
    fillIfEmpty(_pubYearCtrl, details.publicationYear);
    fillIfEmpty(_descriptionCtrl, details.description);

    // details that aren't edited on this screen
    final cubit = context.read<EditBookCubit>();
    final book = cubit.state;
    final date = book.publicationDate;
    final detailsDate = details.publicationDate;
    cubit.setBook(book.copyWith(
      titleReading: book.titleReading ?? details.titleReading,
      authorReading: book.authorReading ?? details.authorReading,
      label: book.label ?? details.series,
      classification: book.classification ?? details.classification,
      tags: details.isManga && !hasTag(book, mangaTag)
          ? tagsWith(book, mangaTag, added: true)
          : null,
      publicationDate:
          (detailsDate?.length ?? 0) > (date?.length ?? 0) ? detailsDate : date,
    ));
    _afterFill();
  }

  void _downloadWork() async {
    if (widget.work != null) {
      final openLibraryWork = await OpenLibraryService().getWork(widget.work!);

      if (!mounted) return;

      _beforeFill();
      setState(() {
        if (openLibraryWork.description != null) {
          _descriptionCtrl.text = openLibraryWork.description ?? '';
        }
      });
      _afterFill();
    }
  }

  Widget _buildCover() {
    if (_isCoverDownloading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 50),
        child: Platform.isIOS
            ? CupertinoActivityIndicator(
                radius: 20,
                color: Theme.of(context).colorScheme.primary,
              )
            : LoadingAnimationWidget.threeArchedCircle(
                color: Theme.of(context).colorScheme.primary,
                size: 36,
              ),
      );
    } else {
      return const CoverViewEdit();
    }
  }

  void _addNewTag() {
    if (_tagsCtrl.text.isEmpty) {
      FocusManager.instance.primaryFocus?.unfocus();
      return;
    }
    _addTypedTag();
  }

  // also when saving, for one typed and not confirmed
  void _addTypedTag() {
    final tag = _tagsCtrl.text.replaceAll('|', '').trim();
    if (tag.isNotEmpty) context.read<EditBookCubit>().addNewTag(tag);
    if (_tagsCtrl.text.isNotEmpty) _tagsCtrl.clear();
  }

  void _unselectTag(String tag) {
    context.read<EditBookCubit>().removeTag(tag);
  }

  void _attachListeners() {
    _titleCtrl.addListener(() {
      context.read<EditBookCubit>().setTitle(_titleCtrl.text);
    });

    _subtitleCtrl.addListener(() {
      context.read<EditBookCubit>().setSubtitle(_subtitleCtrl.text);
    });

    _authorCtrl.addListener(() {
      context.read<EditBookCubit>().setAuthor(_authorCtrl.text);
    });

    _pagesCtrl.addListener(() {
      context.read<EditBookCubit>().setPages(_pagesCtrl.text);
    });

    _descriptionCtrl.addListener(() {
      context.read<EditBookCubit>().setDescription(_descriptionCtrl.text);
    });

    _isbnCtrl.addListener(() {
      context.read<EditBookCubit>().setISBN(_isbnCtrl.text);
    });

    _olidCtrl.addListener(() {
      context.read<EditBookCubit>().setOLEditionId(_olidCtrl.text);
    });

    _seriesNameCtrl.addListener(() {
      context.read<EditBookCubit>().setSeriesName(_seriesNameCtrl.text);
    });

    _seriesVolumeCtrl.addListener(() {
      context.read<EditBookCubit>().setSeriesVolume(_seriesVolumeCtrl.text);
    });

    _publisherCtrl.addListener(() {
      context.read<EditBookCubit>().setPublisher(_publisherCtrl.text);
    });

    _pubYearCtrl.addListener(() {
      context.read<EditBookCubit>().setPublicationYear(_pubYearCtrl.text);
    });

    _myReviewCtrl.addListener(() {
      context.read<EditBookCubit>().setMyReview(_myReviewCtrl.text);
    });

    _notesCtrl.addListener(() {
      context.read<EditBookCubit>().setNotes(_notesCtrl.text);
    });
  }

  void _setDefaultTags(Book book) {
    final defaultTags = context.read<DefaultBookTagsCubit>().state;

    // e.g. マンガ or ほしい set when the book was found
    if (book.id == null) {
      context.read<EditBookCubit>().setBook(book.copyWith(
            tags: withDefaultTags(book.tags, defaultTags),
          ));
    }
  }

  void _downloadInitData() {
    if (widget.fromOpenLibrary || widget.fromOpenLibraryEdition) {
      if (widget.coverOpenLibraryID != null || widget.coverUrls != null) {
        _downloadCover();
      } else {
        // Remove temp cover file if book/edition has no cover
        context.read<EditBookCoverCubit>().setCover(null);
      }

      if (widget.fromOpenLibrary) {
        _downloadWork();
      }

      if (widget.moreDetails != null) {
        _addMoreDetails();
      }
    }
  }

  @override
  void initState() {
    AddBookScreen.openCount++;
    final book = context.read<EditBookCubit>().state;

    _setDefaultTags(book);
    context
        .read<EditBookCubit>()
        .setTodayForNewBook(fill: !widget.duplicatingBook);
    _originallyAnonymous =
        widget.editingExistingBook && book.author.trim().isEmpty;
    _hadCover = book.hasCover;
    _blurHashAtStart = book.blurHash;
    _prefillBookDetails(book);
    _attachListeners();
    _downloadInitData();

    super.initState();

    // after the first frame: the default tags and status are set by then
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _unchanged == null) _afterFill();
    });
  }

  @override
  void dispose() {
    AddBookScreen.openCount--;
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _authorCtrl.dispose();
    _pagesCtrl.dispose();
    _publisherCtrl.dispose();
    _seriesNameCtrl.dispose();
    _seriesVolumeCtrl.dispose();
    _pubYearCtrl.dispose();
    _descriptionCtrl.dispose();
    _isbnCtrl.dispose();
    _olidCtrl.dispose();
    _tagsCtrl.dispose();
    _myReviewCtrl.dispose();
    _notesCtrl.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = KeyboardDismissible(
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.editingExistingBook
                ? LocaleKeys.edit_book.tr()
                : LocaleKeys.add_new_book.tr(),
            style: const TextStyle(fontSize: 18),
          ),
          actions: [
            BlocBuilder<EditBookCubit, Book>(
              builder: (context, state) {
                return TextButton(
                  onPressed: state.id != null ? _updateBook : _saveNewBook,
                  child: Text(
                    LocaleKeys.save.tr(),
                    style: const TextStyle(fontSize: 16),
                  ),
                );
              },
            )
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              children: <Widget>[
                _buildCover(),
                const Padding(
                  padding: EdgeInsets.all(10),
                  child: Divider(),
                ),
                BookTextField(
                  controller: _titleCtrl,
                  hint: LocaleKeys.enter_title.tr(),
                  icon: Icons.book,
                  keyboardType: TextInputType.text,
                  autofocus:
                      (widget.fromOpenLibrary || widget.editingExistingBook)
                          ? false
                          : true,
                  maxLines: 5,
                  maxLength: 255,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 10),
                BookTextField(
                  controller: _subtitleCtrl,
                  hint: LocaleKeys.enter_subtitle.tr(),
                  icon: Icons.book,
                  keyboardType: TextInputType.text,
                  maxLines: 5,
                  maxLength: 255,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 10),
                StreamBuilder<List<String>>(
                    stream: bookCubit.authors,
                    builder: (context, AsyncSnapshot<List<String>?> snapshot) {
                      return BookTextField(
                        controller: _authorCtrl,
                        hint: LocaleKeys.enter_author.tr(),
                        icon: Icons.person,
                        keyboardType: TextInputType.text,
                        maxLines: 5,
                        maxLength: 255,
                        textCapitalization: TextCapitalization.words,
                        suggestions: snapshot.data,
                      );
                    }),
                const SizedBox(height: 10),
                _buildSeriesFields(),
                const Padding(
                  padding: EdgeInsets.all(10),
                  child: Divider(),
                ),
                BookStatusRow(
                  animDuration: _animDuration,
                  defaultHeight: Constants.formHeight,
                ),
                const SizedBox(height: 10),
                BookRatingBar(animDuration: _animDuration),
                BlocBuilder<EditBookCubit, Book>(
                  builder: (context, state) {
                    return Column(
                      children: [
                        ...state.readings.asMap().entries.map(
                          (entry) {
                            return ReadingRow(
                              index: entry.key,
                              reading: entry.value,
                            );
                          },
                        ),
                      ],
                    );
                  },
                ),
                _buildAddNewReadingButton(context),
                const Padding(
                  padding: EdgeInsets.all(10),
                  child: Divider(),
                ),
                BookTypeDropdown(
                  bookTypes: bookTypes,
                  changeBookType: _changeBookType,
                ),
                const SizedBox(height: 10),
                StreamBuilder<List<String>>(
                    stream: bookCubit.publishers,
                    builder: (context, AsyncSnapshot<List<String>?> snapshot) {
                      return BookTextField(
                        controller: _publisherCtrl,
                        hint: LocaleKeys.enter_publisher.tr(),
                        icon: Icons.library_books,
                        keyboardType: TextInputType.text,
                        maxLines: 5,
                        maxLength: 255,
                        textCapitalization: TextCapitalization.sentences,
                        suggestions: snapshot.data,
                      );
                    }),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: BookTextField(
                        controller: _pagesCtrl,
                        hint: LocaleKeys.enter_pages.tr(),
                        icon: FontAwesomeIcons.solidFileLines.data,
                        keyboardType: TextInputType.number,
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        maxLength: 10,
                        padding: const EdgeInsets.fromLTRB(10, 0, 5, 0),
                      ),
                    ),
                    Expanded(
                      child: BookTextField(
                        controller: _pubYearCtrl,
                        hint: LocaleKeys.enter_publication_year.tr(),
                        icon: FontAwesomeIcons.solidCalendar.data,
                        keyboardType: const TextInputType.numberWithOptions(
                          signed: true,
                        ),
                        inputFormatters: <TextInputFormatter>[
                          // allow optional leading '-' for BCE years
                          FilteringTextInputFormatter.allow(
                              RegExp(r'^-?\d{0,4}')),
                        ],
                        // allow space for a leading '-' (e.g. -500)
                        maxLength: 5,
                        padding: const EdgeInsets.fromLTRB(5, 0, 10, 0),
                      ),
                    ),
                  ],
                ),
                // saving now would leave e.g. the number of pages empty
                if (_isLoadingMoreDetails)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(15, 5, 10, 0),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            LocaleKeys.loading_more_book_details.tr(),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                BookTextField(
                  controller: _descriptionCtrl,
                  hint: LocaleKeys.enter_description.tr(),
                  icon: FontAwesomeIcons.solidKeyboard.data,
                  keyboardType: TextInputType.multiline,
                  maxLength: Constants.maxLongTextLength,
                  hideCounter: false,
                  maxLines: 15,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: BookTextField(
                        controller: _isbnCtrl,
                        hint: LocaleKeys.isbn.tr(),
                        icon: FontAwesomeIcons.i.data,
                        textCapitalization: TextCapitalization.characters,
                        keyboardType: TextInputType.text,
                        maxLength: 20,
                      ),
                    ),
                    Opacity(
                      opacity:
                          (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
                      child: InkWell(
                        customBorder: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(cornerRadius),
                        ),
                        onTap: () async {
                          if (!(Platform.isAndroid || Platform.isIOS)) {
                            errorSnackBar(LocaleKeys
                                .action_not_supported_on_platform_error
                                .tr());
                            return;
                          }

                          final isbn = await Navigator.push<String>(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  const BarcodeScannerScreen(),
                            ),
                          );

                          if (!mounted) return;

                          if (isbn != null) {
                            setState(() {
                              _isbnCtrl.text = isbn;
                            });
                          }
                        },
                        child: Container(
                          height: 60,
                          width: 60,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(cornerRadius),
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                                .withValues(alpha: 0.5),
                          ),
                          child: Icon(
                            FontAwesomeIcons.barcode.data,
                            size: 28,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                ),
                const SizedBox(height: 10),
                BookTextField(
                  controller: _olidCtrl,
                  hint: LocaleKeys.open_library_ID.tr(),
                  icon: FontAwesomeIcons.o.data,
                  keyboardType: TextInputType.text,
                  maxLength: 20,
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 10),
                StreamBuilder<List<String>>(
                  stream: bookCubit.tags,
                  builder: (context, AsyncSnapshot<List<String>?> snapshot) {
                    return TagsField(
                      controller: _tagsCtrl,
                      hint: LocaleKeys.enter_tags.tr(),
                      icon: FontAwesomeIcons.tags.data,
                      keyboardType: TextInputType.text,
                      maxLength: Constants.maxTagLength,
                      onSubmitted: (_) => _addNewTag(),
                      onEditingComplete: () {},
                      unselectTag: (tag) => _unselectTag(tag),
                      allTags: snapshot.data,
                    );
                  },
                ),
                const Padding(
                  padding: EdgeInsets.all(10),
                  child: Divider(),
                ),
                BookTextField(
                  controller: _myReviewCtrl,
                  hint: LocaleKeys.my_review.tr(),
                  icon: FontAwesomeIcons.solidKeyboard.data,
                  keyboardType: TextInputType.multiline,
                  maxLength: Constants.maxLongTextLength,
                  hideCounter: false,
                  maxLines: 15,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 10),
                BookTextField(
                  controller: _notesCtrl,
                  hint: LocaleKeys.notes.tr(),
                  icon: FontAwesomeIcons.noteSticky.data,
                  keyboardType: TextInputType.multiline,
                  maxLength: Constants.maxLongTextLength,
                  hideCounter: false,
                  maxLines: 15,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 30),
                Row(
                  children: [
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 10,
                      child: FilledButton.tonal(
                        onPressed: () => Navigator.maybePop(context),
                        style: ButtonStyle(
                          shape: WidgetStateProperty.all(RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(cornerRadius),
                          )),
                        ),
                        child: Center(child: Text(LocaleKeys.cancel.tr())),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 19,
                      child: BlocBuilder<EditBookCubit, Book>(
                        builder: (context, state) {
                          return FilledButton(
                            onPressed:
                                state.id != null ? _updateBook : _saveNewBook,
                            style: ButtonStyle(
                              shape: WidgetStateProperty.all(
                                  RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(cornerRadius),
                              )),
                            ),
                            child: Center(child: Text(LocaleKeys.save.tr())),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                ),
                const SizedBox(height: 50.0),
              ],
            ),
          ),
        ),
      ),
    );

    // back goes back at once when nothing was changed, and asks otherwise
    return BlocBuilder<EditBookCubit, Book>(
      builder: (context, _) => ListenableBuilder(
        listenable: _tagsCtrl,
        builder: (context, child) => PopScope(
          canPop: !_hasChanges,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _confirmLeave();
          },
          child: child!,
        ),
        child: content,
      ),
    );
  }

  Padding _buildAddNewReadingButton(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
      child: FilledButton.tonal(
        onPressed: () {
          context.read<EditBookCubit>().addNewReading(Reading());
        },
        style: ButtonStyle(
          shape: WidgetStateProperty.all(RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(cornerRadius),
          )),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.add),
            const SizedBox(width: 10),
            Text(LocaleKeys.add_additional_reading_time.tr()),
          ],
        ),
      ),
    );
  }
}
