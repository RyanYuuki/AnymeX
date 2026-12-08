import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/l10n/locale_controller.dart';
import 'package:anymex/screens/settings/sub_settings/settings_episode_metadata.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_badge.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class SettingsCommon extends StatefulWidget {
  const SettingsCommon({super.key});

  @override
  State<SettingsCommon> createState() => _SettingsCommonState();
}

class _SettingsCommonState extends State<SettingsCommon> {
  final settings = Get.find<Settings>();

  late bool hideAdultContent = General.hideAdultContent.get<bool>(true);
  late bool unifiedLibrary = General.unifiedLibrary.get<bool>(false);

  @override
  Widget build(BuildContext context) {
    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.contentPreferences,
      body: Builder(
        builder: (ctx) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16.0,
            AnymeXHeaderScope.of(ctx),
            16.0,
            30.0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnymeXSectionBuilder(
                title: context.l10n.libraryContentSafety,
                children: [
                  Obx(() {
                    final localeController = Get.find<LocaleController>();
                    return AnymeXTile(
                      icon: Icons.language_rounded,
                      title: context.l10n.labelLanguage,
                      badge: AnymeXBadge.newBadge(context),
                      subtitle:
                          '${localeController.currentLanguageNativeName} (${localeController.currentLanguageName})',
                      onTap: () => _showLanguageDialog(context),
                    );
                  }),
                  AnymeXTile(
                    icon: Icons.subtitles_outlined,
                    title: context.l10n.episodeMetadata,
                    badge: AnymeXBadge.newBadge(context),
                    subtitle: context.l10n.configureAnizipKitsuSimklAnilist,
                    onTap: () => navigate(() => const SettingsEpisodeMetadata()),
                  ),
                  AnymeXTile.toggle(
                    icon: Icons.collections_bookmark_rounded,
                    title: context.l10n.unifiedLibrary,
                    subtitle: context.l10n.ifEnabledAllLibraryItemsWill,
                    value: unifiedLibrary,
                    onChanged: (e) {
                      setState(() {
                        unifiedLibrary = e;
                        General.unifiedLibrary.set(e);
                      });
                    },
                  ),
                  AnymeXTile.toggle(
                    icon: Icons.play_disabled_rounded,
                    title: context.l10n.hideAdultContent,
                    subtitle: context.l10n.ifEnabledYouWillNotGet,
                    value: hideAdultContent,
                    onChanged: (e) {
                      setState(() {
                        hideAdultContent = e;
                        General.hideAdultContent.set(e);
                      });
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showLanguageDialog(BuildContext context) {
    final localeController = Get.find<LocaleController>();
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AnymeXDialog(
            title: context.l10n.labelLanguage,
            showCancelButton: false,
            confirmText: context.l10n.actionClose,
            onConfirm: () {},
            contentWidget: AnymeXTileBuilder<LanguageOption>(
              items: LocaleController.supportedLanguages,
              isSelected: (opt) =>
                  opt.locale.languageCode ==
                  localeController.currentLocale.value.languageCode,
              isRadio: true,
              getTitle: (opt) => opt.nativeName,
              getSubtitle: (opt) => opt.name,
              onItemPressed: (opt) {
                localeController.changeLocale(opt.locale);
                setDialogState(() {});
                Navigator.pop(context);
              },
            ),
          );
        },
      ),
    );
  }
}
