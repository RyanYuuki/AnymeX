import 'dart:io';

import 'package:anymex/database/isar_models/video.dart' as model;
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/screens/anime/watch/controller/player_controller.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/episodes_pane.dart';
import 'package:anymex/screens/anime/watch/controls/widgets/watch_settings_pane.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/screens/anime/watch/player/base_player.dart';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';

import 'package:anymex/utils/theme_extensions.dart';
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
                    child: AnymeXProgressIndicator(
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
          color: cs.primary.opaque(0.14, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 11,
              height: 11,
              child: AnymeXProgressIndicator(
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
          color: badgeColor.opaque(0.16, iReallyMeanIt: true),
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
        color: cs.error.opaque(0.16, iReallyMeanIt: true),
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
                      child: AnymeXProgressIndicator(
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

  Widget _buildServersList(ColorScheme cs, ThemeData theme) {
    return Obx(() {
      final servers = widget.controller.episodeTracks;
      final selectedServer = widget.controller.selectedVideo.value;
      final resultsSnapshot = Map<String, ({int stateIndex, int? latencyMs, int? statusCode})>.from(
        widget.controller.serverTestResults,
      );

      if (servers.isEmpty) {
        return _buildEmpty(
            cs, theme, Icons.dns_rounded, 'No servers available');
      }

      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: AnymeXTileBuilder<model.Video>(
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
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnymeXText(
                  'Server',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                if (result != null) ...[
                  const SizedBox(width: 8),
                  _buildStatusBadge(cs, theme, result),
                ],
              ],
            );
          },
          getIcon: (server) => Icons.dns_rounded,
          onItemPressed: (server) {
            widget.controller.setServerTrack(server);
          },
          lazy: true,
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
          Icon(icon, size: 48, color: cs.onSurface.opaque(0.3, iReallyMeanIt: true)),
          const SizedBox(height: 16),
          AnymeXText(
            message,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: cs.onSurface.opaque(0.5, iReallyMeanIt: true),
            ),
          ),
        ],
      ),
    );
  }
}
