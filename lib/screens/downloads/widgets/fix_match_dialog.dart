import 'package:anymex/controllers/services/anilist/anilist_data.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/services/media_tools/local_folder_metadata_service.dart';
import 'package:anymex/services/media_tools/ytdlp_downloader_service.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

/// Lets the user search AniList to fix a series match, pick a local cover image,
/// or reset an override for a local AnymeX Downloader folder.
class FixMatchDialog extends StatefulWidget {
  final LocalDownloadFolder folder;
  final LocalFolderMetadata? existing;

  const FixMatchDialog({
    super.key,
    required this.folder,
    this.existing,
  });

  static Future<bool> show(
    BuildContext context, {
    required LocalDownloadFolder folder,
    LocalFolderMetadata? existing,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => FixMatchDialog(
        folder: folder,
        existing: existing,
      ),
    );
    return result == true;
  }

  @override
  State<FixMatchDialog> createState() => _FixMatchDialogState();
}

class _FixMatchDialogState extends State<FixMatchDialog> {
  late final TextEditingController _searchCtrl;
  List<Media> _results = const [];
  bool _isLoading = false;
  bool _hasSearched = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final queries = LocalFolderMetadataService.buildSearchQueries(
      widget.folder.title,
    );
    final seed = widget.existing?.displayTitle?.trim().isNotEmpty == true
        ? widget.existing!.displayTitle!
        : (queries.isNotEmpty ? queries.first : widget.folder.title);
    _searchCtrl = TextEditingController(text: seed);
    _runSearch();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _runSearch() async {
    final query = _searchCtrl.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _isLoading = true;
      _error = null;
      _hasSearched = true;
    });

    try {
      final hits = await AnilistData.anilistSearch(
        isManga: false,
        query: query,
        isAdult: false,
      );
      if (!mounted) return;
      setState(() {
        _results = hits;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Search failed. Check your connection and try again.';
        _isLoading = false;
      });
    }
  }

  Future<void> _selectMatch(Media media) async {
    await LocalFolderMetadataService.to
        .applyManualMatch(widget.folder.folderPath, media);
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _pickLocalImage() async {
    final picked = await FilePicker.platform.pickFiles(
      dialogTitle: 'Choose Series Cover Image',
      type: FileType.image,
    );
    final path = picked?.files.single.path;
    if (path == null || path.trim().isEmpty) return;
    await LocalFolderMetadataService.to
        .applyLocalImage(widget.folder.folderPath, path);
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _resetMatch() async {
    await LocalFolderMetadataService.to.clearMatch(widget.folder);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.colors;

    return Dialog(
      backgroundColor: theme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: theme.outline.opaque(0.18)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 580),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const AnymeXText(
                          'Fix Match',
                          variant: TextVariant.bold,
                          size: 17,
                        ),
                        const SizedBox(height: 2),
                        AnymeXText(
                          widget.folder.title,
                          size: 12,
                          color: theme.onSurface.opaque(0.6),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: Icon(Icons.close_rounded,
                        color: theme.onSurface.opaque(0.75)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _runSearch(),
                      decoration: InputDecoration(
                        hintText: 'Search anime title on AniList',
                        isDense: true,
                        filled: true,
                        fillColor: theme.surfaceContainerHighest.opaque(0.5),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 11),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide:
                              BorderSide(color: theme.outline.opaque(0.18)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide:
                              BorderSide(color: theme.outline.opaque(0.18)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: _isLoading ? null : _runSearch,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.primary,
                      foregroundColor: theme.onPrimary,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text('Search'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _isLoading
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 10),
                            AnymeXText(
                              'Searching AniList...',
                              size: 12.5,
                              color: theme.onSurface.opaque(0.65),
                            ),
                          ],
                        ),
                      )
                    : _error != null
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.wifi_off_rounded,
                                    size: 36, color: theme.error),
                                const SizedBox(height: 8),
                                AnymeXText(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  size: 12.5,
                                  color: theme.onSurface.opaque(0.7),
                                ),
                                const SizedBox(height: 10),
                                TextButton.icon(
                                  onPressed: _runSearch,
                                  icon: const Icon(Icons.refresh_rounded,
                                      size: 16),
                                  label: const Text('Retry'),
                                ),
                              ],
                            ),
                          )
                        : _results.isEmpty
                            ? Center(
                                child: AnymeXText(
                                  _hasSearched
                                      ? 'No matches found. Try shortening the title or pick a local image.'
                                      : 'Type an anime title to search.',
                                  textAlign: TextAlign.center,
                                  size: 12.5,
                                  color: theme.onSurface.opaque(0.6),
                                ),
                              )
                            : ListView.separated(
                                itemCount: _results.length,
                                separatorBuilder: (_, __) => Divider(
                                  height: 1,
                                  color: theme.outline.opaque(0.1),
                                ),
                                itemBuilder: (_, index) {
                                  final item = _results[index];
                                  final poster = item.largePoster != '?' &&
                                          item.largePoster.isNotEmpty
                                      ? item.largePoster
                                      : item.poster;
                                  final metaParts = <String>[
                                    if (item.type.isNotEmpty && item.type != '?')
                                      item.type,
                                    if (item.totalEpisodes.isNotEmpty &&
                                        item.totalEpisodes != '?' &&
                                        item.totalEpisodes != '0')
                                      '${item.totalEpisodes} eps',
                                    if (item.rating.isNotEmpty &&
                                        item.rating != '?' &&
                                        item.rating != '0')
                                      '${item.rating}%',
                                  ];

                                  return InkWell(
                                    onTap: () => _selectMatch(item),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 8),
                                      child: Row(
                                        children: [
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            child: SizedBox(
                                              width: 42,
                                              height: 60,
                                              child: poster.isNotEmpty &&
                                                      poster != '?'
                                                  ? AnymeXImage(
                                                      imageUrl: poster,
                                                      width: 42,
                                                      height: 60,
                                                      fit: BoxFit.cover,
                                                      radius: 0,
                                                    )
                                                  : Container(
                                                      color: theme
                                                          .surfaceContainerHighest,
                                                      child: const Icon(
                                                          Icons.movie_outlined,
                                                          size: 18),
                                                    ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                AnymeXText(
                                                  item.displayTitle,
                                                  variant: TextVariant.semiBold,
                                                  size: 13.5,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                if (metaParts.isNotEmpty) ...[
                                                  const SizedBox(height: 3),
                                                  AnymeXText(
                                                    metaParts.join(' · '),
                                                    size: 11.5,
                                                    color: theme.onSurface
                                                        .opaque(0.6),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          Icon(
                                            Icons.check_circle_outline_rounded,
                                            size: 18,
                                            color:
                                                theme.onSurface.opaque(0.45),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: theme.outline.opaque(0.12)),
              const SizedBox(height: 10),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _pickLocalImage,
                    icon: const Icon(Icons.image_outlined, size: 16),
                    label: const Text('Local Image'),
                  ),
                  const Spacer(),
                  if (widget.existing != null)
                    TextButton(
                      onPressed: _resetMatch,
                      style: TextButton.styleFrom(
                        foregroundColor: theme.error,
                      ),
                      child: const Text('Reset Match'),
                    ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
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
