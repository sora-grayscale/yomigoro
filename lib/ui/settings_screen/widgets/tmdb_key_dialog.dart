import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/diary/diary_covers.dart';

/// Takes the user's own key for TMDB; left empty, the key is removed
class TmdbKeyDialog extends StatefulWidget {
  const TmdbKeyDialog({super.key});

  @override
  State<TmdbKeyDialog> createState() => _TmdbKeyDialogState();
}

class _TmdbKeyDialogState extends State<TmdbKeyDialog> {
  late final _key = TextEditingController(text: DiaryCovers.ownKey.value);
  String? _error;
  bool _checking = false;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final key = _key.text.trim();
    setState(() {
      _checking = true;
      _error = null;
    });
    String? error;
    try {
      if (key.isNotEmpty && !await DiaryCovers.finder.takesKey(key)) {
        error = LocaleKeys.diary_tmdb_key_wrong.tr();
      }
    } catch (_) {
      error = LocaleKeys.diary_tmdb_key_unchecked.tr();
    }
    if (error == null) {
      try {
        await DiaryCovers.setOwnKey(key);
      } catch (_) {
        error = LocaleKeys.diary_tmdb_key_failed.tr();
      }
    }
    if (error != null) {
      if (mounted) {
        setState(() {
          _error = error;
          _checking = false;
        });
      }
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(LocaleKeys.diary_tmdb_key.tr()),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(LocaleKeys.diary_tmdb_key_help.tr()),
          const SizedBox(height: 16),
          TextField(
            controller: _key,
            autocorrect: false,
            enableSuggestions: false,
            maxLines: 3,
            minLines: 1,
            decoration: InputDecoration(
              labelText: LocaleKeys.diary_tmdb_key.tr(),
              border: const OutlineInputBorder(),
              errorText: _error,
              errorMaxLines: 3,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(LocaleKeys.cancel.tr()),
        ),
        FilledButton(
          onPressed: _checking ? null : _save,
          child: Text(LocaleKeys.save.tr()),
        ),
      ],
    );
  }
}
