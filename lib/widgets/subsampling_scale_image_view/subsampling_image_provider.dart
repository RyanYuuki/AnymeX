import 'package:anymex/l10n/l10n_extension.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:anymex/controllers/services/storage/anymex_cache_manager.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_progress.dart';
import 'package:anymex_extension_runtime_bridge/anymex_extension_runtime_bridge.dart';
import 'package:extended_image/extended_image.dart' as ext;
import 'package:anymex/utils/image_cropper.dart';
import 'subsampling_scale_image_view.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/utils/theme_extensions.dart';

class SubsamplingImageProvider extends StatefulWidget {
  static const int _maxCachedFiles = 60;
  static final Map<String, File> _resolvedFileCache = {};

  static File? getCachedFile(String url) {
    final file = _resolvedFileCache[url];
    if (file != null && file.existsSync()) return file;
    if (file != null) _resolvedFileCache.remove(url);
    return null;
  }

  static void cacheResolvedFile(String url, File file) {
    if (_resolvedFileCache.length >= _maxCachedFiles &&
        !_resolvedFileCache.containsKey(url)) {
      _resolvedFileCache.remove(_resolvedFileCache.keys.first);
    }
    _resolvedFileCache[url] = file;
  }

  final PageUrl page;
  final BoxFit fit;
  final Alignment alignment;
  final bool cropBorders;
  final bool isContinuousMode;
  final Widget? placeholder;
  final Function(double width, double height)? onImageLoaded;
  final double? width;
  final double? height;
  final Future<File?>? upscaledFileFuture;

  const SubsamplingImageProvider({
    super.key,
    required this.page,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
    required this.cropBorders,
    this.isContinuousMode = false,
    this.placeholder,
    this.onImageLoaded,
    this.width,
    this.height,
    this.upscaledFileFuture,
  });

  @override
  State<SubsamplingImageProvider> createState() =>
      _SubsamplingImageProviderState();
}

class _SubsamplingImageProviderState extends State<SubsamplingImageProvider> {
  Future<File>? _loadFuture;
  File? _resolvedFile;
  File? _upscaledFile;

  @override
  void initState() {
    super.initState();
    _initLoad();
    _subscribeUpscale();
  }

