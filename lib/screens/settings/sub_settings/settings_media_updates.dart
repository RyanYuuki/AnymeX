import 'package:anymex/services/media_subscription_service.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class SettingsMediaUpdates extends StatelessWidget {
  const SettingsMediaUpdates({super.key});

  static void push(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SettingsMediaUpdates()),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<MediaSubscriptionService>()) {
      Get.put(MediaSubscriptionService(), permanent: true);
    }
    final svc = Get.find<MediaSubscriptionService>();
    final colorScheme = context.colors;

    return AnymeXScaffold(
      showHeader: true,
      headerTitle: 'New Episode Alerts',
      body: Obx(() {
        final settings = svc.settings.value;
        final grouped = svc.groupedBySource();
        final sourceNames = grouped.keys.toList()..sort();

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 120, 16, 24),
          children: [
            AnymeXText('Alerts', size: 14, variant: TextVariant.bold, color: colorScheme.primary),
            const SizedBox(height: 8),
            SwitchListTile(
              title: const Text('Enable alerts'),
              value: settings.enabled,
              onChanged: (v) => svc.updateSettings(settings.copyWith(enabled: v)),
            ),
            SwitchListTile(
              title: const Text('Anime alerts'),
              value: settings.anime,
              onChanged: (v) => svc.updateSettings(settings.copyWith(anime: v)),
            ),
            SwitchListTile(
              title: const Text('Manga alerts'),
              value: settings.manga,
              onChanged: (v) => svc.updateSettings(settings.copyWith(manga: v)),
            ),
            SwitchListTile(
              title: const Text('Novel alerts'),
              value: settings.novel,
              onChanged: (v) => svc.updateSettings(settings.copyWith(novel: v)),
            ),
            ListTile(
              title: const Text('Check interval'),
              subtitle: Text(settings.intervalHours == 0 ? 'Manual only' : 'Every ${settings.intervalHours} hours'),
              trailing: DropdownButton<int>(
                value: settings.intervalHours,
                items: const [
                  DropdownMenuItem(value: 0, child: Text('Manual')),
                  DropdownMenuItem(value: 6, child: Text('6h')),
                  DropdownMenuItem(value: 12, child: Text('12h')),
                  DropdownMenuItem(value: 24, child: Text('24h')),
                ],
                onChanged: (v) {
                  if (v != null) svc.updateSettings(settings.copyWith(intervalHours: v));
                },
              ),
            ),
            ListTile(
              title: const Text('Check now'),
              subtitle: Text(settings.lastCheckedAt == null
                  ? 'Never checked'
                  : 'Last checked: ${DateTime.fromMillisecondsSinceEpoch(settings.lastCheckedAt!)}'),
              trailing: svc.isChecking.value
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh_rounded),
              onTap: svc.checkNow,
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                AnymeXText('Subscriptions', size: 14, variant: TextVariant.bold, color: colorScheme.primary),
                if (svc.subscriptions.isNotEmpty)
                  TextButton(
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Remove all subscriptions?'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
                          ],
                        ),
                      );
                      if (ok == true) svc.removeAll();
                    },
                    child: const Text('Remove all'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (svc.subscriptions.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: AnymeXText(
                  'No subscriptions. Tap the bell on a title to get notified.',
                  size: 13,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            for (final sourceName in sourceNames) ...[
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: AnymeXText(
                        '$sourceName (${grouped[sourceName]!.length})',
                        size: 13,
                        variant: TextVariant.semiBold,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove all from source',
                      onPressed: () {
                        final sourceId = grouped[sourceName]!.first.sourceId;
                        if (sourceId != null) svc.removeForSource(sourceId);
                      },
                      icon: Icon(Icons.delete_outline_rounded, color: colorScheme.error),
                    ),
                  ],
                ),
              ),
              ...grouped[sourceName]!.map((sub) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ListTile(
                      leading: sub.cover.isNotEmpty
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: Image.network(sub.cover, width: 40, height: 56, fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Icon(Icons.image_outlined, color: colorScheme.onSurfaceVariant)),
                            )
                          : Icon(Icons.image_outlined, color: colorScheme.onSurfaceVariant),
                      title: Text(sub.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${sub.mediaType}${sub.lastError != null ? ' • ${sub.lastError}' : ''}',
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () => svc.removeByKey(sub.key),
                      ),
                    ),
                  )),
            ],
          ],
        );
      }),
    );
  }
}
