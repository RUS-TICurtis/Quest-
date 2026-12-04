import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';
import 'package:quest/features/interaction/create/data/models/create_submission_payload.dart';
import 'package:quest/features/interaction/create/data/models/media_overlay_item.dart';
import 'widgets/edit/draggable_media_overlay.dart';
import 'widgets/edit/edit_top_bar.dart';
import 'widgets/edit/edit_sticker_drawer.dart';
import 'widgets/edit/edit_caption_overlay.dart';
import 'widgets/edit/edit_bottom_bar.dart';

class MediaEditPreviewScreen extends StatefulWidget {
  final CreateSubmissionPayload payload;

  const MediaEditPreviewScreen({
    super.key,
    required this.payload,
  });

  @override
  State<MediaEditPreviewScreen> createState() => _MediaEditPreviewScreenState();
}

class _MediaEditPreviewScreenState extends State<MediaEditPreviewScreen> {
  VideoPlayerController? _videoController;
  bool _isVideoInitialized = false;
  bool _isMuted = false;

  String _caption = '';
  Color _captionColor = Colors.black87;
  bool _isEditingCaption = false;
  String? _editingOverlayId;
  final List<MediaOverlayItem> _overlayItems = [];
  bool _isDraggingOverlay = false;
  bool _isOverTrash = false;

  @override
  void initState() {
    super.initState();
    _caption = widget.payload.overlayCaption ?? '';
    _captionColor = widget.payload.overlayColor ?? Colors.black87;
    _isMuted = widget.payload.isMuted;

    if (widget.payload.overlayItems.isNotEmpty) {
      _overlayItems.addAll(widget.payload.overlayItems);
    } else {
      if (_caption.isNotEmpty) {
        _overlayItems.add(
          MediaOverlayItem(
            id: 'cap_init',
            type: MediaOverlayType.caption,
            text: _caption,
            y: 0.72,
            color: _captionColor,
          ),
        );
      }
      for (var i = 0; i < widget.payload.stickers.length; i++) {
        _overlayItems.add(
          MediaOverlayItem(
            id: 'stk_init_$i',
            type: MediaOverlayType.sticker,
            text: widget.payload.stickers[i],
            x: (0.3 + (i % 3) * 0.2).clamp(0.15, 0.85),
            y: (0.28 + (i ~/ 3) * 0.14).clamp(0.15, 0.8),
          ),
        );
      }
    }

    if (widget.payload.isVideo && widget.payload.mediaPath != null) {
      _initVideo(widget.payload.mediaPath!);
    }
  }

