import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:androidstudiowinhelper/core/log_manager.dart';
import 'package:androidstudiowinhelper/core/models/scan_progress.dart';
import 'package:androidstudiowinhelper/ui/mimo_tokens.dart';
import 'package:androidstudiowinhelper/ui/mimo_widgets.dart';

// ── 导航辅助 ──

Future<void> openInExplorer(String path) async {
  try {
    await Process.start(
      'explorer',
      [path],
      mode: ProcessStartMode.detached,
    );
  } catch (e) {
    LogManager.instance.write('UI', '打开文件夹失败 ($path): $e');
  }
}

Future<void> openUrl(String url) async {
  try {
    await Process.start(
      'rundll32',
      ['url.dll,FileProtocolHandler', url],
      mode: ProcessStartMode.detached,
    );
  } catch (e) {
    LogManager.instance.write('UI', '打开链接失败 ($url): $e');
  }
}

/// 统一提示条：自定义状态色时强制白字，避免暗色主题下黑字落蓝/红底。
void showMimoSnackBar(
  BuildContext context,
  String message, {
  MimoTone? tone,
  Duration duration = const Duration(seconds: 3),
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  if (tone == null) {
    messenger.showSnackBar(
      SnackBar(content: Text(message), duration: duration),
    );
    return;
  }
  final bg = context.mimo.tone(tone);
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        message,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Colors.white,
        ),
      ),
      backgroundColor: bg,
      duration: duration,
    ),
  );
}

// ── 通用 UI 组件 ──
//
// 视觉规范见 lib/ui/mimo_tokens.dart：1px 细线分层、零阴影、数字等宽。

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.icon,
    required this.title,
    this.trailing,
    required this.action,
  });

  final IconData icon;
  final String title;
  final String? trailing;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Icon(icon, size: 16, color: c.ink2),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 10),
                Flexible(
                  child: MimoMicroLabel(
                    trailing!,
                    color: c.ink3,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        action,
      ],
    );
  }
}

class ActionButton extends StatelessWidget {
  const ActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.loading,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool loading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final spinnerColor = onPressed == null ? context.c.ink3 : Colors.white;
    return FilledButton.icon(
      onPressed: onPressed,
      icon: loading
          ? ExcludeSemantics(
              child: SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: spinnerColor,
                ),
              ),
            )
          : Icon(icon, size: 16),
      label: Text(loading ? '进行中…' : label),
    );
  }
}

class ProgressPanel extends StatelessWidget {
  const ProgressPanel({super.key, required this.progress});

  final ScanProgress progress;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final done = progress.percent >= 100;
    final value = (progress.percent / 100).clamp(0, 1).toDouble();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: MimoStatusCard(
        title: '扫描进度',
        dot: done ? MimoTone.ok : MimoTone.blue,
        status: Text(
          done ? '已完成' : '进行中',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: done ? c.green : c.accent,
            fontWeight: FontWeight.w600,
          ),
        ),
        strip: null,
        action: Text(
          '${progress.percent}%',
          style: TextStyle(
            fontFamily: MimoFont.latin,
            fontFamilyFallback: MimoFont.fallback,
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: c.ink,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        footer: progress.path.isEmpty
            ? null
            : SelectableText(
                progress.path,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: MimoFont.latin,
                  fontFamilyFallback: MimoFont.fallback,
                  fontSize: 11.5,
                  color: c.ink3,
                ),
              ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 4,
                backgroundColor: c.surface3,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              progress.message,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: c.ink2),
            ),
          ],
        ),
      ),
    );
  }
}

class EmptyPanel extends StatelessWidget {
  const EmptyPanel({
    super.key,
    required this.hint,
    this.title,
    this.icon,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
  });

  final String hint;
  final String? title;
  final IconData? icon;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final showAction = actionLabel != null && onAction != null;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon ??
                (showAction ? Icons.download_outlined : Icons.travel_explore),
            size: 34,
            color: c.ink3,
          ),
          const SizedBox(height: 12),
          if (title != null) ...[
            Text(title!, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
          ],
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              hint,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          if (showAction) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onAction,
              icon: Icon(actionIcon ?? Icons.arrow_forward, size: 16),
              label: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

class ErrorPanel extends StatelessWidget {
  const ErrorPanel({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: mimoTint(context, MimoTone.danger),
          borderRadius: BorderRadius.circular(MimoMetrics.radius),
          border: Border.all(color: c.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, size: 16, color: c.live),
            const SizedBox(width: 10),
            Expanded(
              child: SelectableText(
                message,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: c.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class WarningPanel extends StatelessWidget {
  const WarningPanel({super.key, required this.messages});

  final List<String> messages;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: mimoTint(context, MimoTone.warn),
          borderRadius: BorderRadius.circular(MimoMetrics.radius),
          border: Border.all(color: c.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                MimoDot(tone: MimoTone.warn),
                const SizedBox(width: 8),
                Text(
                  '部分数据源获取失败',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final msg in messages)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  msg,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: c.ink2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class CopyButton extends StatelessWidget {
  const CopyButton({super.key, required this.value});

  final String value;

  void _copy(BuildContext context) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          content: Text('已复制'),
          duration: Duration(seconds: 1),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Tooltip(
      message: '复制',
      excludeFromSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
        onTap: () => _copy(context),
        child: SizedBox(
          width: 22,
          height: 22,
          child: Icon(Icons.copy, size: 13, color: c.ink3),
        ),
      ),
    );
  }
}

class InfoChipRow extends StatelessWidget {
  const InfoChipRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    if (value.isEmpty) return const SizedBox.shrink();
    final c = context.c;

    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 68, child: MimoMicroLabel(label)),
          const SizedBox(width: 8),
          Flexible(
            child: SelectableText(
              value,
              style: TextStyle(
                fontFamily: MimoFont.latin,
                fontFamilyFallback: MimoFont.fallback,
                fontSize: 11.5,
                height: 1.5,
                color: c.ink2,
              ),
            ),
          ),
          const SizedBox(width: 4),
          CopyButton(value: value),
        ],
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  const InfoRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    if (value.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MimoMicroLabel(label),
          const SizedBox(height: 2),
          SelectableText(
            value,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: context.c.ink, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class FolderButton extends StatelessWidget {
  const FolderButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '打开文件夹',
      excludeFromSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Icon(Icons.folder_open, size: 14, color: context.c.ink3),
        ),
      ),
    );
  }
}

class OpenFolderRow extends StatelessWidget {
  const OpenFolderRow({super.key, required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final c = context.c;

    return InkWell(
      onTap: () => openInExplorer(path),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.grid)),
        ),
        child: Row(
          children: [
            Icon(Icons.folder_outlined, size: 15, color: c.ink3),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                path,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: MimoFont.latin,
                  fontFamilyFallback: MimoFont.fallback,
                  fontSize: 11.5,
                  color: c.ink2,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Icon(Icons.open_in_new, size: 13, color: c.ink3),
          ],
        ),
      ),
    );
  }
}

String channelDisplayName(String channel) => switch (channel) {
  'release' => 'Stable',
  'beta' => 'Beta',
  'eap' => 'Canary',
  'milestone' => 'Dev',
  'archive' => '历史',
  _ => channel,
};
