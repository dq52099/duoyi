import 'package:flutter/material.dart';

/// 全局设计 Token。
///
/// 所有新写 UI 应从这里取颜色 / 圆角 / 间距 / 字阶 / 阴影。
/// 业务色（主题色 / AppBar 色等）仍然走 `Theme.of(ctx).colorScheme`；
/// 这里只定义"跨主题通用"的语义色与度量。
///
/// 对应 `Requirement 10.1`。
class DesignTokens {
  DesignTokens._();

  // ----- Spacing（4 的倍数，保持节奏一致） -----
  static const double spaceXxs = 2;
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 12;
  static const double spaceLg = 16;
  static const double spaceXl = 20;
  static const double spaceXxl = 24;
  static const double space3xl = 32;
  static const double space4xl = 40;
  static const double space5xl = 48;

  // ----- Default palette -----
  static const Color defaultPageBackground = Color(0xFFF6F7F9);
  static const Color defaultSurface = Color(0xFFFFFFFF);
  static const Color defaultSurfaceMuted = Color(0xFFF3F4F6);
  static const Color defaultText = Color(0xFF111827);
  static const Color defaultTextMuted = Color(0xFF6B7280);
  static const Color defaultTextHint = Color(0xFF9CA3AF);
  static const Color defaultBorder = Color(0xFFECEEF2);
  static const Color defaultDivider = Color(0xFFE5E7EB);
  static const Color defaultPrimary = Color(0xFF2563EB);
  static const Color defaultPrimarySoft = Color(0xFFEEF4FF);
  static const Color defaultPrimaryPressed = Color(0xFF1D4ED8);
  static const Color defaultAccent = Color(0xFF2F8F83);
  static const Color defaultInfo = Color(0xFF2F6FAE);
  static const Color defaultSuccess = Color(0xFF16A34A);
  static const Color defaultSuccessSoft = Color(0xFFECFDF5);
  static const Color defaultWarning = Color(0xFFD97706);
  static const Color defaultError = Color(0xFFDC2626);
  static const Color defaultErrorSoft = Color(0xFFFEF2F2);
  static const Color segmentedTrackLight = Color(0xFFECEEF2);
  static const Color inputFillLight = Color(0xFFF3F4F6);
  static const Color kanbanColumnLight = Color(0xFFEFF1F5);

  // 兼容既有卡片与控件的配色名称。
  static const Color paperTextMuted = defaultTextMuted;
  static const Color paperCardBorder = defaultBorder;
  static const Color paperHairline = defaultDivider;

  // ----- Radius -----
  static const double radiusXs = 4;
  static const double radiusSm = 8;
  static const double radiusControl = 10;
  static const double radiusMd = 10;
  static const double radiusCard = 12;
  static const double radiusLg = 16;
  static const double radiusXl = 20;
  static const double radiusXxl = 28;
  static const double radiusPill = 999;

  // ----- 默认主题和液态玻璃的控件尺寸，以及共享弹层圆角 -----
  static const double radiusControlIos = 12; // 控件圆角 iOS 档（≥12）
  static const double radiusCardIos = 16; // 卡片圆角 iOS 档（≥16）
  static const double dialogIosRadius = 22; // 对话框圆角 iOS 档
  static const double sheetIosTopRadius = 22; // 底部弹层顶角 iOS 档
  static const double buttonIosMinHeight = 44; // 按钮最小高度（44pt 触达）
  static const double inputIosVerticalPadding = 12; // 输入框纵向内边距
  static const double dividerIosAlpha = 0.40; // 亮色分隔线（更柔和）
  static const double dividerIosDarkAlpha = 0.44; // 暗色分隔线（更柔和）
  static const double navBarIosBackgroundAlpha = 0.72; // 底部导航半透明底色
  static const double navBarIosBlurSigma = 18; // 底部导航毛玻璃模糊半径
  // 移动端液态玻璃底栏和 Web 导航共用的轻量模糊上限。
  static const double navBarWebBlurSigma = 10;

