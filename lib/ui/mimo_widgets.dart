import 'package:flutter/material.dart';

import 'package:androidstudiowinhelper/ui/mimo_tokens.dart';

/// MiMo WenKai UI 组件原语。页面拼装用这些，不要再自己写 BoxDecoration。
///
/// 规律只有三条：1px 细线分层、零阴影、数字等宽。

/// 9.5px 灰标签（导航遥测格、kv 条的上标）
class MimoMicroLabel extends StatelessWidget {
  const MimoMicroLabel(
    this.text, {
    super.key,
    this.color,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final Color? color;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: maxLines,
      overflow: overflow,
      style: TextStyle(
        fontFamily: MimoFont.latin,
        fontFamilyFallback: MimoFont.fallback,
        fontSize: 9.5,
        height: 1.3,
        letterSpacing: 0.5,
        color: color ?? context.c.ink3,
      ),
    );
  }
}

/// 7px 状态圆点（`.dot`）
class MimoDot extends StatelessWidget {
  const MimoDot({super.key, this.tone = MimoTone.muted, this.size = 7});

  final MimoTone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: context.mimo.tone(tone),
        shape: BoxShape.circle,
      ),
    );
  }
}

/// 细线小标签（`.chip`），可带状态点
class MimoChip extends StatelessWidget {
  const MimoChip({
    super.key,
    required this.label,
    this.tone,
    this.icon,
    this.selected = false,
    this.onTap,
    this.tooltip,
  });

  final String label;
  final MimoTone? tone;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tone != null) ...[
            MimoDot(tone: tone!, size: 6),
            const SizedBox(width: 6),
          ],
          if (icon != null) ...[
            Icon(icon, size: 13, color: selected ? c.bg : c.ink2),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontFamily: MimoFont.latin,
              fontFamilyFallback: MimoFont.fallback,
              fontSize: 12,
              height: 1.3,
              fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
              color: selected ? c.bg : c.ink2,
            ),
          ),
        ],
      ),
    );

    final body = Material(
      color: selected ? c.ink : c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
        side: BorderSide(color: selected ? c.ink : c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? content
          : InkWell(onTap: onTap, child: content),
    );

    return tooltip == null
        ? body
        : Tooltip(message: tooltip!, child: body);
  }
}

typedef MimoSegOption<T> = ({T value, String label});

