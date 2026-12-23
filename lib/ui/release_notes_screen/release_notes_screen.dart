import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/ja/release_notes.dart';
import 'package:openreads/ui/diary_screen/diary_style.dart';
import 'package:url_launcher/url_launcher.dart';

/// What changed in one version
class _Note extends StatelessWidget {
  const _Note(this.note);

  final ReleaseNote note;

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final section in note.sections) ...[
          if (section.heading.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(section.heading, style: style.title),
            ),
          for (final line in section.lines)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Text('・', style: style.feeling),
                  ),
                  Expanded(child: Text(line, style: style.feeling)),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// What is new since the version used before: the last one in full, and one
/// sentence of each that was skipped
Future<void> showNewReleaseNotes(BuildContext page) async {
  final before = await ReleaseNotes.markSeen();
  final List<ReleaseNote> notes;
  try {
    notes = await ReleaseNotes.all();
  } catch (_) {
    return;
  }
  if (notes.isEmpty || !page.mounted) return;
  final skipped = [
    if (before != null)
      for (final note in notes.skip(1))
        if (note.number > before) note,
  ];

  await showModalBottomSheet<void>(
    context: page,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      final style = DiaryText(context);
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${LocaleKeys.release_notes_new.tr()} · ${notes.first.name}',
              style: style.accent,
            ),
            const SizedBox(height: 4),
            Text(notes.first.summary, style: style.heading),
            _Note(notes.first),
            if (skipped.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text(LocaleKeys.release_notes_before.tr(), style: style.title),
              for (final note in skipped)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child:
                      Text('${note.name}  ${note.summary}', style: style.meta),
                ),
            ],
            const SizedBox(height: 16),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                Navigator.of(page).push(MaterialPageRoute<void>(
                    builder: (_) => const ReleaseNotesScreen()));
              },
              child: Text(LocaleKeys.release_notes_all.tr()),
            ),
          ],
        ),
      );
    },
  );
}

/// What changed in every version (更新履歴)
class ReleaseNotesScreen extends StatefulWidget {
  const ReleaseNotesScreen({super.key});

  @override
  State<ReleaseNotesScreen> createState() => _ReleaseNotesScreenState();
}

class _ReleaseNotesScreenState extends State<ReleaseNotesScreen> {
  final _notes = ReleaseNotes.all();

  @override
  void initState() {
    super.initState();
    ReleaseNotes.markSeen();
  }

  @override
  Widget build(BuildContext context) {
    final style = DiaryText(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(LocaleKeys.changelog.tr()),
        actions: [
          IconButton(
            tooltip: LocaleKeys.release_notes_web.tr(),
            icon: const Icon(Icons.open_in_new_rounded),
            onPressed: () => launchUrl(
              Uri.parse('https://github.com/sora-grayscale/yomigoro/releases'),
              mode: LaunchMode.externalApplication,
            ),
          ),
        ],
      ),
      body: FutureBuilder<List<ReleaseNote>>(
        future: _notes,
        builder: (context, snapshot) {
          final notes = snapshot.data ?? const [];
          return ListView.builder(
            itemCount: notes.length,
            itemBuilder: (context, index) {
              final note = notes[index];
              return ExpansionTile(
                key: PageStorageKey(note.number),
                initiallyExpanded: index == 0,
                shape: const Border(),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                title: Text(note.summary, style: style.title),
                subtitle: Text(note.name, style: style.meta),
                children: [_Note(note)],
              );
            },
          );
        },
      ),
    );
  }
}