  // ----- 液态玻璃（liquidGlass 主题）档位 -----
  //
  // 卡片走"半透明填充 + 白高光描边"的伪玻璃（性能优先：列表内不逐卡
  // BackdropFilter，无背景图场景真模糊也无视觉收益）；真模糊只用于底部
  // 导航（navBarIosBlurSigma，复用 AppSurfaceStyle.navBarBlurSigma 挂点）。
  static const double glassBlurSigma = 14; // 预留：弹层/悬浮卡真模糊档
  static const double glassFillLightAlpha = 0.45; // 亮色玻璃填充（白）下限
  static const double glassFillDarkAlpha = 0.60; // 暗色玻璃填充（深色）档
  static const double glassHighlightAlpha = 0.35; // 白色高光描边 alpha

  // Convenience shapes
  static const BorderRadius borderRadiusSm = BorderRadius.all(
    Radius.circular(radiusSm),
  );
  static const BorderRadius borderRadiusMd = BorderRadius.all(
    Radius.circular(radiusMd),
  );
  static const BorderRadius borderRadiusLg = BorderRadius.all(
    Radius.circular(radiusLg),
  );
  static const BorderRadius borderRadiusXl = BorderRadius.all(
    Radius.circular(radiusXl),
  );

  // ----- Typography scale（与 ThemeData TextTheme 协同，提供字号常量） -----
  static const double fontSizeXs = 11;
  static const double fontSizeSm = 12;
  static const double fontSizeBase = 14;
  static const double fontSizeSection = 15;
  static const double fontSizeMd = 16;
  static const double fontSizeLg = 18;
  static const double fontSizeXl = 22;
  static const double fontSizeXxl = 28;

  static const double fontSizeCaption = fontSizeXs;
  static const double fontSizeSecondary = fontSizeSm;
  static const double fontSizeBody = fontSizeBase;
  static const double fontSizeListTitle = fontSizeSection;
  static const double fontSizeCardTitle = fontSizeMd;
  static const double fontSizeNavigationTitle = fontSizeMd;
  static const double fontSizePageTitle = fontSizeLg;
  static const double fontSizeNumericHighlight = 26;
  static const double fontSizeButton = 13;
  static const double fontSizeBottomNavLabel = 12;

  // 正文和列表、卡片标题和操作、页面和弹层标题。
  static const FontWeight fontWeightRegular = FontWeight.w400;
  static const FontWeight fontWeightMedium = FontWeight.w500;
  static const FontWeight fontWeightSemibold = FontWeight.w600;

