import 'dart:async';
import 'dart:io';
import 'package:anymex/controllers/settings/settings.dart';
import 'package:anymex/screens/settings/sub_settings/logcat_panel.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/utils/logger.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:hugeicons/hugeicons.dart';

class SettingsLogs extends StatefulWidget {
  const SettingsLogs({super.key});

  @override
  State<SettingsLogs> createState() => _SettingsLogsState();
}

class _SettingsLogsState extends State<SettingsLogs> {
  static const int _pageSize = 200;

  final List<LogEntry> _allLogs = [];
  final List<LogEntry> _pendingLiveLogs = [];
  final Map<LogLevel, int> _levelCounts = {};
  List<LogEntry> _cachedFilteredLogs = const [];
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final Set<int> _expandedEntries = <int>{};
  final Set<int> _expandedMessages = <int>{};

  StreamSubscription<LogEntry>? _logSubscription;
  StreamSubscription<void>? _clearSubscription;
  Timer? _searchDebounce;
  Timer? _liveFlushTimer;
  LogLevel? _selectedLevel;
  String _searchQuery = '';
  bool _autoScroll = true;
  bool _isUserScrolling = false;
  bool _isLoadingLogs = true;
  bool _showLogcat = false;
  int _loadedSequenceCutoff = 0;
  int _visibleWindow = _pageSize;

  final GlobalKey<LogcatPanelState> _logcatKey = GlobalKey<LogcatPanelState>();
  String _logcatLevel = 'ALL';
  bool _logcatLive = false;
  Map<String, int> _logcatCounts = const {};

  @override
  void initState() {
    super.initState();
    _loadInitialLogs();
    _logSubscription = Logger.liveStream.listen((entry) {
      if (!mounted || _isLoadingLogs) return;
      if (entry.sequenceId != null &&
          entry.sequenceId! <= _loadedSequenceCutoff) {
        return;
      }
      _pendingLiveLogs.add(entry);
      _liveFlushTimer ??= Timer(const Duration(milliseconds: 120), _flushLiveLogs);
    });

    _clearSubscription = Logger.onClear.listen((_) {
      if (!mounted) return;
      _pendingLiveLogs.clear();
      _liveFlushTimer?.cancel();
      _liveFlushTimer = null;
      setState(() {
        _allLogs.clear();
        _expandedEntries.clear();
        _expandedMessages.clear();
        _visibleWindow = _pageSize;
        _rebuildFilterCache();
      });
    });

    _scrollController.addListener(_onScroll);
  }

  void _flushLiveLogs() {
    _liveFlushTimer = null;
    if (!mounted || _pendingLiveLogs.isEmpty) return;
    final batch = List<LogEntry>.from(_pendingLiveLogs);
    _pendingLiveLogs.clear();
    setState(() {
      _allLogs.addAll(batch);
      _rebuildFilterCache();
    });
    if (_autoScroll && !_isUserScrolling) {
      _scrollToBottom();
    }
  }

