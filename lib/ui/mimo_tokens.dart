import 'package:flutter/material.dart';

/// MiMo WenKai UI 设计令牌 —— 对应 skill 的 `resources/tokens.css`。
///
/// 一切颜色、圆角、字号都从这里取，页面里不要再写字面量色值。
class MimoColors {
  const MimoColors({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.border,
    required this.grid,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.accent,
    required this.orange,
    required this.green,
    required this.amber,
    required this.live,
    required this.baseline,
  });

  final Color bg;
  final Color surface;
  final Color surface2;
  final Color surface3;
  final Color border;
  final Color grid;
  final Color ink;
  final Color ink2;
  final Color ink3;
  final Color accent;
  final Color orange;
  final Color green;
  final Color amber;
  final Color live;
  final Color baseline;

  static const light = MimoColors(
    bg: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFF5F5F4),
    surface3: Color(0xFFE9E9E7),
    border: Color(0xFFE4E4E1),
    grid: Color(0xFFECECEA),
    ink: Color(0xFF111111),
    ink2: Color(0xFF5C5C59),
    ink3: Color(0xFF8C8C88),
    accent: Color(0xFF2A78D6),
    orange: Color(0xFFE05A2B),
    green: Color(0xFF1F8A5B),
    amber: Color(0xFFC98A1A),
    live: Color(0xFFD9463F),
    baseline: Color(0xFF9A9A96),
  );

  static const dark = MimoColors(
    bg: Color(0xFF111111),
    surface: Color(0xFF161616),
    surface2: Color(0xFF1E1E1E),
    surface3: Color(0xFF2A2A2A),
    border: Color(0xFF2A2A29),
    grid: Color(0xFF242423),
    ink: Color(0xFFECECEA),
    ink2: Color(0xFFA3A3A0),
    ink3: Color(0xFF6F6F6C),
    accent: Color(0xFF3987E5),
    orange: Color(0xFFEE6C40),
    green: Color(0xFF2CB67D),
    amber: Color(0xFFE2A93B),
    live: Color(0xFFEF5350),
    baseline: Color(0xFF6E6E6B),
  );
}

/// 字体：拉丁/数字走 JetBrains Mono，汉字自动落到霞鹜文楷（打包了子集）。
class MimoFont {
  static const latin = 'JetBrains Mono';
  static const cjk = 'LXGW WenKai Screen';
  static const fallback = <String>[cjk, 'Microsoft YaHei', 'Consolas'];
}

class MimoMetrics {
  /// 卡片/面板圆角（tokens.css 的 --radius）
  static const radius = 6.0;

  /// 按钮、chip、seg 的小圆角
  static const radiusSm = 4.0;

  /// 顶栏高度
  static const navHeight = 48.0;

  /// 内容最大宽度与内边距
  static const maxContentWidth = 1440.0;
  static const gutter = 20.0;
}

/// 状态点配色（对应 `.dot-ok` / `.dot-danger` …）
enum MimoTone { ok, danger, warn, blue, orange, muted }

/// 挂在 Theme 上的令牌，页面里用 `context.mimo` 取。
@immutable
class MimoTokens extends ThemeExtension<MimoTokens> {
  const MimoTokens({required this.colors});

  final MimoColors colors;

  Color tone(MimoTone t) => switch (t) {
        MimoTone.ok => colors.green,
        MimoTone.danger => colors.live,
        MimoTone.warn => colors.amber,
        MimoTone.blue => colors.accent,
        MimoTone.orange => colors.orange,
        MimoTone.muted => colors.baseline,
      };

  @override
  MimoTokens copyWith({MimoColors? colors}) =>
      MimoTokens(colors: colors ?? this.colors);

  @override
  MimoTokens lerp(ThemeExtension<MimoTokens>? other, double t) {
    if (other is! MimoTokens) return this;
    return t < 0.5 ? this : other;
  }
}

extension MimoContext on BuildContext {
  /// 原始令牌：`context.mimo.colors.ink2`
  MimoTokens get mimo =>
      Theme.of(this).extension<MimoTokens>() ??
      const MimoTokens(colors: MimoColors.light);

  MimoColors get c => mimo.colors;
}
