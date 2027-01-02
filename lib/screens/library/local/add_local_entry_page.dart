import 'dart:convert';
import 'dart:io';

import 'package:anymex/controllers/local_library/local_library_controller.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:anymex/services/local_library/local_library_paths.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_image.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_section_builder.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tabbar.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile.dart';
import 'package:anymex/widgets/common/anymex_scaffold.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart'
    show ItemType;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

class AddLocalEntryPage extends StatefulWidget {
  final ItemType type;

  const AddLocalEntryPage({super.key, required this.type});

  @override
  State<AddLocalEntryPage> createState() => _AddLocalEntryPageState();
}

class _AddLocalEntryPageState extends State<AddLocalEntryPage> {
  static const List<ItemType> _tabTypes = [
    ItemType.anime,
    ItemType.manga,
    ItemType.novel,
  ];

  late ItemType _activeType;
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final _genresController = TextEditingController();
  final List<({String sourcePath, TextEditingController nameCtrl})> _chapters =
      [];

  String? _coverPath;
  String? _videoFolderPath;
  bool _isSaving = false;
  bool _isPicking = false;

  @override
  void initState() {
    super.initState();
    _activeType = widget.type;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _genresController.dispose();
    for (final c in _chapters) {
      c.nameCtrl.dispose();
    }
    super.dispose();
  }

  String _sanitizeFolderName(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
    return cleaned.isEmpty
        ? 'Entry_${DateTime.now().millisecondsSinceEpoch}'
        : cleaned;
  }

