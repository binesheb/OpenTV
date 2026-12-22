import 'package:bnsh_tv/screen_awake.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <bool>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(PlaybackScreenAwake.channel, (call) async {
      expect(call.method, 'keepScreenOn');
      calls.add(call.arguments['enabled'] as bool);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(PlaybackScreenAwake.channel, null);
  });

  test('requests screen-on only for active foreground playback', () async {
    final awake = PlaybackScreenAwake(supported: true);
    void update(bool foreground, bool playing, {bool failed = false}) {
      awake.update(foreground: foreground, playing: playing, failed: failed);
    }

    update(true, false); // no channel yet
    update(true, true); // play
    update(true, true); // duplicate notification
    update(true, false); // pause or tune a new channel
    update(true, true); // resume
    update(false, true); // background
    update(false, true); // duplicate notification
    update(true, true); // foreground
    update(true, true, failed: true); // stream error
    update(true, true, failed: true);
    update(true, true); // successful retry
    update(false, false); // dispose
    await Future<void>.delayed(Duration.zero);
    expect(calls, [true, false, true, false, true, false, true, false]);
  });

  test('switching from TV to radio clears the flag, radio never enables it', () async {
    final awake = PlaybackScreenAwake(supported: true);
    awake.update(foreground: true, playing: true, failed: false);
    awake.update(foreground: true, playing: true, failed: false, audioOnly: true);
    awake.update(foreground: true, playing: true, failed: false, audioOnly: true);
    awake.update(foreground: true, playing: true, failed: false);
    await Future<void>.delayed(Duration.zero);
    expect(calls, [true, false, true]);
  });

  test('unsupported platforms do not invoke Android channel', () async {
    final awake = PlaybackScreenAwake(supported: false);
    awake.update(foreground: true, playing: true, failed: false);
    await Future<void>.delayed(Duration.zero);
    expect(calls, isEmpty);
  });
}