  // ----- Elevation / Shadow -----
  static const List<BoxShadow> shadowXs = [
    BoxShadow(
      color: Color(0x0A0F172A),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ];
  static const List<BoxShadow> shadowSm = [
    BoxShadow(
      color: Color(0x14000000), // #000 8%
      blurRadius: 7,
      offset: Offset(0, 2),
    ),
  ];
  static const List<BoxShadow> shadowMd = [
    BoxShadow(
      color: Color(0x1A000000), // #000 10%
      blurRadius: 12,
      offset: Offset(0, 3),
    ),
  ];
  static const List<BoxShadow> shadowLg = [
    BoxShadow(
      color: Color(0x24000000), // #000 14%
      blurRadius: 18,
      offset: Offset(0, 6),
    ),
  ];

  // ----- Durations -----
  static const Duration durationInstant = Duration(milliseconds: 80);
  static const Duration durationFast = Duration(milliseconds: 160);
  static const Duration durationBase = Duration(milliseconds: 240);
  static const Duration durationSlow = Duration(milliseconds: 320);
  static const Duration durationFade = Duration(milliseconds: 300);

  // ----- 语义色：完成态 / 过期 / 临期 / 归档 / 一般状态 -----
  //
  // 这些是跨主题通用的"语义颜色"。具体视觉状态（已完成、临期、过期、归档、普通）
  // 由 `CompletionVisibilityPolicy.visualState(...)` 决定，颜色映射用这里的 token。
  static const Color todoNormal = defaultText;
  static const Color todoDueSoon = Color(0xFFB45309);
  static const Color todoOverdue = defaultError;
  static const Color todoCompleted = Color(0xFF15803D);
  static const Color todoArchived = defaultTextMuted;

  // 深色主题下的语义色（保持 >= 4.5:1 对比度，避免纯黑或低对比暖色失真）
  static const Color todoNormalDark = Color(0xFFF2F4F7);
  static const Color todoDueSoonDark = Color(0xFFFBBF24);
  static const Color todoOverdueDark = Color(0xFFFF6961);
  static const Color todoCompletedDark = Color(0xFF4ADE80);
  static const Color todoArchivedDark = Color(0xFF98A2B3);

  /// 完成态文本的"灰度 70%"：与 `todoCompleted` 配套使用。
  static const double completedTextOpacity = 0.7;

  // ----- 结果态 -----
  static const Color resultEmpty = defaultTextMuted;
  static const Color resultEmptyDark = Color(0xFF98A2B3);
  static const Color resultError = defaultError;
  static const Color resultErrorDark = Color(0xFFFF6961);
  static const Color resultLoadingShimmerBase = Color(0xFFE9EDF3);
  static const Color resultLoadingShimmerHighlight = Color(0xFFF7F9FC);
  static const Color resultLoadingShimmerBaseDark = Color(0xFF232834);
  static const Color resultLoadingShimmerHighlightDark = Color(0xFF2F3646);

  // ----- 优先级色标（对齐 TodoItem.priority） -----
  static const Color priorityHigh = Color(0xFFE53935); // red 600
  static const Color priorityMedium = Color(0xFFFB8C00); // orange 600
  static const Color priorityLow = Color(0xFF43A047); // green 600
  static const Color priorityNone = Color(0xFFB0BEC5); // blueGrey 200

  // ----- Dialog / 二次确认 统一样式 token -----
  static const EdgeInsets dialogContentPadding = EdgeInsets.fromLTRB(
    spaceXxl,
    spaceLg,
    spaceXxl,
    spaceSm,
  );
  static const EdgeInsets dialogActionsPadding = EdgeInsets.fromLTRB(
    spaceMd,
    0,
    spaceMd,
    spaceSm,
  );
  static const BorderRadius dialogBorderRadius = borderRadiusLg;
}

/// 表面 / 控件的"观感档位"（ThemeExtension）。
///
/// 每个品牌的 Material Card、自绘卡片、底部弹层和导航共用同一份样式。
class AppSurfaceStyle extends ThemeExtension<AppSurfaceStyle> {
  final double cardRadius;

  /// 指标卡等小型卡片的圆角（控件档）。
  final double smallTileRadius;

  /// 卡片默认描边；[Border]（四边 none）表示"去描边"，null 表示沿用调用点既有描边。
  final Border? cardBorder;

  /// 卡片默认填充色（玻璃主题给半透明白/深色）；null 表示沿用 cs.surface。
  /// 调用方显式传 color 时自动豁免（选中态、横幅等语义色优先）。
  final Color? cardFillColor;

  /// `elevation <= 0` 时卡片默认阴影。
  final List<BoxShadow> cardShadow;

  /// 底部弹层顶角。
  final double sheetTopRadius;

  /// 底部导航毛玻璃模糊半径；`<= 0` 表示不启用（ThemeData 做不出液态玻璃，
  /// 需调用点在 NavigationBar 外包 BackdropFilter）。
  final double navBarBlurSigma;

  const AppSurfaceStyle({
    required this.cardRadius,
    required this.smallTileRadius,
    required this.cardShadow,
    required this.sheetTopRadius,
    this.cardBorder,
    this.cardFillColor,
    this.navBarBlurSigma = 0,
  });

