import 'package:duoyi/core/focus_room_ui_copy.dart';
import 'package:duoyi/core/focus_sound_catalog.dart';
import 'package:duoyi/core/i18n.dart';
import 'package:duoyi/providers/auth_provider.dart';
import 'package:duoyi/providers/custom_focus_sound_provider.dart';
import 'package:duoyi/providers/focus_room_provider.dart';
import 'package:duoyi/providers/pomodoro_provider.dart';
import 'package:duoyi/screens/pomodoro_screen.dart';
import 'package:duoyi/services/focus_sound_service.dart';
import 'package:duoyi/widgets/surface_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../support/priority_theme_fixture.dart';

// Exercise the real mix and settings changes without starting platform audio.
class _SheetPomodoro extends PomodoroProvider {
  final masterChanges = <({bool preview, bool persist})>[];
  final trackChanges = <({String id, bool persist})>[];
  bool _playing = false;

  @override
  bool get isAmbientAudiblyPlaying => _playing;

  @override
  Future<bool> toggleAmbientQuickPlay() async {
    _playing = !_playing;
    notifyListeners();
    return _playing;
  }

  @override
  Future<bool> applyAmbientScenePreset(
    FocusSoundScenePreset preset, {
    bool preview = true,
  }) => super.applyAmbientScenePreset(preset, preview: false);

  @override
  Future<bool> setWhiteNoiseSound(String sound, {bool preview = true}) =>
      super.setWhiteNoiseSound(sound, preview: false);

  @override
  Future<bool> setFocusSoundVolume(
    double volume, {
    bool preview = true,
    bool persist = true,
  }) {
    masterChanges.add((preview: preview, persist: persist));
    return super.setFocusSoundVolume(volume, preview: false, persist: persist);
  }

  @override
  Future<void> setMixerTrackVolume(
    String trackId,
    double volume, {
    bool persist = true,
  }) {
    trackChanges.add((id: trackId, persist: persist));
    return super.setMixerTrackVolume(trackId, volume, persist: persist);
  }
}

Future<_SheetPomodoro> _mount(
  WidgetTester tester, {
  required AppLocale locale,
  Size size = const Size(390, 844),
  double scale = 1,
}) async {
  final provider = _SheetPomodoro();
  await mountPriorityFixture(
    tester,
    auth: AuthProvider(),
    brand: 'defaultBrand',
    locale: locale,
    size: size,
    scale: scale,
    home: MultiProvider(
      providers: [
        ChangeNotifierProvider<PomodoroProvider>(create: (_) => provider),
        ChangeNotifierProvider(create: (_) => FocusRoomProvider()),
        ChangeNotifierProvider(create: (_) => CustomFocusSoundProvider()),
      ],
      child: const PomodoroScreen(),
    ),
  );
  return provider;
}

Future<void> _openPicker(WidgetTester tester) async {
  final tile = find.text(FocusRoomUiCopy.whiteNoiseLabel(I18n.current));
  await tester.ensureVisible(tile);
  await tester.tap(tile);
  await tester.pumpAndSettle();
  expect(find.byType(AppModalSheet), findsOneWidget);
}

