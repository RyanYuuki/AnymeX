import 'dart:convert';
import 'dart:io';

import 'package:anymex/controllers/local_library/local_library_controller.dart';
import 'package:anymex/controllers/offline/offline_storage_controller.dart';
import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/controllers/services/torrent/torrent_service.dart';
import 'package:anymex/database/isar_models/episode.dart';
import 'package:anymex/database/isar_models/video.dart' as model;
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/screens/anime/watch/watch_view.dart';
import 'package:anymex/screens/library/local/add_local_entry_page.dart';
import 'package:anymex/screens/manga/details_page.dart';
import 'package:anymex/screens/novel/details/details_view.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/services/local_library/local_library_scanner.dart';
import 'package:anymex/utils/function.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_button.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    show ItemType;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;

bool _isValidStreamUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null) return false;
  final scheme = uri.scheme.toLowerCase();
  if (const {'http', 'https', 'rtsp', 'rtmp', 'udp'}.contains(scheme)) {
    return uri.host.isNotEmpty || raw.trim().length > scheme.length + 3;
  }
  final lower = raw.trim().toLowerCase();
  return lower.endsWith('.m3u8') || lower.endsWith('.mpd');
}

Map<String, String> _collectNormalizedHeaders(
  List<({TextEditingController key, TextEditingController value})> rows,
) {
  final result = <String, String>{};
  final seenLower = <String, String>{};
  for (final row in rows) {
    final k = row.key.text.trim();
    final v = row.value.text.trim();
    if (k.isEmpty || v.isEmpty) continue;
    final lower = k.toLowerCase();
    final existingKey = seenLower[lower];
    if (existingKey != null) {
      result.remove(existingKey);
    }
    seenLower[lower] = k;
    result[k] = v;
  }
  return result;
}

Map<String, String> _parsePastedHeaders(String raw) {
  final parsed = <String, String>{};
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return parsed;
  if (trimmed.startsWith('{')) {
    try {
      final decoded = json.decode(trimmed);
      if (decoded is Map) {
        decoded.forEach((k, v) {
          final key = k.toString().trim();
          final val = v.toString().trim();
          if (key.isNotEmpty && val.isNotEmpty) {
            parsed[key] = val;
          }
        });
        return parsed;
      }
    } catch (_) {}
  }
  for (final line in trimmed.split(RegExp(r'\r?\n'))) {
    final idx = line.indexOf(':');
    if (idx <= 0) continue;
    final k = line.substring(0, idx).trim();
    final v = line.substring(idx + 1).trim();
    if (k.isNotEmpty && v.isNotEmpty) {
      parsed[k] = v;
    }
  }
  return parsed;
}

Future<void> pickAndPlayLocalMediaFile(BuildContext context) async {
  try {
    final res = await FilePicker.platform.pickFiles(type: FileType.media);
    final path = res?.files.singleOrNull?.path;
    if (path == null || path.trim().isEmpty) return;
    final title = p.basenameWithoutExtension(path);
    final mediaId =
        '${LocalLibraryPaths.buildMediaId(ItemType.anime, p.basename(path))}#${path.hashCode.toRadixString(16)}';
    final episode = Episode(
      number: '1',
      title: title,
      link: path,
      source: 'local',
    );
    final video = model.Video(url: path, quality: 'Local', originalUrl: path);
    final media = Media(
      id: mediaId,
      title: title,
      serviceType: ServicesType.offline,
    );
    if (Get.isRegistered<OfflineStorageController>()) {
      await Get.find<OfflineStorageController>()
          .addOrUpdateAnime(media, [episode], episode);
    }
    navigate(
      () => WatchScreen(
        episodeSrc: video,
        episodeList: [episode],
        anilistData: media,
        currentEpisode: episode,
        episodeTracks: [video],
        shouldTrack: false,
      ),
    );
  } catch (e) {
    if (context.mounted) {
      errorSnackBar(context.l10n.couldNotSelectFolder(e.toString()));
    }
  }
}

