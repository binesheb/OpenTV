import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Requests the Android activity's screen-on flag only for foreground playback.
/// The operating system remains responsible for manual locking.
class PlaybackScreenAwake {
  PlaybackScreenAwake({required this.supported});

  final bool supported;
  static const channel = MethodChannel('tech.bnsh.bnsh_tv/playback');
  bool? _requested = false;
  int _generation = 0;

  void update({
    required bool foreground,
    required bool playing,
    required bool failed,
    bool audioOnly = false,
  }) {
    if (!supported) return;
    final enabled = foreground && playing && !failed && !audioOnly;
    if (_requested == enabled) return;
    _requested = enabled;
    unawaited(_apply(enabled, ++_generation));
  }

  Future<void> _apply(bool enabled, int generation) async {
    try {
      await channel.invokeMethod<void>('keepScreenOn', {'enabled': enabled});
    } on PlatformException {
      if (_generation == generation) _requested = null;
      debugPrint('Unable to change the playback screen-on flag.');
    } on MissingPluginException {
      if (_generation == generation) _requested = null;
      debugPrint('Playback screen-on channel is unavailable.');
    }
  }
}
