import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Full-screen pure-Flutter image cropper where the image (pinch-to-zoom & pan)
/// and the crop box (corner/edge handles) operate independently without interfering.
class AvatarCropperDialog extends StatefulWidget {
  final Uint8List imageBytes;

  const AvatarCropperDialog({super.key, required this.imageBytes});

  static Future<Uint8List?> show(
    BuildContext context, {
    required Uint8List imageBytes,
  }) {
    return showGeneralDialog<Uint8List>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black,
      pageBuilder: (_, _, _) => AvatarCropperDialog(imageBytes: imageBytes),
    );
  }

  @override
  State<AvatarCropperDialog> createState() => _AvatarCropperDialogState();
}

class _AvatarCropperDialogState extends State<AvatarCropperDialog> {
  static const double _minCropSize = 84.0;
  static const double _handleTouchSize = 40.0;

  final GlobalKey _boundaryKey = GlobalKey();
  final TransformationController _transformController =
      TransformationController();

  int _quarterTurns = 0;
  bool _isExporting = false;
  Size? _imageSize;
  Size? _canvasSize;
  Rect? _cropRect;

  @override
  void initState() {
    super.initState();
    _decodeDimensions();
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _decodeDimensions() {
    ui.decodeImageFromList(widget.imageBytes, (ui.Image img) {
      final size = Size(img.width.toDouble(), img.height.toDouble());
      img.dispose();
      if (!mounted) return;
      setState(() {
        _imageSize = size;
        _initCropRectIfReady();
      });
    });
  }

  Rect _fittedImageRect(Size canvas, Size raw, int quarterTurns) {
    final isSwapped = quarterTurns % 2 == 1;
    final imgW = isSwapped ? raw.height : raw.width;
    final imgH = isSwapped ? raw.width : raw.height;
    final scale = math.min(canvas.width / imgW, canvas.height / imgH);
    final dispW = imgW * scale;
    final dispH = imgH * scale;
    final left = (canvas.width - dispW) / 2.0;
    final top = (canvas.height - dispH) / 2.0;
    return Rect.fromLTWH(left, top, dispW, dispH);
  }

  void _initCropRectIfReady() {
    final canvas = _canvasSize;
    final raw = _imageSize;
    if (canvas == null || raw == null) return;
    final imgRect = _fittedImageRect(canvas, raw, _quarterTurns);
    final side = math
        .min(imgRect.width, imgRect.height)
        .clamp(_minCropSize, math.min(canvas.width, canvas.height))
        .toDouble();
    final initialSide = (side * 0.86).clamp(_minCropSize, side).toDouble();
    _cropRect = Rect.fromCenter(
      center: imgRect.center,
      width: initialSide,
      height: initialSide,
    );
  }

  void _rotate90() {
    HapticFeedback.selectionClick();
    setState(() {
      _quarterTurns = (_quarterTurns + 1) % 4;
      _transformController.value = Matrix4.identity();
      _cropRect = null;
      _initCropRectIfReady();
    });
  }

  void _resizeCorner({
    required bool isLeft,
    required bool isTop,
    required Offset delta,
  }) {
    final rect = _cropRect;
    final canvas = _canvasSize;
    if (rect == null || canvas == null) return;

    final anchorX = isLeft ? rect.right : rect.left;
    final anchorY = isTop ? rect.bottom : rect.top;
    final maxW = isLeft ? anchorX : (canvas.width - anchorX);
    final maxH = isTop ? anchorY : (canvas.height - anchorY);
    final maxSide = math.min(maxW, maxH).toDouble();
    if (maxSide < _minCropSize) return;

    final signedDx = isLeft ? -delta.dx : delta.dx;
    final signedDy = isTop ? -delta.dy : delta.dy;
    final step = signedDx.abs() > signedDy.abs() ? signedDx : signedDy;
    final nextSide = (rect.width + step).clamp(_minCropSize, maxSide).toDouble();

    final left = isLeft ? anchorX - nextSide : anchorX;
    final top = isTop ? anchorY - nextSide : anchorY;

    setState(() {
      _cropRect = Rect.fromLTWH(left, top, nextSide, nextSide);
    });
  }

  void _moveCropBox(Offset delta) {
    final rect = _cropRect;
    final canvas = _canvasSize;
    if (rect == null || canvas == null) return;

    final newLeft = (rect.left + delta.dx)
        .clamp(0.0, math.max(0.0, canvas.width - rect.width))
        .toDouble();
    final newTop = (rect.top + delta.dy)
        .clamp(0.0, math.max(0.0, canvas.height - rect.height))
        .toDouble();
    setState(() {
      _cropRect = Rect.fromLTWH(newLeft, newTop, rect.width, rect.height);
    });
  }

  Future<void> _confirmCrop() async {
    final crop = _cropRect;
    if (_isExporting || crop == null) return;
    setState(() => _isExporting = true);
    HapticFeedback.mediumImpact();

    try {
      final boundary = _boundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        if (mounted) Navigator.of(context).pop();
        return;
      }

      const double pixelRatio = 2.5;
      final fullImage = await boundary.toImage(pixelRatio: pixelRatio);

      final srcRect = Rect.fromLTWH(
        (crop.left * pixelRatio).clamp(0.0, fullImage.width.toDouble()),
        (crop.top * pixelRatio).clamp(0.0, fullImage.height.toDouble()),
        (crop.width * pixelRatio).clamp(1.0, fullImage.width.toDouble()),
        (crop.height * pixelRatio).clamp(1.0, fullImage.height.toDouble()),
      );

      final outSize = srcRect.width.round().clamp(64, 1440);
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImageRect(
        fullImage,
        srcRect,
        Rect.fromLTWH(0, 0, outSize.toDouble(), outSize.toDouble()),
        Paint()..filterQuality = FilterQuality.high,
      );
      final picture = recorder.endRecording();
      final croppedImage = await picture.toImage(outSize, outSize);
      final byteData =
          await croppedImage.toByteData(format: ui.ImageByteFormat.png);

      fullImage.dispose();
      croppedImage.dispose();
      picture.dispose();

      if (!mounted) return;
      Navigator.of(context).pop(byteData?.buffer.asUint8List());
    } catch (_) {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  List<Widget> _buildIndependentCropHandles(Rect rect) {
    const half = _handleTouchSize / 2;
    return [
      // 4 independent corner resize handles
      _cornerHandle(
        left: rect.left - half,
        top: rect.top - half,
        onDrag: (d) => _resizeCorner(isLeft: true, isTop: true, delta: d),
      ),
      _cornerHandle(
        left: rect.right - half,
        top: rect.top - half,
        onDrag: (d) => _resizeCorner(isLeft: false, isTop: true, delta: d),
      ),
      _cornerHandle(
        left: rect.left - half,
        top: rect.bottom - half,
        onDrag: (d) => _resizeCorner(isLeft: true, isTop: false, delta: d),
      ),
      _cornerHandle(
        left: rect.right - half,
        top: rect.bottom - half,
        onDrag: (d) => _resizeCorner(isLeft: false, isTop: false, delta: d),
      ),
      // 4 edge midpoint handles to reposition the crop box independently
      _cornerHandle(
        left: rect.center.dx - half,
        top: rect.top - half,
        onDrag: _moveCropBox,
      ),
      _cornerHandle(
        left: rect.center.dx - half,
        top: rect.bottom - half,
        onDrag: _moveCropBox,
      ),
      _cornerHandle(
        left: rect.left - half,
        top: rect.center.dy - half,
        onDrag: _moveCropBox,
      ),
      _cornerHandle(
        left: rect.right - half,
        top: rect.center.dy - half,
        onDrag: _moveCropBox,
      ),
    ];
  }

  Widget _cornerHandle({
    required double left,
    required double top,
    required void Function(Offset delta) onDrag,
  }) {
    return Positioned(
      left: left,
      top: top,
      width: _handleTouchSize,
      height: _handleTouchSize,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanUpdate: (details) => onDrag(details.delta),
        child: const SizedBox.expand(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final canvas = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  if (_canvasSize != canvas) {
                    _canvasSize = canvas;
                    if (_cropRect == null && _imageSize != null) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted && _cropRect == null) {
                          setState(_initCropRectIfReady);
                        }
                      });
                    }
                  }

                  final imgRect = _imageSize != null
                      ? _fittedImageRect(canvas, _imageSize!, _quarterTurns)
                      : null;

                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      // Image layer: handles pan + pinch-to-zoom anywhere freely
                      RepaintBoundary(
                        key: _boundaryKey,
                        child: Container(
                          color: Colors.black,
                          child: imgRect == null
                              ? Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: colors.questBlue,
                                  ),
                                )
                              : InteractiveViewer(
                                  transformationController:
                                      _transformController,
                                  minScale: 1.0,
                                  maxScale: 5.0,
                                  boundaryMargin: const EdgeInsets.all(400),
                                  child: SizedBox(
                                    width: canvas.width,
                                    height: canvas.height,
                                    child: Center(
                                      child: SizedBox(
                                        width: imgRect.width,
                                        height: imgRect.height,
                                        child: RotatedBox(
                                          quarterTurns: _quarterTurns,
                                          child: Image.memory(
                                            widget.imageBytes,
                                            fit: BoxFit.contain,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                      ),
                      // Visual overlay (non-interactive)
                      if (_cropRect != null)
                        IgnorePointer(
                          child: CustomPaint(
                            painter: _CropOverlayPainter(cropRect: _cropRect!),
                          ),
                        ),
                      // Independent corner & edge handles for the crop box
                      if (_cropRect != null)
                        ..._buildIndependentCropHandles(_cropRect!),
                    ],
                  );
                },
              ),
            ),
            Container(
              height: 64,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              color: Colors.black,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed:
                        _isExporting ? null : () => Navigator.of(context).pop(),
                    child: Text(
                      'Cancel',
                      style: TextStyle(
                        color: colors.emerald,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Rotate 90°',
                    onPressed: _isExporting ? null : _rotate90,
                    icon: const Icon(
                      LucideIcons.rotateCcw,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  TextButton(
                    onPressed: _isExporting || _cropRect == null
                        ? null
                        : _confirmCrop,
                    child: _isExporting
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colors.emerald,
                            ),
                          )
                        : Text(
                            'Done',
                            style: TextStyle(
                              color: colors.emerald,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CropOverlayPainter extends CustomPainter {
  final Rect cropRect;

  const _CropOverlayPainter({required this.cropRect});

  @override
  void paint(Canvas canvas, Size size) {
    // Dimmed overlay outside the crop box
    final overlayPath = Path()
      ..addRect(Offset.zero & size)
      ..addRect(cropRect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      overlayPath,
      Paint()..color = Colors.black.withValues(alpha: 0.56),
    );

    // 3x3 rule-of-thirds grid
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.42)
      ..strokeWidth = 0.8;

    final thirdW = cropRect.width / 3;
    final thirdH = cropRect.height / 3;
    for (int i = 1; i <= 2; i++) {
      final x = cropRect.left + thirdW * i;
      canvas.drawLine(
        Offset(x, cropRect.top),
        Offset(x, cropRect.bottom),
        gridPaint,
      );
      final y = cropRect.top + thirdH * i;
      canvas.drawLine(
        Offset(cropRect.left, y),
        Offset(cropRect.right, y),
        gridPaint,
      );
    }

    // Outer border
    canvas.drawRect(
      cropRect,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Thick white corner L-brackets & edge midpoints
    final handlePaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.square;

    const len = 20.0;
    final l = cropRect.left;
    final t = cropRect.top;
    final r = cropRect.right;
    final b = cropRect.bottom;
    final cx = cropRect.center.dx;
    final cy = cropRect.center.dy;

    // Top-left
    canvas.drawLine(Offset(l, t), Offset(l + len, t), handlePaint);
    canvas.drawLine(Offset(l, t), Offset(l, t + len), handlePaint);
    // Top-right
    canvas.drawLine(Offset(r - len, t), Offset(r, t), handlePaint);
    canvas.drawLine(Offset(r, t), Offset(r, t + len), handlePaint);
    // Bottom-left
    canvas.drawLine(Offset(l, b - len), Offset(l, b), handlePaint);
    canvas.drawLine(Offset(l, b), Offset(l + len, b), handlePaint);
    // Bottom-right
    canvas.drawLine(Offset(r - len, b), Offset(r, b), handlePaint);
    canvas.drawLine(Offset(r, b - len), Offset(r, b), handlePaint);

    // Midpoint ticks
    const tick = 10.0;
    canvas.drawLine(Offset(cx - tick, t), Offset(cx + tick, t), handlePaint);
    canvas.drawLine(Offset(cx - tick, b), Offset(cx + tick, b), handlePaint);
    canvas.drawLine(Offset(l, cy - tick), Offset(l, cy + tick), handlePaint);
    canvas.drawLine(Offset(r, cy - tick), Offset(r, cy + tick), handlePaint);
  }

  @override
  bool shouldRepaint(covariant _CropOverlayPainter oldDelegate) =>
      oldDelegate.cropRect != cropRect;
}