  /// 默认浅色主题的白卡共用 0.5px 细边和浅阴影。
  static const AppSurfaceStyle ios = AppSurfaceStyle(
    cardRadius: DesignTokens.radiusCardIos,
    smallTileRadius: DesignTokens.radiusControlIos,
    cardFillColor: DesignTokens.defaultSurface,
    cardBorder: Border.fromBorderSide(
      BorderSide(color: DesignTokens.paperCardBorder, width: 0.5),
    ),
    cardShadow: DesignTokens.shadowXs,
    sheetTopRadius: DesignTokens.sheetIosTopRadius,
    navBarBlurSigma: DesignTokens.navBarIosBlurSigma,
  );

  /// 深色模式沿用相同的几何尺寸。
  static final AppSurfaceStyle obsidian = ios.copyWith(
    cardFillColor: const Color(0xFF242427),
    cardBorder: Border.all(color: const Color(0xFF333336), width: 0.5),
  );

  /// 液态玻璃主题（liquidGlass）专用：半透明白填充 + 白高光描边的伪玻璃卡片，
  /// 底部导航启用真模糊（BackdropFilter）。非 const：填充/描边色由玻璃档
  /// alpha 常量派生（Colors.white.withValues）。
  static final AppSurfaceStyle liquidGlass = AppSurfaceStyle(
    cardRadius: DesignTokens.radiusCardIos,
    smallTileRadius: DesignTokens.radiusControlIos,
    // 白 @ glassFillLightAlpha（0x73 ≈ 45%）。
    cardFillColor: Colors.white.withValues(
      alpha: DesignTokens.glassFillLightAlpha,
    ),
    cardBorder: Border.fromBorderSide(
      BorderSide(
        color: Colors.white.withValues(alpha: DesignTokens.glassHighlightAlpha),
        width: 0.55,
      ),
    ),
    cardShadow: DesignTokens.shadowXs,
    sheetTopRadius: DesignTokens.sheetIosTopRadius,
    navBarBlurSigma: DesignTokens.navBarIosBlurSigma,
  );

  static const AppSurfaceStyle softJournal = AppSurfaceStyle(
    cardRadius: 20,
    smallTileRadius: 14,
    cardFillColor: Color(0xE0FFFDFB),
    cardBorder: Border.fromBorderSide(
      BorderSide(color: Color(0x38D9468F), width: 0.5),
    ),
    cardShadow: [
      BoxShadow(color: Color(0x12B93160), blurRadius: 6, offset: Offset(0, 3)),
    ],
    sheetTopRadius: 26,
    navBarBlurSigma: 14,
  );

  static const AppSurfaceStyle teyvatParchment = AppSurfaceStyle(
    cardRadius: 14,
    smallTileRadius: 10,
    cardFillColor: Color(0xE8FCF8EE),
    cardBorder: Border.fromBorderSide(
      BorderSide(color: Color(0x66C59B4E), width: 1.0),
    ),
    cardShadow: [
      BoxShadow(color: Color(0x148B6B2E), blurRadius: 5, offset: Offset(0, 2)),
    ],
    sheetTopRadius: 20,
    navBarBlurSigma: 12,
  );

  static const AppSurfaceStyle starlightHud = AppSurfaceStyle(
    cardRadius: 10,
    smallTileRadius: 8,
    cardFillColor: Color(0xDC11192E),
    cardBorder: Border.fromBorderSide(
      BorderSide(color: Color(0x555BC0F8), width: 1.0),
    ),
    cardShadow: [
      BoxShadow(color: Color(0x1E38BDF8), blurRadius: 5, offset: Offset(0, 2)),
    ],
    sheetTopRadius: 16,
    navBarBlurSigma: 14,
  );

