import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/cupertino.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:openreads/core/helpers/backup/backup.dart';
import 'package:openreads/core/helpers/cross_platform/alert_dialog.dart';
import 'package:openreads/logic/backup/auto_backup.dart';
import 'package:openreads/main.dart' show dateFormat;
import 'package:openreads/logic/bloc/migration_v1_to_v2_bloc/migration_v1_to_v2_bloc.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/theme_bloc/theme_bloc.dart';
import 'package:openreads/logic/cubit/backup_progress_cubit.dart';
import 'package:openreads/ui/welcome_screen/widgets/widgets.dart';
import 'package:settings_ui/settings_ui.dart';

/// When the newest backup was made, by itself or not
String lastBackupText() {
  final newest = AutoBackup.state.value.newest;
  return newest == null
      ? LocaleKeys.last_backup_none.tr()
      : LocaleKeys.last_backup.tr(args: [dateFormat.format(newest)]);
}

class SettingsBackupScreen extends StatefulWidget {
  const SettingsBackupScreen({
    super.key,
    this.autoMigrationV1ToV2 = false,
  });

  final bool autoMigrationV1ToV2;

  @override
  State<SettingsBackupScreen> createState() => _SettingsBackupScreenState();
}

enum _Task {
  save,
  share,
  restore,
  exportCsv,
  goodreads,
  bookwyrm,
  storyGraph,
  openreads
}

class _SettingsBackupScreenState extends State<SettingsBackupScreen> {
  _Task? _active;
  late final _androidInfo = DeviceInfoPlugin().androidInfo;

  @override
  void initState() {
    super.initState();
    AutoBackup.load();
  }

  // Don't race a restore against an export. A dismissed picker and a
  // failed file preparation must both release the busy state.
  Future<void> _run(BuildContext context, _Task task) async {
    if (_active != null) return;
    if (!Platform.isAndroid && !Platform.isIOS && task != _Task.restore) {
      BackupGeneral.showInfoSnackbar(
          LocaleKeys.action_not_supported_on_platform_error.tr());
      return;
    }
    setState(() => _active = task);
    try {
      final legacy = task != _Task.share &&
          Platform.isAndroid &&
          (await _androidInfo).version.sdkInt < 30;
      if (!context.mounted) return;
      if (legacy) {
        final granted = await BackupGeneral.requestStoragePermission(context);
        if (!granted || !context.mounted) return;
      }
      switch (task) {
        case _Task.share:
          await BackupExport.shareBackup(context);
          break;
        case _Task.save:
          if (legacy) {
            await BackupExport.createLocalBackupLegacyStorage(context);
          } else {
            await BackupExport.createLocalBackup(context);
          }
          break;
        case _Task.restore:
          if (legacy) {
            await BackupImport.restoreLocalBackupLegacyStorage(context);
          } else {
            await BackupImport.restoreLocalBackup(context);
          }
          break;
        case _Task.exportCsv:
          if (legacy) {
            await CSVExport.exportCSVLegacyStorage(context);
          } else {
            await CSVExport.exportCSV();
          }
          break;
        case _Task.goodreads:
          if (legacy) {
            await CSVImportGoodreads.importCSVLegacyStorage(context);
          } else {
            await CSVImportGoodreads.importCSV(context);
          }
          break;
        case _Task.bookwyrm:
          if (legacy) {
            await CSVImportBookwyrm.importCSVLegacyStorage(context);
          } else {
            await CSVImportBookwyrm.importCSV(context);
          }
          break;
        case _Task.storyGraph:
          if (legacy) {
            await CSVImportStoryGraph.importCSVLegacyStorage(context);
          } else {
            await CSVImportStoryGraph.importCSV(context);
          }
          break;
        case _Task.openreads:
          if (legacy) {
            await CSVImportOpenreads.importCSVLegacyStorage(context);
          } else {
            await CSVImportOpenreads.importCSV(context);
          }
          break;
      }
    } catch (_) {
      BackupGeneral.showInfoSnackbar(LocaleKeys.internal_error.tr());
    } finally {
      if (mounted) setState(() => _active = null);
    }
  }

