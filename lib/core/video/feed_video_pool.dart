import 'package:video_player/video_player.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PoolEntry {
  final VideoPlayerController controller;
  bool isInitialized = false;
  bool isError = false;

  PoolEntry(this.controller);
}

class FeedVideoPool extends Notifier<int> {
  final Map<int, PoolEntry> _entries = {};
  List<String> _urls = [];
  int _currentIndex = 0;
  bool _isGloballyPaused = false;

  @override
  int build() => 0;

  void setVideos(List<String> urls) {
    _urls = urls;
    if (_urls.isNotEmpty) {
      _activateWindow(_currentIndex);
    }
  }

  void onPageChanged(int index) {
    if (index == _currentIndex) return;

    // Pause previous
    _entries[_currentIndex]?.controller.pause();

    _currentIndex = index;

    // Play new
    if (!_isGloballyPaused) {
      _entries[_currentIndex]?.controller.play();
    }

    _activateWindow(_currentIndex);
    _disposeOutsideWindow(_currentIndex);
  }

  void setGlobalPause(bool paused) {
    _isGloballyPaused = paused;
    if (paused) {
      _entries[_currentIndex]?.controller.pause();
    } else {
      _entries[_currentIndex]?.controller.play();
    }
  }

  void _activateWindow(int centerIndex) {
    // Preload previous 1 and next 2 videos to eliminate swipe buffering
    for (int i = centerIndex - 1; i <= centerIndex + 2; i++) {
      if (i >= 0 && i < _urls.length) {
        if (!_entries.containsKey(i)) {
          _initializeEntry(
            i,
            autoPlay: i == _currentIndex && !_isGloballyPaused,
          );
        }
      }
    }
  }

  Future<void> _initializeEntry(int index, {required bool autoPlay}) async {
    final String url = _urls[index];

    if (url.isEmpty) return;

    final controller = VideoPlayerController.networkUrl(
      Uri.parse(url),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    final entry = PoolEntry(controller);
    _entries[index] = entry;

    try {
      await controller.initialize();
      controller.setLooping(true);
      entry.isInitialized = true;

      // Play immediately if this index is active (either requested or user swiped here during init)
      if (index == _currentIndex && !_isGloballyPaused) {
        controller.play();
      }
      state++;
    } catch (e) {
      entry.isError = true;
      state++;
    }
  }

  void _disposeOutsideWindow(int centerIndex) {
    final keysToRemove = <int>[];
    for (final key in _entries.keys) {
      if (key < centerIndex - 1 || key > centerIndex + 2) {
        keysToRemove.add(key);
      }
    }

    for (final key in keysToRemove) {
      final entry = _entries.remove(key);
      entry?.controller.dispose();
    }
  }

  VideoPlayerController? getController(int index) {
    return _entries[index]?.controller;
  }

  bool isInitialized(int index) {
    return _entries[index]?.isInitialized ?? false;
  }

  bool isError(int index) {
    return _entries[index]?.isError ?? false;
  }
}

final feedVideoPoolProvider = NotifierProvider<FeedVideoPool, int>(() {
  return FeedVideoPool();
});

final eventsVideoPoolProvider = NotifierProvider<FeedVideoPool, int>(() {
  return FeedVideoPool();
});

final storiesVideoPoolProvider = NotifierProvider<FeedVideoPool, int>(() {
  return FeedVideoPool();
});
