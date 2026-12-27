import 'dart:io';

import 'package:anymex/database/isar_models/video.dart' as model;
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/anime/watch/controller/server_preference_helper.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/episodes_pane.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/watch_settings_pane.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/screens/anime/watch/player/base_player.dart';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

enum _QualityTab { servers, inbuilt }

enum _ServerTestState { testing, ok, failed }

typedef _ServerTestResult = ({
  _ServerTestState state,
  int? latencyMs,
  int? statusCode,
});

class SourcePopup extends StatelessWidget {
  final PlayerController controller;

  const SourcePopup({super.key, required this.controller});

  void _closePane() {
    controller.isSourcePaneOpened.value = false;
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() => EpisodeSidePane(
          isVisible: controller.isSourcePaneOpened.value,
          onOverlayTap: _closePane,
          child: _SourcePopupContent(
            controller: controller,
            onClose: _closePane,
          ),
        ));
  }
}

class _SourcePopupContent extends StatefulWidget {
  final PlayerController controller;
  final VoidCallback onClose;

  const _SourcePopupContent({
    required this.controller,
    required this.onClose,
  });

  @override
  State<_SourcePopupContent> createState() => _SourcePopupContentState();
}

class _SourcePopupContentState extends State<_SourcePopupContent> {
  _QualityTab _currentTab = _QualityTab.servers;

  String _serverKey(model.Video server) =>
      '${server.quality ?? ''}_${server.url ?? ''}';

  Future<void> _testAllServers(List<model.Video> servers) async {
    final isTestingAll = widget.controller.isTestingServers;
    final testResults = widget.controller.serverTestResults;
    if (isTestingAll.value || servers.isEmpty) return;

    isTestingAll.value = true;
    final initial =
        <String, ({int stateIndex, int? latencyMs, int? statusCode})>{};
    for (final server in servers) {
      initial[_serverKey(server)] = (
        stateIndex: _ServerTestState.testing.index,
        latencyMs: null,
        statusCode: null,
      );
    }
    testResults.assignAll(initial);

    await Future.wait([
      for (final server in servers) _testSingleServer(server),
    ]);

    isTestingAll.value = false;
  }

  Future<void> _testSingleServer(model.Video server) async {
    final result = await _probeServer(server);
    widget.controller.serverTestResults[_serverKey(server)] = (
      stateIndex: result.state.index,
      latencyMs: result.latencyMs,
      statusCode: result.statusCode,
    );
  }

  Future<_ServerTestResult> _probeServer(model.Video server) async {
    final rawUrl = server.url?.trim() ?? '';
    if (rawUrl.isEmpty) {
      return (state: _ServerTestState.failed, latencyMs: null, statusCode: null);
    }

    final uri = Uri.tryParse(rawUrl);
    if (uri == null || (!uri.hasScheme)) {
      final exists = File(rawUrl).existsSync();
      return (
        state: exists ? _ServerTestState.ok : _ServerTestState.failed,
        latencyMs: exists ? 0 : null,
        statusCode: null,
      );
    }
    if (uri.scheme == 'file') {
      final exists = File(uri.toFilePath()).existsSync();
      return (
        state: exists ? _ServerTestState.ok : _ServerTestState.failed,
        latencyMs: exists ? 0 : null,
        statusCode: null,
      );
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      return (state: _ServerTestState.failed, latencyMs: null, statusCode: null);
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6)
      ..badCertificateCallback = (_, __, ___) => true;

    final headers = server.headers ?? const <String, String>{};
    final stopwatch = Stopwatch()..start();

    try {
      Future<int> sendProbe(String method, {bool withRange = false}) async {
        final request = await client
            .openUrl(method, uri)
            .timeout(const Duration(seconds: 6));
        request.followRedirects = true;
        headers.forEach((k, v) {
          if (k.toLowerCase() != 'host') {
            request.headers.set(k, v);
          }
        });
        if (withRange) {
          request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-0');
        }
        final response =
            await request.close().timeout(const Duration(seconds: 6));
        final code = response.statusCode;
        await response.drain<void>().catchError((_) {});
        return code;
      }

      var statusCode = await sendProbe('HEAD');
      if (statusCode == 405 || statusCode == 403 || statusCode == 400) {
        statusCode = await sendProbe('GET', withRange: true);
      }

      stopwatch.stop();
      final isOk = statusCode >= 200 && statusCode < 400;
      return (
        state: isOk ? _ServerTestState.ok : _ServerTestState.failed,
        latencyMs: stopwatch.elapsedMilliseconds,
        statusCode: statusCode,
      );
    } catch (_) {
      stopwatch.stop();
      return (
        state: _ServerTestState.failed,
        latencyMs: null,
        statusCode: null,
      );
    } finally {
      client.close(force: true);
    }
  }