/// 分段控件（`.seg`）：选中项反色成 ink
class MimoSeg<T> extends StatelessWidget {
  const MimoSeg({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final List<MimoSegOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < options.length; i++)
            Builder(
              builder: (context) {
                final active = options[i].value == value;
                return DecoratedBox(
                  decoration: BoxDecoration(
                    border: i == options.length - 1
                        ? null
                        : Border(right: BorderSide(color: c.border)),
                  ),
                  child: Material(
                    color: active ? c.ink : c.surface,
                    child: InkWell(
                      onTap: () => onChanged(options[i].value),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        child: Text(
                          options[i].label,
                          style: TextStyle(
                            fontFamily: MimoFont.latin,
                            fontFamilyFallback: MimoFont.fallback,
                            fontSize: 12,
                            height: 1.3,
                            fontWeight: active
                                ? FontWeight.w500
                                : FontWeight.w400,
                            color: active ? c.bg : c.ink2,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

/// 1px 细线面板（`.card`），可选一行标题栏
class MimoPanel extends StatelessWidget {
  const MimoPanel({
    super.key,
    this.child,
    this.title,
    this.dot,
    this.meta,
    this.action,
    this.footer,
    this.padding = const EdgeInsets.all(14),
    this.tint,
  });

  final Widget? child;
  final String? title;
  final MimoTone? dot;
  final Widget? meta;
  final Widget? action;
  final Widget? footer;
  final EdgeInsets padding;

  /// 用状态色给整块面板上一层极淡的底色（错误/警告面板块用）
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final hasHeader = title != null || action != null || meta != null;

    return Container(
      decoration: BoxDecoration(
        color: tint ?? c.surface,
        borderRadius: BorderRadius.circular(MimoMetrics.radius),
        border: Border.all(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasHeader)
            Padding(
              padding: EdgeInsets.fromLTRB(padding.left, 10, padding.right, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        if (dot != null) ...[
                          MimoDot(tone: dot!),
                          const SizedBox(width: 8),
                        ],
                        if (title != null)
                          Flexible(
                            child: Text(
                              title!,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                        if (meta != null) ...[
                          const SizedBox(width: 10),
                          Flexible(child: meta!),
                        ],
                      ],
                    ),
                  ),
                  if (action != null) ...[const SizedBox(width: 10), action!],
                ],
              ),
            ),
          if (hasHeader && child != null) Divider(height: 1, color: c.border),
          if (child != null) Padding(padding: padding, child: child!),
          if (footer != null) ...[
            Divider(height: 1, color: c.border),
            Container(
              color: c.surface2,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: footer,
            ),
          ],
        ],
      ),
    );
  }
}

/// kv 条里的一格：小标签 + 大号等宽数值
class MimoKv extends StatelessWidget {
  const MimoKv({
    super.key,
    required this.label,
    required this.value,
    this.tone,
    this.suffix,
  });

  final String label;
  final String value;
  final MimoTone? tone;
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        MimoMicroLabel(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 3),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: MimoFont.latin,
                  fontFamilyFallback: MimoFont.fallback,
                  fontSize: 19,
                  height: 1.15,
                  fontWeight: FontWeight.w600,
                  color: tone == null ? c.ink : context.mimo.tone(tone!),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            if (suffix != null) ...[
              const SizedBox(width: 3),
              Text(
                suffix!,
                style: TextStyle(
                  fontFamily: MimoFont.latin,
                  fontFamilyFallback: MimoFont.fallback,
                  fontSize: 11,
                  height: 1.2,
                  color: c.ink3,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// 横向 kv 条：格子之间用 1px 竖线分隔（`.kv-strip`）
class MimoKvStrip extends StatelessWidget {
  const MimoKvStrip({super.key, required this.items});

  final List<MimoKv> items;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              VerticalDivider(width: 1, thickness: 1, color: c.border)
            else
              const SizedBox(width: 2),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 2,
                ),
                child: items[i],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 签名组件：带状态点的状态卡（`.status-card`）= 标题栏 + kv 条 + 可选脚注
class MimoStatusCard extends StatelessWidget {
  const MimoStatusCard({
    super.key,
    required this.title,
    required this.dot,
    this.strip,
    this.child,
    this.status,
    this.meta,
    this.action,
    this.footer,
  });

  final String title;
  final MimoTone dot;

  /// 底部 kv 条；传 null 则只显示标题栏
  final MimoKvStrip? strip;

  /// 标题栏与 kv 条之间的主体
  final Widget? child;
  final Widget? status;
  final Widget? meta;
  final Widget? action;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(MimoMetrics.radius),
        border: Border.all(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      MimoDot(tone: dot),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          title,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      if (status != null) ...[
                        const SizedBox(width: 10),
                        status!,
                      ],
                    ],
                  ),
                ),
                if (meta != null) ...[const SizedBox(width: 10), meta!],
                if (action != null) ...[const SizedBox(width: 10), action!],
              ],
            ),
          ),
          if (child != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: child!,
            ),
          if (strip != null) ...[
            Divider(height: 1, color: c.border),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: strip!,
            ),
          ],
          if (footer != null) ...[
            Divider(height: 1, color: c.border),
            Container(
              color: c.surface2,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              child: footer,
            ),
          ],
        ],
      ),
    );
  }
}

/// 表格/列表行里的 4px 内联进度条（`.row-bar`）
class MimoBar extends StatelessWidget {
  const MimoBar({
    super.key,
    required this.value,
    this.width = 90,
    this.tone = MimoTone.blue,
  });

  final double value;
  final double width;
  final MimoTone tone;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SizedBox(
      width: width,
      height: 4,
      child: Stack(
        children: [
          Container(color: c.surface3),
          FractionallySizedBox(
            widthFactor: value.clamp(0, 1),
            child: Container(color: context.mimo.tone(tone)),
          ),
        ],
      ),
    );
  }
}

/// 极淡状态底色，用于错误/警告/成功面板（替代 Material 的 Container 色）
Color mimoTint(BuildContext context, MimoTone tone) {
  final c = context.c;
  return Color.alphaBlend(
    context.mimo.tone(tone).withValues(alpha: 0.07),
    c.surface,
  );
}

/// 1px 细线（替代 Divider 的手写 Container）
class MimoHairline extends StatelessWidget {
  const MimoHairline({super.key, this.height = 1, this.color});

  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      Container(height: height, color: color ?? context.c.border);
}
