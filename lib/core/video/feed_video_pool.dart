import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'package:video_player/video_player.dart';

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
  int _generation = 0;
  bool _disposed = false;

  @override
  int build() {
    _disposed = false;
    ref.onDispose(_disposeAll);
    return 0;
  }

  void _disposeAll() {
    _disposed = true;
    _generation++;
    for (final entry in _entries.values) {
      entry.controller.dispose();
    }
    _entries.clear();
  }

  void setVideos(List<String> urls) {
    final bool isReset = _urls.isNotEmpty &&
        (urls.length < _urls.length ||
            (urls.isNotEmpty && _urls.first != urls.first));
    if (isReset) {
      _generation++;
      for (final entry in _entries.values) {
        entry.controller.dispose();
      }
      _entries.clear();
      _currentIndex = 0;
    }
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

  Future<void> _activateWindow(int centerIndex) async {
    bool wifiOnly = false;
    try {
      wifiOnly = ref.read(localStorageServiceProvider).wifiOnly;
    } catch (_) {}

    bool allowPreload = true;
    if (wifiOnly) {
      try {
        final results = await Connectivity().checkConnectivity();
        allowPreload = results.contains(ConnectivityResult.wifi) ||
            results.contains(ConnectivityResult.ethernet);
      } catch (_) {}
    }

    if (_disposed) return;

    final int start = allowPreload ? centerIndex - 1 : centerIndex;
    final int end = allowPreload ? centerIndex + 2 : centerIndex;

    // Preload previous 1 and next 2 videos to eliminate swipe buffering
    for (int i = start; i <= end; i++) {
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
    if (url.isEmpty || _disposed) return;

    final int entryGeneration = _generation;
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(url),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    final entry = PoolEntry(controller);
    _entries[index] = entry;

    try {
      await controller.initialize();
      if (_disposed ||
          entryGeneration != _generation ||
          _entries[index] != entry) {
        await controller.dispose();
        return;
      }
      controller.setLooping(true);
      entry.isInitialized = true;

      // Play immediately if this index is active (either requested or user swiped here during init)
      if (index == _currentIndex && !_isGloballyPaused) {
        controller.play();
      }
      state++;
    } catch (e) {
      debugPrint('[FeedVideoPool] Init error at $index: $e');
      if (_disposed || entryGeneration != _generation) {
        await controller.dispose();
        return;
      }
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

  /// Disposes all preloaded controllers except [_currentIndex] to reclaim memory.
  void trimToCurrent() {
    final keysToRemove = _entries.keys
        .where((k) => k != _currentIndex)
        .toList();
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

final eventsVideoPoolProvider =
    NotifierProvider.autoDispose<FeedVideoPool, int>(() {
  return FeedVideoPool();
});

final storiesVideoPoolProvider =
    NotifierProvider.autoDispose<FeedVideoPool, int>(() {
  return FeedVideoPool();
});
