library;

import 'package:anymex/l10n/l10n_extension.dart';

import 'dart:io';

import 'package:anymex/controllers/custom_logo/custom_logo_service.dart';
import 'package:anymex/controllers/settings/methods.dart';
import 'package:anymex/models/custom_logo_model.dart';
import 'package:anymex/models/logo_animation_type.dart';
import 'package:anymex/utils/theme_extensions.dart';
import 'package:file_picker/file_picker.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_animated_logo.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_container.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_dialog.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_tile_builder.dart';
import 'package:anymex/widgets/common/anymex_slider_m3.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:anymex/l10n/ui_labels.dart';

class LogoAnimationPreviewDialog extends StatefulWidget {
  final LogoAnimationType initialAnimation;
  final Function(LogoAnimationType) onConfirm;

  const LogoAnimationPreviewDialog({
    super.key,
    required this.initialAnimation,
    required this.onConfirm,
  });

  @override
  State<LogoAnimationPreviewDialog> createState() =>
      _LogoAnimationPreviewDialogState();
}

class _LogoAnimationPreviewDialogState
    extends State<LogoAnimationPreviewDialog> {
  late LogoAnimationType _selectedAnimation;
  String? _selectedCustomLogoId;
  List<CustomLogo> _customLogos = [];
  Key _logoKey = UniqueKey();

  @override
  void initState() {
    super.initState();
    _selectedAnimation = widget.initialAnimation;
    _selectedCustomLogoId = CustomLogoService.getSelectedCustomLogoId();
    _customLogos = CustomLogoService.getCustomLogos();
  }

  void _replayAnimation() {
    setState(() {
      _logoKey = UniqueKey();
    });
  }

  String? _getActiveCustomLogoPath() {
    if (_selectedCustomLogoId == null || _selectedCustomLogoId!.isEmpty) {
      return null;
    }
    try {
      final match = _customLogos.firstWhere(
        (l) => l.id == _selectedCustomLogoId,
      );
      if (File(match.filePath).existsSync()) {
        return match.filePath;
      }
    } catch (_) {}
    return null;
  }

  CustomLogo? _getActiveCustomLogo() {
    if (_selectedCustomLogoId == null || _selectedCustomLogoId!.isEmpty) {
      return null;
    }
    try {
      return _customLogos.firstWhere(
        (l) => l.id == _selectedCustomLogoId,
      );
    } catch (_) {}
    return null;
  }

  String _getNextDefaultLogoName() {
    final existingNames =
        _customLogos.map((l) => l.name.trim().toLowerCase()).toSet();
    if (!existingNames.contains('my animated logo')) {
      return 'My Animated Logo';
    }
    int index = 1;
    while (existingNames.contains('my animated logo $index')) {
      index++;
    }
    return 'My Animated Logo $index';
  }

  void _showAddCustomLogoDialog() {
    final defaultName = _getNextDefaultLogoName();
    final nameController = TextEditingController(text: defaultName);
    CustomLogoSizeMode sizeMode = CustomLogoSizeMode.defaultSize;
    double customScale = 1.0;
    PlatformFile? selectedFile;
    bool isPicking = false;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final trimmedName = nameController.text.trim();
            final isEmpty = trimmedName.isEmpty;
            final isDuplicate = _customLogos.any(
              (l) => l.name.trim().toLowerCase() == trimmedName.toLowerCase(),
            );
            final String? errorText = isDuplicate
                ? context.l10n.logoNameExists
                : (isEmpty ? context.l10n.nameCannotBeEmpty : null);

            return AnymeXDialog(
              title: context.l10n.addCustomLogo,
              confirmText: context.l10n.saveLogo,
              isConfirmEnabled: selectedFile != null && !isDuplicate && !isEmpty,
              contentWidget: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (selectedFile == null)
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: isPicking
                            ? null
                            : () async {
                                setDialogState(() => isPicking = true);
                                try {
                                  final file =
                                      await CustomLogoService.pickLogoFile();
                                  if (file != null) {
                                    setDialogState(() => selectedFile = file);
                                  }
                                } catch (e) {
                                  snackBar(e
                                      .toString()
                                      .replaceAll('Exception: ', ''));
                                } finally {
                                  setDialogState(() => isPicking = false);
                                }
                              },
                        child: AnymeXContainer(
                          radius: 12,
                          color: dialogContext.colors.surfaceContainer,
                          padding: const EdgeInsets.symmetric(
                              vertical: 22, horizontal: 16),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isPicking
                                      ? Icons.hourglass_top_rounded
                                      : Icons.cloud_upload_outlined,
                                  size: 36,
                                  color: dialogContext.colors.primary,
                                ),
                                const SizedBox(height: 8),
                                AnymeXText(
                                  isPicking
                                      ? context.l10n.openingFilePicker
                                      : context.l10n.tapToChooseLogoFile,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                AnymeXText(
                                  context.l10n.pngJpgWebpGifMax20mb,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color:
                                        dialogContext.colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      AnymeXContainer(
                        radius: 12,
                        color: dialogContext.colors.surfaceContainer,
                        padding: const EdgeInsets.all(10),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                width: 44,
                                height: 44,
                                color: dialogContext
                                    .colors.surfaceContainerHighest,
                                child: selectedFile!.path != null &&
                                        !selectedFile!.path!
                                            .toLowerCase()
                                            .endsWith('.gif')
                                    ? Image.file(
                                        File(selectedFile!.path!),
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => Icon(
                                          Icons.image_outlined,
                                          color: dialogContext.colors.primary,
                                        ),
                                      )
                                    : Icon(
                                        Icons.image_outlined,
                                        color: dialogContext.colors.primary,
                                      ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AnymeXText(
                                    selectedFile!.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  AnymeXText(
                                    '${(selectedFile!.size / (1024 * 1024)).toStringAsFixed(2)} MB',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: dialogContext
                                          .colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: context.l10n.changeFile,
                              icon: Icon(
                                Icons.sync_rounded,
                                size: 20,
                                color: dialogContext.colors.primary,
                              ),
                              onPressed: isPicking
                                  ? null
                                  : () async {
                                      setDialogState(() => isPicking = true);
                                      try {
                                        final file = await CustomLogoService
                                            .pickLogoFile();
                                        if (file != null) {
                                          setDialogState(
                                              () => selectedFile = file);
                                        }
                                      } catch (e) {
                                        snackBar(e
                                            .toString()
                                            .replaceAll('Exception: ', ''));
                                      } finally {
                                        setDialogState(
                                            () => isPicking = false);
                                      }
                                    },
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    AnymeXText(
                      context.l10n.logoName,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nameController,
                      onChanged: (_) {
                        setDialogState(() {});
                      },
                      decoration: InputDecoration(
                        hintText: context.l10n.eGMyAnimeLogo,
                        errorText: errorText,
                        filled: true,
                        fillColor: dialogContext.colors.surfaceContainer,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                        errorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                              color: Colors.redAccent, width: 1),
                        ),
                        focusedErrorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                              color: Colors.redAccent, width: 1.5),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 12),
                    AnymeXContainer(
                      radius: 10,
                      color: dialogContext.colors.surfaceContainer,
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnymeXText(
                            context.l10n.sizeMode,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _buildIconOnlySizeModeSelector(
                            context: dialogContext,
                            currentMode: sizeMode,
                            onModeChanged: (newMode) {
                              setDialogState(() {
                                sizeMode = newMode;
                              });
                            },
                          ),
                          if (sizeMode == CustomLogoSizeMode.customScale) ...[
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                AnymeXText(
                                  context.l10n.scaleFactor,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                AnymeXText(
                                  '${(customScale * 100).toInt()}% (${(customScale * 200).toInt()}px)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: dialogContext.colors.primary,
                                  ),
                                ),
                              ],
                            ),
                            AnymeXSliderM3(
                              value: customScale.clamp(0.5, 3.0),
                              min: 0.5,
                              max: 3.0,
                              divisions: 25,
                              onChanged: (val) {
                                setDialogState(() {
                                  customScale = val;
                                });
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              onConfirm: () async {
                if (selectedFile == null) {
                  snackBar(context.l10n.pleaseChooseALogoFile);
                  return;
                }
                final currentName = nameController.text.trim();
                if (currentName.isEmpty ||
                    _customLogos.any((l) =>
                        l.name.trim().toLowerCase() ==
                        currentName.toLowerCase())) {
                  snackBar(context.l10n.aLogoWithThisNameAlready);
                  return;
                }
                try {
                  final newLogo = await CustomLogoService.savePickedLogoFile(
                    file: selectedFile!,
                    name: currentName,
                    sizeMode: sizeMode,
                    customScale: customScale,
                  );
                  if (mounted) {
                    setState(() {
                      _customLogos = CustomLogoService.getCustomLogos();
                      _selectedCustomLogoId = newLogo.id;
                      _logoKey = UniqueKey();
                    });
                    snackBar(context.l10n.addedSuccessfully(newLogo.name.toString()));
                  }
                } catch (e) {
                  snackBar(e.toString().replaceAll('Exception: ', ''));
                }
              },
            );
          },
        );
      },
    );
  }

  void _showEditCustomLogoDialog(CustomLogo logo) {
    final nameController = TextEditingController(text: logo.name);
    CustomLogoSizeMode sizeMode = logo.sizeMode;
    double customScale = logo.customScale;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final trimmedName = nameController.text.trim();
            final isEmpty = trimmedName.isEmpty;
            final isDuplicate = _customLogos.any(
              (l) =>
                  l.id != logo.id &&
                  l.name.trim().toLowerCase() == trimmedName.toLowerCase(),
            );
            final String? errorText = isDuplicate
                ? context.l10n.logoNameExists
                : (isEmpty ? context.l10n.nameCannotBeEmpty : null);

            return AnymeXDialog(
              title: context.l10n.editLogoSettings,
              confirmText: context.l10n.saveChanges2,
              isConfirmEnabled: !isDuplicate && !isEmpty,
              contentWidget: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnymeXContainer(
                      radius: 12,
                      color: dialogContext.colors.surfaceContainer,
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              width: 44,
                              height: 44,
                              color: dialogContext
                                  .colors.surfaceContainerHighest,
                              child: File(logo.filePath).existsSync() &&
                                      !logo.filePath
                                          .toLowerCase()
                                          .endsWith('.gif')
                                  ? Image.file(
                                      File(logo.filePath),
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Icon(
                                        Icons.image_outlined,
                                        color: dialogContext.colors.primary,
                                      ),
                                    )
                                  : Icon(
                                      Icons.image_outlined,
                                      color: dialogContext.colors.primary,
                                    ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AnymeXText(
                                  logo.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                AnymeXText(
                                  logo.formattedSize,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: dialogContext
                                        .colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    AnymeXText(
                      context.l10n.logoName,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nameController,
                      onChanged: (_) {
                        setDialogState(() {});
                      },
                      decoration: InputDecoration(
                        hintText: context.l10n.eGMyAnimeLogo,
                        errorText: errorText,
                        filled: true,
                        fillColor: dialogContext.colors.surfaceContainer,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                        errorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                              color: Colors.redAccent, width: 1),
                        ),
                        focusedErrorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                              color: Colors.redAccent, width: 1.5),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 12),
                    AnymeXContainer(
                      radius: 10,
                      color: dialogContext.colors.surfaceContainer,
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnymeXText(
                            context.l10n.sizeMode,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _buildIconOnlySizeModeSelector(
                            context: dialogContext,
                            currentMode: sizeMode,
                            onModeChanged: (newMode) {
                              setDialogState(() {
                                sizeMode = newMode;
                              });
                            },
                          ),
                          if (sizeMode == CustomLogoSizeMode.customScale) ...[
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                AnymeXText(
                                  context.l10n.scaleFactor,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                AnymeXText(
                                  '${(customScale * 100).toInt()}% (${(customScale * 200).toInt()}px)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: dialogContext.colors.primary,
                                  ),
                                ),
                              ],
                            ),
                            AnymeXSliderM3(
                              value: customScale.clamp(0.5, 3.0),
                              min: 0.5,
                              max: 3.0,
                              divisions: 25,
                              onChanged: (val) {
                                setDialogState(() {
                                  customScale = val;
                                });
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              onConfirm: () async {
                final currentName = nameController.text.trim();
                if (currentName.isEmpty ||
                    _customLogos.any((l) =>
                        l.id != logo.id &&
                        l.name.trim().toLowerCase() ==
                            currentName.toLowerCase())) {
                  snackBar(context.l10n.aLogoWithThisNameAlready);
                  return;
                }
                try {
                  final updated = await CustomLogoService.updateCustomLogo(
                    logo.id,
                    name: currentName,
                    sizeMode: sizeMode,
                    customScale: customScale,
                  );
                  if (updated != null && mounted) {
                    setState(() {
                      _customLogos = CustomLogoService.getCustomLogos();
                      _logoKey = UniqueKey();
                    });
                    snackBar(context.l10n.updatedSuccessfully(updated.name.toString()));
                  }
                } catch (e) {
                  snackBar(e.toString().replaceAll('Exception: ', ''));
                }
              },
            );
          },
        );
      },
    );
  }

  void _confirmDeleteCustomLogo(CustomLogo logo) {
    AnymeXDialog(
      title: context.l10n.deleteCustomLogo,
      message: context.l10n.areYouSureYouWantTo2(logo.name.toString()),
      confirmText: context.l10n.delete,
      onConfirm: () async {
        await CustomLogoService.deleteCustomLogo(logo.id);
        if (mounted) {
          setState(() {
            _customLogos = CustomLogoService.getCustomLogos();
            if (_selectedCustomLogoId == logo.id) {
              _selectedCustomLogoId = '';
            }
            _logoKey = UniqueKey();
          });
          snackBar(context.l10n.deleted(logo.name.toString()));
        }
      },
    ).show(context);
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;

    return SizedBox(
      height: (screenHeight * 0.65).clamp(440.0, 620.0),
      child: _buildLayout(),
    );
  }

  Widget _buildPreviewLogo(
      double size, String? activeCustomPath, CustomLogo? activeCustomLogo) {
    final isOriginal =
        activeCustomLogo?.sizeMode == CustomLogoSizeMode.originalSize;
    final isCustomScale =
        activeCustomLogo?.sizeMode == CustomLogoSizeMode.customScale;
    final customScale = activeCustomLogo?.customScale ?? 1.0;

    Widget logo = AnymeXAnimatedLogo(
      key: _logoKey,
      size: size,
      useOriginalSize: isOriginal ? true : null,
      autoPlay: true,
      forceCustomLogoPath: activeCustomPath,
      forceAnimationType:
          activeCustomPath == null ? _selectedAnimation : null,
    );

    if (isCustomScale) {
      logo = Transform.scale(
        scale: customScale,
        alignment: Alignment.center,
        child: logo,
      );
    }

    return logo;
  }

  Widget _buildIconOnlySizeModeSelector({
    required BuildContext context,
    required CustomLogoSizeMode currentMode,
    required ValueChanged<CustomLogoSizeMode> onModeChanged,
  }) {
    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerHighest.opaque(0.5, iReallyMeanIt: true),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildIconSegmentItem(
              context: context,
              icon: Icons.crop_square_rounded,
              tooltip: context.l10n.defaultSize200px,
              isSelected: currentMode == CustomLogoSizeMode.defaultSize,
              onTap: () => onModeChanged(CustomLogoSizeMode.defaultSize),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _buildIconSegmentItem(
              context: context,
              icon: Icons.aspect_ratio_rounded,
              tooltip: context.l10n.originalSize,
              isSelected: currentMode == CustomLogoSizeMode.originalSize,
              onTap: () => onModeChanged(CustomLogoSizeMode.originalSize),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _buildIconSegmentItem(
              context: context,
              icon: Icons.zoom_in_rounded,
              tooltip: context.l10n.customScale,
              isSelected: currentMode == CustomLogoSizeMode.customScale,
              onTap: () => onModeChanged(CustomLogoSizeMode.customScale),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIconSegmentItem({
    required BuildContext context,
    required IconData icon,
    required String tooltip,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? context.colors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: 20,
            color: isSelected
                ? context.colors.onPrimary
                : context.colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildLayout() {
    final activeCustomPath = _getActiveCustomLogoPath();
    final activeCustomLogo = _getActiveCustomLogo();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnymeXContainer(
          height: 160,
          radius: 16,
          clipBehavior: Clip.antiAlias,
          color: context.colors.surfaceContainer,
          child: Center(
            child: _buildPreviewLogo(120, activeCustomPath, activeCustomLogo),
          ),
        ),
        const SizedBox(height: 8),
        if (activeCustomLogo != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: _buildIconOnlySizeModeSelector(
              context: context,
              currentMode: activeCustomLogo.sizeMode,
              onModeChanged: (newMode) {
                CustomLogoService.setSizeMode(activeCustomLogo.id, newMode);
                setState(() {
                  _customLogos = CustomLogoService.getCustomLogos();
                  _logoKey = UniqueKey();
                });
              },
            ),
          ),
          const SizedBox(height: 6),
        ],
        Center(
          child: TextButton.icon(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.replay_rounded, size: 16),
            label: AnymeXText(context.l10n.replay,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            onPressed: _replayAnimation,
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: _buildAnimationList(),
        ),
      ],
    );
  }

  Widget _buildAnimationList() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Add Custom Logo Button
          AnymeXContainer(
            radius: 12,
            color: context.colors.primary.opaque(0.12, iReallyMeanIt: true),
            border: Border.all(
              color: context.colors.primary.opaque(0.35, iReallyMeanIt: true),
              width: 1.5,
            ),
            child: InkWell(
              onTap: _showAddCustomLogoDialog,
              borderRadius: BorderRadius.circular(12.multiplyRadius()),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_photo_alternate_rounded,
                        color: context.colors.primary, size: 20),
                    const SizedBox(width: 8),
                    AnymeXText(
                      context.l10n.addCustomLogoGifWebp,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: context.colors.primary,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_customLogos.isNotEmpty) ...[
            const SizedBox(height: 16),
            AnymeXText(
              context.l10n.customLogos,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            const SizedBox(height: 8),
            ...List.generate(_customLogos.length, (index) {
              final logo = _customLogos[index];
              final isSelected = _selectedCustomLogoId == logo.id;
              return AnymeXContainer(
                radius: 12,
                margin: const EdgeInsets.only(bottom: 8),
                color: isSelected
                    ? context.colors.primary.opaque(0.15, iReallyMeanIt: true)
                    : context.colors.surfaceContainer,
                border: Border.all(
                  color: isSelected
                      ? context.colors.primary
                      : Colors.transparent,
                  width: 1.5,
                ),
                child: ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: Image.file(
                        File(logo.filePath),
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Icon(Icons.image),
                      ),
                    ),
                  ),
                  title: AnymeXText(
                    logo.name,
                    style: TextStyle(
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.w600,
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        AnymeXText(
                          '${logo.formattedSize} • ',
                          style: TextStyle(
                            fontSize: 11,
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: logo.sizeMode !=
                                    CustomLogoSizeMode.defaultSize
                                ? context.colors.primary.opaque(0.2, iReallyMeanIt: true)
                                : context.colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                logo.sizeMode ==
                                        CustomLogoSizeMode.originalSize
                                    ? Icons.aspect_ratio
                                    : (logo.sizeMode ==
                                            CustomLogoSizeMode.customScale
                                        ? Icons.zoom_in
                                        : Icons.crop_square),
                                size: 11,
                                color: logo.sizeMode !=
                                        CustomLogoSizeMode.defaultSize
                                    ? context.colors.primary
                                    : context.colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 3),
                              AnymeXText(
                                logo.sizeMode ==
                                        CustomLogoSizeMode.originalSize
                                    ? 'Original'
                                    : (logo.sizeMode ==
                                            CustomLogoSizeMode.customScale
                                        ? context.l10n.customScalePercent((logo.customScale * 100).toInt())
                                        : 'Default'),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: logo.sizeMode !=
                                          CustomLogoSizeMode.defaultSize
                                      ? context.colors.primary
                                      : context.colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isSelected)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(Icons.check_circle_rounded,
                              color: context.colors.primary, size: 20),
                        ),
                      IconButton(
                        icon: Icon(Icons.tune_rounded,
                            size: 20, color: context.colors.primary),
                        tooltip: context.l10n.editLogoSettings,
                        onPressed: () => _showEditCustomLogoDialog(logo),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded,
                            size: 20, color: Colors.redAccent),
                        tooltip: context.l10n.deleteLogo,
                        onPressed: () => _confirmDeleteCustomLogo(logo),
                      ),
                    ],
                  ),
                  onTap: () {
                    setState(() {
                      _selectedCustomLogoId = logo.id;
                      _logoKey = UniqueKey();
                    });
                    CustomLogoService.selectCustomLogo(logo.id);
                  },
                ),
              );
            }),
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 8),
            AnymeXText(
              context.l10n.builtInStyles,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            const SizedBox(height: 8),
          ],
          AnymeXTileBuilder<LogoAnimationType>(
            items: LogoAnimationType.values,
            selectedItem: (_selectedCustomLogoId == null ||
                    _selectedCustomLogoId!.isEmpty)
                ? _selectedAnimation
                : null,
            getTitle: (type) => uiLabel(context.l10n, type.displayName),
            getSubtitle: (type) => uiLabel(context.l10n, type.description),
            onItemPressed: (type) {
              setState(() {
                _selectedAnimation = type;
                _selectedCustomLogoId = '';
                _logoKey = UniqueKey();
              });
              CustomLogoService.clearCustomLogoSelection();
              widget.onConfirm(type);
            },
          ),
        ],
      ),
    );
  }
}
