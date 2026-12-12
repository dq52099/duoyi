import 'dart:io';

import 'package:duoyi/core/app_brand.dart';
import 'package:duoyi/core/design_tokens.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrastRatio(Color a, Color b) {
  final aLum = a.computeLuminance();
  final bLum = b.computeLuminance();
  final lighter = aLum > bLum ? aLum : bLum;
  final darker = aLum > bLum ? bLum : aLum;
  return (lighter + 0.05) / (darker + 0.05);
}

Color _resolveColor(WidgetStateProperty<Color?>? property, String label) {
  final color = property?.resolve(const <WidgetState>{});
  expect(color, isNotNull, reason: '$label should resolve a color.');
  return color!;
}

Color _resolveSelectedColor(
  WidgetStateProperty<Color?>? property,
  String label,
) {
  final color = property?.resolve(const <WidgetState>{WidgetState.selected});
  expect(color, isNotNull, reason: '$label should resolve a selected color.');
  return color!;
}

void main() {
  test('all nine brands apply their surface and control shapes', () {
    // Surface preset, control radius, FAB radius, navigation indicator radius.
    final expected = <BrandStyle, (AppSurfaceStyle, double, double, double)>{
      BrandStyle.defaultBrand: (AppSurfaceStyle.ios, 12, 16, 14),
      BrandStyle.liquidGlass: (AppSurfaceStyle.liquidGlass, 12, 16, 999),
      BrandStyle.re0: (AppSurfaceStyle.softJournal, 16, 18, 999),
      BrandStyle.genshin: (AppSurfaceStyle.teyvatParchment, 10, 12, 10),
      BrandStyle.starRail: (AppSurfaceStyle.starlightHud, 8, 10, 8),
      BrandStyle.wuthering: (AppSurfaceStyle.tideMinimal, 8, 10, 10),
      BrandStyle.zzz: (AppSurfaceStyle.urbanStreet, 6, 6, 6),
      BrandStyle.yanyun: (AppSurfaceStyle.xuanScroll, 6, 8, 6),
      BrandStyle.botw: (AppSurfaceStyle.sheikahSlate, 8, 8, 8),
    };
    final surfaces = <AppSurfaceStyle>{};
    expect(AppBrands.all, hasLength(9));
    for (final brand in AppBrands.all) {
      final theme = brand.theme;
      final style = theme.extension<AppSurfaceStyle>();
      final (preset, control, fab, nav) = expected[brand.style]!;
      expect(style, isNotNull, reason: brand.id);
      expect(style, same(preset), reason: brand.id);
      surfaces.add(style!);
      final card = theme.cardTheme.shape as RoundedRectangleBorder;
      expect(theme.cardTheme.color, style.cardFillColor, reason: brand.id);
      expect(card.side, style.cardBorder!.top, reason: brand.id);
      expect(card.borderRadius, BorderRadius.circular(style.cardRadius));

      void checkRadius(ShapeBorder? shape, double radius) {
        expect(
          (shape as RoundedRectangleBorder).borderRadius,
          BorderRadius.circular(radius),
          reason: brand.id,
        );
      }

      for (final button in [
        theme.filledButtonTheme.style,
        theme.elevatedButtonTheme.style,
        theme.outlinedButtonTheme.style,
        theme.textButtonTheme.style,
        theme.segmentedButtonTheme.style,
      ]) {
        checkRadius(button!.shape!.resolve(const <WidgetState>{}), control);
      }
      checkRadius(theme.chipTheme.shape, control);
      checkRadius(theme.dialogTheme.shape, control);
      checkRadius(theme.floatingActionButtonTheme.shape, fab);
      checkRadius(theme.navigationBarTheme.indicatorShape, nav);
      checkRadius(theme.navigationRailTheme.indicatorShape, nav);
    }
    expect(surfaces, hasLength(9));
    expect(
      surfaces.map((style) => style.cardRadius).toSet(),
      unorderedEquals([6, 8, 10, 12, 14, 16, 20]),
    );
    expect(
      AppBrands.defaultBrand.darkTheme!.extension<AppSurfaceStyle>(),
      same(AppSurfaceStyle.obsidian),
    );
  });

  test('headers align left and only editorial headings use serif', () {
    const editorial = {BrandStyle.yanyun, BrandStyle.genshin, BrandStyle.re0};
    const semibold = DesignTokens.fontWeightSemibold;
    const sans = [
      'HarmonyOS Sans SC',
      'MiSans',
      'Roboto',
      'PingFang SC',
      'Noto Sans SC',
      'Noto Sans CJK SC',
      'sans-serif',
      if (kIsWeb) ...['Microsoft YaHei', 'Hiragino Sans GB'],
    ];
    const serif = [
      'Noto Serif SC',
      'Noto Serif CJK SC',
      'Source Han Serif CN',
      'Songti SC',
      'STSong',
      'Georgia',
      'serif',
    ];
    for (final (brand, theme) in [
      for (final brand in AppBrands.all) (brand, brand.theme),
      (AppBrands.defaultBrand, AppBrands.defaultBrand.darkTheme!),
    ]) {
      final text = theme.textTheme;
      final bar = theme.appBarTheme;
      final inputs = theme.inputDecorationTheme;
      final useSerif = editorial.contains(brand.style);
      final fallback = useSerif ? serif : sans;
      final reason = '${brand.id} ${theme.brightness.name}';
      expect(bar.centerTitle, isFalse, reason: reason);
      expect(bar.titleSpacing, 16, reason: reason);
      for (final (style, size, height, spacing) in [
        (bar.titleTextStyle!, 18, 1.28, useSerif ? 0.5 : -0.2),
        (text.displayLarge!, 36, 1.2, useSerif ? 0.45 : -0.5),
        (text.displayMedium!, 32, 1.2, useSerif ? 0.45 : -0.5),
        (text.displaySmall!, 28, 1.22, useSerif ? 0.45 : -0.4),
        (text.headlineLarge!, 26, 1.22, useSerif ? 0.45 : -0.4),
        (text.headlineMedium!, 24, 1.25, useSerif ? 0.45 : -0.35),
        (text.headlineSmall!, 20, 1.28, useSerif ? 0.45 : -0.25),
        (text.titleLarge!, 18.5, 1.3, useSerif ? 0.45 : -0.2),
      ]) {
        expect(style.fontSize, size, reason: reason);
        expect(style.height, height, reason: reason);
        expect(style.letterSpacing, spacing, reason: reason);
        expect(style.fontWeight, semibold, reason: reason);
        if (useSerif) {
          expect(style.fontFamily, 'serif', reason: reason);
        } else {
          expect(style.fontFamily, isNot('serif'), reason: reason);
        }
        expect(style.fontFamilyFallback, fallback, reason: reason);
      }
      for (final style in [
        text.titleMedium,
        text.titleSmall,
        text.bodyLarge,
        text.bodyMedium,
        text.bodySmall,
        text.labelLarge,
        text.labelMedium,
        text.labelSmall,
        bar.toolbarTextStyle,
        theme.listTileTheme.titleTextStyle,
        inputs.hintStyle,
        inputs.labelStyle,
        theme.popupMenuTheme.textStyle,
        theme.dropdownMenuTheme.textStyle,
      ]) {
        expect(style!.fontFamily, isNot('serif'), reason: reason);
        expect(style.fontFamilyFallback, sans, reason: reason);
      }
      expect(inputs.hintStyle!.height, 1.32, reason: reason);
      expect(inputs.labelStyle!.height, 1.26, reason: reason);
    }
  });

  test('body, card titles and labels use the shared reading scale', () {
    const regular = DesignTokens.fontWeightRegular;
    const medium = DesignTokens.fontWeightMedium;
    for (final brand in AppBrands.all) {
      final text = brand.theme.textTheme;
      for (final (style, size, weight, height, spacing) in [
        (text.titleMedium!, 15.5, medium, 1.36, -0.1),
        (text.titleSmall!, 14, medium, 1.36, 0),
        (text.bodyLarge!, 15.5, regular, 1.52, 0),
        (text.bodyMedium!, 14, regular, 1.48, 0),
        (text.bodySmall!, 12, regular, 1.42, 0.1),
        (text.labelLarge!, 14, medium, 1.3, 0.1),
        (text.labelMedium!, 12.5, regular, 1.3, 0),
        (text.labelSmall!, 11, regular, 1.3, 0.2),
      ]) {
        expect(style.fontSize, size, reason: brand.id);
        expect(style.fontWeight, weight, reason: brand.id);
        expect(style.height, height, reason: brand.id);
        expect(style.letterSpacing, spacing, reason: brand.id);
      }
    }
  });

  test('card text, selected controls and snackbar actions meet 4.5:1', () {
    for (final brand in AppBrands.all) {
      final theme = brand.theme;
      void check(Color background, Color foreground, String role) {
        expect(
          _contrastRatio(background, Color.alphaBlend(foreground, background)),
          greaterThanOrEqualTo(4.5),
          reason: '${brand.id} $role',
        );
      }

      // Use the least favorable wallpaper pixel behind the brand overlay.
      final backdrops = [
        theme.scaffoldBackgroundColor,
        if (brand.backgroundAsset != null)
          Color.alphaBlend(
            brand.backgroundOverlay.withValues(
              alpha: brand.backgroundOverlayOpacity,
            ),
            theme.brightness == Brightness.dark ? Colors.white : Colors.black,
          ),
        if (brand.style == BrandStyle.liquidGlass) const Color(0xFFCCDEF8),
      ];
      final action = _resolveColor(
        theme.textButtonTheme.style!.foregroundColor,
        brand.id,
      );
      for (final backdrop in backdrops) {
        final card = Color.alphaBlend(theme.cardTheme.color!, backdrop);
        check(card, theme.colorScheme.onSurface, 'card foreground');
        check(card, theme.textTheme.bodyMedium!.color!, 'card body');
        check(card, theme.textTheme.bodySmall!.color!, 'card caption');
        check(card, action, 'card action');
      }
      final tab = theme.tabBarTheme;
      check((tab.indicator! as BoxDecoration).color!, tab.labelColor!, 'tab');
      final nav = theme.navigationBarTheme;
      const selected = <WidgetState>{WidgetState.selected};
      check(
        nav.indicatorColor!,
        nav.iconTheme!.resolve(selected)!.color!,
        'navigation icon',
      );
      check(
        Color.alphaBlend(nav.backgroundColor!, theme.scaffoldBackgroundColor),
        nav.labelTextStyle!.resolve(selected)!.color!,
        'navigation label',
      );
      final chip = theme.chipTheme;
      check(chip.selectedColor!, chip.secondaryLabelStyle!.color!, 'chip');
      final snack = theme.snackBarTheme;
      check(snack.backgroundColor!, snack.actionTextColor!, 'snackbar action');
      check(snack.backgroundColor!, snack.contentTextStyle!.color!, 'snackbar');
    }
  });

  test('三类卡面（Material Card / AppSurfaceCard / AppMetricCard）共用玻璃档', () {
    for (final brand in [AppBrands.defaultBrand, AppBrands.liquidGlass]) {
      final theme = brand.theme;
      final style = theme.extension<AppSurfaceStyle>();
      expect(style, isNotNull, reason: '${brand.id} 必须注册 AppSurfaceStyle');

      // 填充：Material Card cardTheme.color 与玻璃档 cardFillColor 同源
      // （AppSurfaceCard / AppMetricCard 直接读取 cardFillColor）。
      expect(
        theme.cardTheme.color,
        style!.cardFillColor,
        reason: '${brand.id} Material Card 填充须与玻璃档同源',
      );

      // 描边：Material Card cardTheme.shape.side 与玻璃档 cardBorder 同源。
      final shape = theme.cardTheme.shape;
      expect(shape, isA<RoundedRectangleBorder>());
      final side = (shape! as RoundedRectangleBorder).side;
      final glassBorder = style.cardBorder!;
      expect(
        side.color,
        glassBorder.top.color,
        reason: '${brand.id} Material Card 描边色须与玻璃档同源',
      );
      expect(
        side.width,
        glassBorder.top.width,
        reason: '${brand.id} Material Card 描边宽须与玻璃档同源',
      );

      // 阴影：三类卡面统一 shadowXs（SurfaceCard / MetricCard 读取
      // cardShadow；Material Card 经 cardTheme elevation 0 保持无立体）。
      expect(style.cardShadow, DesignTokens.shadowXs);
    }
  });

  test('default brand uses Duoyi name', () {
    final source = File('lib/core/app_brand.dart').readAsStringSync();
    final strings = File('lib/core/brand_strings.dart').readAsStringSync();
    expect(source, contains("name: '多仪'"));
    expect(strings, contains("appTitle: '多仪'"));
  });

  test('selected controls use readable foreground tokens', () {
    final source = File('lib/core/app_brand.dart').readAsStringSync();

    expect(source, contains('Color _highContrastForeground'));
    expect(source, contains('Color _buttonActionBackground'));
    expect(
      source,
      contains('final primaryForeground = _highContrastForeground'),
    );
    expect(
      source,
      contains('final actionBackground = _buttonActionBackground'),
    );
    expect(
      source,
      contains('final actionForeground = _highContrastForeground'),
    );
    expect(source, contains('backgroundColor: actionBackground'));
    expect(source, contains('foregroundColor: actionForeground'));
    expect(source, contains('foregroundColor: actionBackground'));
    expect(
      source,
      contains('final selectedControlBackground = Color.alphaBlend('),
    );
    expect(
      source,
      contains('cs.primary.withValues(alpha: isDark ? 0.18 : 0.10)'),
    );
    expect(source, contains('final selectedControlForeground'));
    expect(source, contains('return selectedControlForeground;'));
    expect(source, contains('final selectedTabBackground = Color.alphaBlend'));
    expect(source, contains('final selectedTabForeground'));
    expect(source, contains('final selectedNavigationBackground'));
    expect(source, contains('final selectedNavigationForeground'));
    expect(source, contains('color: selectedTabBackground'));
    expect(source, contains('indicatorColor: selectedNavigationBackground'));
    expect(source, contains('labelColor: selectedTabForeground'));
    expect(source, contains('color: selected ? selectedNavigationForeground'));
    expect(
      source,
      isNot(contains('color: cs.primary.withValues(alpha: 0.12)')),
    );
    expect(
      source,
      isNot(contains('indicatorColor: cs.primary.withValues(alpha: 0.14)')),
    );
    expect(source, isNot(contains('labelColor: cs.primary')));
    expect(source, isNot(contains('color: selected ? cs.primary')));
    expect(source, contains('selectedColor: selectedControlBackground'));
    expect(
      source,
      contains('secondaryLabelStyle: theme.textTheme.labelMedium?.copyWith('),
    );
    expect(source, contains('color: selectedControlForeground'));
    expect(
      source,
      contains('checkColor: WidgetStatePropertyAll<Color>(primaryForeground)'),
    );
    expect(
      source,
      isNot(contains('foregroundColor: cs.onSurfaceVariant,\n        padding')),
    );
  });

  test('global button themes resolve compact readable colors', () {
    for (final brand in AppBrands.all) {
      final theme = brand.theme;
      final surface = theme.colorScheme.surface;
      final filled = theme.filledButtonTheme.style;
      final elevated = theme.elevatedButtonTheme.style;
      final outlined = theme.outlinedButtonTheme.style;
      final text = theme.textButtonTheme.style;
      final segmented = theme.segmentedButtonTheme.style;
      // 默认主题与液态玻璃主题走 iOS 档（44pt 触达），其余主题保持既有 38pt 档。
      final usesIosFeel =
          brand.style == BrandStyle.defaultBrand ||
          brand.style == BrandStyle.liquidGlass;
      final primaryButtonMinHeight = usesIosFeel ? 44 : 38;

      expect(filled, isNotNull, reason: '${brand.id} filled button theme');
      expect(elevated, isNotNull, reason: '${brand.id} elevated button theme');
      expect(outlined, isNotNull, reason: '${brand.id} outlined button theme');
      expect(text, isNotNull, reason: '${brand.id} text button theme');
      expect(segmented, isNotNull, reason: '${brand.id} segmented theme');

      final filledBg = _resolveColor(
        filled!.backgroundColor,
        '${brand.id} filled background',
      );
      final filledFg = _resolveColor(
        filled.foregroundColor,
        '${brand.id} filled foreground',
      );
      expect(
        _contrastRatio(filledBg, filledFg),
        greaterThanOrEqualTo(4.5),
        reason: '${brand.id} filled button foreground must stay readable.',
      );
      expect(
        filled.minimumSize?.resolve(const <WidgetState>{})?.height,
        primaryButtonMinHeight,
      );

      final elevatedBg = _resolveColor(
        elevated!.backgroundColor,
        '${brand.id} elevated background',
      );
      final elevatedFg = _resolveColor(
        elevated.foregroundColor,
        '${brand.id} elevated foreground',
      );
      expect(
        _contrastRatio(elevatedBg, elevatedFg),
        greaterThanOrEqualTo(4.5),
        reason: '${brand.id} elevated button foreground must stay readable.',
      );
      expect(
        elevated.minimumSize?.resolve(const <WidgetState>{})?.height,
        primaryButtonMinHeight,
      );

      final outlinedFg = _resolveColor(
        outlined!.foregroundColor,
        '${brand.id} outlined foreground',
      );
      expect(
        _contrastRatio(outlinedFg, surface),
        greaterThanOrEqualTo(4.5),
        reason: '${brand.id} outlined button text must contrast surface.',
      );
      expect(outlined.minimumSize?.resolve(const <WidgetState>{})?.height, 36);

      final textFg = _resolveColor(
        text!.foregroundColor,
        '${brand.id} text foreground',
      );
      expect(
        _contrastRatio(textFg, surface),
        greaterThanOrEqualTo(4.5),
        reason: '${brand.id} text button color must contrast surface.',
      );
      expect(text.minimumSize?.resolve(const <WidgetState>{})?.height, 34);

      final segmentBg = _resolveSelectedColor(
        segmented!.backgroundColor,
        '${brand.id} segmented selected background',
      );
      final segmentFg = _resolveSelectedColor(
        segmented.foregroundColor,
        '${brand.id} segmented selected foreground',
      );
      expect(
        _contrastRatio(segmentBg, segmentFg),
        greaterThanOrEqualTo(4.5),
        reason: '${brand.id} segmented selected text must stay readable.',
      );
    }
  });
}