  InputDecoration _inputDecoration(
    BuildContext context, {
    required String hintText,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    final colors = context.colors;
    return InputDecoration(
      filled: true,
      fillColor: colors.surfaceContainerHighest.opaque(0.35, iReallyMeanIt: true),
      hintText: hintText,
      hintStyle: TextStyle(
        fontSize: 13,
        color: colors.onSurface.opaque(0.45, iReallyMeanIt: true),
      ),
      prefixIcon: Icon(
        prefixIcon,
        size: 18,
        color: colors.onSurface.opaque(0.55, iReallyMeanIt: true),
      ),
      suffixIcon: suffixIcon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: colors.onSurface.opaque(0.08, iReallyMeanIt: true),
          width: 0.5,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: colors.primary.opaque(0.45, iReallyMeanIt: true),
          width: 1.2,
        ),
      ),
    );
  }

  Future<void> _pickCover() async {
    if (_isPicking) return;
    _isPicking = true;
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.image);
      if (!mounted) return;
      final picked = res?.files.singleOrNull?.path;
      if (picked != null && picked.trim().isNotEmpty) {
        setState(() => _coverPath = picked);
      }
    } catch (e) {
      if (mounted) {
        errorSnackBar(context.l10n.couldNotSelectFolder(e.toString()));
      }
    } finally {
      _isPicking = false;
    }
  }

  Future<void> _pickVideoFolder() async {
    if (_isPicking) return;
    _isPicking = true;
    try {
      final picked = await FilePicker.platform.getDirectoryPath();
      if (!mounted) return;
      if (picked != null && picked.trim().isNotEmpty) {
        final normalized = p.normalize(picked.trim());
        setState(() {
          _videoFolderPath = normalized;
          if (_titleController.text.trim().isEmpty) {
            final base = p.basename(normalized);
            if (base.isNotEmpty) {
              _titleController.text = base;
            }
          }
        });
      }
    } catch (e) {
      if (mounted) {
        errorSnackBar(context.l10n.couldNotSelectFolder(e.toString()));
      }
    } finally {
      _isPicking = false;
    }
  }

  Future<void> _pickChapterFiles() async {
    if (_isPicking) return;
    _isPicking = true;
    try {
      final extensions = _activeType == ItemType.manga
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
        allowMultiple: true,
      );
      if (!mounted || res == null || res.files.isEmpty) return;
      setState(() {
        for (final f in res.files) {
          final path = f.path;
          if (path == null || path.trim().isEmpty) continue;
          _chapters.add((
            sourcePath: p.normalize(path.trim()),
            nameCtrl: TextEditingController(),
          ));
        }
      });
    } catch (e) {
      if (mounted) {
        errorSnackBar(context.l10n.couldNotSelectFolder(e.toString()));
      }
    } finally {
      _isPicking = false;
    }
  }

  Future<void> _saveEntry() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      errorSnackBar(context.l10n.entryTitleRequired);
      return;
    }
    setState(() => _isSaving = true);
    try {
      final baseDir = await LocalLibraryPaths.resolveTypeSubfolder(_activeType);
      final baseName = _sanitizeFolderName(title);
      var folderName = baseName;
      var suffix = 2;
      while (await Directory(p.join(baseDir, folderName)).exists()) {
        folderName = '$baseName ($suffix)';
        suffix++;
      }
      final entryDir = Directory(p.join(baseDir, folderName));
      await entryDir.create(recursive: true);

      String? savedCoverName;
      if (_coverPath != null && File(_coverPath!).existsSync()) {
        final ext = p.extension(_coverPath!).isNotEmpty
            ? p.extension(_coverPath!)
            : '.jpg';
        savedCoverName = 'cover$ext';
        await File(_coverPath!).copy(p.join(entryDir.path, savedCoverName));
      }

      final savedChapters = <Map<String, dynamic>>[];
      if (_activeType != ItemType.anime) {
        for (var i = 0; i < _chapters.length; i++) {
          final item = _chapters[i];
          final src = File(item.sourcePath);
          if (!await src.exists()) continue;
          final fileName = p.basename(src.path);
          final destPath = p.join(entryDir.path, fileName);
          if (p.normalize(src.path) != p.normalize(destPath)) {
            await src.copy(destPath);
          }
          final customName = item.nameCtrl.text.trim();
          savedChapters.add({
            'file': fileName,
            'name': customName.isNotEmpty
                ? customName
                : p.basenameWithoutExtension(fileName),
            'number': i + 1,
          });
        }
      }

      final genres = _genresController.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      final meta = <String, dynamic>{
        'title': title,
        'type': _activeType.name,
        if (_descController.text.trim().isNotEmpty)
          'description': _descController.text.trim(),
        if (genres.isNotEmpty) 'genres': genres,
        if (savedCoverName != null) 'cover': savedCoverName,
        if (_activeType == ItemType.anime &&
            _videoFolderPath != null &&
            _videoFolderPath!.trim().isNotEmpty)
          'sourceFolder': _videoFolderPath!.trim(),
        if (savedChapters.isNotEmpty) 'chapters': savedChapters,
      };

      final metaFile = File(p.join(entryDir.path, 'metadata.json'));
      await metaFile.writeAsString(json.encode(meta));

      await LocalLibraryController.to.scanType(_activeType);
      if (!mounted) return;
      snackBar(context.l10n.entryCreated);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        errorSnackBar(context.l10n.couldNotSelectFolder(e.toString()));
        setState(() => _isSaving = false);
      }
    }
  }

  Widget _buildStyledField({
    required TextEditingController controller,
    required String hintText,
    required IconData prefixIcon,
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: context.colors.onSurface,
      ),
      decoration: _inputDecoration(
        context,
        hintText: hintText,
        prefixIcon: prefixIcon,
      ),
    );
  }

  Widget _buildPosterPicker(BuildContext context) {
    final colors = context.colors;
    final hasCover = _coverPath != null && File(_coverPath!).existsSync();

    return GestureDetector(
      onTap: _pickCover,
      child: Container(
        width: 118,
        height: 172,
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest.opaque(0.35, iReallyMeanIt: true),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: hasCover
                ? colors.primary.opaque(0.45, iReallyMeanIt: true)
                : colors.onSurface.opaque(0.1, iReallyMeanIt: true),
            width: hasCover ? 1.2 : 0.7,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasCover)
              AnymeXImage(
                imageUrl: _coverPath!,
                width: 118,
                height: 172,
                radius: 0,
                fit: BoxFit.cover,
              )
            else
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.add_photo_alternate_outlined,
                    size: 30,
                    color: colors.primary,
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: AnymeXText(
                      context.l10n.pickCoverImage,
                      size: 11,
                      color: colors.onSurfaceVariant,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                    ),
                  ),
                ],
              ),
            if (hasCover)
              Positioned(
                top: 6,
                right: 6,
                child: Material(
                  color: Colors.black.opaque(0.65, iReallyMeanIt: true),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _coverPath = null),
                    child: const Padding(
                      padding: EdgeInsets.all(5),
                      child: Icon(
                        Icons.close_rounded,
                        size: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typeLabel = switch (_activeType) {
      ItemType.anime => context.l10n.media,
      ItemType.manga => context.l10n.manga,
      ItemType.novel => context.l10n.novel,
    };

    return AnymeXScaffold(
      showHeader: true,
      headerTitle: context.l10n.createLocalEntry,
      headerSubtitle: typeLabel,
      headerBottomHeight: 42,
      headerBottom: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        child: AnymeXTabBar(
          selectTabs: [
            context.l10n.media,
            context.l10n.manga,
            context.l10n.novel,
          ],
          icons: const [
            Icons.movie_creation_outlined,
            Icons.menu_book_outlined,
            Icons.auto_stories_outlined,
          ],
          size: AnymeXTabBarSize.s,
          selectedIndex: _tabTypes.indexOf(_activeType).clamp(0, 2),
          onTabSelected: (index) {
            final next = _tabTypes[index];
            if (next != _activeType) {
              setState(() {
                _activeType = next;
                for (final c in _chapters) {
                  c.nameCtrl.dispose();
                }
                _chapters.clear();
              });
            }
          },
        ),
      ),
      headerAction: IconButton(
        tooltip: context.l10n.save,
        onPressed: _isSaving ? null : _saveEntry,
        icon: _isSaving
            ? const SizedBox(
                width: 18,
                height: 18,
                child: AnymeXProgressIndicator(strokeWidth: 2),
              )
            : Icon(Icons.check_rounded, color: colors.primary),
      ),
      body: Builder(
        builder: (ctx) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16.0,
            AnymeXHeaderScope.of(ctx),
            16.0,
            32.0,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildPosterPicker(context),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            children: [
                              _buildStyledField(
                                controller: _titleController,
                                hintText: context.l10n.entryTitle,
                                prefixIcon: Icons.title_rounded,
                              ),
                              const SizedBox(height: 10),
                              _buildStyledField(
                                controller: _descController,
                                hintText: context.l10n.entryDescription,
                                prefixIcon: Icons.notes_rounded,
                                maxLines: 4,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildStyledField(
                      controller: _genresController,
                      hintText: context.l10n.entryGenres,
                      prefixIcon: Icons.category_outlined,
                    ),
                    const SizedBox(height: 18),
                    if (_activeType == ItemType.anime)
                      AnymeXSectionBuilder(
                        title: context.l10n.mediaSource,
                        margin: EdgeInsets.zero,
                        children: [
                          AnymeXTile(
                            icon: Icons.folder_open_rounded,
                            title: context.l10n.selectVideoFolder,
                            subtitle: _videoFolderPath ??
                                context.l10n.noFolderSelected,
                            trailing: _videoFolderPath != null
                                ? IconButton(
                                    icon: Icon(
                                      Icons.close_rounded,
                                      color: colors.onSurfaceVariant,
                                    ),
                                    onPressed: () =>
                                        setState(() => _videoFolderPath = null),
                                  )
                                : null,
                            onTap: _pickVideoFolder,
                          ),
                        ],
                      )
                    else
                      AnymeXSectionBuilder(
                        title: context.l10n.chaptersAndVolumes,
                        margin: EdgeInsets.zero,
                        children: [
                          AnymeXTile(
                            icon: Icons.note_add_outlined,
                            title: context.l10n.addChapterVolume,
                            subtitle: _chapters.isEmpty
                                ? context.l10n.noChaptersAdded
                                : context.l10n
                                    .folderItemCount(_chapters.length),
                            onTap: _pickChapterFiles,
                          ),
                          for (var i = 0; i < _chapters.length; i++)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 4, 4, 8),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _chapters[i].nameCtrl,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontFamily: 'Linotte',
                                        color: colors.onSurface,
                                      ),
                                      decoration: _inputDecoration(
                                        context,
                                        hintText: p.basenameWithoutExtension(
                                            _chapters[i].sourcePath),
                                        prefixIcon: Icons.menu_book_outlined,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: Icon(
                                      Icons.remove_circle_outline_rounded,
                                      color: colors.error,
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        final removed = _chapters.removeAt(i);
                                        removed.nameCtrl.dispose();
                                      });
                                    },
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