Future<void> pickAndOpenDocumentFile(
  BuildContext context,
  ItemType type,
) async {
  try {
    final extensions = type == ItemType.manga
        ? const [
            'cbz',
            'cbr',
            'cb7',
            'cbt',
            'cbc',
            'cba',
            'pdf',
            'epub',
            'ora',
            'zip',
            'rar',
            'tar',
          ]
        : const ['epub', 'pdf', 'md', 'fb2', 'txt', 'html', 'htm'];
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    final path = res?.files.singleOrNull?.path;
    if (path == null || path.trim().isEmpty) return;

    final entry = await LocalLibraryScanner.scanStandaloneFile(
      type,
      File(path),
    );
    if (entry == null) return;
    entry.mediaId =
        '${LocalLibraryPaths.buildMediaId(type, p.basename(path))}#${path.hashCode.toRadixString(16)}';
    final list = LocalLibraryController.to.entriesForType(type);
    final existingIdx = list.indexWhere((e) => e.mediaId == entry.mediaId);
    if (existingIdx >= 0) {
      list[existingIdx] = entry;
    } else {
      list.insert(0, entry);
    }
    final media = Media.fromOfflineMedia(entry, type);
    if (Get.isRegistered<OfflineStorageController>()) {
      final storage = Get.find<OfflineStorageController>();
      final chapters = entry.chapters ?? const [];
      if (type == ItemType.manga) {
        await storage.addOrUpdateManga(
          media,
          chapters,
          chapters.firstOrNull,
        );
      } else {
        await storage.addOrUpdateNovel(
          media,
          chapters,
          chapters.firstOrNull,
          null,
        );
      }
    }
    final tag = '${entry.mediaId}-picked-${type.name}';
    if (type == ItemType.manga) {
      await navigateWithAnimation(
          () => MangaDetailsPage(media: media, tag: tag, isLibraryEntry: true));
    } else {
      await navigateWithAnimation(
          () => NovelDetailsPage(media: media, tag: tag, isLibraryEntry: true));
    }
  } catch (e) {
    if (context.mounted) {
      errorSnackBar(context.l10n.couldNotSelectFolder(e.toString()));
    }
  }
}

