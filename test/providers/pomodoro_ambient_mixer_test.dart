import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
// ignore: depend_on_referenced_packages
import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart'
    show AudioplayersPlatformInterface, GlobalAudioplayersPlatformInterface;
import 'package:duoyi/core/focus_sound_catalog.dart';
import 'package:duoyi/core/i18n.dart';
import 'package:duoyi/providers/pomodoro_provider.dart';
import 'package:duoyi/services/focus_sound_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const presets = FocusSoundCatalog.scenePresets;
  const mixerKey = PomodoroProvider.ambientMixerPrefsKey;
  final sound = FocusSoundService.instance;
  late PomodoroProvider provider;
  late SharedPreferences prefs;
  late _MixerAudio audio;

  final originalGlobal = GlobalAudioplayersPlatformInterface.instance;
  final originalAudio = AudioplayersPlatformInterface.instance;
  final originalCache = AudioCache.instance;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const foreground = MethodChannel('duoyi/focus_sound_foreground');
  const distraction = MethodChannel('duoyi/focus_distraction');

  setUp(() async {
    GlobalAudioplayersPlatformInterface.instance = _GlobalAudio();
    AudioCache.instance = _AssetCache();
    messenger.setMockMethodCallHandler(foreground, (_) async => null);
    messenger.setMockMethodCallHandler(distraction, (_) async => true);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    audio = _MixerAudio();
    AudioplayersPlatformInterface.instance = audio;
    provider = PomodoroProvider();
  });

  tearDown(() async {
    provider.dispose();
    await provider.waitForSnapshotWrites();
    await sound.stop();
    await sound.setVolume(FocusSoundService.defaultVolume);
    await Future<void>.delayed(Duration.zero);
    GlobalAudioplayersPlatformInterface.instance = originalGlobal;
    AudioplayersPlatformInterface.instance = originalAudio;
    AudioCache.instance = originalCache;
    messenger.setMockMethodCallHandler(foreground, null);
    messenger.setMockMethodCallHandler(distraction, null);
    expect(audio.events, isEmpty);
  });

  test('scenes have bilingual labels and use published tracks', () {
    expect(presets.map((scene) => scene.id), [
      'rainy_study',
      'cafe_rain',
      'forest_stream',
      'coastal_breeze',
      'deep_thunder',
    ]);
    expect(presets.map((scene) => scene.displayLabel(locale: AppLocale.zh)), [
      '雨夜书房',
      '雨天咖啡馆',
      '林间溪流',
      '海岸微风',
      '檐下雷雨',
    ]);
    expect(presets.map((scene) => scene.displayLabel(locale: AppLocale.en)), [
      'Rainy Study',
      'Rainy Café',
      'Forest Stream',
      'Coastal Breeze',
      'Veranda Storm',
    ]);
    for (final scene in presets) {
      expect(scene.label, scene.displayLabel(locale: I18n.current));
      for (final locale in AppLocale.values) {
        expect(scene.displayLabel(locale: locale), isNot(matches('噪|合成|生成')));
      }
      expect(
        scene.trackVolumes.keys,
        everyElement(isIn(FocusSoundCatalog.assetMap.keys)),
      );
      expect(
        scene.trackVolumes.values,
        everyElement(inInclusiveRange(0.1, 1.0)),
      );
    }
  });

  test('nature recordings and scenes match their labels', () {
    for (final (id, zh, en) in const [
      ('night_rain', '夜雨蛙鸣', 'Night rain & frogs'),
      ('wind', '呼啸强风', 'Howling wind'),
    ]) {
      final track = FocusSoundCatalog.trackFor(id)!;
      final option = FocusSoundCatalog.optionFor(id)!;
      expect(track.category, FocusSoundCategory.nature);
      expect(option.category, track.category);
      expect(track.displayLabel(locale: AppLocale.zh), zh);
      expect(track.displayLabel(locale: AppLocale.en), en);
      expect(option.displayLabel(locale: AppLocale.zh), zh);
      expect(option.displayLabel(locale: AppLocale.en), en);
    }
    final study = presets.singleWhere((scene) => scene.id == 'rainy_study');
    final coast = presets.singleWhere((scene) => scene.id == 'coastal_breeze');
    expect(study.trackVolumes.keys, ['rain', 'campfire', 'clock']);
    expect(coast.trackVolumes.keys, ['waves', 'breeze_birds']);
    expect(study.tracksSummary(locale: AppLocale.zh), '窗边雨声 + 篝火轻响 + 机械钟摆');
    expect(
      coast.tracksSummary(locale: AppLocale.en),
      'Waves on the shore + Birds in the breeze',
    );
  });

  test('active scene clears on single selection or clearing the mix', () async {
    expect(provider.activeAmbientScenePreset, isNull);
    await provider.applyAmbientScenePreset(presets.first, preview: false);
    expect(provider.activeAmbientScenePreset, same(presets.first));
    await provider.selectSingleAmbientTrack('rain', preview: false);
    expect(provider.activeAmbientScenePreset, isNull);
    await provider.applyAmbientScenePreset(presets.last, preview: false);
    expect(provider.activeAmbientScenePreset, same(presets.last));
    await provider.clearMixerTracks();
    expect(provider.activeAmbientScenePreset, isNull);
  });

  test('selecting a scene saves its primary track and weights', () async {
    final scene = presets.first;
    final applied = await provider.applyAmbientScenePreset(
      scene,
      preview: false,
    );
    expect(applied, isTrue);
    expect(provider.ambientMixerTracks, scene.trackVolumes);
    expect(provider.state.whiteNoiseSound, 'rain');
    expect(provider.config.whiteNoiseSound, 'rain');
    expect(jsonDecode(prefs.getString(mixerKey)!), scene.trackVolumes);
    expect(provider.isScenePresetActive(scene), isTrue);
    expect(provider.isScenePresetActive(presets.last), isFalse);
    expect(provider.isAmbientAudiblyPlaying, isFalse);
  });

  test('only the primary track takes Android audio focus', () async {
    final layer = FocusSoundService.mixerLayerAudioContext.android;
    expect(layer.audioFocus, AndroidAudioFocus.none);
    expect(layer.stayAwake, isTrue);
    await provider.applyAmbientScenePreset(presets.first);
    expect(audio.focusFor('rain'), AndroidAudioFocus.gain);
    expect(audio.focusFor('campfire'), AndroidAudioFocus.none);
    expect(audio.focusFor('clock'), AndroidAudioFocus.none);
    expect(audio.events, hasLength(3));
  });

  test('live drags scale all players without writing preferences', () async {
    await provider.applyAmbientScenePreset(presets.first);
    final config = prefs.getString('pomodoro_config');
    final mix = prefs.getString(mixerKey);
    expect(
      await provider.setFocusSoundVolume(0.8, preview: false, persist: false),
      isTrue,
    );
    expect(provider.config.focusSoundVolume, 0.8);
    expect(audio.volumeFor('rain'), closeTo(0.68, 1e-9));
    expect(audio.volumeFor('campfire'), closeTo(0.36, 1e-9));
    expect(audio.volumeFor('clock'), closeTo(0.28, 1e-9));
    await provider.setMixerTrackVolume('rain', -1, persist: false);
    await provider.setMixerTrackVolume('clock', 2, persist: false);
    expect(provider.ambientMixerTracks['rain'], 0.1);
    expect(provider.ambientMixerTracks['clock'], 1.0);
    expect(
      audio.volumeFor('rain'),
      FocusSoundService.minimumAudibleVolume,
    );
    expect(audio.volumeFor('clock'), 0.8);
    expect(provider.isScenePresetActive(presets.first), isTrue);
    expect(prefs.getString('pomodoro_config'), config);
    expect(prefs.getString(mixerKey), mix);

    await provider.setFocusSoundVolume(0.8, preview: false);
    final saved = jsonDecode(prefs.getString('pomodoro_config')!);
    expect(saved['focusSoundVolume'], 0.8);
  });

  testWidgets('track saves coalesce and reset cancels a save', (tester) async {
    await provider.applyAmbientScenePreset(presets.first, preview: false);
    final original = prefs.getString(mixerKey);
    final first = provider.setMixerTrackVolume('clock', 0.4);
    await tester.pump(const Duration(milliseconds: 100));
    final last = provider.setMixerTrackVolume('clock', 0.6);
    await tester.pump(const Duration(milliseconds: 100));
    expect(prefs.getString(mixerKey), original);
    await tester.pump(const Duration(milliseconds: 60));
    await Future.wait([first, last]);
    expect(jsonDecode(prefs.getString(mixerKey)!)['clock'], 0.6);
    final pending = provider.setMixerTrackVolume('clock', 0.9);
    provider.resetLocalState();
    await tester.pump(const Duration(milliseconds: 200));
    await pending;
    expect(jsonDecode(prefs.getString(mixerKey)!)['clock'], 0.6);
  });

  testWidgets('pause and reset release every player', (tester) async {
    // Drain stream cancellation and platform disposal without advancing the
    // fade clock. Some completed futures resume outside the fake timer zone.
    Future<void> drainAudio() async {
      await tester.pump(Duration.zero);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(Duration.zero);
    }

    await provider.applyAmbientScenePreset(presets.first, preview: false);
    provider.startIfIdle();
    await drainAudio();
    expect(audio.volumeFor('rain'), closeTo(0.51, 1e-9));
    expect(await provider.toggleMixerAudition(), isTrue);
    expect(audio.events, hasLength(3));
    provider.toggleTimer();
    expect(provider.isMixerAuditioning, isFalse);
    await drainAudio();
    expect(audio.events, hasLength(1));
    expect(audio.isAllocated('rain'), isTrue);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 30));
    }
    await drainAudio();
    expect(provider.isAmbientAudiblyPlaying, isFalse);
    expect(audio.events, isEmpty);
    expect(await provider.toggleAmbientQuickPlay(), isTrue);
    expect(provider.isMixerAuditioning, isTrue);
    provider.resetTimer();
    await drainAudio();
    expect(provider.isMixerAuditioning, isFalse);
    expect(audio.events, isEmpty);
  });

  test('reset releases a layer that finishes preparing late', () async {
    final held = audio.holdClock = Completer<void>();
    final applying = provider.applyAmbientScenePreset(presets.first);
    await audio.clockPreparing.future;
    provider.resetTimer();
    held.complete();
    await applying;
    await provider.waitForSnapshotWrites();
    expect(audio.wasStarted('clock'), isFalse);
    expect(provider.isAmbientAudiblyPlaying, isFalse);
    expect(audio.events, isEmpty);
  });

  test('quick play uses rain and foreground stop silences a mix', () async {
    expect(await provider.toggleAmbientQuickPlay(), isTrue);
    expect(sound.currentSound, 'rain');
    expect(await provider.toggleAmbientQuickPlay(), isFalse);
    expect(audio.events, isEmpty);
    await provider.applyAmbientScenePreset(presets.last);
    expect(provider.isMixerAuditioning, isTrue);
    await provider.handleFocusForegroundStopRequested();
    expect(provider.state.whiteNoiseSound, FocusSoundCatalog.none);
    expect(provider.isAmbientAudiblyPlaying, isFalse);
    expect(audio.events, isEmpty);
  });
}

