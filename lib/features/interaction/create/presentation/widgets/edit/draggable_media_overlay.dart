import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quest/features/interaction/create/data/models/media_overlay_item.dart';

/// Interactive draggable, pinch-resizable, and rotatable overlay widget
/// for captions and emoji stickers on [MediaEditPreviewScreen].
class DraggableMediaOverlay extends StatefulWidget {
  final MediaOverlayItem item;
  final Size canvasSize;
  final ValueChanged<MediaOverlayItem> onChanged;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final void Function(bool isDragging, bool isOverTrash)? onDragStateChanged;
  final VoidCallback? onDelete;

  const DraggableMediaOverlay({
    super.key,
    required this.item,
    required this.canvasSize,
    required this.onChanged,
    this.onTap,
    this.onDoubleTap,
    this.onDragStateChanged,
    this.onDelete,
  });

  @override
  State<DraggableMediaOverlay> createState() => _DraggableMediaOverlayState();
}

class _DraggableMediaOverlayState extends State<DraggableMediaOverlay> {
  double _baseScale = 1.0;
  double _baseRotation = 0.0;
  Offset _lastFocalPoint = Offset.zero;
  bool _isDragging = false;
  bool _isOverTrash = false;

  bool _checkOverTrash(double normalizedY, double normalizedX) {
    return normalizedY > 0.84 && (normalizedX - 0.5).abs() < 0.22;
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.canvasSize.width > 0 ? widget.canvasSize.width : 360.0;
    final h = widget.canvasSize.height > 0 ? widget.canvasSize.height : 640.0;
    final center = Offset(widget.item.x * w, widget.item.y * h);

    return Positioned(
      left: center.dx - 140,
      top: center.dy - 60,
      width: 280,
      height: 120,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: widget.onTap,
        onDoubleTap: widget.onDoubleTap,
        onScaleStart: (details) {
          _baseScale = widget.item.scale;
          _baseRotation = widget.item.rotation;
          _lastFocalPoint = details.focalPoint;
          setState(() => _isDragging = true);
          widget.onDragStateChanged?.call(true, false);
        },
        onScaleUpdate: (details) {
          final delta = details.focalPoint - _lastFocalPoint;
          _lastFocalPoint = details.focalPoint;

          final nextX = (widget.item.x + delta.dx / w).clamp(0.05, 0.95);
          final nextY = (widget.item.y + delta.dy / h).clamp(0.06, 0.94);
          final nextScale = (_baseScale * details.scale).clamp(0.4, 4.0);
          final nextRotation = _baseRotation + details.rotation;

          final overTrash = _checkOverTrash(nextY, nextX);
          if (overTrash != _isOverTrash) {
            _isOverTrash = overTrash;
            if (overTrash) HapticFeedback.lightImpact();
          }
          widget.onDragStateChanged?.call(true, overTrash);

          widget.onChanged(
            widget.item.copyWith(
              x: nextX,
              y: nextY,
              scale: nextScale,
              rotation: nextRotation,
            ),
          );
        },
        onScaleEnd: (_) {
          final shouldDelete = _isOverTrash;
          setState(() {
            _isDragging = false;
            _isOverTrash = false;
          });
          widget.onDragStateChanged?.call(false, false);
          if (shouldDelete) {
            HapticFeedback.mediumImpact();
            widget.onDelete?.call();
          }
        },
        child: Center(
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 120),
            opacity: _isOverTrash ? 0.45 : 1.0,
            child: Transform.rotate(
              angle: widget.item.rotation,
              child: Transform.scale(
                scale: widget.item.scale * (_isDragging ? 1.04 : 1.0),
                child: widget.item.type == MediaOverlayType.sticker
                    ? Text(
                        widget.item.text,
                        style: const TextStyle(fontSize: 48),
                      )
                    : _buildCaptionChip(widget.item),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCaptionChip(MediaOverlayItem item) {
    final Color bg;
    final List<Shadow> shadows;
    switch (item.styleIndex) {
      case 1:
        bg = item.color.withValues(alpha: 0.55);
        shadows = const [];
        break;
      case 2:
        bg = Colors.transparent;
        shadows = const [
          Shadow(color: Colors.black87, blurRadius: 8, offset: Offset(0, 2)),
        ];
        break;
      case 0:
      default:
        bg = item.color;
        shadows = const [];
        break;
    }

    return Container(
      constraints: const BoxConstraints(maxWidth: 260),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        boxShadow: item.styleIndex == 2
            ? null
            : const [
                BoxShadow(
                  color: Colors.black38,
                  blurRadius: 8,
                  offset: Offset(0, 3),
                ),
              ],
      ),
      child: Text(
        item.text,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.bold,
          shadows: shadows,
        ),
      ),
    );
  }
}
