import 'package:flutter/material.dart';

enum MediaOverlayType { caption, sticker }

/// Represents a draggable, pinch-resizable, and rotatable caption or emoji
/// sticker placed on top of a photo or video in [MediaEditPreviewScreen].
class MediaOverlayItem {
  final String id;
  final MediaOverlayType type;
  final String text;

  /// Normalized canvas coordinates in [0.0, 1.0].
  final double x;
  final double y;

  /// Pinch scale factor clamped to [0.4, 4.0].
  final double scale;

  /// Rotation in radians.
  final double rotation;

  /// Background/accent color for caption pills.
  final Color color;

  /// Visual style preset: 0 = solid pill, 1 = translucent, 2 = shadow text only.
  final int styleIndex;

  const MediaOverlayItem({
    required this.id,
    required this.type,
    required this.text,
    this.x = 0.5,
    this.y = 0.5,
    this.scale = 1.0,
    this.rotation = 0.0,
    this.color = Colors.black87,
    this.styleIndex = 0,
  });

  MediaOverlayItem copyWith({
    String? id,
    MediaOverlayType? type,
    String? text,
    double? x,
    double? y,
    double? scale,
    double? rotation,
    Color? color,
    int? styleIndex,
  }) {
    return MediaOverlayItem(
      id: id ?? this.id,
      type: type ?? this.type,
      text: text ?? this.text,
      x: x ?? this.x,
      y: y ?? this.y,
      scale: scale ?? this.scale,
      rotation: rotation ?? this.rotation,
      color: color ?? this.color,
      styleIndex: styleIndex ?? this.styleIndex,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'text': text,
        'x': x,
        'y': y,
        'scale': scale,
        'rotation': rotation,
        'color': color.toARGB32(),
        'styleIndex': styleIndex,
      };

  factory MediaOverlayItem.fromJson(Map<String, dynamic> json) {
    return MediaOverlayItem(
      id: json['id']?.toString() ?? '',
      type: json['type'] == 'sticker'
          ? MediaOverlayType.sticker
          : MediaOverlayType.caption,
      text: json['text']?.toString() ?? '',
      x: (json['x'] as num?)?.toDouble() ?? 0.5,
      y: (json['y'] as num?)?.toDouble() ?? 0.5,
      scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
      rotation: (json['rotation'] as num?)?.toDouble() ?? 0.0,
      color: Color((json['color'] as int?) ?? Colors.black87.toARGB32()),
      styleIndex: (json['styleIndex'] as int?) ?? 0,
    );
  }
}
