import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:openreads/core/helpers/backup/backup_general.dart';
import 'package:openreads/core/helpers/backup/backup_import.dart';
import 'package:openreads/core/helpers/backup/csv_import_bookwyrm.dart';
import 'package:openreads/core/helpers/backup/csv_import_storygraph.dart';
import 'package:openreads/core/helpers/backup/csv_import_goodreads.dart';
import 'package:openreads/core/helpers/backup/csv_import_openreads.dart';
import 'package:openreads/core/themes/app_theme.dart';
import 'package:openreads/logic/bloc/migration_v1_to_v2_bloc/migration_v1_to_v2_bloc.dart';
import 'package:openreads/generated/locale_keys.g.dart';
import 'package:openreads/logic/bloc/theme_bloc/theme_bloc.dart';
import 'package:openreads/logic/bloc/welcome_bloc/welcome_bloc.dart';
import 'package:openreads/logic/ja/release_notes.dart';
import 'package:openreads/ui/home_screen/home_screen.dart';
import 'package:openreads/ui/welcome_screen/widgets/widgets.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  @override
  void initState() {
    super.initState();
    // all is new to who begins, so nothing is told as new
    ReleaseNotes.markSeen();
  }

  final _controller = PageController();
  bool preparationTriggered = false;

  bool _checkIfMigrationIsOngoing() {
    if (context.read<MigrationV1ToV2Bloc>().state is MigrationOnging) {
      return true;
    } else {
      return false;
    }
  }

  _setWelcomeState() {
    BlocProvider.of<WelcomeBloc>(context).add(
      const ChangeWelcomeEvent(showWelcome: false),
    );
  }

  _moveToBooksScreen() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const HomeScreen()),
      (Route<dynamic> route) => false,
    );
  }

  bool _bringing = false;

  /// Books brought from elsewhere. The welcome is over only when there
  /// were some: closing the picker leaves the choice for the next time.
  Future<void> _bring(
    Future<bool> Function(BuildContext context) bring, {
    required Future<bool> Function(BuildContext context) legacy,
  }) async {
    if (_bringing || _checkIfMigrationIsOngoing()) return;
    _bringing = true;
    // this screen may be gone when the books are there
    final welcome = context.read<WelcomeBloc>();
    try {
      final old = Platform.isAndroid &&
          (await DeviceInfoPlugin().androidInfo).version.sdkInt < 30;
      if (!mounted) return;
      if (old) {
        final granted = await BackupGeneral.requestStoragePermission(context);
        if (!granted || !mounted) return;
      }
      if (await (old ? legacy : bring)(context)) {
        welcome.add(const ChangeWelcomeEvent(showWelcome: false));
      }
    } finally {
      _bringing = false;
    }
  }

  Future<void> _restoreBackup() => _bring(BackupImport.restoreLocalBackup,
      legacy: BackupImport.restoreLocalBackupLegacyStorage);

  Future<void> _import(
    Future<bool> Function(BuildContext context) bring, {
    required Future<bool> Function(BuildContext context) legacy,
  }) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      BackupGeneral.showInfoSnackbar(
        LocaleKeys.action_not_supported_on_platform_error.tr(),
      );
      return;
    }
    await _bring(bring, legacy: legacy);
  }

  Future<void> _importOpenreadsCsv() => _import(CSVImportOpenreads.importCSV,
      legacy: CSVImportOpenreads.importCSVLegacyStorage);

  Future<void> _importGoodreadsCsv() => _import(CSVImportGoodreads.importCSV,
      legacy: CSVImportGoodreads.importCSVLegacyStorage);

  Future<void> _importBookwyrmCsv() => _import(CSVImportBookwyrm.importCSV,
      legacy: CSVImportBookwyrm.importCSVLegacyStorage);

  Future<void> _importStoryGraphCsv() => _import(CSVImportStoryGraph.importCSV,
      legacy: CSVImportStoryGraph.importCSVLegacyStorage);

  _skipImportingBooks() {
    if (_checkIfMigrationIsOngoing()) return;

    _setWelcomeState();
    _moveToBooksScreen();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ThemeBloc, ThemeState>(
      builder: (context, state) {
        if (state is SetThemeState) {
          AppTheme.init(state, context);

          return Scaffold(
            appBar: AppBar(
              automaticallyImplyLeading: false,
            ),
            body: SafeArea(
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                          child: Text(
                            LocaleKeys.welcome_1.tr(),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Expanded(
                    child: PageView(
                      controller: _controller,
                      children: [
                        WelcomePageText(
                          descriptions: [
                            LocaleKeys.welcome_1_description_1.tr(),
                            LocaleKeys.welcome_1_description_2.tr(),
                          ],
                          image: Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              color: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer
                                  .withAlpha(15),
                            ),
                            child: Image.asset(
                              'assets/icons/icon_cropped.png',
                              width: MediaQuery.of(context).size.width * 0.25,
                              height: MediaQuery.of(context).size.width * 0.25,
                            ),
                          ),
                        ),
                        WelcomePageText(
                          descriptions: [
                            LocaleKeys.welcome_2_description_1.tr(),
                            LocaleKeys.welcome_2_description_2.tr(),
                          ],
                          image: FaIcon(
                            FontAwesomeIcons.chartSimple,
                            size: 60,
                            color: Theme.of(
                              context,
                            ).colorScheme.primaryContainer,
                          ),
                        ),
                        WelcomePageText(
                          descriptions: [
                            LocaleKeys.welcome_3_description_1.tr(),
                            LocaleKeys.welcome_3_description_2.tr(),
                            LocaleKeys.welcome_3_description_3.tr(),
                          ],
                          image: FaIcon(
                            FontAwesomeIcons.code,
                            size: 60,
                            color: Theme.of(
                              context,
                            ).colorScheme.primaryContainer,
                          ),
                        ),
                        WelcomePageChoices(
                          restoreBackup: _restoreBackup,
                          importOpenreadsCsv: _importOpenreadsCsv,
                          importGoodreadsCsv: _importGoodreadsCsv,
                          importBookwyrmCsv: _importBookwyrmCsv,
                          importStoryGraphCsv: _importStoryGraphCsv,
                          skipImportingBooks: _skipImportingBooks,
                        ),
                      ],
                    ),
                  ),
                  SmoothPageIndicator(
                    controller: _controller,
                    count: 4,
                    effect: ExpandingDotsEffect(
                      activeDotColor:
                          Theme.of(context).colorScheme.primaryContainer,
                      dotColor: Theme.of(context).colorScheme.surfaceContainer,
                      dotHeight: 12,
                      dotWidth: 12,
                    ),
                    onDotClicked: (index) {
                      _controller.animateToPage(
                        index,
                        duration: const Duration(milliseconds: 500),
                        curve: Curves.ease,
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                  BlocBuilder<MigrationV1ToV2Bloc, MigrationV1ToV2State>(
                    builder: (context, migrationState) {
                      if (migrationState is MigrationNotStarted) {
                        BlocProvider.of<MigrationV1ToV2Bloc>(context).add(
                          StartMigration(context: context),
                        );
                      } else if (migrationState is MigrationOnging) {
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
                  SizedBox(height: MediaQuery.of(context).padding.bottom),
                ],
              ),
            ),
          );
        } else {
          return const SizedBox();
        }
      },
    );
  }
}