  @override
  void didUpdateWidget(SubsamplingImageProvider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page.url != widget.page.url) {
      _upscaledFile = null;
      _resolvedFile = null;
      _initLoad();
      _subscribeUpscale();
    } else if (oldWidget.upscaledFileFuture != widget.upscaledFileFuture) {
      _subscribeUpscale();
    }
  }

  void _subscribeUpscale() {
    widget.upscaledFileFuture?.then((file) {
      if (file != null && mounted) {
        setState(() {
          _upscaledFile = file;
          _resolvedFile = file;
          _loadFuture = Future.value(file);
        });
      }
    });
  }

  void _initLoad() {
    if (_upscaledFile != null) {
      _resolvedFile = _upscaledFile;
      _loadFuture = Future.value(_upscaledFile);
      return;
    }
    final url = widget.page.url;
    if (url.startsWith('http')) {
      final cached = SubsamplingImageProvider.getCachedFile(url);
      if (cached != null) {
        _resolvedFile = cached;
        _loadFuture = Future.value(cached);
        return;
      }
      _resolvedFile = null;
      _loadFuture = AnymeXCacheManager.instance
          .getSingleFile(
            url,
            headers: widget.page.headers,
          )
          .then((file) {
        SubsamplingImageProvider.cacheResolvedFile(url, file);
        return file;
      });
    } else {
      final file = File(url);
      _resolvedFile = file.existsSync() ? file : null;
      _loadFuture = Future.value(file);
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectiveUrl = _upscaledFile?.path ?? widget.page.url;
    final effectiveHeaders =
        _upscaledFile != null ? null : widget.page.headers;

    if (widget.isContinuousMode) {
      final url = effectiveUrl;
      if (url.startsWith('http')) {
        return ext.ExtendedImage.network(
          url,
          headers: effectiveHeaders,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          alignment: widget.alignment,
          isAntiAlias: false,
          enableLoadState: true,
          loadStateChanged: (ext.ExtendedImageState state) {
            if (state.extendedImageLoadState == ext.LoadState.loading) {
              return widget.placeholder;
            }
            if (state.extendedImageLoadState == ext.LoadState.completed &&
                state.extendedImageInfo != null) {
              final img = state.extendedImageInfo!.image;
              widget.onImageLoaded
                  ?.call(img.width.toDouble(), img.height.toDouble());
            }
            if (state.extendedImageLoadState == ext.LoadState.failed) {
              return _buildErrorWidget(context, () => state.reLoadImage());
            }
            return null;
          },
        );
      } else {
        final file = File(url);
        if (file.existsSync()) {
          return ext.ExtendedImage.file(
            file,
            scale: 1.0,
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            alignment: widget.alignment,
            isAntiAlias: false,
            enableLoadState: true,
            clearMemoryCacheWhenDispose: true,
            loadStateChanged: (ext.ExtendedImageState state) {
              if (state.extendedImageLoadState == ext.LoadState.loading) {
                return widget.placeholder;
              }
              if (state.extendedImageLoadState == ext.LoadState.completed &&
                  state.extendedImageInfo != null) {
                final img = state.extendedImageInfo!.image;
                widget.onImageLoaded
                    ?.call(img.width.toDouble(), img.height.toDouble());
              }
              if (state.extendedImageLoadState == ext.LoadState.failed) {
                return _buildErrorWidget(context, () => state.reLoadImage());
              }
              return null;
            },
          );
        } else {
          return _buildErrorWidget(context, () {
            setState(() {
              _initLoad();
            });
          });
        }
      }
    }

    if (Platform.isLinux) {
      if (widget.cropBorders) {
        return CroppedNetworkImage(
          url: effectiveUrl,
          headers: effectiveHeaders,
          fit: widget.fit,
          alignment: widget.alignment,
          cropThreshold: 30,
          placeholder: widget.placeholder,
        );
      } else {
        final url = effectiveUrl;
        if (url.startsWith('http')) {
          return ext.ExtendedImage.network(
            url,
            headers: effectiveHeaders,
            width: widget.width,
            height: widget.height,
            fit: widget.fit,
            alignment: widget.alignment,
            enableLoadState: true,
            loadStateChanged: (ext.ExtendedImageState state) {
              if (state.extendedImageLoadState == ext.LoadState.loading) {
                return widget.placeholder;
              }
              if (state.extendedImageLoadState == ext.LoadState.failed) {
                return _buildErrorWidget(context, () => state.reLoadImage());
              }
              return null;
            },
          );
        } else {
          final file = File(url);
          if (file.existsSync()) {
            return ext.ExtendedImage.file(
              file,
              scale: 1.0,
              width: widget.width,
              height: widget.height,
              fit: widget.fit,
              alignment: widget.alignment,
              enableLoadState: true,
              clearMemoryCacheWhenDispose: true,
            );
          } else {
            return _buildErrorWidget(context, () {
              setState(() {
                _initLoad();
              });
            });
          }
        }
      }
    }

    Widget buildResolvedFile(File file) {
      final scaleType = widget.fit == BoxFit.fitWidth
          ? ScaleType.fitWidth
          : ScaleType.centerInside;
      Widget subsamplingView = SubsamplingScaleImageView(
        key: ValueKey(file.path),
        image: FileImage(file, scale: 1.0),
        resolvedFilePath: file.path,
        cropBorders: widget.cropBorders,
        fit: widget.fit,
        minimumScaleType: scaleType,
        panEnabled: false,
        zoomEnabled: false,
        quickScaleEnabled: false,
      );
      if (widget.width != null) {
        subsamplingView = SizedBox(
          width: widget.width,
          child: subsamplingView,
        );
      }
      return subsamplingView;
    }

    final syncFile = _resolvedFile;
    if (syncFile != null && syncFile.existsSync()) {
      return buildResolvedFile(syncFile);
    }

    return FutureBuilder<File>(
      future: _loadFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return widget.placeholder ??
              const Center(child: AnymeXProgressIndicator());
        }
        if (snapshot.hasData && snapshot.data != null) {
          final file = snapshot.data!;
          if (file.existsSync()) {
            return buildResolvedFile(file);
          }
        }
        return _buildErrorWidget(context, () {
          setState(() {
            _initLoad();
          });
        });
      },
    );
  }

  Widget _buildErrorWidget(BuildContext context, VoidCallback onRetry) {
    final colors = context.colors;
    final content = Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.error.opaque(0.12, iReallyMeanIt: true),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.broken_image_rounded,
                color: colors.error,
                size: 32,
              ),
            ),
            const SizedBox(height: 12),
            AnymeXText(context.l10n.failedToLoadPage,
              variant: TextVariant.bold,
              size: 14,
            ),
            const SizedBox(height: 6),
            AnymeXText(
              context.l10n.tapRetryToAttemptLoading,
              size: 12,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(height: 14),
            InkWell(
              onTap: onRetry,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.refresh_rounded,
                      size: 16,
                      color: colors.onPrimary,
                    ),
                    const SizedBox(width: 8),
                    AnymeXText(
                      context.l10n.actionRetry,
                      variant: TextVariant.bold,
                      size: 13,
                      color: colors.onPrimary,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (widget.height != null && widget.width != null) {
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: content,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenHeight = MediaQuery.of(context).size.height;
        final targetHeight = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : (constraints.hasBoundedWidth
                ? constraints.maxWidth * 1.4
                : screenHeight * 0.7);
        return SizedBox(
          width: constraints.hasBoundedWidth ? constraints.maxWidth : double.infinity,
          height: targetHeight > 0 ? targetHeight : screenHeight * 0.7,
          child: content,
        );
      },
    );
  }
}
