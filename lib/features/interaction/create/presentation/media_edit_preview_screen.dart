import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';
import 'package:quest/features/interaction/create/data/models/create_submission_payload.dart';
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
  final List<String> _stickers = [];

  @override
  void initState() {
    super.initState();
    _caption = widget.payload.overlayCaption ?? '';
    _captionColor = widget.payload.overlayColor ?? Colors.black87;
    _isMuted = widget.payload.isMuted;
    _stickers.addAll(widget.payload.stickers);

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
    setState(() => _stickers.add(sticker));
  }

  void _onSaveToDevice() {
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Media saved to device gallery!'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _onNext() {
    final updatedPayload = widget.payload.copyWith(
      overlayCaption: _caption.trim().isNotEmpty ? _caption.trim() : null,
      overlayColor: _captionColor,
      stickers: _stickers,
      isMuted: _isMuted,
    );
    context.push('/share-experience', extra: updatedPayload);
  }

  Future<void> _onDiscard() async {
    if (_caption.isNotEmpty || _stickers.isNotEmpty) {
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

          // 2. Overlay Stickers
          if (_stickers.isNotEmpty && !_isEditingCaption)
            Positioned(
              top: 100,
              left: 20,
              right: 20,
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: _stickers.map((s) {
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() => _stickers.remove(s));
                    },
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Colors.black26,
                        shape: BoxShape.circle,
                      ),
                      child: Text(s, style: const TextStyle(fontSize: 38)),
                    ),
                  );
                }).toList(),
              ),
            ),

          // 3. Static Caption Banner (When not actively editing)
          if (_caption.isNotEmpty && !_isEditingCaption)
            Positioned(
              left: 24,
              right: 24,
              bottom: 120,
              child: GestureDetector(
                onTap: () => setState(() => _isEditingCaption = true),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: _captionColor,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black45,
                        blurRadius: 8,
                        offset: Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Text(
                    _caption,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),

          // 4. Top Action Bar
          if (!_isEditingCaption)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: EditTopBar(
                isVideo: widget.payload.isVideo,
                isMuted: _isMuted,
                isCaptionActive: _caption.isNotEmpty,
                onDiscard: _onDiscard,
                onToggleMute: _toggleMute,
                onToggleCaption: () => setState(() => _isEditingCaption = true),
                onOpenStickers: () => EditStickerDrawer.show(
                  context,
                  onSelected: _onStickerSelected,
                ),
              ),
            ),

          // 5. Bottom Navigation Bar with "Send To" Pill
          if (!_isEditingCaption)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: EditBottomBar(
                onSave: _onSaveToDevice,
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
                onDismiss: () => setState(() => _isEditingCaption = false),
              ),
            ),
        ],
      ),
    );
  }
}