void main() {
  final originalLocale = I18n.current;
  tearDown(() => I18n.setLocale(originalLocale));
  final presets = find.byKey(const ValueKey('pomodoro_sound_scene_presets'));
  final filters = find.byKey(const ValueKey('pomodoro_sound_category_filter'));
  final mixer = find.byKey(const ValueKey('pomodoro_mobile_mixer_panel'));
  final toggle = find.byKey(const ValueKey('pomodoro_quick_sound_toggle'));

  for (final locale in AppLocale.values) {
    testWidgets('shows five scenes and filters tracks in ${locale.name}', (
      tester,
    ) async {
      await _mount(tester, locale: locale);
      expect(toggle, findsOneWidget);
      await _openPicker(tester);
      expect(presets, findsOneWidget);
      expect(filters, findsOneWidget);
      expect(mixer, findsOneWidget);
      for (final percent in ['40%', '60%', '80%', '100%']) {
        expect(find.widgetWithText(ChoiceChip, percent), findsOneWidget);
      }
      expect(
        find.descendant(of: presets, matching: find.byType(ChoiceChip)),
        findsNWidgets(5),
      );
      for (final preset in FocusSoundCatalog.scenePresets) {
        expect(
          find.descendant(
            of: presets,
            matching: find.text(preset.displayLabel(locale: locale)),
          ),
          findsOneWidget,
        );
      }

      final tiles = find.descendant(
        of: find.byType(AppModalSheet),
        matching: find.byType(ListTile),
      );
      expect(tiles, findsNWidgets(FocusSoundCatalog.options.length));
      final group = FocusSoundCatalog.groupedOptions.first;
      final category = find.descendant(
        of: filters,
        matching: find.text(group.category.displayLabel(locale: locale)),
      );
      await tester.tap(category);
      await tester.pumpAndSettle();
      expect(tiles, findsNWidgets(group.options.length));
      for (final option in group.options) {
        expect(
          find.descendant(
            of: tiles,
            matching: find.text(option.displayLabel(locale: locale)),
          ),
          findsOneWidget,
        );
      }
      await tester.tap(
        find.descendant(
          of: filters,
          matching: find.text(locale == AppLocale.en ? 'All' : '全部'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tiles, findsNWidgets(FocusSoundCatalog.options.length));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('scene selects its mix and sliders commit only on release', (
    tester,
  ) async {
    final provider = await _mount(tester, locale: AppLocale.en);
    final originalVolume = FocusSoundService.instance.volume;
    addTearDown(() => FocusSoundService.instance.setVolume(originalVolume));
    await _openPicker(tester);
    final preset = FocusSoundCatalog.scenePresets.first;
    final chip = find.widgetWithText(ChoiceChip, preset.label);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(provider.hasMultiTrackMix, isTrue);
    expect(provider.ambientMixerTracks, preset.trackVolumes);
    expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
    final primary = preset.trackVolumes.keys.first;
    expect(provider.state.whiteNoiseSound, primary);
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, FocusSoundCatalog.labelFor(primary)),
        matching: find.byIcon(Icons.check_rounded),
      ),
      findsOneWidget,
    );

    final sliders = find.descendant(
      of: find.byType(AppModalSheet),
      matching: find.byType(Slider),
    );
    final master = tester.widget<Slider>(sliders.first);
    expect(master.min, FocusSoundService.minimumAudibleVolume);
    expect(master.max, 1);
    expect(master.divisions, isNull);
    expect(master.semanticFormatterCallback!(master.min), '40%');
    master.onChanged!(0.57);
    await tester.pump();
    expect(tester.widget<Slider>(sliders.first).value, 0.57);
    expect(provider.masterChanges, [(preview: false, persist: false)]);
    master.onChangeEnd!(0.57);
    await tester.pumpAndSettle();
    expect(provider.masterChanges.last, (preview: true, persist: true));

    final tracks = find.descendant(of: mixer, matching: find.byType(Slider));
    expect(tracks, findsNWidgets(preset.trackVolumes.length));
    final track = tester.widget<Slider>(tracks.first);
    track.onChanged!(0.32);
    await tester.pump();
    expect(tester.widget<Slider>(tracks.first).value, 0.32);
    expect(provider.trackChanges, [(id: primary, persist: false)]);
    track.onChangeEnd!(0.32);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(provider.trackChanges.last, (id: primary, persist: true));
    expect(provider.ambientMixerTracks[primary], 0.32);

    // Previewing the current primary should still drop the other layers.
    final preview = find.descendant(
      of: find.widgetWithText(ListTile, FocusSoundCatalog.labelFor(primary)),
      matching: find.byIcon(Icons.volume_up_outlined),
    );
    await tester.ensureVisible(preview);
    await tester.pumpAndSettle();
    await tester.tap(preview);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(chip).selected, isFalse);
    expect(tracks, findsOneWidget);
    expect(provider.activeMixerTrackIds, [primary]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quick play and stop fit at large text without opening picker', (
    tester,
  ) async {
    final provider = await _mount(
      tester,
      locale: AppLocale.en,
      size: const Size(568, 320),
      scale: 2,
    );
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    expect(toggle.hitTestable(), findsOneWidget);
    expect(tester.getSize(toggle).shortestSide, greaterThanOrEqualTo(44));
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(provider.isAmbientAudiblyPlaying, isTrue);
    expect(
      find.descendant(of: toggle, matching: find.byIcon(Icons.pause_rounded)),
      findsOneWidget,
    );
    expect(find.byType(AppModalSheet), findsNothing);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(provider.isAmbientAudiblyPlaying, isFalse);
    expect(find.byType(AppModalSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
