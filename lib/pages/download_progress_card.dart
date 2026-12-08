import 'package:flutter/material.dart';

import 'package:androidstudiowinhelper/core/format_utils.dart';
import 'package:androidstudiowinhelper/core/models/download_task.dart';
import 'package:androidstudiowinhelper/ui/mimo_tokens.dart';
import 'package:androidstudiowinhelper/ui/mimo_widgets.dart';

enum DownloadAction { start, pause, resume, cancel, open, install, copy }

class DownloadProgressCard extends StatelessWidget {
  const DownloadProgressCard({
    super.key,
    required this.task,
    required this.onAction,
    this.hasUrl = true,
    this.showCopyLink = false,
    this.checking = false,
  });

  final DownloadTask? task;
  final void Function(DownloadAction action) onAction;
  final bool hasUrl;
  final bool showCopyLink;
  final bool checking;

  @override
  Widget build(BuildContext context) {
    if (!hasUrl) return const SizedBox.shrink();

    final state = task?.state ?? DownloadState.idle;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return switch (state) {
      DownloadState.idle => _buildIdleButton(context),
      DownloadState.connecting => _buildConnecting(context),
      DownloadState.downloading => _buildDownloading(context),
      DownloadState.paused => _buildPaused(context),
      DownloadState.completed => _buildCompleted(context, colorScheme),
      DownloadState.error => _buildError(context, colorScheme, textTheme),
    };
  }