  void _startMigratingV1ToV2() {
    BlocProvider.of<MigrationV1ToV2Bloc>(context).add(
      StartMigration(context: context, retrigger: true),
    );
  }

  @override
  Widget build(BuildContext originalContext) {
    return BlocProvider(
      create: (context) => BackupProgressCubit(),
      child: Builder(builder: (context) {
        return Scaffold(
          appBar: AppBar(
            title: Text(
              LocaleKeys.backup.tr(),
              style: const TextStyle(fontSize: 18),
            ),
          ),
          body: Column(
            children: [
              BlocBuilder<BackupProgressCubit, String?>(
                builder: (context, state) {
                  if (state == null) return const SizedBox();

                  return Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const LinearProgressIndicator(),
                            Container(
                              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                              child: Text(
                                state,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              Expanded(
                child: BlocBuilder<ThemeBloc, ThemeState>(
                  builder: (context, state) {
                    late final bool amoledDark;

                    if (state is SetThemeState) {
                      amoledDark = state.amoledDark;
                    } else {
                      amoledDark = false;
                    }

                    return ValueListenableBuilder<AutoBackupState>(
                      valueListenable: AutoBackup.state,
                      builder: (context, auto, _) => SettingsList(
                        contentPadding: const EdgeInsets.only(top: 10),
                        darkTheme: SettingsThemeData(
                          settingsListBackground: amoledDark
                              ? Colors.black
                              : Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerLowest,
                        ),
                        lightTheme: SettingsThemeData(
                          settingsListBackground: Theme.of(context)
                              .colorScheme
                              .surfaceContainerLowest,
                        ),
                        sections: [
                          _buildBackupSection(context, auto),
                          SettingsSection(
                            title: Text(
                              LocaleKeys.csv.tr(),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            tiles: <SettingsTile>[
                              _buildExportAsCSV(),
                              _buildImportCSV(),
                              _buildImportGoodreadsCSV(),
                              _buildImportBookwyrmCSV(),
                              _buildImportStoryGraphCSV(),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              BlocBuilder<MigrationV1ToV2Bloc, MigrationV1ToV2State>(
                builder: (context, migrationState) {
                  if (migrationState is MigrationOnging) {
                    return MigrationNotification(
                      done: migrationState.done,
                      total: migrationState.total,
                    );
                  } else if (migrationState is MigrationFailed) {
                    return MigrationNotification(
                      error: migrationState.error,
                    );
                  } else if (migrationState is MigrationSucceded) {
                    return const MigrationNotification(
                      success: true,
                    );
                  }

                  return const SizedBox();
                },
              ),
            ],
          ),
        );
      }),
    );
  }

  SettingsTile _buildV1ToV2Migration(BuildContext context) {
    return SettingsTile(
      title: Text(
        LocaleKeys.migration_v1_to_v2_retrigger.tr(),
        style: TextStyle(
          fontSize: 16,
          color: widget.autoMigrationV1ToV2
              ? Theme.of(context).colorScheme.primary
              : null,
        ),
      ),
      leading: FaIcon(
        FontAwesomeIcons.wrench,
        color: widget.autoMigrationV1ToV2
            ? Theme.of(context).colorScheme.primary
            : null,
      ),
      description: Text(
        LocaleKeys.migration_v1_to_v2_retrigger_description.tr(),
        style: TextStyle(
          color: widget.autoMigrationV1ToV2
              ? Theme.of(context).colorScheme.primary
              : null,
        ),
      ),
      onPressed: (context) {
        showDialog(
          context: context,
          builder: (context) {
            return buildPlatformSpecificAlertDialog(
              title: Text(
                LocaleKeys.are_you_sure.tr(),
              ),
              content: Text(
                LocaleKeys.restore_backup_alert_content.tr(),
              ),
              actionsAlignment: MainAxisAlignment.spaceBetween,
              actions: [
                FilledButton.tonal(
                  onPressed: () {
                    _startMigratingV1ToV2();
                    Navigator.of(context).pop();
                  },
                  child: Text(LocaleKeys.yes.tr()),
                ),
                FilledButton.tonal(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(LocaleKeys.no.tr()),
                ),
              ],
            );
          },
        );
      },
    );
  }

  SettingsTile _buildRestoreBackup(BuildContext builderContext) {
    return SettingsTile(
      title: Text(
        LocaleKeys.restore_backup.tr(),
        style: const TextStyle(
          fontSize: 16,
        ),
      ),
      leading: (_active == _Task.restore)
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(),
            )
          : const FaIcon(FontAwesomeIcons.arrowUpFromBracket),
      description: Text(
        '${LocaleKeys.restore_backup_description_1.tr()}\n${LocaleKeys.restore_backup_description_2.tr()}',
      ),
      onPressed: (context) {
        showDialog(
          context: context,
          builder: (context) {
            final actions = [
              Platform.isIOS
                  ? CupertinoDialogAction(
                      onPressed: () {
                        _run(builderContext, _Task.restore);
                        Navigator.of(context).pop();
                      },
                      child: Text(LocaleKeys.yes.tr()),
                    )
                  : FilledButton.tonal(
                      onPressed: () {
                        _run(builderContext, _Task.restore);
                        Navigator.of(context).pop();
                      },
                      child: Text(LocaleKeys.yes.tr()),
                    ),
              Platform.isIOS
                  ? CupertinoDialogAction(
                      isDefaultAction: true,
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(LocaleKeys.no.tr()),
                    )
                  : FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(LocaleKeys.no.tr()),
                    ),
            ];
            return Builder(
              builder: (context) => buildPlatformSpecificAlertDialog(
                  title: Text(LocaleKeys.are_you_sure.tr()),
                  content: Text(LocaleKeys.restore_backup_alert_content.tr()),
                  actions: actions,
                  actionsAlignment: MainAxisAlignment.spaceBetween),
            );
          },
        );
      },
    );
  }

  SettingsTile _buildShareBackup() {
    return SettingsTile(
      title: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: Text(
          LocaleKeys.create_cloud_backup.tr(),
          style: const TextStyle(
            fontSize: 16,
          ),
        ),
      ),
      leading: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: (_active == _Task.share)
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(),
              )
            : const Icon(Icons.ios_share_rounded),
      ),
      description: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: Text(
          [
            LocaleKeys.create_cloud_backup_description.tr(),
            lastBackupText(),
          ].join('\n'),
        ),
      ),
      onPressed: (context) => _run(context, _Task.share),
    );
  }

  SettingsTile _buildCreateLocalBackup() {
    return SettingsTile(
      title: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: Text(
          LocaleKeys.create_local_backup.tr(),
          style: const TextStyle(
            fontSize: 16,
          ),
        ),
      ),
      leading: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: (_active == _Task.save)
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(),
              )
            : const Icon(Icons.save_alt_rounded),
      ),
      description: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: Text(
          LocaleKeys.create_local_backup_description.tr(),
        ),
      ),
      onPressed: (context) => _run(context, _Task.save),
    );
  }

  SettingsTile _buildExportAsCSV() {
    return SettingsTile(
      title: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: Text(
          LocaleKeys.export_csv.tr(),
          style: const TextStyle(
            fontSize: 16,
          ),
        ),
      ),
      leading: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: (_active == _Task.exportCsv)
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(),
              )
            : const FaIcon(FontAwesomeIcons.fileCsv),
      ),
      description: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: Text(
          LocaleKeys.export_csv_description_1.tr(),
        ),
      ),
      onPressed: (context) => _run(context, _Task.exportCsv),
    );
  }

  SettingsTile _buildImportGoodreadsCSV() {
    return SettingsTile(
      title: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: Text(
          LocaleKeys.import_goodreads_csv.tr(),
          style: const TextStyle(
            fontSize: 16,
          ),
        ),
      ),
      leading: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: (_active == _Task.goodreads)
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(),
              )
            : const FaIcon(FontAwesomeIcons.g),
      ),
      onPressed: (context) => _run(context, _Task.goodreads),
    );
  }

  SettingsTile _buildImportBookwyrmCSV() {
    return SettingsTile(
      title: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: Text(
          LocaleKeys.import_bookwyrm_csv.tr(),
          style: const TextStyle(
            fontSize: 16,
          ),
        ),
      ),
      leading: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: (_active == _Task.bookwyrm)
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(),
              )
            : const FaIcon(FontAwesomeIcons.b),
      ),
      onPressed: (context) => _run(context, _Task.bookwyrm),
    );
  }

  SettingsTile _buildImportStoryGraphCSV() {
    return SettingsTile(
      title: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: Text(
          LocaleKeys.import_storygraph_csv.tr(),
          style: const TextStyle(
            fontSize: 16,
          ),
        ),
      ),
      leading: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: (_active == _Task.storyGraph)
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(),
              )
            : const FaIcon(FontAwesomeIcons.s),
      ),
      onPressed: (context) => _run(context, _Task.storyGraph),
    );
  }

  SettingsTile _buildImportCSV() {
    return SettingsTile(
      title: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: Text(
          LocaleKeys.import_csv.tr(),
          style: const TextStyle(
            fontSize: 16,
          ),
        ),
      ),
      leading: Opacity(
        opacity: (Platform.isAndroid || Platform.isIOS) ? 1.0 : 0.5,
        child: (_active == _Task.openreads)
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(),
              )
            : Image.asset(
                // the CSV files of Openreads, which this app is built on
                'assets/icons/openreads_logo.png',
                width: 24,
                height: 24,
              ),
      ),
      onPressed: (context) => _run(context, _Task.openreads),
    );
  }

  Future<void> _chooseFolder(BuildContext context) async {
    try {
      if (!await AutoBackup.choose() || !context.mounted) return;
      await AutoBackup.run(() => BackupExport.encodeAll(context));
    } catch (_) {
      BackupGeneral.showInfoSnackbar(LocaleKeys.internal_error.tr());
    }
  }

  // in a folder of the user's; there is no such a thing on iOS, where the
  // files of an app are gone with it
  List<AbstractSettingsTile> _buildAutoBackup(AutoBackupState auto) => [
        SettingsTile.switchTile(
          initialValue: auto.on,
          onToggle: (on) =>
              on ? _chooseFolder(this.context) : AutoBackup.turnOff(),
          leading: const Icon(Icons.history_rounded),
          title: Text(LocaleKeys.auto_backup.tr(),
              style: const TextStyle(fontSize: 16)),
          description: Text(
            auto.failed
                ? LocaleKeys.auto_backup_failed.tr(args: [auto.folderName])
                : auto.on
                    ? LocaleKeys.auto_backup_on.tr(args: [auto.folderName])
                    : LocaleKeys.auto_backup_off.tr(),
            style: auto.failed
                ? TextStyle(color: Theme.of(this.context).colorScheme.error)
                : null,
          ),
        ),
        if (auto.on)
          SettingsTile(
            leading: const Icon(Icons.folder_open_rounded),
            title: Text(LocaleKeys.auto_backup_folder.tr(),
                style: const TextStyle(fontSize: 16)),
            onPressed: _chooseFolder,
          ),
      ];

  AbstractSettingsSection _buildBackupSection(
      BuildContext context, AutoBackupState auto) {
    final listOfTiles = <AbstractSettingsTile>[
      if (Platform.isAndroid) ..._buildAutoBackup(auto),
      if (!Platform.isIOS) _buildCreateLocalBackup(),
      _buildShareBackup(),
      _buildRestoreBackup(context),
    ];

    //TODO: This should be removed in the future
    if (Platform.isAndroid) {
      listOfTiles.add(_buildV1ToV2Migration(context));
    }

    return SettingsSection(
      title: Text(
        LocaleKeys.openreads_backup.tr(),
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
      tiles: listOfTiles,
    );
  }
}