  static const AppSurfaceStyle tideMinimal = AppSurfaceStyle(
    cardRadius: 12,
    smallTileRadius: 8,
    cardFillColor: Color(0xE8F6F9FC),
    cardBorder: Border.fromBorderSide(
      BorderSide(color: Color(0x4D64748B), width: 0.5),
    ),
    cardShadow: [],
    sheetTopRadius: 16,
    navBarBlurSigma: 10,
  );

  static const AppSurfaceStyle urbanStreet = AppSurfaceStyle(
    cardRadius: 6,
    smallTileRadius: 6,
    cardFillColor: Color(0xEB181A20),
    cardBorder: Border.fromBorderSide(
      BorderSide(color: Color(0x99E4FF1A), width: 1.4),
    ),
    cardShadow: [
      BoxShadow(color: Color(0x59000000), blurRadius: 0, offset: Offset(3, 3)),
    ],
    sheetTopRadius: 10,
    navBarBlurSigma: 0,
  );

  static const AppSurfaceStyle xuanScroll = AppSurfaceStyle(
    cardRadius: 8,
    smallTileRadius: 6,
    cardFillColor: Color(0xEBFAF4E8),
    cardBorder: Border.fromBorderSide(
      BorderSide(color: Color(0x4D6B4E3D), width: 1.0),
    ),
    cardShadow: [],
    sheetTopRadius: 12,
    navBarBlurSigma: 0,
  );

  static const AppSurfaceStyle sheikahSlate = AppSurfaceStyle(
    cardRadius: 8,
    smallTileRadius: 6,
    cardFillColor: Color(0xE6151D20),
    cardBorder: Border.fromBorderSide(
      BorderSide(color: Color(0x6638D9F5), width: 1.0),
    ),
    cardShadow: [
      BoxShadow(color: Color(0x1C38D9F5), blurRadius: 10, offset: Offset(0, 2)),
    ],
    sheetTopRadius: 12,
    navBarBlurSigma: 10,
  );

  @override
  AppSurfaceStyle copyWith({
    double? cardRadius,
    double? smallTileRadius,
    Border? cardBorder,
    Color? cardFillColor,
    List<BoxShadow>? cardShadow,
    double? sheetTopRadius,
    double? navBarBlurSigma,
  }) {
    return AppSurfaceStyle(
      cardRadius: cardRadius ?? this.cardRadius,
      smallTileRadius: smallTileRadius ?? this.smallTileRadius,
      cardBorder: cardBorder ?? this.cardBorder,
      cardFillColor: cardFillColor ?? this.cardFillColor,
      cardShadow: cardShadow ?? this.cardShadow,
      sheetTopRadius: sheetTopRadius ?? this.sheetTopRadius,
      navBarBlurSigma: navBarBlurSigma ?? this.navBarBlurSigma,
    );
  }

  @override
  AppSurfaceStyle lerp(AppSurfaceStyle? other, double t) {
    if (other == null || t < 0.5) return this;
    return other;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AppSurfaceStyle &&
            other.cardRadius == cardRadius &&
            other.smallTileRadius == smallTileRadius &&
            other.cardBorder == cardBorder &&
            other.cardFillColor == cardFillColor &&
            other.cardShadow == cardShadow &&
            other.sheetTopRadius == sheetTopRadius &&
            other.navBarBlurSigma == navBarBlurSigma;
  }

  @override
  int get hashCode => Object.hash(
    cardRadius,
    smallTileRadius,
    cardBorder,
    cardFillColor,
    cardShadow,
    sheetTopRadius,
    navBarBlurSigma,
  );

  @override
  String toString() =>
      'AppSurfaceStyle(cardRadius: $cardRadius, smallTileRadius: '
      '$smallTileRadius, cardBorder: $cardBorder, '
      'cardFillColor: $cardFillColor, cardShadow: $cardShadow, '
      'sheetTopRadius: $sheetTopRadius, navBarBlurSigma: $navBarBlurSigma)';
}
