import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/database/data_keys/keys.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/helper/tv_wrapper.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:url_launcher/url_launcher.dart';

void showDiscordJoinDialog(BuildContext context) {
  final settings = Get.find<Settings>();

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (dialogCtx) {
      return StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          return PopScope(
            canPop: false,
            child: AnymeXDialog(
              title: context.l10n.discordTakenDown,
              forceAction: true,
              showCancelButton: false,
              confirmText: context.l10n.okay,
              isConfirmEnabled: true,
              onConfirm: () {},
              contentWidget: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnymeXText(
                    context.l10n.welcomeDiscordMovedUnlocked,
                    size: 14,
                    color: context.colors.onSurfaceVariant,
                    textAlign: TextAlign.center,
                    maxLines: 999,
                  ),
                  const SizedBox(height: 20),
                  AnymexOnTap(
                    onTap: () async {
                      General.hasJoinedNewDiscord.set(true);
                      final url = settings.discordUrl.value;
                      await launchUrl(
                        Uri.parse(url),
                        mode: LaunchMode.externalApplication,
                      );
                      KvHelper.set('anymex_discord_notice_unlocked', true);
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 16,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF5865F2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            HugeIcons.strokeRoundedDiscord,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          AnymeXText(
                            context.l10n.joinNewDiscord,
                            color: Colors.white,
                            variant: TextVariant.bold,
                            size: 13,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  AnymexOnTap(
                    onTap: () async {
                      final url = settings.telegramUrl.value;
                      await launchUrl(
                        Uri.parse(url),
                        mode: LaunchMode.externalApplication,
                      );
                      KvHelper.set('anymex_discord_notice_unlocked', true);
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 16,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0088CC),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            HugeIcons.strokeRoundedTelegram,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          AnymeXText(
                            context.l10n.joinTelegramChannel,
                            color: Colors.white,
                            variant: TextVariant.bold,
                            size: 13,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
