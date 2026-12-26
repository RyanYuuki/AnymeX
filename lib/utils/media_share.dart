import 'package:anymex/controllers/service_handler/service_handler.dart';
import 'package:anymex/models/Media/media.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_bottomsheet.dart';
import 'package:anymex/widgets/non_widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:anymex/widgets/anymex_widgets/anymex_text.dart';
import 'package:anymex/l10n/l10n_extension.dart';
import 'package:get/get.dart';

class MediaShare {
  static Future<void> showOptions({
    required BuildContext context,
    required Media baseMedia,
    required Media? hydratedMedia,
    required bool isManga,
  }) async {
    final selectedService = serviceHandler.serviceType.value;
    final resolvedService = _resolveShareService(
      selectedService: selectedService,
      mediaService: baseMedia.serviceType,
    );

    AnymeXSheet.custom(
      Builder(
        builder: (sheetContext) {
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.public_rounded),
                  title: AnymeXText(
                    resolvedService == null
                        ? Get.context!.l10n.shareTrackingLink
                        : Get.context!.l10n.shareServiceLink(_serviceLabel(resolvedService)),
                  ),
                  subtitle:
                      AnymeXText(Get.context!.l10n.shareWithYourSelectedTrackingService),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    final link = _buildTrackingShareLink(
                      service: resolvedService,
                      baseMedia: baseMedia,
                      hydratedMedia: hydratedMedia,
                      isManga: isManga,
                    );
                    await _shareLink(
                      link: link,
                      fallbackMessage:
                          Get.context!.l10n.trackingLinkUnavailable,
                      title: hydratedMedia?.title ?? baseMedia.title,
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.share_rounded),
                  title: AnymeXText(Get.context!.l10n.shareAnymexLink),
                  subtitle: AnymeXText(Get.context!.l10n.opensDirectlyInAnymex),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    final link = _buildAnymexShareLink(
                      service: resolvedService,
                      baseMedia: baseMedia,
                      hydratedMedia: hydratedMedia,
                      isManga: isManga,
                    );
                    await _shareLink(
                      link: link,
                      fallbackMessage:
                          Get.context!.l10n.anymexLinkUnavailable,
                      title: hydratedMedia?.title ?? baseMedia.title,
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
      context,
      showDragHandle: true,
    );
  }

  static Future<void> _shareLink({
    required String? link,
    required String fallbackMessage,
    required String title,
  }) async {
    if (link == null) {
      snackBar(fallbackMessage);
      return;
    }
    await Share.share(link, subject: title);
  }

  static ServicesType? _resolveShareService({
    required ServicesType selectedService,
    required ServicesType mediaService,
  }) {
    if (selectedService != ServicesType.extensions) {
      return selectedService;
    }
    if (mediaService != ServicesType.extensions) {
      return mediaService;
    }
    return null;
  }

  static String _serviceLabel(ServicesType service) {
    switch (service) {
      case ServicesType.anilist:
        return 'AniList';
      case ServicesType.mal:
        return 'MyAnimeList';
      case ServicesType.simkl:
        return 'Simkl';
      case ServicesType.trakt:
        return 'Trakt';
      case ServicesType.mangabaka:
        return 'MangaBaka';
      case ServicesType.mangaupdates:
        return 'MangaUpdates';
      case ServicesType.kitsu:
        return 'Kitsu';
      case ServicesType.extensions:
      case ServicesType.offline:
        return Get.context!.l10n.trackingLabel;
    }
  }

  static String? _buildTrackingShareLink({
    required ServicesType? service,
    required Media baseMedia,
    required Media? hydratedMedia,
    required bool isManga,
  }) {
    if (service == null) return null;

    switch (service) {
      case ServicesType.anilist:
        final id =
            _resolveAnilistId(baseMedia: baseMedia, hydrated: hydratedMedia);
        if (id == null) return null;
        final path = isManga ? 'manga' : 'anime';
        return 'https://anilist.co/$path/$id';
      case ServicesType.mal:
        final id = _resolveMalId(baseMedia: baseMedia, hydrated: hydratedMedia);
        if (id == null) return null;
        final path = isManga ? 'manga' : 'anime';
        return 'https://myanimelist.net/$path/$id';
      case ServicesType.simkl:
        if (isManga) return null;
        final id =
            _resolveSimklId(baseMedia: baseMedia, hydrated: hydratedMedia);
        if (id == null) return null;
        final path =
            _isSimklMovie(baseMedia: baseMedia, hydrated: hydratedMedia)
                ? 'movie'
                : 'anime';
        return 'https://simkl.com/$path/$id';
      case ServicesType.trakt:
        final id = _extractNumericId(baseMedia.id);
        if (id == null) return null;
        final path = baseMedia.type == 'SERIES' ? 'shows' : 'movies';
        return 'https://trakt.tv/$path/$id';
      case ServicesType.mangabaka:
        final id = _extractNumericId(baseMedia.id);
        if (id == null) return null;
        return 'https://mangabaka.org/manga/$id';
      case ServicesType.mangaupdates:
        final id = _extractNumericId(baseMedia.id);
        if (id == null) return null;
        return 'https://www.mangaupdates.com/series.html?id=$id';
      case ServicesType.kitsu:
        final id = _extractNumericId(baseMedia.id);
        if (id == null) return null;
        final path = isManga ? 'manga' : 'anime';
        return 'https://kitsu.io/$path/$id';
      case ServicesType.extensions:
      case ServicesType.offline:
        return null;
    }
  }

  static String? _buildAnymexShareLink({
    required ServicesType? service,
    required Media baseMedia,
    required Media? hydratedMedia,
    required bool isManga,
  }) {
    if (service == null) return null;

    switch (service) {
      case ServicesType.anilist:
        final id =
            _resolveAnilistId(baseMedia: baseMedia, hydrated: hydratedMedia);
        if (id == null) return null;
        final path = isManga ? 'manga' : 'anime';
        return 'anymex://anilist/$path/$id';
      case ServicesType.mal:
        final id = _resolveMalId(baseMedia: baseMedia, hydrated: hydratedMedia);
        if (id == null) return null;
        final path = isManga ? 'manga' : 'anime';
        return 'anymex://mal/$path/$id';
      case ServicesType.simkl:
        if (isManga) return null;
        final id =
            _resolveSimklId(baseMedia: baseMedia, hydrated: hydratedMedia);
        if (id == null) return null;
        final path =
            _isSimklMovie(baseMedia: baseMedia, hydrated: hydratedMedia)
                ? 'movie'
                : 'anime';
        return 'anymex://simkl/$path/$id';
      case ServicesType.trakt:
        final id = _extractNumericId(baseMedia.id);
        if (id == null) return null;
        final path = baseMedia.type == 'SERIES' ? 'shows' : 'movies';
        return 'anymex://trakt/$path/$id';
      case ServicesType.mangabaka:
        final id = _extractNumericId(baseMedia.id);
        if (id == null) return null;
        return 'anymex://mangabaka/manga/$id';
      case ServicesType.mangaupdates:
        final id = _extractNumericId(baseMedia.id);
        if (id == null) return null;
        return 'anymex://mangaupdates/manga/$id';
      case ServicesType.kitsu:
        final id = _extractNumericId(baseMedia.id);
        if (id == null) return null;
        final path = isManga ? 'manga' : 'anime';
        return 'anymex://kitsu/$path/$id';
      case ServicesType.extensions:
      case ServicesType.offline:
        return null;
    }
  }

  static String? _resolveAnilistId({
    required Media baseMedia,
    required Media? hydrated,
  }) {
    if (baseMedia.serviceType == ServicesType.anilist) {
      return _extractNumericId(baseMedia.id);
    }
    return _extractNumericId(hydrated?.id ?? baseMedia.id);
  }

  static String? _resolveMalId({
    required Media baseMedia,
    required Media? hydrated,
  }) {
    if (baseMedia.serviceType == ServicesType.mal) {
      return _extractNumericId(baseMedia.id);
    }

    final mappedMalId = _extractNumericId(hydrated?.idMal ?? '');
    if (mappedMalId != null) return mappedMalId;

    return _extractNumericId(baseMedia.idMal);
  }

  static String? _resolveSimklId({
    required Media baseMedia,
    required Media? hydrated,
  }) {
    if (baseMedia.serviceType == ServicesType.simkl) {
      return _extractNumericId(baseMedia.id.split('*').first);
    }

    final detailId = hydrated?.id;
    if (detailId == null) return null;
    return _extractNumericId(detailId.split('*').first);
  }

  static bool _isSimklMovie({
    required Media baseMedia,
    required Media? hydrated,
  }) {
    final mediaId = (hydrated?.id ?? baseMedia.id).toUpperCase();
    final mediaType = (hydrated?.type ?? baseMedia.type).toUpperCase();
    return mediaId.contains('*MOVIE') ||
        mediaType.contains('MOVIE') ||
        mediaType.contains('FILM');
  }

  static String? _extractNumericId(String rawId) {
    final trimmed = rawId.trim();
    if (trimmed.isEmpty || trimmed == '0') return null;
    final match = RegExp(r'\d+').firstMatch(trimmed);
    return match?.group(0);
  }
}
