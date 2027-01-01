import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/l10n/locale_controller.dart';
import 'package:anymex/screens/library/controller/library_controller.dart';
import 'package:anymex/screens/settings/sub_settings/settings_episode_metadata.dart';
import 'package:anymex/services/translation_service.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_badge.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/common/translation_language_picker.dart';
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
  late bool unifiedLibrary = General.unifiedLibrary.get<bool>(true);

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
                      onTap: () => showAppLanguageDialog(context),
                    );
                  }),
                  AnymeXTile(
                    icon: Icons.translate_rounded,
                    title: context.l10n.translateTo,
                    subtitle: TranslationService.targetLanguage.isEmpty
                        ? context.l10n.offTapToChooseLanguage
                        : TranslationService.languageName(
                            TranslationService.targetLanguage),
                    onTap: () async {
                      final picked =
                          await showTranslationLanguagePicker(context);
                      if (picked != null && mounted) setState(() {});
                    },
                  ),
                  if (TranslationService.targetLanguage.isNotEmpty) ...[
                    AnymeXTile.toggle(
                      icon: Icons.auto_awesome_rounded,
                      title: context.l10n.autoTranslate,
                      subtitle: context.l10n.autoTranslateDesc,
                      value: TranslationService.autoTranslateDescriptions,
                      onChanged: (v) {
                        TranslationService.setAutoTranslateDescriptions(v);
                        setState(() {});
                      },
                    ),
                    if (TranslationService.autoTranslateDescriptions) ...[
                      AnymeXTile.toggle(
                        icon: Icons.movie_outlined,
                        title: context.l10n.autoTranslateMediaDescriptions,
                        subtitle:
                            context.l10n.autoTranslateMediaDescriptionsDesc,
                        value: TranslationService.autoTranslateMedia,
                        onChanged: (v) {
                          TranslationService.setAutoTranslateMedia(v);
                          setState(() {});
                        },
                      ),
                      AnymeXTile.toggle(
                        icon: Icons.person_outline_rounded,
                        title: context.l10n.autoTranslateCharacterBios,
                        subtitle:
                            context.l10n.autoTranslateCharacterBiosDesc,
                        value: TranslationService.autoTranslateCharacterBio,
                        onChanged: (v) {
                          TranslationService.setAutoTranslateCharacterBio(v);
                          setState(() {});
                        },
                      ),
                      AnymeXTile.toggle(
                        icon: Icons.badge_outlined,
                        title: context.l10n.autoTranslateProfileBios,
                        subtitle:
                            context.l10n.autoTranslateProfileBiosDesc,
                        value: TranslationService.autoTranslateProfileBio,
                        onChanged: (v) {
                          TranslationService.setAutoTranslateProfileBio(v);
                          setState(() {});
                        },
                      ),
                      AnymeXTile.toggle(
                        icon: Icons.comment_outlined,
                        title: context.l10n.autoTranslateComments,
                        subtitle: context.l10n.autoTranslateCommentsDesc,
                        value: TranslationService.autoTranslateComments,
                        onChanged: (v) {
                          TranslationService.setAutoTranslateComments(v);
                          setState(() {});
                        },
                      ),
                    ],
                  ],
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
                      if (Get.isRegistered<LibraryController>()) {
                        Get.find<LibraryController>().refreshFromDatabase();
                      }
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
              const SizedBox(height: 16),
              AnymeXSectionBuilder(
                title: 'Lists & Grouping',
                children: [
                  AnymeXTile.pills<int>(
                    icon: Icons.view_module_rounded,
                    title: 'Episode Chunk Size',
                    subtitle: 'How episodes are grouped into range tabs',
                    value: settings.episodeChunkSize,
                    options: const [0, 12, 25, 50, 75, 100, -1],
                    optionLabelTransformer: (v) => switch (v) {
                      0 => 'Auto',
                      -1 => 'All',
                      _ => '$v',
                    },
                    wrap: true,
                    expand: false,
                    onChanged: (v) {
                      settings.episodeChunkSize = v;
                      setState(() {});
                    },
                  ),
                  AnymeXTile.pills<int>(
                    icon: Icons.view_module_outlined,
                    title: 'Chapter Chunk Size',
                    subtitle:
                        'How manga & novel chapters are grouped into ranges',
                    value: settings.chapterChunkSize,
                    options: const [0, 12, 25, 50, 75, 100, -1],
                    optionLabelTransformer: (v) => switch (v) {
                      0 => 'Auto',
                      -1 => 'All',
                      _ => '$v',
                    },
                    wrap: true,
                    expand: false,
                    onChanged: (v) {
                      settings.chapterChunkSize = v;
                      setState(() {});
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

}

void showAppLanguageDialog(BuildContext context, {VoidCallback? onChanged}) {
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
              onChanged?.call();
              Navigator.pop(context);
            },
          ),
        );
      },
    ),
  );
}