  Future<void> _loadInitialLogs() async {
    final snapshotSeq = Logger.totalLoggedCount;
    final fileLogs = await Logger.readAllFileLogs();
    if (!mounted) return;
    final postReadLive = Logger.recentLogs
        .where((e) => e.sequenceId != null && e.sequenceId! > snapshotSeq)
        .toList();
    setState(() {
      _allLogs
        ..clear()
        ..addAll(fileLogs)
        ..addAll(postReadLive);
      _loadedSequenceCutoff = Logger.totalLoggedCount;
      _isLoadingLogs = false;
      _visibleWindow = _pageSize;
      _rebuildFilterCache();
    });
    if (_autoScroll) {
      _scrollToBottom();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _liveFlushTimer?.cancel();
    _logSubscription?.cancel();
    _clearSubscription?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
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

  void _rebuildFilterCache() {
    _levelCounts.clear();
    final query = _searchQuery.toLowerCase().trim();
    final filtered = <LogEntry>[];

    for (final entry in _allLogs) {
      _levelCounts[entry.level] = (_levelCounts[entry.level] ?? 0) + 1;
      if (_selectedLevel != null && entry.level != _selectedLevel) {
        continue;
      }
      if (query.isNotEmpty) {
        final matches = entry.message.toLowerCase().contains(query) ||
            entry.tag.toLowerCase().contains(query) ||
            (entry.error?.toString().toLowerCase().contains(query) ?? false);
        if (!matches) continue;
      }
      filtered.add(entry);
    }
    _cachedFilteredLogs = filtered;
  }

  void _onSearchChanged(String val) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      setState(() {
        _searchQuery = val;
        _visibleWindow = _pageSize;
        _rebuildFilterCache();
      });
    });
  }

  int _countForLevel(LogLevel? level) {
    if (level == null) return _allLogs.length;
    return _levelCounts[level] ?? 0;
  }

  Color _levelColor(LogLevel level, ThemeData theme) {
    return switch (level) {
      LogLevel.error => Colors.redAccent,
      LogLevel.warning => Colors.orangeAccent,
      LogLevel.info => Colors.lightBlueAccent,
      LogLevel.debug => theme.colorScheme.onSurfaceVariant.withOpacity(0.7),
    };
  }

  void _showSettingsSheet() {
    final settings = Get.find<Settings>();
    final theme = Theme.of(context);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurfaceVariant.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4.0),
                child: AnymeXText(
                  context.l10n.logCapture,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Obx(
                () => AnymeXTile.toggle(
                  icon: HugeIcons.strokeRoundedFile02,
                  title: context.l10n.writeLogToAFile,
                  subtitle: context.l10n.whenEnabledAnymexSavesLogsLocally,
                  value: settings.writeLogToFile.value,
                  onChanged: (value) => settings.saveWriteLogToFile(value),
                ),
              ),
              Obx(
                () => AnymeXTile(
                  icon: HugeIcons.strokeRoundedFolder01,
                  title: context.l10n.logDirectory,
                  subtitle: settings.customLogDirectory.value.isEmpty
                      ? context.l10n.defaultAppDocuments
                      : settings.customLogDirectory.value,
                  onTap: () async {
                    String? result =
                        await FilePicker.platform.getDirectoryPath();
                    if (result != null) {
                      settings.saveCustomLogDirectory(result);
                    }
                  },
                ),
              ),
              AnymeXTile(
                icon: HugeIcons.strokeRoundedDelete02,
                title: context.l10n.clearStoredLogFiles,
                subtitle: context.l10n.resetInMemoryAndDiskLogFiles,
                onTap: () async {
                  await Logger.clearLogs();
                  Get.back();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required int count,
    required bool isSelected,
    required VoidCallback onTap,
    Color? activeColor,
  }) {
    final theme = Theme.of(context);
    final color = activeColor ?? theme.colorScheme.primary;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withOpacity(0.2)
              : theme.colorScheme.surfaceVariant.opaque(0.2),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? color
                : theme.colorScheme.outline.withOpacity(0.2),
            width: isSelected ? 1.2 : 0.6,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnymeXText(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? color : theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: isSelected
                    ? color.withOpacity(0.25)
                    : theme.colorScheme.onSurfaceVariant.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: AnymeXText(
                '$count',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: isSelected
                      ? color
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChipsRow() {
    final theme = Theme.of(context);
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final h = isDesktop ? 24.0 : 16.0;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: h, vertical: 6.0),
      child: Row(
        children: [
          _buildFilterChip(
            label: 'ALL',
            count: _countForLevel(null),
            isSelected: _selectedLevel == null,
            onTap: () => setState(() {
              _selectedLevel = null;
              _visibleWindow = _pageSize;
              _rebuildFilterCache();
            }),
          ),
          const SizedBox(width: 8),
          _buildFilterChip(
            label: 'ERROR',
            count: _countForLevel(LogLevel.error),
            isSelected: _selectedLevel == LogLevel.error,
            activeColor: Colors.redAccent,
            onTap: () => setState(() {
              _selectedLevel = LogLevel.error;
              _visibleWindow = _pageSize;
              _rebuildFilterCache();
            }),
          ),
          const SizedBox(width: 8),
          _buildFilterChip(
            label: 'WARN',
            count: _countForLevel(LogLevel.warning),
            isSelected: _selectedLevel == LogLevel.warning,
            activeColor: Colors.orangeAccent,
            onTap: () => setState(() {
              _selectedLevel = LogLevel.warning;
              _visibleWindow = _pageSize;
              _rebuildFilterCache();
            }),
          ),
          const SizedBox(width: 8),
          _buildFilterChip(
            label: 'INFO',
            count: _countForLevel(LogLevel.info),
            isSelected: _selectedLevel == LogLevel.info,
            activeColor: Colors.lightBlueAccent,
            onTap: () => setState(() {
              _selectedLevel = LogLevel.info;
              _visibleWindow = _pageSize;
              _rebuildFilterCache();
            }),
          ),
          const SizedBox(width: 8),
          _buildFilterChip(
            label: 'DEBUG',
            count: _countForLevel(LogLevel.debug),
            isSelected: _selectedLevel == LogLevel.debug,
            activeColor: theme.colorScheme.onSurfaceVariant,
            onTap: () => setState(() {
              _selectedLevel = LogLevel.debug;
              _visibleWindow = _pageSize;
              _rebuildFilterCache();
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildLogcatChipsRow() {
    final theme = Theme.of(context);
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final h = isDesktop ? 24.0 : 16.0;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: h, vertical: 6.0),
      child: Row(
        children: [
          _buildFilterChip(
            label: 'ALL',
            count: _logcatCounts['ALL'] ?? 0,
            isSelected: _logcatLevel == 'ALL',
            onTap: () => setState(() => _logcatLevel = 'ALL'),
          ),
          const SizedBox(width: 8),
          _buildFilterChip(
            label: 'ERROR',
            count: _logcatCounts['E'] ?? 0,
            isSelected: _logcatLevel == 'E',
            activeColor: Colors.redAccent,
            onTap: () => setState(() => _logcatLevel = 'E'),
          ),
          const SizedBox(width: 8),
          _buildFilterChip(
            label: 'WARN',
            count: _logcatCounts['W'] ?? 0,
            isSelected: _logcatLevel == 'W',
            activeColor: Colors.orangeAccent,
            onTap: () => setState(() => _logcatLevel = 'W'),
          ),
          const SizedBox(width: 8),
          _buildFilterChip(
            label: 'INFO',
            count: _logcatCounts['I'] ?? 0,
            isSelected: _logcatLevel == 'I',
            activeColor: Colors.lightBlueAccent,
            onTap: () => setState(() => _logcatLevel = 'I'),
          ),
          const SizedBox(width: 8),
          _buildFilterChip(
            label: 'DEBUG',
            count: _logcatCounts['D'] ?? 0,
            isSelected: _logcatLevel == 'D',
            activeColor: theme.colorScheme.onSurfaceVariant,
            onTap: () => setState(() => _logcatLevel = 'D'),
          ),
          const SizedBox(width: 8),
          _buildFilterChip(
            label: 'VERBOSE',
            count: _logcatCounts['V'] ?? 0,
            isSelected: _logcatLevel == 'V',
            activeColor: theme.colorScheme.onSurfaceVariant.withOpacity(0.7),
            onTap: () => setState(() => _logcatLevel = 'V'),
          ),
          const SizedBox(width: 8),
          _buildFilterChip(
            label: 'FATAL',
            count: (_logcatCounts['F'] ?? 0) + (_logcatCounts['A'] ?? 0),
            isSelected: _logcatLevel == 'F',
            activeColor: Colors.red.shade300,
            onTap: () => setState(() => _logcatLevel = 'F'),
          ),
        ],
      ),
    );
  }

  Widget _buildLogTile(LogEntry entry) {
    final entryKey = identityHashCode(entry);
    final theme = Theme.of(context);
    final color = _levelColor(entry.level, theme);
    final hasDetails = entry.error != null || entry.stackTrace != null;
    final isExpanded = _expandedEntries.contains(entryKey);
    final isMessageExpanded = _expandedMessages.contains(entryKey);
    final isLongMessage =
        '\n'.allMatches(entry.message).length >= 4 || entry.message.length > 220;
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final h = isDesktop ? 24.0 : 16.0;

    return Container(
      margin: EdgeInsets.symmetric(horizontal: h, vertical: 3.0),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceVariant.opaque(0.18),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: theme.colorScheme.outline.withOpacity(0.08),
          width: 0.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onLongPress: () {
          Clipboard.setData(ClipboardData(text: entry.toFormattedString()));
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(context.l10n.logsCopiedToClipboard),
              duration: const Duration(seconds: 1),
            ),
          );
        },
        onTap: hasDetails
            ? () {
                setState(() {
                  if (isExpanded) {
                    _expandedEntries.remove(entryKey);
                  } else {
                    _expandedEntries.add(entryKey);
                  }
                });
              }
            : null,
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
                      color: color.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: color.withOpacity(0.4),
                        width: 0.8,
                      ),
                    ),
                    child: AnymeXText(
                      entry.levelPrefix,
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
                    entry.formattedTimestamp,
                    style: TextStyle(
                      fontSize: 10,
                      color: theme.colorScheme.onSurfaceVariant.withOpacity(0.7),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (hasDetails) ...[
                    const SizedBox(width: 4),
                    Icon(
                      isExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              AnymeXText(
                entry.message,
                maxLines: isLongMessage && !isMessageExpanded ? 4 : null,
                overflow: isLongMessage && !isMessageExpanded
                    ? TextOverflow.ellipsis
                    : TextOverflow.visible,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: theme.colorScheme.onSurface.withOpacity(0.9),
                  height: 1.35,
                ),
              ),
              if (isLongMessage) ...[
                const SizedBox(height: 4),
                GestureDetector(
                  onTap: () {
                    setState(() {
                      if (isMessageExpanded) {
                        _expandedMessages.remove(entryKey);
                      } else {
                        _expandedMessages.add(entryKey);
                      }
                    });
                  },
                  child: AnymeXText(
                    isMessageExpanded
                        ? context.l10n.showLess2
                        : context.l10n.readMore2,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
              if (hasDetails && isExpanded) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8.0),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.25),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.redAccent.withOpacity(0.3),
                      width: 0.8,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          AnymeXText(
                            context.l10n.errorDetails,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.redAccent.shade100,
                            ),
                          ),
                          InkWell(
                            onTap: () {
                              final text = StringBuffer();
                              if (entry.error != null) {
                                text.writeln('ERROR: ${entry.error}');
                              }
                              if (entry.stackTrace != null) {
                                text.writeln('STACK: ${entry.stackTrace}');
                              }
                              Clipboard.setData(ClipboardData(text: text.toString()));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(context.l10n.errorCopiedToClipboard),
                                  duration: const Duration(seconds: 1),
                                ),
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(2.0),
                              child: Row(
                                children: [
                                  Icon(
                                    HugeIcons.strokeRoundedCopy01,
                                    size: 13,
                                    color: Colors.redAccent.shade100,
                                  ),
                                  const SizedBox(width: 4),
                                  AnymeXText(
                                    context.l10n.actionCopy,
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Colors.redAccent.shade100,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (entry.error != null)
                        AnymeXText(
                          '${entry.error}',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: Colors.red.shade200,
                          ),
                        ),
                      if (entry.stackTrace != null) ...[
                        const SizedBox(height: 6),
                        AnymeXText(
                          '${entry.stackTrace}',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              HugeIcons.strokeRoundedDocumentCode,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant.withOpacity(0.4),
            ),
            const SizedBox(height: 12),
            AnymeXText(
              _searchQuery.isNotEmpty
                  ? context.l10n.noLogsMatchQuery(_searchQuery)
                  : context.l10n.noLogsRecordedYet,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeSwitch() {
    if (!Platform.isAndroid) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _showLogcat = false),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: !_showLogcat
                      ? theme.colorScheme.primary.withOpacity(0.2)
                      : theme.colorScheme.surfaceVariant.opaque(0.2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: !_showLogcat
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outline.withOpacity(0.2),
                  ),
                ),
                child: Center(
                  child: AnymeXText(
                    context.l10n.appLogs,
                    size: 11,
                    variant: !_showLogcat
                        ? TextVariant.semiBold
                        : TextVariant.regular,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _showLogcat = true),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: _showLogcat
                      ? theme.colorScheme.primary.withOpacity(0.2)
                      : theme.colorScheme.surfaceVariant.opaque(0.2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _showLogcat
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outline.withOpacity(0.2),
                  ),
                ),
                child: Center(
                  child: AnymeXText(
                    context.l10n.logcatAdb,
                    size: 11,
                    variant: _showLogcat
                        ? TextVariant.semiBold
                        : TextVariant.regular,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final logs = _cachedFilteredLogs;
    final hasMoreOlder = logs.length > _visibleWindow;
    final startOffset = hasMoreOlder ? logs.length - _visibleWindow : 0;
    final visibleCount = logs.length - startOffset;
    final showLogcat = Platform.isAndroid && _showLogcat;

    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.logs,
      headerEnableSearch: true,
      headerSearchController: _searchController,
      headerSearchHint: context.l10n.searchLogsHint,
      onHeaderSearchChanged: _onSearchChanged,
      onHeaderSearchClear: () {
        _searchDebounce?.cancel();
        setState(() {
          _searchQuery = '';
          _visibleWindow = _pageSize;
          _rebuildFilterCache();
        });
      },
      headerBottom: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildModeSwitch(),
          if (!showLogcat) _buildFilterChipsRow() else _buildLogcatChipsRow(),
        ],
      ),
      headerBottomHeight: Platform.isAndroid ? 94.0 : 48.0,
      headerAction: showLogcat
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: _logcatLive
                      ? context.l10n.pauseLiveLogcat
                      : context.l10n.startLiveLogcat,
                  icon: Icon(
                    _logcatLive
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    size: 20,
                    color: _logcatLive
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  onPressed: () =>
                      setState(() => _logcatLive = !_logcatLive),
                ),
                IconButton(
                  tooltip: context.l10n.copyLogs,
                  icon: const Icon(HugeIcons.strokeRoundedCopy01, size: 20),
                  onPressed: () => _logcatKey.currentState?.copyAll(),
                ),
                IconButton(
                  tooltip: context.l10n.shareLogs,
                  icon: const Icon(HugeIcons.strokeRoundedShare08, size: 20),
                  onPressed: () => _logcatKey.currentState?.shareAll(),
                ),
                IconButton(
                  tooltip: context.l10n.clearLogcatBuffer,
                  icon: const Icon(HugeIcons.strokeRoundedDelete02, size: 20),
                  onPressed: () => _logcatKey.currentState?.clearBuffer(),
                ),
                IconButton(
                  tooltip: context.l10n.settings,
                  icon: const Icon(HugeIcons.strokeRoundedSettings01, size: 20),
                  onPressed: () => _logcatKey.currentState?.showGrantSheet(),
                ),
              ],
            )
          : Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: _autoScroll ? context.l10n.autoScrollOn : context.l10n.autoScrollOff,
            icon: Icon(
              Icons.vertical_align_bottom_rounded,
              color: _autoScroll
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant.withOpacity(0.5),
              size: 20,
            ),
            onPressed: () {
              setState(() => _autoScroll = !_autoScroll);
              if (_autoScroll) _scrollToBottom();
            },
          ),
          IconButton(
            tooltip: context.l10n.copyLogs,
            icon: const Icon(HugeIcons.strokeRoundedCopy01, size: 20),
            onPressed: () => Logger.copyLogs(
              filterLevel: _selectedLevel,
              searchQuery: _searchQuery,
            ),
          ),
          IconButton(
            tooltip: context.l10n.shareLogs,
            icon: const Icon(HugeIcons.strokeRoundedShare08, size: 20),
            onPressed: () => Logger.share(),
          ),
          IconButton(
            tooltip: context.l10n.clearLogs,
            icon: const Icon(HugeIcons.strokeRoundedDelete02, size: 20),
            onPressed: () async => await Logger.clearLogs(),
          ),
          IconButton(
            tooltip: context.l10n.settings,
            icon: const Icon(HugeIcons.strokeRoundedSettings01, size: 20),
            onPressed: _showSettingsSheet,
          ),
        ],
      ),
      body: Builder(
        builder: (ctx) {
          final topPadding = AnymeXHeaderScope.of(ctx);

          if (showLogcat) {
            return LogcatPanel(
              key: _logcatKey,
              searchQuery: _searchQuery,
              topPadding: topPadding,
              level: _logcatLevel,
              live: _logcatLive,
              onCountsChanged: (counts) {
                if (!mounted) return;
                setState(() => _logcatCounts = counts);
              },
            );
          }

          if (_isLoadingLogs) {
            return Padding(
              padding: EdgeInsets.only(top: topPadding),
              child: const Center(child: CircularProgressIndicator()),
            );
          }

          if (logs.isEmpty) {
            return Padding(
              padding: EdgeInsets.only(top: topPadding),
              child: _buildEmptyState(),
            );
          }

          return Listener(
            onPointerDown: (_) => _isUserScrolling = true,
            onPointerUp: (_) => _isUserScrolling = false,
            child: ListView.builder(
              controller: _scrollController,
              padding: EdgeInsets.fromLTRB(0, topPadding + 4, 0, 30),
              itemCount: visibleCount + (hasMoreOlder ? 1 : 0),
              itemBuilder: (context, index) {
                if (hasMoreOlder && index == 0) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                      child: TextButton.icon(
                        onPressed: () {
                          setState(() {
                            _visibleWindow += _pageSize;
                          });
                        },
                        icon: const Icon(Icons.history_rounded, size: 16),
                        label: AnymeXText(
                          'Load older logs ($startOffset remaining)',
                          size: 12,
                          variant: TextVariant.semiBold,
                        ),
                      ),
                    ),
                  );
                }
                final logIndex = startOffset + index - (hasMoreOlder ? 1 : 0);
                return _buildLogTile(logs[logIndex]);
              },
            ),
          );
        },
      ),
    );
  }
}
