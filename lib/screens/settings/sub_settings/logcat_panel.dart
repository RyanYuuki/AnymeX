import 'dart:async';
import 'dart:io';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/services/logcat_recorder.dart';
import 'package:anymex/services/logcat_service.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class LogcatPanel extends StatefulWidget {
  final String searchQuery;
  final double topPadding;
  final String level;
  final bool live;
  final ValueChanged<Map<String, int>>? onCountsChanged;

  const LogcatPanel({
    super.key,
    required this.searchQuery,
    required this.topPadding,
    this.level = 'ALL',
    this.live = false,
    this.onCountsChanged,
  });

  @override
  LogcatPanelState createState() => LogcatPanelState();
}

class LogcatPanelState extends State<LogcatPanel> {
  static const _grantCommand =
      'adb root && adb shell pm grant com.ryan.anymex android.permission.READ_LOGS';

  LogcatStatus _status = const LogcatStatus(
    hasReadLogs: false,
    pid: 0,
    uid: 0,
    sdk: 0,
    isDebuggable: false,
  );
  LogcatResult? _result;
  bool _loading = true;
  bool _busy = false;
  bool _autoScroll = true;
  bool _reloading = false;
  Timer? _liveTimer;
  final ScrollController _scrollController = ScrollController();
  final Set<int> _expanded = <int>{};

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    reload();
    if (widget.live) _startLiveTimer();
  }

  @override
  void didUpdateWidget(LogcatPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.level != widget.level) {
      reload();
    }
    if (oldWidget.live != widget.live) {
      if (widget.live) {
        _startLiveTimer();
      } else {
        _stopLiveTimer();
      }
    }
  }

  @override
  void dispose() {
    _stopLiveTimer();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.offset;
    final isAtBottom = (maxScroll - currentScroll).abs() < 50;
    if (!isAtBottom && _autoScroll) {
      setState(() => _autoScroll = false);
    } else if (isAtBottom && !_autoScroll) {
      setState(() => _autoScroll = true);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  void _startLiveTimer() {
    _liveTimer?.cancel();
    _liveTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => reload(showLoading: false),
    );
  }

  void _stopLiveTimer() {
    _liveTimer?.cancel();
    _liveTimer = null;
  }

  Future<void> reload({bool showLoading = true}) async {
    if (!mounted || _reloading) return;
    _reloading = true;
    try {
      if (showLoading) {
        setState(() => _loading = true);
      }
      final result = await LogcatService.read(
        minLevel: widget.level == 'ALL' ? null : widget.level,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _status = result.status;
        _loading = false;
        if (showLoading) _expanded.clear();
      });
      _reportCounts();
      if (_autoScroll) _scrollToBottom();
      unawaited(LogcatRecorder.appendSnapshot(result.raw.split('\n')));
    } finally {
      _reloading = false;
    }
  }

  void _reportCounts() {
    final entries = _result?.entries ?? const <LogcatEntry>[];
    final counts = <String, int>{'ALL': entries.length};
    for (final entry in entries) {
      counts[entry.level] = (counts[entry.level] ?? 0) + 1;
    }
    widget.onCountsChanged?.call(counts);
  }

  List<LogcatEntry> get _visibleEntries {
    final entries = _result?.entries ?? const <LogcatEntry>[];
    final query = widget.searchQuery.toLowerCase().trim();
    if (query.isEmpty) return entries;
    return entries
        .where((e) =>
            e.message.toLowerCase().contains(query) ||
            e.tag.toLowerCase().contains(query) ||
            e.raw.toLowerCase().contains(query))
        .toList(growable: false);
  }

  Color _levelColor(String level, ThemeData theme) {
    return switch (level) {
      'E' || 'F' || 'A' => Colors.redAccent,
      'W' => Colors.orangeAccent,
      'I' => Colors.lightBlueAccent,
      'D' => theme.colorScheme.onSurfaceVariant,
      _ => theme.colorScheme.onSurfaceVariant.opaque(0.7, iReallyMeanIt: true),
    };
  }

  void _toast(String message) {
    if (!mounted) return;
    AnymeXToast.show(message: message);
  }

  Future<void> copyAll() async {
    final raw = _result?.raw ?? '';
    final emptyMessage = context.l10n.noLogsToCopy;
    final copiedMessage = context.l10n.logsCopiedToClipboard;
    if (raw.trim().isEmpty) {
      _toast(emptyMessage);
      return;
    }
    await Clipboard.setData(
        ClipboardData(text: LogcatService.redactSensitive(raw)));
    _toast(copiedMessage);
  }

  Future<void> shareAll() async {
    if (_busy) return;
    final raw = _result?.raw ?? '';
    final emptyMessage = context.l10n.noLogsAvailableToShare;
    final copiedMessage = context.l10n.logsCopiedToClipboard;
    if (raw.trim().isEmpty) {
      _toast(emptyMessage);
      return;
    }
    setState(() => _busy = true);
    try {
      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/anymex_logcat.txt');
      await file.writeAsString(LogcatService.redactSensitive(raw));
      if (Platform.isAndroid || Platform.isIOS) {
        await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
      } else {
        await Clipboard.setData(ClipboardData(text: await file.readAsString()));
        _toast(copiedMessage);
      }
    } catch (e) {
      if (mounted) _toast(context.l10n.logcatShareFailed('$e'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> clearBuffer() async {
    if (_busy) return;
    setState(() => _busy = true);
    final res = await LogcatService.clear();
    if (!mounted) return;
    setState(() => _busy = false);
    if (res['success'] == true) {
      _toast(context.l10n.logcatBufferCleared);
      await reload();
    } else {
      _toast(context.l10n
          .logcatClearFailed(res['error'] ?? 'permission denied'));
    }
  }

  void showGrantSheet() {
    final theme = Theme.of(context);
    final granted = _status.hasReadLogs;
    final exitsFuture = LogcatService.readProcessExits();
    AnymeXSheet(
      title: context.l10n.logcatGrantTitle,
      showDragHandle: true,
      contentWidget: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnymeXTile(
            icon: granted
                ? HugeIcons.strokeRoundedUserCheck01
                : HugeIcons.strokeRoundedSecurityLock,
            title: granted
                ? context.l10n.logcatSystemWide
                : context.l10n.logcatOwnProcess,
            subtitle: granted
                ? context.l10n.logcatReadingFullBuffer(_status.pid)
                : context.l10n.logcatOwnProcessLimited(_status.pid),
            showChevron: false,
            iconColor: granted ? Colors.greenAccent : Colors.orangeAccent,
          ),
          AnymeXText(
            context.l10n.logcatGrantExplanation,
            style: theme.textTheme.bodySmall,
            maxLines: null,
          ),
          const SizedBox(height: 12),
          AnymeXContainer(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            color: theme.colorScheme.surfaceContainerHighest.opaque(0.3),
            borderRadius: BorderRadius.circular(10),
            child: const AnymeXText(
              _grantCommand,
              style: TextStyle(fontFamily: 'monospace', fontSize: 11),
              maxLines: null,
            ),
          ),
          const SizedBox(height: 8),
          AnymeXTile(
            icon: HugeIcons.strokeRoundedCopy01,
            title: context.l10n.copyCommand,
            subtitle: context.l10n.copyAdbCommandToClipboard,
            onTap: () async {
              final copiedMessage = context.l10n.adbCommandCopied;
              await Clipboard.setData(const ClipboardData(text: _grantCommand));
              _toast(copiedMessage);
            },
          ),
          AnymeXTile(
            icon: HugeIcons.strokeRoundedSettings01,
            title: context.l10n.developerOptions,
            subtitle: context.l10n.openAndroidDeveloperSettings,
            onTap: () async {
              final failMessage = context.l10n.couldNotOpenDeveloperOptions;
              final ok = await LogcatService.openDeveloperOptions();
              if (!ok) _toast(failMessage);
            },
          ),
          AnymeXTile(
            icon: HugeIcons.strokeRoundedFile02,
            title: context.l10n.savedLogcatFile,
            subtitle: context.l10n.savedLogcatFileSubtitle,
            onTap: () async {
              final copiedMessage = context.l10n.logcatFilePathCopied;
              final path = await LogcatRecorder.filePath();
              await Clipboard.setData(ClipboardData(text: path));
              _toast(copiedMessage);
            },
          ),
          AnymeXTile(
            icon: HugeIcons.strokeRoundedDelete02,
            title: context.l10n.clearSavedLogcatFile,
            subtitle: context.l10n.clearSavedLogcatFileSubtitle,
            onTap: () async {
              final clearedMessage = context.l10n.savedLogcatFileCleared;
              await LogcatRecorder.clear();
              _toast(clearedMessage);
            },
          ),
          const SizedBox(height: 8),
          AnymeXText(
            'Recent crashes',
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          FutureBuilder<List<ProcessExitInfo>>(
            future: exitsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: AnymeXProgressIndicator()),
                );
              }
              final exits = snapshot.data ?? const <ProcessExitInfo>[];
              if (exits.isEmpty) {
                return AnymeXText(
                  'No crashes or process exits recorded',
                  style: theme.textTheme.bodySmall,
                );
              }
              return Column(
                children: [
                  for (final exit in exits.take(10))
                    AnymeXTile(
                      icon: HugeIcons.strokeRoundedAlert02,
                      title: exit.reasonLabel,
                      subtitle: exit.toText(),
                      onTap: () async {
                        await Clipboard.setData(
                            ClipboardData(text: exit.toText()));
                        _toast('Crash details copied');
                      },
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 6),
          AnymeXText(
            context.l10n.logcatGrantAlternative,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            maxLines: null,
          ),
          const SizedBox(height: 16),
        ],
      ),
    ).show(context);
  }

  Widget _buildEntryTile(LogcatEntry entry, ThemeData theme, int index) {
    final color = _levelColor(entry.level, theme);
    final expanded = _expanded.contains(index);
    final isLong = entry.message.length > 220 ||
        '\n'.allMatches(entry.message).length >= 4;
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final h = isDesktop ? 24.0 : 16.0;

    return AnymeXContainer(
      margin: EdgeInsets.symmetric(horizontal: h, vertical: 3.0),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.opaque(0.18),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: theme.colorScheme.outline.opaque(0.08, iReallyMeanIt: true),
          width: 0.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          if (isLong) {
            setState(() {
              if (expanded) {
                _expanded.remove(index);
              } else {
                _expanded.add(index);
              }
            });
          } else {
            Clipboard.setData(ClipboardData(text: entry.raw));
            _toast(context.l10n.logcatLineCopied);
          }
        },
        onLongPress: () {
          Clipboard.setData(ClipboardData(text: entry.raw));
          _toast(context.l10n.logcatLineCopied);
        },
        child: Padding(
          padding: const EdgeInsets.all(10.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: color.opaque(0.18, iReallyMeanIt: true),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: color.opaque(0.4, iReallyMeanIt: true),
                        width: 0.8,
                      ),
                    ),
                    child: AnymeXText(
                      entry.level,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AnymeXText(
                      entry.tag,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.primary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnymeXText(
                    entry.time,
                    style: TextStyle(
                      fontSize: 10,
                      color:
                          theme.colorScheme.onSurfaceVariant.opaque(0.7, iReallyMeanIt: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              AnymeXText(
                entry.message,
                maxLines: isLong && !expanded ? 4 : null,
                overflow: isLong && !expanded
                    ? TextOverflow.ellipsis
                    : TextOverflow.visible,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: theme.colorScheme.onSurface.opaque(0.9, iReallyMeanIt: true),
                  height: 1.35,
                ),
              ),
              if (isLong) ...[
                const SizedBox(height: 4),
                GestureDetector(
                  onTap: () {
                    setState(() {
                      if (expanded) {
                        _expanded.remove(index);
                      } else {
                        _expanded.add(index);
                      }
                    });
                  },
                  child: AnymeXText(
                    expanded ? context.l10n.showLess2 : context.l10n.readMore2,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = _visibleEntries;

    return _loading
        ? Padding(
            padding: EdgeInsets.only(top: widget.topPadding),
            child: const Center(child: AnymeXProgressIndicator()),
          )
        : entries.isEmpty
            ? Padding(
                padding: EdgeInsets.only(top: widget.topPadding),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          HugeIcons.strokeRoundedDocumentCode,
                          size: 48,
                          color: theme.colorScheme.onSurfaceVariant
                              .opaque(0.4, iReallyMeanIt: true),
                        ),
                        const SizedBox(height: 12),
                        AnymeXText(
                          widget.searchQuery.isNotEmpty
                              ? context.l10n.logcatNoMatch
                              : context.l10n.logcatNoLines,
                          maxLines: null,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : ListView.builder(
                controller: _scrollController,
                padding:
                    EdgeInsets.fromLTRB(0, widget.topPadding + 4, 0, 30),
                itemCount: entries.length,
                itemBuilder: (context, index) =>
                    _buildEntryTile(entries[index], theme, index),
              );
  }
}