  Future<void> _initVideo(String path) async {
    try {
      final file = File(path);
      _videoController = VideoPlayerController.file(file);
      await _videoController!.initialize();
      _videoController!.setLooping(true);
      _videoController!.setVolume(_isMuted ? 0.0 : 1.0);
      await _videoController!.play();
      if (mounted) setState(() => _isVideoInitialized = true);
    } catch (e) {
      debugPrint('[MediaEditPreviewScreen] Video init error: $e');
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  void _toggleMute() {
    setState(() {
      _isMuted = !_isMuted;
      _videoController?.setVolume(_isMuted ? 0.0 : 1.0);
    });
  }

  void _onStickerSelected(String sticker) {
    setState(() {
      _overlayItems.add(
        MediaOverlayItem(
          id: 'stk_${DateTime.now().millisecondsSinceEpoch}',
          type: MediaOverlayType.sticker,
          text: sticker,
          x: 0.5,
          y: 0.45,
        ),
      );
    });
  }

  void _openCaptionEditor({MediaOverlayItem? existing}) {
    setState(() {
      _editingOverlayId = existing?.id;
      _caption = existing?.text ?? '';
      _captionColor = existing?.color ?? _captionColor;
      _isEditingCaption = true;
    });
  }

  void _commitCaptionEdit() {
    final trimmed = _caption.trim();
    setState(() {
      if (_editingOverlayId != null) {
        final idx = _overlayItems.indexWhere((e) => e.id == _editingOverlayId);
        if (idx != -1) {
          if (trimmed.isEmpty) {
            _overlayItems.removeAt(idx);
          } else {
            _overlayItems[idx] = _overlayItems[idx].copyWith(
              text: trimmed,
              color: _captionColor,
            );
          }
        }
      } else if (trimmed.isNotEmpty) {
        _overlayItems.add(
          MediaOverlayItem(
            id: 'cap_${DateTime.now().millisecondsSinceEpoch}',
            type: MediaOverlayType.caption,
            text: trimmed,
            x: 0.5,
            y: 0.68,
            color: _captionColor,
          ),
        );
      }
      _editingOverlayId = null;
      _isEditingCaption = false;
    });
  }

  void _onNext() {
    final captions = _overlayItems
        .where((e) => e.type == MediaOverlayType.caption)
        .map((e) => e.text)
        .toList();
    final stickers = _overlayItems
        .where((e) => e.type == MediaOverlayType.sticker)
        .map((e) => e.text)
        .toList();
    final updatedPayload = widget.payload.copyWith(
      overlayCaption: captions.isNotEmpty ? captions.join(' ') : null,
      overlayColor: _captionColor,
      stickers: stickers,
      overlayItems: List.unmodifiable(_overlayItems),
      isMuted: _isMuted,
    );
    context.push('/share-experience', extra: updatedPayload);
  }

  Future<void> _onDiscard() async {
    if (_overlayItems.isNotEmpty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.grey[900],
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Discard edits?', style: TextStyle(color: Colors.white)),
          content: const Text(
            'If you go back now, you will lose your caption and stickers.',
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep Editing', style: TextStyle(color: Colors.white70)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Discard', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
      if (discard != true) return;
    }
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final mediaPath = widget.payload.mediaPath;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Full-Screen Media Canvas
          GestureDetector(
            onTap: () {
              if (_isEditingCaption) {
                setState(() => _isEditingCaption = false);
              } else if (_videoController != null) {
                if (_videoController!.value.isPlaying) {
                  _videoController!.pause();
                } else {
                  _videoController!.play();
                }
              }
            },
            child: Center(
              child: widget.payload.isVideo
                  ? (_isVideoInitialized && _videoController != null)
                      ? AspectRatio(
                          aspectRatio: _videoController!.value.aspectRatio,
                          child: VideoPlayer(_videoController!),
                        )
                      : const CircularProgressIndicator(color: Colors.white)
                  : (mediaPath != null)
                      ? Image.file(
                          File(mediaPath),
                          fit: BoxFit.contain,
                          width: double.infinity,
                          height: double.infinity,
                        )
                      : const SizedBox.shrink(),
            ),
          ),

          // 2. Draggable / Pinch-Resizable / Rotatable Captions & Emoji Stickers
          if (_overlayItems.isNotEmpty && !_isEditingCaption)
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final canvasSize = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  return Stack(
                    children: _overlayItems.map((item) {
                      return DraggableMediaOverlay(
                        key: ValueKey(item.id),
                        item: item,
                        canvasSize: canvasSize,
                        onChanged: (updated) {
                          setState(() {
                            final idx = _overlayItems
                                .indexWhere((e) => e.id == updated.id);
                            if (idx != -1) _overlayItems[idx] = updated;
                          });
                        },
                        onTap: item.type == MediaOverlayType.caption
                            ? () => _openCaptionEditor(existing: item)
                            : null,
                        onDoubleTap: item.type == MediaOverlayType.caption
                            ? () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  final idx = _overlayItems
                                      .indexWhere((e) => e.id == item.id);
                                  if (idx != -1) {
                                    _overlayItems[idx] = item.copyWith(
                                      styleIndex: (item.styleIndex + 1) % 3,
                                    );
                                  }
                                });
                              }
                            : null,
                        onDragStateChanged: (dragging, overTrash) {
                          if (_isDraggingOverlay != dragging ||
                              _isOverTrash != overTrash) {
                            setState(() {
                              _isDraggingOverlay = dragging;
                              _isOverTrash = overTrash;
                            });
                          }
                        },
                        onDelete: () {
                          setState(() {
                            _overlayItems.removeWhere((e) => e.id == item.id);
                          });
                        },
                      );
                    }).toList(),
                  );
                },
              ),
            ),

          // 3. Drag-to-Delete Trash Zone
          if (_isDraggingOverlay && !_isEditingCaption)
            Positioned(
              bottom: 36,
              left: 0,
              right: 0,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: _isOverTrash ? 64 : 52,
                  height: _isOverTrash ? 64 : 52,
                  decoration: BoxDecoration(
                    color: _isOverTrash ? Colors.redAccent : Colors.black54,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white70, width: 1.5),
                  ),
                  child: const Icon(
                    LucideIcons.trash2,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ),
            ),

          // 4. Top Action Bar
          if (!_isEditingCaption && !_isDraggingOverlay)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: EditTopBar(
                isVideo: widget.payload.isVideo,
                isMuted: _isMuted,
                isCaptionActive: _overlayItems
                    .any((e) => e.type == MediaOverlayType.caption),
                onDiscard: _onDiscard,
                onToggleMute: _toggleMute,
                onToggleCaption: () => _openCaptionEditor(),
                onOpenStickers: () => EditStickerDrawer.show(
                  context,
                  onSelected: _onStickerSelected,
                ),
              ),
            ),

          // 5. Bottom Navigation Bar with "Send To" Pill
          if (!_isEditingCaption && !_isDraggingOverlay)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: EditBottomBar(
                onNext: _onNext,
              ),
            ),

          // 6. Active Caption Overlay Editor
          if (_isEditingCaption)
            Positioned.fill(
              child: EditCaptionOverlay(
                caption: _caption,
                backgroundColor: _captionColor,
                onCaptionChanged: (val) => _caption = val,
                onColorChanged: (c) => setState(() => _captionColor = c),
                onDismiss: _commitCaptionEdit,
              ),
            ),
        ],
      ),
    );
  }
}
