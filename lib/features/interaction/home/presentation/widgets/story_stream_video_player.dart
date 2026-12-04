import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:story_view/story_view.dart';
import 'package:video_player/video_player.dart';
import 'package:quest/core/theme/app_colors_extension.dart';

/// Streams a remote story video directly via HLS/network URL without
/// downloading full MP4 files to disk cache, and disposes immediately on unmount.
class StoryStreamVideoPlayer extends StatefulWidget {
  final String streamUrl;
  final StoryController controller;

  const StoryStreamVideoPlayer({
    super.key,
    required this.streamUrl,
    required this.controller,
  });

  @override
  State<StoryStreamVideoPlayer> createState() => _StoryStreamVideoPlayerState();
}

class _StoryStreamVideoPlayerState extends State<StoryStreamVideoPlayer> {
  VideoPlayerController? _videoController;
  StreamSubscription<PlaybackState>? _playbackSub;
  bool _isInitialized = false;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _initPlayer();
    _playbackSub = widget.controller.playbackNotifier.listen((state) {
      final vc = _videoController;
      if (vc == null || !_isInitialized) return;
      if (state == PlaybackState.pause) {
        vc.pause();
      } else if (state == PlaybackState.play) {
        vc.play();
      }
    });
  }

  Future<void> _initPlayer() async {
    try {
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(widget.streamUrl),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      _videoController = controller;
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      await controller.play();
      if (mounted) {
        setState(() => _isInitialized = true);
      }
    } catch (e) {
      debugPrint('[StoryStreamVideoPlayer] Stream error: $e');
      if (mounted) {
        setState(() => _hasError = true);
      }
    }
  }

  @override
  void dispose() {
    _playbackSub?.cancel();
    _videoController?.dispose();
    _videoController = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return Container(
        color: Colors.black,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.circleAlert, color: context.colors.textMuted, size: 36),
              const SizedBox(height: 8),
              Text(
                'Video unavailable',
                style: TextStyle(color: context.colors.textMuted, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    if (!_isInitialized || _videoController == null) {
      return Container(
        color: Colors.black,
        child: Center(
          child: CircularProgressIndicator(
            color: context.colors.questBlue,
            strokeWidth: 2.5,
          ),
        ),
      );
    }

    return Container(
      color: Colors.black,
      child: Center(
        child: ValueListenableBuilder<VideoPlayerValue>(
          valueListenable: _videoController!,
          builder: (context, value, _) {
            return Stack(
              alignment: Alignment.center,
              children: [
                AspectRatio(
                  aspectRatio: value.aspectRatio > 0 ? value.aspectRatio : 9 / 16,
                  child: VideoPlayer(_videoController!),
                ),
                if (value.isBuffering)
                  CircularProgressIndicator(
                    color: context.colors.questBlue,
                    strokeWidth: 2,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
