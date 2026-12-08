import 'package:flutter/material.dart';

import 'package:androidstudiowinhelper/core/app_settings.dart';
import 'package:androidstudiowinhelper/ui/mimo_tokens.dart';

/// MiMo WenKai UI 主题：Material 组件全部压成 1px 细线、零阴影、密集排版。
///
/// 页面里尽量只写结构，颜色/边框/圆角交给这里。
class MimoTheme {
  static ThemeData light() => _build(MimoColors.light, Brightness.light);

  static ThemeData dark() => _build(MimoColors.dark, Brightness.dark);

  static ThemeData _build(MimoColors c, Brightness brightness) {
    final scheme = _scheme(c, brightness);
    final text = _textTheme(c);

    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
      borderSide: BorderSide(color: color),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: c.bg,
      canvasColor: c.bg,
      dividerColor: c.border,
      visualDensity: VisualDensity.compact,
      splashFactory: InkRipple.splashFactory,
      fontFamily: MimoFont.latin,
      extensions: [MimoTokens(colors: c)],
      textTheme: text,
      primaryTextTheme: text,
      iconTheme: IconThemeData(size: 18, color: c.ink2),
      primaryIconTheme: IconThemeData(size: 18, color: c.ink),
      dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.accent,
        selectionColor: c.accent.withValues(alpha: 0.22),
        selectionHandleColor: c.accent,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(8),
        radius: const Radius.circular(4),
        thumbColor: WidgetStatePropertyAll(c.ink3.withValues(alpha: 0.5)),
        trackColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      // ── 卡片 / 对话框：1px 细线，零阴影 ──
      cardTheme: CardThemeData(
        color: c.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MimoMetrics.radius),
          side: BorderSide(color: c.border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        titleTextStyle: text.titleMedium,
        contentTextStyle: text.bodyMedium,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MimoMetrics.radius),
          side: BorderSide(color: c.border),
        ),
      ),
      appBarTheme: AppBarThemeData(
        backgroundColor: c.bg,
        foregroundColor: c.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: MimoMetrics.navHeight,
        centerTitle: false,
        titleTextStyle: text.titleMedium,
        shape: Border(bottom: BorderSide(color: c.border)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        textStyle: text.bodyMedium,
        labelTextStyle: WidgetStatePropertyAll(text.bodyMedium),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
          side: BorderSide(color: c.border),
        ),
      ),
      // ── 按钮：小圆角、无阴影、紧凑内边距（含完整禁用态） ──
      filledButtonTheme: FilledButtonThemeData(style: _buttonStyle(c)),
      elevatedButtonTheme: ElevatedButtonThemeData(style: _buttonStyle(c)),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: _buttonStyle(c).copyWith(
          backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? c.ink3 : c.ink,
          ),
          side: WidgetStateProperty.resolveWith(
            (s) => BorderSide(
              color: s.contains(WidgetState.disabled) ? c.grid : c.border,
            ),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: _buttonStyle(c).copyWith(
          backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? c.ink3 : c.ink2,
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          iconSize: const WidgetStatePropertyAll(18),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? c.ink3 : c.ink2,
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
            ),
          ),
        ),
      ),
      // ── 表单控件 ──
      inputDecorationTheme: InputDecorationThemeData(
        isDense: true,
        filled: true,
        fillColor: c.surface2,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 10,
        ),
        hintStyle: text.bodySmall!.copyWith(color: c.ink3),
        labelStyle: text.labelMedium!.copyWith(color: c.ink3),
        border: border(c.border),
        enabledBorder: border(c.border),
        focusedBorder: border(c.accent),
        errorBorder: border(c.live),
        focusedErrorBorder: border(c.live),
        disabledBorder: border(c.grid),
      ),
      checkboxTheme: CheckboxThemeData(
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        fillColor: WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.selected) ? c.accent : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(c.bg),
        side: BorderSide(color: c.ink3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.bg : c.ink2,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.accent : c.surface3,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      // ── 分段控件：选中项反色成 --ink（tokens.css 的 .seg） ──
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          elevation: const WidgetStatePropertyAll(0),
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? c.ink : c.surface,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? c.bg : c.ink2,
          ),
          side: WidgetStatePropertyAll(BorderSide(color: c.border)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
            ),
          ),
          textStyle: WidgetStatePropertyAll(
            const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              fontFamily: MimoFont.latin,
              fontFamilyFallback: MimoFont.fallback,
            ),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surface,
        selectedColor: c.surface2,
        side: BorderSide(color: c.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
        ),
        labelStyle: text.bodySmall!.copyWith(color: c.ink2),
        secondaryLabelStyle: text.bodySmall!.copyWith(color: c.ink),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        showCheckmark: false,
      ),
      listTileTheme: ListTileThemeData(
        dense: true,
        iconColor: c.ink2,
        textColor: c.ink,
        titleTextStyle: text.bodyMedium,
        subtitleTextStyle: text.bodySmall,
        minVerticalPadding: 6,
        shape: const RoundedRectangleBorder(),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        backgroundColor: Colors.transparent,
        collapsedBackgroundColor: Colors.transparent,
        textColor: c.ink,
        collapsedTextColor: c.ink,
        iconColor: c.ink2,
        collapsedIconColor: c.ink3,
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        shape: const Border(),
        collapsedShape: const Border(),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.accent,
        linearTrackColor: c.surface2,
        circularTrackColor: Colors.transparent,
        linearMinHeight: 4,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        textStyle: text.bodySmall!.copyWith(color: c.bg),
        decoration: BoxDecoration(
          color: c.ink,
          borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.ink,
        contentTextStyle: text.bodyMedium!.copyWith(color: c.bg),
        actionTextColor: c.accent,
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
        ),
      ),
    );
  }

  static ButtonStyle _buttonStyle(MimoColors c) => ButtonStyle(
    elevation: const WidgetStatePropertyAll(0),
    backgroundColor: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.disabled) ? c.surface3 : c.accent,
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.disabled) ? c.ink3 : Colors.white,
    ),
    visualDensity: VisualDensity.compact,
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    ),
    minimumSize: const WidgetStatePropertyAll(Size(0, 32)),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        fontFamily: MimoFont.latin,
        fontFamilyFallback: MimoFont.fallback,
      ),
    ),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
      ),
    ),
  );

  /// Material 组件里仍在用 `colorScheme.*` 的地方，也全部落到 MiMo 色板。
  static ColorScheme _scheme(MimoColors c, Brightness brightness) {
    Color tint(Color base, double alpha) =>
        Color.alphaBlend(base.withValues(alpha: alpha), c.surface);

    return ColorScheme(
      brightness: brightness,
      primary: c.accent,
      onPrimary: Colors.white,
      primaryContainer: tint(c.accent, 0.10),
      onPrimaryContainer: c.ink,
      secondary: c.orange,
      onSecondary: Colors.white,
      secondaryContainer: tint(c.orange, 0.10),
      onSecondaryContainer: c.ink,
      tertiary: c.amber,
      onTertiary: Colors.white,
      tertiaryContainer: tint(c.amber, 0.12),
      onTertiaryContainer: c.ink,
      error: c.live,
      onError: Colors.white,
      errorContainer: tint(c.live, 0.10),
      onErrorContainer: c.ink,
      surface: c.surface,
      onSurface: c.ink,
      onSurfaceVariant: c.ink2,
      surfaceDim: c.surface2,
      surfaceBright: c.surface,
      surfaceContainerLowest: c.bg,
      surfaceContainerLow: c.surface2,
      surfaceContainer: c.surface2,
      surfaceContainerHigh: c.surface3,
      surfaceContainerHighest: c.surface3,
      outline: c.border,
      outlineVariant: c.border,
      shadow: Colors.transparent,
      scrim: const Color(0x66000000),
      inverseSurface: c.ink,
      onInverseSurface: c.bg,
      inversePrimary: c.accent,
      surfaceTint: Colors.transparent,
    );
  }

  /// 13.5px 基准、数字等宽、标签极小化的密集排版。
  static TextTheme _textTheme(MimoColors c) {
    TextStyle s(
      double size, {
      FontWeight weight = FontWeight.w400,
      Color? color,
      double? height,
      double? spacing,
    }) => TextStyle(
      fontFamily: MimoFont.latin,
      fontFamilyFallback: MimoFont.fallback,
      fontSize: size,
      fontWeight: weight,
      color: color ?? c.ink,
      height: height ?? 1.5,
      letterSpacing: spacing,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return TextTheme(
      headlineSmall: s(18, weight: FontWeight.w600, height: 1.3),
      titleLarge: s(16, weight: FontWeight.w600, height: 1.35),
      titleMedium: s(14.5, weight: FontWeight.w600, height: 1.35),
      titleSmall: s(13.5, weight: FontWeight.w600, height: 1.4),
      bodyLarge: s(13.5),
      bodyMedium: s(13.5, color: c.ink),
      bodySmall: s(12, color: c.ink3),
      labelLarge: s(12.5, weight: FontWeight.w500),
      labelMedium: s(11.5, color: c.ink2),
      labelSmall: s(10.5, color: c.ink3, spacing: 0.4),
    );
  }
}

/// 亮/暗主题开关，选择持久化在 app_settings.json。
class ThemeController extends ValueNotifier<ThemeMode> {
  ThemeController._() : super(ThemeMode.light);

  static final instance = ThemeController._();

  void init() {
    value = AppSettings.load().themeMode == 'dark'
        ? ThemeMode.dark
        : ThemeMode.light;
  }

  bool get isDark => value == ThemeMode.dark;

  void toggle() {
    value = isDark ? ThemeMode.light : ThemeMode.dark;
    AppSettings.load().setThemeMode(isDark ? 'dark' : 'light');
  }
}