  Widget _buildTestButton(
    ColorScheme cs,
    ThemeData theme,
    List<model.Video> servers,
  ) {
    final isTesting = widget.controller.isTestingServers.value;
    return Material(
      color: cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isTesting ? null : () => _testAllServers(servers),
        child: SizedBox(
          height: 40,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isTesting)
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: cs.primary,
                    ),
                  )
                else
                  Icon(Icons.speed_rounded, size: 18, color: cs.primary),
                const SizedBox(width: 6),
                AnymeXText(
                  isTesting ? 'Testing' : 'Test',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: cs.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(
    ColorScheme cs,
    ThemeData theme,
    _ServerTestResult? result,
  ) {
    if (result == null) return const SizedBox.shrink();

    if (result.state == _ServerTestState.testing) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: cs.primary.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 11,
              height: 11,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: cs.primary,
              ),
            ),
            const SizedBox(width: 5),
            AnymeXText(
              'Testing',
              style: theme.textTheme.labelSmall?.copyWith(
                color: cs.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
    }

    if (result.state == _ServerTestState.ok) {
      final ms = result.latencyMs ?? 0;
      final badgeColor = ms < 500
          ? Colors.green
          : ms < 1500
              ? Colors.orange
              : Colors.deepOrange;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: badgeColor.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(10),
        ),
        child: AnymeXText(
          '${ms}ms',
          style: theme.textTheme.labelSmall?.copyWith(
            color: badgeColor,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      );
    }

    final errorLabel =
        result.statusCode != null ? 'Err ${result.statusCode}' : 'Failed';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: cs.error.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
      ),
      child: AnymeXText(
        errorLabel,
        style: theme.textTheme.labelSmall?.copyWith(
          color: cs.error,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final cs = theme.colorScheme;

    return Obx(() {
      final qualities = widget.controller.embeddedQuality.value
          .where((e) => e.height != null && e.width != null)
          .toList();
      final servers = widget.controller.episodeTracks.toList();
      final hasInbuilt = qualities.isNotEmpty;

      if (_currentTab == _QualityTab.inbuilt && !hasInbuilt) {
        _currentTab = _QualityTab.servers;
      }

      return WatchSettingsPane(
        title: context.l10n.qualitySettings,
        onClose: widget.onClose,
        actions: _currentTab == _QualityTab.servers &&
                (servers.isNotEmpty ||
                    widget.controller.isServerStreamLoading.value)
            ? [
                if (widget.controller.isServerStreamLoading.value)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: cs.primary,
                      ),
                    ),
                  ),
                if (servers.isNotEmpty) _buildTestButton(cs, theme, servers),
              ]
            : null,
        tabBar: _buildTabBar(cs, theme, hasInbuilt: hasInbuilt),
        child: switch (_currentTab) {
          _QualityTab.servers => _buildServersList(cs, theme),
          _QualityTab.inbuilt => _buildInbuiltList(cs, theme),
        },
      );
    });
  }

  Widget _buildTabBar(ColorScheme cs, ThemeData theme,
      {required bool hasInbuilt}) {
    final tabs = [context.l10n.servers, if (hasInbuilt) context.l10n.tabInbuilt];
    final icons = [Icons.dns_rounded, if (hasInbuilt) Icons.high_quality_rounded];
    final activeIndex = switch (_currentTab) {
      _QualityTab.servers => 0,
      _QualityTab.inbuilt => 1,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: AnymeXTabBar(
        selectTabs: tabs,
        selectedIndex: activeIndex,
        icons: icons,
        onTabSelected: (index) {
          setState(() {
            _currentTab = switch (index) {
              0 => _QualityTab.servers,
              _ => _QualityTab.inbuilt,
            };
          });
        },
      ),
    );
  }

  static const _clearSentinel = '__CLEAR_PREF__';

  List<String> _uniqueServerLabels(List<model.Video> servers) {
    final seen = <String>{};
    final labels = <String>[];
    for (final server in servers) {
      final label = ServerPreferenceHelper.savedValueFor(server);
      final normalized = ServerPreferenceHelper.normalizeLabel(label);
      if (normalized.isEmpty || !seen.add(normalized)) continue;
      labels.add(label);
    }
    return labels;
  }

  Widget _buildPreferenceBadge(
    ThemeData theme, {
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
      ),
      child: AnymeXText(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildPreferenceRow({
    required ColorScheme cs,
    required ThemeData theme,
    required IconData icon,
    required String label,
    required String valueText,
    required bool hasValue,
    required List<String> options,
    required String? currentValue,
    required String clearLabel,
    required ValueChanged<String?> onChanged,
  }) {
    final normalizedCurrent =
        ServerPreferenceHelper.normalizeLabel(currentValue);

    return PopupMenuButton<String>(
      tooltip: 'Choose $label server',
      color: cs.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: (selected) {
        if (selected == _clearSentinel) {
          onChanged(null);
        } else {
          onChanged(selected);
        }
      },
      itemBuilder: (context) => [
        for (final option in options)
          PopupMenuItem<String>(
            value: option,
            child: Row(
              children: [
                Expanded(
                  child: AnymeXText(
                    option,
                    maxLines: 1,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: ServerPreferenceHelper.normalizeLabel(option) ==
                              normalizedCurrent
                          ? cs.primary
                          : cs.onSurface,
                      fontWeight:
                          ServerPreferenceHelper.normalizeLabel(option) ==
                                  normalizedCurrent
                              ? FontWeight.w600
                              : FontWeight.w400,
                    ),
                  ),
                ),
                if (ServerPreferenceHelper.normalizeLabel(option) ==
                    normalizedCurrent) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.check_rounded, size: 18, color: cs.primary),
                ],
              ],
            ),
          ),
        if (hasValue) ...[
          const PopupMenuDivider(),
          PopupMenuItem<String>(
            value: _clearSentinel,
            child: Row(
              children: [
                Icon(Icons.close_rounded, size: 18, color: cs.error),
                const SizedBox(width: 8),
                AnymeXText(
                  clearLabel,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.error,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 46),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 18, color: hasValue ? cs.primary : cs.onSurfaceVariant),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnymeXText(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 1),
                    AnymeXText(
                      valueText,
                      maxLines: 1,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: hasValue ? cs.onSurface : cs.onSurfaceVariant,
                        fontWeight:
                            hasValue ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.unfold_more_rounded,
                size: 18,
                color: cs.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildServerPreferencesCard(
    ColorScheme cs,
    ThemeData theme,
    List<model.Video> servers,
  ) {
    final remember = widget.controller.rememberServerQuality.value;
    final defaultQuality = widget.controller.defaultServerQuality.value;
    final backupQuality = widget.controller.backupServerQuality.value;
    final options = _uniqueServerLabels(servers);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(18),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => widget.controller.setRememberServerQuality(!remember),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    Icon(
                      remember
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_outline_rounded,
                      size: 18,
                      color: remember ? cs.primary : cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnymeXText(
                            'Remember default',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: cs.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          AnymeXText(
                            remember
                                ? 'Auto-pick saved server globally'
                                : 'Ask every time you open an episode',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Switch(
                      value: remember,
                      onChanged: widget.controller.setRememberServerQuality,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Divider(
            height: 1,
            thickness: 0.6,
            indent: 14,
            endIndent: 14,
            color: cs.onSurface.withValues(alpha: 0.08),
          ),
          _buildPreferenceRow(
            cs: cs,
            theme: theme,
            icon: Icons.star_outline_rounded,
            label: 'Default server',
            valueText: defaultQuality ?? 'First choice will be saved',
            hasValue: defaultQuality != null,
            options: options,
            currentValue: defaultQuality,
            clearLabel: 'Clear default',
            onChanged: widget.controller.setDefaultServerQuality,
          ),
          Divider(
            height: 1,
            thickness: 0.6,
            indent: 14,
            endIndent: 14,
            color: cs.onSurface.withValues(alpha: 0.08),
          ),
          _buildPreferenceRow(
            cs: cs,
            theme: theme,
            icon: Icons.swap_horiz_rounded,
            label: 'Backup server',
            valueText: backupQuality ?? 'None (ask if default fails)',
            hasValue: backupQuality != null,
            options: options,
            currentValue: backupQuality,
            clearLabel: 'Clear backup',
            onChanged: widget.controller.setBackupServerQuality,
          ),
        ],
      ),
    );
  }

  Widget _buildServersList(ColorScheme cs, ThemeData theme) {
    return Obx(() {
      final servers = widget.controller.episodeTracks.toList();
      final selectedServer = widget.controller.selectedVideo.value;
      final defaultQuality = widget.controller.defaultServerQuality.value;
      final backupQuality = widget.controller.backupServerQuality.value;
      final resultsSnapshot =
          Map<String, ({int stateIndex, int? latencyMs, int? statusCode})>.from(
        widget.controller.serverTestResults,
      );

      if (servers.isEmpty) {
        return _buildEmpty(
            cs, theme, Icons.dns_rounded, 'No servers available');
      }

      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        physics: const BouncingScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildServerPreferencesCard(cs, theme, servers),
            AnymeXTileBuilder<model.Video>(
              items: servers,
              selectedItem: selectedServer,
              getTitle: (server) => server.quality ?? 'Auto',
              getSubtitleWidget: (server) {
                final raw = resultsSnapshot[_serverKey(server)];
                final _ServerTestResult? result = raw == null
                    ? null
                    : (
                        state: _ServerTestState.values[raw.stateIndex],
                        latencyMs: raw.latencyMs,
                        statusCode: raw.statusCode,
                      );
                final isDefault = defaultQuality != null &&
                    ServerPreferenceHelper.matchesLabel(server, defaultQuality);
                final isBackup = backupQuality != null &&
                    ServerPreferenceHelper.matchesLabel(server, backupQuality);
                return Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AnymeXText(
                      'Server',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    if (isDefault)
                      _buildPreferenceBadge(
                        theme,
                        label: context.l10n.defaultLabel,
                        color: cs.primary,
                      ),
                    if (isBackup)
                      _buildPreferenceBadge(
                        theme,
                        label: 'Backup',
                        color: cs.secondary,
                      ),
                    if (result != null) _buildStatusBadge(cs, theme, result),
                  ],
                );
              },
              getIcon: (server) => Icons.dns_rounded,
              onItemPressed: (server) {
                widget.controller.setServerTrack(server);
              },
              lazy: false,
            ),
          ],
        ),
      );
    });
  }

  Widget _buildInbuiltList(ColorScheme cs, ThemeData theme) {
    return Obx(() {
      final qualities = widget.controller.embeddedQuality.value
          .where((e) => e.height != null && e.width != null)
          .toList();
      final selected = widget.controller.selectedQualityTrack.value;

      if (qualities.isEmpty) {
        return _buildEmpty(
            cs, theme, Icons.high_quality_rounded, context.l10n.noQualityTracks);
      }

      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: AnymeXTileBuilder<VideoTrack>(
          items: qualities,
          selectedItem: selected,
          getTitle: (track) => '${track.height}p',
          getSubtitle: (track) => context.l10n.embeddedQuality,
          getIcon: (track) => Icons.high_quality_rounded,
          onItemPressed: (track) {
            widget.controller.setVideoTrack(track);
            widget.controller.selectedQualityTrack.value = track;
          },
          lazy: true,
        ),
      );
    });
  }

  Widget _buildEmpty(
      ColorScheme cs, ThemeData theme, IconData icon, String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 48, color: cs.onSurface.withOpacity(0.3)),
          const SizedBox(height: 16),
          AnymeXText(
            message,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: cs.onSurface.withOpacity(0.5),
            ),
          ),
        ],
      ),
    );
  }
}
