import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class ChatVideoPlayerDialog extends StatefulWidget {
  final String videoUrl;

  const ChatVideoPlayerDialog({super.key, required this.videoUrl});

  static Future<void> show(BuildContext context, String videoUrl) {
    return showDialog(
      context: context,
      builder: (_) => ChatVideoPlayerDialog(videoUrl: videoUrl),
    );
  }

  @override
  State<ChatVideoPlayerDialog> createState() => _ChatVideoPlayerDialogState();
}

class _ChatVideoPlayerDialogState extends State<ChatVideoPlayerDialog> {
  late final VideoPlayerController _controller;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl))
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() => _ready = true);
        _controller.play();
      }).catchError((_) {
        if (!mounted) return;
        setState(() => _failed = true);
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(16),
      child: AspectRatio(
        aspectRatio: _ready && _controller.value.aspectRatio > 0
            ? _controller.value.aspectRatio
            : 9 / 16,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (_failed)
              const Text(
                'Unable to play video',
                style: TextStyle(color: Colors.white70),
              )
            else if (_ready)
              GestureDetector(
                onTap: () {
                  if (_controller.value.isPlaying) {
                    _controller.pause();
                  } else {
                    _controller.play();
                  }
                  setState(() {});
                },
                child: VideoPlayer(_controller),
              )
            else
              const CircularProgressIndicator(color: Colors.white),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                icon: const Icon(LucideIcons.x, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