void showPlayUrlHeadersSheet(
  BuildContext context,
  LocalLibraryController controller, {
  SavedStreamEntry? initial,
}) {
  final urlController = TextEditingController(text: initial?.url ?? '');
  final titleController = TextEditingController(text: initial?.title ?? '');
  final headerRows =
      <({TextEditingController key, TextEditingController value})>[];
  if (initial != null && initial.headers.isNotEmpty) {
    initial.headers.forEach((k, v) {
      headerRows.add((
        key: TextEditingController(text: k),
        value: TextEditingController(text: v),
      ));
    });
  } else {
    headerRows.add((
      key: TextEditingController(),
      value: TextEditingController(),
    ));
  }
  var saveToHistory = true;

  const presets = ['Referer', 'User-Agent', 'Origin', 'Cookie', 'Authorization'];

  AnymeXSheet.custom(
    StatefulBuilder(
      builder: (sheetCtx, setSheetState) {
        final colors = sheetCtx.colors;

        void addHeaderRow([String key = '', String value = '']) {
          setSheetState(() {
            headerRows.add((
              key: TextEditingController(text: key),
              value: TextEditingController(text: value),
            ));
          });
        }

        Future<void> openPasteDialog() async {
          final pasteCtrl = TextEditingController();
          await showDialog(
            context: sheetCtx,
            builder: (dlgCtx) => AnymeXDialog(
              title: sheetCtx.l10n.pasteJsonOrCurlHeaders,
              confirmText: sheetCtx.l10n.addHeader,
              onConfirm: () {
                final parsed = _parsePastedHeaders(pasteCtrl.text);
                if (parsed.isEmpty) return;
                setSheetState(() {
                  headerRows.removeWhere((r) =>
                      r.key.text.trim().isEmpty && r.value.text.trim().isEmpty);
                  parsed.forEach((k, v) {
                    headerRows.add((
                      key: TextEditingController(text: k),
                      value: TextEditingController(text: v),
                    ));
                  });
                });
              },
              contentWidget: TextField(
                controller: pasteCtrl,
                maxLines: 5,
                decoration: InputDecoration(
                  hintText: '{"Referer": "https://..."}',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          );
          pasteCtrl.dispose();
        }

        void play() {
          final url = urlController.text.trim();
          if (!_isValidStreamUrl(url)) {
            errorSnackBar(sheetCtx.l10n.invalidStreamUrl);
            return;
          }
          final headers = _collectNormalizedHeaders(headerRows);
          final parsedUri = Uri.tryParse(url);
          final fallbackTitle = parsedUri != null &&
                  parsedUri.pathSegments.isNotEmpty &&
                  parsedUri.pathSegments.last.isNotEmpty
              ? parsedUri.pathSegments.last
              : (parsedUri?.host.isNotEmpty == true
                  ? parsedUri!.host
                  : sheetCtx.l10n.media);
          final title = titleController.text.trim().isNotEmpty
              ? titleController.text.trim()
              : fallbackTitle;

          if (saveToHistory) {
            controller.saveStreamToHistory(
              url: url,
              title: title,
              headers: headers,
            );
          }

          Navigator.of(sheetCtx).pop();
          final episode = Episode(number: '1', title: title, link: url);
          final video = model.Video(
            url: url,
            quality: 'Stream',
            originalUrl: url,
            headerKeys: headers.isEmpty ? null : headers.keys.toList(),
            headerValues: headers.isEmpty ? null : headers.values.toList(),
          );
          final media = Media(
            id: 'stream_${url.hashCode}',
            title: title,
            serviceType: ServicesType.offline,
          );
          navigate(
            () => WatchScreen(
              episodeSrc: video,
              episodeList: [episode],
              anilistData: media,
              currentEpisode: episode,
              episodeTracks: [video],
              shouldTrack: false,
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnymeXText(
                  sheetCtx.l10n.playUrlHeaders,
                  variant: TextVariant.bold,
                  size: 18,
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: urlController,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: sheetCtx.l10n.streamUrl,
                    hintText: sheetCtx.l10n.streamUrlHint,
                    prefixIcon: const Icon(Icons.link_rounded),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleController,
                  decoration: InputDecoration(
                    labelText: sheetCtx.l10n.optionalTitle,
                    prefixIcon: const Icon(Icons.title_rounded),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: AnymeXText(
                        sheetCtx.l10n.customHeaders,
                        variant: TextVariant.semiBold,
                        size: 14,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: openPasteDialog,
                      icon: const Icon(Icons.paste_rounded, size: 16),
                      label: AnymeXText(sheetCtx.l10n.pasteJsonOrCurlHeaders),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: presets
                      .map(
                        (preset) => ActionChip(
                          label: AnymeXText(preset, size: 12),
                          onPressed: () => addHeaderRow(preset),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 10),
                for (var i = 0; i < headerRows.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 4,
                          child: TextField(
                            controller: headerRows[i].key,
                            decoration: InputDecoration(
                              hintText: sheetCtx.l10n.headerKey,
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 6,
                          child: TextField(
                            controller: headerRows[i].value,
                            decoration: InputDecoration(
                              hintText: sheetCtx.l10n.headerValue,
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.remove_circle_outline_rounded,
                            color: colors.error,
                            size: 20,
                          ),
                          onPressed: () {
                            setSheetState(() {
                              final removed = headerRows.removeAt(i);
                              removed.key.dispose();
                              removed.value.dispose();
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => addHeaderRow(),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: AnymeXText(sheetCtx.l10n.addHeader),
                  ),
                ),
                const SizedBox(height: 6),
                AnymeXTile.toggle(
                  icon: Icons.history_rounded,
                  title: sheetCtx.l10n.saveToMediaHistory,
                  value: saveToHistory,
                  onChanged: (v) => setSheetState(() => saveToHistory = v),
                ),
                const SizedBox(height: 14),
                AnymeXButton(
                  onTap: play,
                  variant: ButtonVariant.simple,
                  width: double.infinity,
                  height: 48,
                  borderRadius: BorderRadius.circular(14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.play_arrow_rounded, color: colors.onPrimary),
                      const SizedBox(width: 8),
                      AnymeXText(
                        sheetCtx.l10n.playStream,
                        variant: TextVariant.semiBold,
                        color: colors.onPrimary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
    context,
  );
}

void showPlayMagnetSheet(BuildContext context) {
  final magnetController = TextEditingController();
  final titleController = TextEditingController();
  var isLoading = false;

  AnymeXSheet.custom(
    StatefulBuilder(
      builder: (sheetCtx, setSheetState) {
        final colors = sheetCtx.colors;

        Future<void> pickTorrentFile() async {
          try {
            final res = await FilePicker.platform.pickFiles(
              type: FileType.custom,
              allowedExtensions: ['torrent'],
            );
            final path = res?.files.singleOrNull?.path;
            if (path != null && path.trim().isNotEmpty) {
              setSheetState(() {
                magnetController.text = path;
                if (titleController.text.trim().isEmpty) {
                  titleController.text = p.basenameWithoutExtension(path);
                }
              });
            }
          } catch (e) {
            if (sheetCtx.mounted) {
              errorSnackBar(sheetCtx.l10n.couldNotSelectFolder(e.toString()));
            }
          }
        }

        Future<void> startTorrent() async {
          final target = magnetController.text.trim();
          final isMagnet = target.toLowerCase().startsWith('magnet:?');
          final isTorrentFile =
              target.isNotEmpty && File(target).existsSync();
          if (!isMagnet && !isTorrentFile) {
            errorSnackBar(sheetCtx.l10n.invalidMagnetOrTorrent);
            return;
          }

          final effectiveTitle = titleController.text.trim().isNotEmpty
              ? titleController.text.trim()
              : (isTorrentFile
                  ? p.basenameWithoutExtension(target)
                  : sheetCtx.l10n.media);

          setSheetState(() => isLoading = true);
          try {
            var streamUrl = await TorrentService.instance.startStream(
              url: target,
              title: effectiveTitle,
            );
            final files = TorrentService.instance.activeTorrentFiles;
            if (files.isEmpty) {
              await TorrentService.instance.stopStream();
              if (sheetCtx.mounted) {
                errorSnackBar(sheetCtx.l10n.noPlayableTorrentFiles);
                setSheetState(() => isLoading = false);
              }
              return;
            }
            var activeFile = TorrentService.instance.activeFile ?? files.first;
            if (files.length > 1 && activeFile.id != files.first.id) {
              activeFile = files.first;
              streamUrl = TorrentService.instance.switchStreamFile(activeFile.id);
            }
            final episodeTitle = p.basenameWithoutExtension(activeFile.path);
            final episode = Episode(
              number: '1',
              title: episodeTitle,
              link: target,
            );
            final video = model.Video(
              url: streamUrl,
              quality: 'Torrent',
              originalUrl: target,
            );
            final media = Media(
              id: 'torrent_${target.hashCode}',
              title: effectiveTitle,
              serviceType: ServicesType.offline,
            );
            if (sheetCtx.mounted) {
              Navigator.of(sheetCtx).pop();
            }
            navigate(
              () => WatchScreen(
                episodeSrc: video,
                episodeList: [episode],
                anilistData: media,
                currentEpisode: episode,
                episodeTracks: [video],
                shouldTrack: false,
              ),
            );
          } catch (e) {
            if (sheetCtx.mounted) setSheetState(() => isLoading = false);
          }
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnymeXText(
                  sheetCtx.l10n.playMagnetTorrent,
                  variant: TextVariant.bold,
                  size: 18,
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: magnetController,
                  minLines: 1,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: sheetCtx.l10n.magnetOrTorrentLink,
                    hintText: sheetCtx.l10n.magnetLinkHint,
                    prefixIcon: const Icon(Icons.bolt_rounded),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: isLoading ? null : pickTorrentFile,
                    icon: const Icon(Icons.attach_file_rounded, size: 18),
                    label: AnymeXText(sheetCtx.l10n.pickTorrentFile),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleController,
                  decoration: InputDecoration(
                    labelText: sheetCtx.l10n.optionalTitle,
                    prefixIcon: const Icon(Icons.title_rounded),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                AnymeXButton(
                  onTap: () {
                    if (!isLoading) startTorrent();
                  },
                  variant: ButtonVariant.simple,
                  width: double.infinity,
                  height: 48,
                  borderRadius: BorderRadius.circular(14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (isLoading)
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.onPrimary,
                          ),
                        )
                      else
                        Icon(Icons.play_arrow_rounded, color: colors.onPrimary),
                      const SizedBox(width: 8),
                      AnymeXText(
                        isLoading
                            ? sheetCtx.l10n.resolvingTorrent
                            : sheetCtx.l10n.playTorrent,
                        variant: TextVariant.semiBold,
                        color: colors.onPrimary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
    context,
  );
}

Widget buildLocalStructureEmptyState(
  BuildContext context,
  ItemType type, {
  required String activePath,
  VoidCallback? onAddFolder,
  VoidCallback? onPickFile,
  VoidCallback? onRescan,
}) {
  final colors = context.colors;
  final sub = LocalLibraryPaths.typeSubfolderName(type);
  final formatHint = switch (type) {
    ItemType.anime =>
      '$sub/\n  └── Show Name/\n      ├── cover.jpg (optional)\n      ├── Episode 01.mkv (.mp4, .mkv, .mov...)\n      └── Episode 01.srt (optional)',
    ItemType.manga =>
      '$sub/\n  └── Manga Name/\n      ├── cover.jpg (optional)\n      ├── Chapter 01/ (image files)\n      └── Chapter 02.cbz (.cbz, .cbr, .cb7, .cbt, .cbc, .cba, .pdf, .epub, .ora)',
    ItemType.novel =>
      '$sub/\n  └── Novel Name/\n      ├── cover.jpg (optional)\n      ├── Volume 01.epub (.epub, .pdf, .fb2)\n      └── Chapter 01.md / .txt / .html',
  };

  return Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: colors.primary.opaque(0.1, iReallyMeanIt: true),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.folder_open_rounded,
              size: 48,
              color: colors.primary,
            ),
          ),
          const SizedBox(height: 16),
          AnymeXText(
            context.l10n.noMediaFoldersFound,
            size: 18,
            variant: TextVariant.bold,
            color: colors.onSurface,
          ),
          const SizedBox(height: 6),
          SelectableText(
            activePath,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: colors.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surfaceContainer.opaque(0.55, iReallyMeanIt: true),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colors.outlineVariant.opaque(0.2, iReallyMeanIt: true),
              ),
            ),
            child: Text(
              formatHint,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                height: 1.45,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          if (onAddFolder != null || onPickFile != null || onRescan != null) ...[
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                if (onAddFolder != null)
                  FilledButton.icon(
                    onPressed: onAddFolder,
                    icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                    label: AnymeXText(context.l10n.addCustomFolder, size: 13),
                  ),
                if (onPickFile != null)
                  FilledButton.tonalIcon(
                    onPressed: onPickFile,
                    icon: const Icon(Icons.file_open_outlined, size: 18),
                    label: AnymeXText(context.l10n.pickMediaFile, size: 13),
                  ),
                if (onRescan != null)
                  OutlinedButton.icon(
                    onPressed: onRescan,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: AnymeXText(context.l10n.refresh, size: 13),
                  ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}

void showAddLocalEntrySheet(BuildContext context, ItemType type) {
  navigate(() => AddLocalEntryPage(type: type));
}
