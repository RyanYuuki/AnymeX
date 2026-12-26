import 'package:anymex/utils/function.dart';
import 'package:flutter/material.dart';

class MediaEntryTileData {
  final String numberLabel;
  final String? title;
  final String? subtitle;
  final String? description;
  final String? thumbnail;
  final String? dateLabel;
  final String? metaLabel;
  final String? ratingText;
  final double progress;
  final bool isCompleted;
  final bool isCurrent;
  final bool isFiller;
  final bool isRecap;
  final bool isLocked;
  final bool hasMusic;
  final bool isAnime;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget? trailingAction;

  MediaEntryTileData({
    required this.numberLabel,
    this.title,
    this.subtitle,
    this.description,
    this.thumbnail,
    String? dateLabel,
    this.metaLabel,
    this.ratingText,
    this.progress = 0.0,
    this.isCompleted = false,
    this.isCurrent = false,
    this.isFiller = false,
    this.isRecap = false,
    this.isLocked = false,
    this.hasMusic = false,
    this.isAnime = true,
    this.onTap,
    this.onLongPress,
    this.trailingAction,
  }) : dateLabel = formatEntryReleaseDate(dateLabel);

  bool get hasThumbnail => thumbnail != null && thumbnail!.trim().isNotEmpty;
}

String? formatEntryReleaseDate(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  final numeric = num.tryParse(trimmed)?.toInt();
  if (numeric != null && numeric > 0) {
    return calcTime(numeric.toString());
  }

  final isoCandidate = trimmed.contains('/') && !trimmed.contains(':')
      ? trimmed.replaceAll('/', '-')
      : trimmed;
  if (DateTime.tryParse(isoCandidate) != null) {
    return calcTime(isoCandidate);
  }

  return trimmed;
}
