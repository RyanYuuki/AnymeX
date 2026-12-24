class CardCustomization {
  final double scale;
  final String aspectRatio;
  final bool isLandscape;
  final double bottomHeight;
  final int titleLines;
  final String ratingPosition;

  const CardCustomization({
    this.scale = 1.0,
    this.aspectRatio = '2:3',
    this.isLandscape = false,
    this.bottomHeight = 66.0,
    this.titleLines = 1,
    this.ratingPosition = 'top_right',
  });

  CardCustomization copyWith({
    double? scale,
    String? aspectRatio,
    bool? isLandscape,
    double? bottomHeight,
    int? titleLines,
    String? ratingPosition,
  }) {
    return CardCustomization(
      scale: scale ?? this.scale,
      aspectRatio: aspectRatio ?? this.aspectRatio,
      isLandscape: isLandscape ?? this.isLandscape,
      bottomHeight: bottomHeight ?? this.bottomHeight,
      titleLines: titleLines ?? this.titleLines,
      ratingPosition: ratingPosition ?? this.ratingPosition,
    );
  }

  double get ratioValue {
    if (isLandscape) return 16.0 / 9.0;
    return switch (aspectRatio) {
      '3:4' => 3.0 / 4.0,
      '1:1' => 1.0,
      '9:16' => 9.0 / 16.0,
      _ => 2.0 / 3.0,
    };
  }

  double cardWidth(bool isDesktop, [int styleIndex = 0]) {
    if (isLandscape) {
      final baseWidth = isDesktop ? 230.0 : 185.0;
      return baseWidth * scale;
    }
    final baseWidth = isDesktop ? 168.0 : 132.0;
    return baseWidth * scale;
  }

  double posterHeight(int styleIndex, bool isDesktop) {
    final w = cardWidth(isDesktop, styleIndex);
    if (isLandscape) {
      return w / (16.0 / 9.0);
    }
    return w / ratioValue;
  }

  double getBottomHeight(int styleIndex, bool isDesktop) {
    final lineHeight = isDesktop ? 20.0 : 18.0;
    final w = cardWidth(isDesktop, styleIndex);
    return switch (styleIndex) {
      0 => 12.0 + (titleLines * lineHeight) + 20.0,
      1 => 0.0,
      2 => 12.0 + (titleLines * lineHeight) + 22.0,
      3 => 28.0 + (titleLines * lineHeight) + 20.0,
      4 => 12.0 + (titleLines * lineHeight) + 18.0,
      5 => (w * 0.40).clamp(60.0, 92.0) + ((titleLines - 1) * lineHeight),
      _ => 12.0 + (titleLines * lineHeight) + 20.0,
    };
  }

  double getExtraHeight(int styleIndex, bool isDesktop) {
    return getBottomHeight(styleIndex, isDesktop);
  }

  double getCardHeight(int styleIndex, bool isDesktop) {
    final posterH = posterHeight(styleIndex, isDesktop);
    final extra = getExtraHeight(styleIndex, isDesktop);
    return posterH + extra;
  }

  double getCardAspectRatio(int styleIndex, bool isDesktop) {
    final w = cardWidth(isDesktop, styleIndex);
    final h = getCardHeight(styleIndex, isDesktop);
    return h > 0 ? (w / h) : 0.65;
  }

  double totalHeight(bool isDesktop) {
    return getCardHeight(0, isDesktop);
  }

  Map<String, dynamic> toJson() => {
        'scale': scale,
        'aspectRatio': aspectRatio,
        'isLandscape': isLandscape,
        'bottomHeight': bottomHeight,
        'titleLines': titleLines,
        'ratingPosition': ratingPosition,
      };

  factory CardCustomization.fromJson(Map<String, dynamic> json) {
    final scaleVal = (json['scale'] as num?)?.toDouble() ??
        (json['customScale'] as num?)?.toDouble() ??
        1.0;
    final ratioStr = json['aspectRatio'] as String? ?? '2:3';
    final isLandscape = json['isLandscape'] as bool? ?? false;
    final bottomH = (json['bottomHeight'] as num?)?.toDouble() ??
        (json['containerHeight'] as num?)?.toDouble() ??
        66.0;
    final lines = (json['titleLines'] as num?)?.toInt() ?? 1;
    final ratingPos = json['ratingPosition'] as String? ?? 'top_right';

    return CardCustomization(
      scale: scaleVal.clamp(0.70, 1.40),
      aspectRatio: ratioStr,
      isLandscape: isLandscape,
      bottomHeight: bottomH.clamp(45.0, 95.0),
      titleLines: lines.clamp(1, 3),
      ratingPosition: ratingPos,
    );
  }

  static const defaultStyle = CardCustomization();
  static const defaultCustomization = CardCustomization();
  static const exoticStyle = CardCustomization();
  static const minimalExoticStyle = CardCustomization();
  static const saikouStyle = CardCustomization();
  static const modernStyle = CardCustomization();
}

typedef CustomCardStyle = CardCustomization;