  Widget _buildIdleButton(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton.icon(
          onPressed: checking ? null : () => onAction(DownloadAction.start),
          icon: checking
              ? SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: context.c.ink3,
                  ),
                )
              : const Icon(Icons.download, size: 18),
          label: Text(checking ? '校验链接…' : '下载安装包'),
        ),
        if (showCopyLink)
          OutlinedButton.icon(
            onPressed: () => onAction(DownloadAction.copy),
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('复制下载链接'),
          ),
      ],
    );
  }

  Widget _buildConnecting(BuildContext context) {
    final c = context.c;
    return Row(
      children: [
        const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: 8),
        Text(
          '连接中…',
          style: TextStyle(
            fontFamily: MimoFont.latin,
            fontFamilyFallback: MimoFont.fallback,
            fontSize: 12,
            height: 1.3,
            color: c.ink2,
          ),
        ),
      ],
    );
  }

  Widget _buildDownloading(BuildContext context) {
    final t = task!;
    final c = context.c;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: t.percent,
            minHeight: 4,
            backgroundColor: c.surface3,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${t.percentInt}%  ${FormatUtils.bytes(t.downloadedBytes)} / ${FormatUtils.bytes(t.totalBytes)}',
              style: TextStyle(
                fontFamily: MimoFont.latin,
                fontFamilyFallback: MimoFont.fallback,
                fontSize: 12,
                height: 1.3,
                color: c.ink2,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (t.speedBytesPerSec > 0)
              Text(
                FormatUtils.speed(t.speedBytesPerSec),
                style: TextStyle(
                  fontFamily: MimoFont.latin,
                  fontFamilyFallback: MimoFont.fallback,
                  fontSize: 12,
                  height: 1.3,
                  color: c.ink3,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            if (t.eta != null)
              Text(
                '剩余 ${FormatUtils.duration(t.eta!)}',
                style: TextStyle(
                  fontFamily: MimoFont.latin,
                  fontFamilyFallback: MimoFont.fallback,
                  fontSize: 12,
                  height: 1.3,
                  color: c.ink3,
                ),
              ),
          ],
        ),
        // 分片与重试信息
        if (t.totalChunks != null && t.totalChunks! > 1) ...[
          const SizedBox(height: 4),
          _buildChunkRetryLine(context),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: () => onAction(DownloadAction.pause),
              icon: const Icon(Icons.pause, size: 16),
              label: const Text('暂停'),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => onAction(DownloadAction.cancel),
              child: const Text('取消'),
            ),
          ],
        ),
      ],
    );
  }

  /// 构建分片/重试状态行。
  Widget _buildChunkRetryLine(BuildContext context) {
    final t = task!;
    final c = context.c;
    final completed = t.completedChunks ?? 0;
    final total = t.totalChunks ?? 0;
    final retries = t.totalRetryCount ?? 0;

    final parts = <String>[];
    parts.add('分片: $completed/$total 完成');
    if (retries > 0) {
      parts.add('重试: $retries 次');
    }

    return Text(
      parts.join(' · '),
      style: TextStyle(
        fontFamily: MimoFont.latin,
        fontFamilyFallback: MimoFont.fallback,
        fontSize: 11,
        height: 1.3,
        color: retries > 0 ? c.amber : c.ink3,
      ),
    );
  }

  Widget _buildPaused(BuildContext context) {
    final t = task!;
    final c = context.c;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: t.percent,
            minHeight: 4,
            backgroundColor: c.surface3,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '已暂停  ${t.percentInt}%  ${FormatUtils.bytes(t.downloadedBytes)} / ${FormatUtils.bytes(t.totalBytes)}',
          style: TextStyle(
            fontFamily: MimoFont.latin,
            fontFamilyFallback: MimoFont.fallback,
            fontSize: 12,
            height: 1.3,
            color: c.ink2,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            FilledButton.icon(
              onPressed: () => onAction(DownloadAction.resume),
              icon: const Icon(Icons.play_arrow, size: 16),
              label: const Text('继续'),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => onAction(DownloadAction.cancel),
              child: const Text('取消'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCompleted(BuildContext context, ColorScheme colorScheme) {
    final c = context.c;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        MimoDot(tone: MimoTone.ok),
        Text(
          '下载完成',
          style: TextStyle(
            fontFamily: MimoFont.latin,
            fontFamilyFallback: MimoFont.fallback,
            fontSize: 12,
            height: 1.3,
            fontWeight: FontWeight.w600,
            color: c.green,
          ),
        ),
        FilledButton.icon(
          onPressed: () => onAction(DownloadAction.install),
          icon: const Icon(Icons.play_arrow, size: 16),
          label: const Text('运行安装程序'),
        ),
        OutlinedButton.icon(
          onPressed: () => onAction(DownloadAction.open),
          icon: const Icon(Icons.folder_open, size: 16),
          label: const Text('打开文件'),
        ),
      ],
    );
  }

  Widget _buildError(
    BuildContext context,
    ColorScheme colorScheme,
    TextTheme textTheme,
  ) {
    final t = task!;
    final c = context.c;
    final hasChunkInfo = t.totalChunks != null && t.totalChunks! > 1;
    final retries = t.totalRetryCount ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.error_outline, size: 16, color: c.live),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '下载失败: ${t.errorMessage}',
                style: TextStyle(
                  fontFamily: MimoFont.latin,
                  fontFamilyFallback: MimoFont.fallback,
                  fontSize: 12,
                  height: 1.3,
                  color: c.live,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        // 分片失败详情
        if (hasChunkInfo) ...[
          const SizedBox(height: 4),
          Text(
            _buildErrorChunkDetail(t),
            style: TextStyle(
              fontFamily: MimoFont.latin,
              fontFamilyFallback: MimoFont.fallback,
              fontSize: 11,
              height: 1.3,
              color: c.ink3,
            ),
          ),
        ],
        // 重试信息
        if (retries > 0) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, size: 14, color: c.amber),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '自动重试已尝试 $retries 次',
                  style: TextStyle(
                    fontFamily: MimoFont.latin,
                    fontFamilyFallback: MimoFont.fallback,
                    fontSize: 11,
                    height: 1.3,
                    color: c.amber,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: () => onAction(DownloadAction.resume),
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('重试'),
            ),
            if (showCopyLink) ...[
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => onAction(DownloadAction.copy),
                icon: const Icon(Icons.copy, size: 16),
                label: const Text('复制下载链接'),
              ),
            ],
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => onAction(DownloadAction.cancel),
              child: const Text('取消'),
            ),
          ],
        ),
      ],
    );
  }

  /// 构建错误状态下的分片详情文字。
  String _buildErrorChunkDetail(DownloadTask t) {
    final completed = t.completedChunks ?? 0;
    final total = t.totalChunks ?? 0;
    final failed = total - completed;
    return '分片进度: $completed/$total 完成, $failed 个失败';
  }
}