class _AssetCache extends AudioCache {
  @override
  Future<String> loadPath(String fileName) async => fileName;
}

class _GlobalAudio extends GlobalAudioplayersPlatformInterface {
  @override
  Future<void> init() => Future<void>.value();

  @override
  Stream<GlobalAudioEvent> getGlobalEventStream() => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _MixerAudio extends AudioplayersPlatformInterface {
  final events = <String, StreamController<AudioEvent>>{};
  final clockPreparing = Completer<void>();
  Completer<void>? holdClock;
  final _players = <String, String>{};
  final _volumes = <String, double>{};
  final _focus = <String, AndroidAudioFocus>{};
  final _resumed = <String>{};

  String _id(String track) => _players[FocusSoundCatalog.assetMap[track]]!;
  double volumeFor(String track) => _volumes[_id(track)]!;
  AndroidAudioFocus focusFor(String track) => _focus[_id(track)]!;
  bool wasStarted(String track) => _resumed.contains(_id(track));
  bool isAllocated(String track) => events.containsKey(_id(track));

  @override
  Future<void> create(String id) async {
    events[id] = StreamController<AudioEvent>.broadcast();
  }

  @override
  Stream<AudioEvent> getEventStream(String id) => events[id]!.stream;

  @override
  Future<void> resume(String id) async {
    _resumed.add(id);
  }

  @override
  Future<void> stop(String playerId) => Future<void>.value();

  @override
  Future<void> release(String playerId) => Future<void>.value();

  @override
  Future<void> setReleaseMode(String playerId, ReleaseMode releaseMode) =>
      Future<void>.value();

  @override
  Future<void> setPlayerMode(String playerId, PlayerMode playerMode) =>
      Future<void>.value();

  @override
  Future<int?> getCurrentPosition(String playerId) async => 0;

  @override
  Future<int?> getDuration(String playerId) async => 60000;

  @override
  Future<void> dispose(String id) async {
    await events.remove(id)?.close();
  }

  @override
  Future<void> setVolume(String id, double volume) async {
    _volumes[id] = volume;
  }

  @override
  Future<void> setAudioContext(String id, AudioContext context) async {
    _focus[id] = context.android.audioFocus;
  }

  @override
  Future<void> setSourceUrl(
    String id,
    String url, {
    bool? isLocal,
    String? mimeType,
  }) async {
    _players[url] = id;
    if (url == FocusSoundCatalog.assetMap['clock'] && holdClock != null) {
      clockPreparing.complete();
      await holdClock!.future;
    }
    events[id]!.add(
      const AudioEvent(eventType: AudioEventType.prepared, isPrepared: true),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}
