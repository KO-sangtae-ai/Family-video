class PlaySettings {
  final String photoSize; // 'small', 'medium', 'large'
  final String fontSize; // 'normal', 'large', 'xlarge'
  final int slideSeconds; // 6, 4, 2

  const PlaySettings({
    this.photoSize = 'medium',
    this.fontSize = 'large',
    this.slideSeconds = 4,
  });

  double get photoHeightFactor {
    switch (photoSize) {
      case 'small':
        return 0.42;
      case 'large':
        return 0.62;
      default:
        return 0.52;
    }
  }

  double get photoWidthFactor {
    switch (photoSize) {
      case 'small':
        return 0.70;
      case 'large':
        return 0.90;
      default:
        return 0.82;
    }
  }

  double messageFont(bool isCompact) {
    switch (fontSize) {
      case 'normal':
        return isCompact ? 16.0 : 21.0;
      case 'xlarge':
        return isCompact ? 22.0 : 30.0;
      default:
        return isCompact ? 18.0 : 25.0;
    }
  }

  double badgeFont(bool isCompact) {
    switch (fontSize) {
      case 'normal':
        return isCompact ? 14.0 : 17.0;
      case 'xlarge':
        return isCompact ? 18.0 : 23.0;
      default:
        return isCompact ? 15.0 : 19.0;
    }
  }

  int get slideMillis {
    if (slideSeconds <= 2) return 2500;
    return slideSeconds * 1000;
  }

  PlaySettings copyWith({
    String? photoSize,
    String? fontSize,
    int? slideSeconds,
  }) {
    return PlaySettings(
      photoSize: photoSize ?? this.photoSize,
      fontSize: fontSize ?? this.fontSize,
      slideSeconds: slideSeconds ?? this.slideSeconds,
    );
  }

  Map<String, dynamic> toJson() => {
        'photoSize': photoSize,
        'fontSize': fontSize,
        'slideSeconds': slideSeconds,
      };

  factory PlaySettings.fromJson(Map<String, dynamic> json) => PlaySettings(
        photoSize: (json['photoSize'] as String?) ?? 'medium',
        fontSize: (json['fontSize'] as String?) ?? 'large',
        slideSeconds: (json['slideSeconds'] as int?) ?? 4,
      );
}
