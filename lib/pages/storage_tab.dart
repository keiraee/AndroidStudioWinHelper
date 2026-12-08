import 'dart:io';

import 'package:flutter/material.dart';

import 'package:androidstudiowinhelper/core/data_dir_scanner.dart';
import 'package:androidstudiowinhelper/core/models/data_dir_entry.dart';
import 'package:androidstudiowinhelper/core/models/scan_progress.dart';
import 'package:androidstudiowinhelper/core/scan_cache.dart';
import 'package:androidstudiowinhelper/pages/shared_widgets.dart';
import 'package:androidstudiowinhelper/ui/mimo_tokens.dart';
import 'package:androidstudiowinhelper/ui/mimo_widgets.dart';

class StorageTab extends StatefulWidget {
  const StorageTab({super.key, this.onNavigateTab});

  final void Function(String tabId)? onNavigateTab;

  @override
  State<StorageTab> createState() => _StorageTabState();
}

class _StorageTabState extends State<StorageTab> {
  final _dataScanner = DataDirScanner();

  bool _loading = false;
  DataDirScanResult? _result;
  List<DataDirEntry> _visibleEntries = const [];
  Set<String> _existingPaths = const {};
  ScanProgress? _progress;
  String? _error;

  bool get _hasCache => _result != null;

  @override
  void initState() {
    super.initState();
    _result = ScanCache.load();
    _rebuildVisibleCache();
  }

  void _rebuildVisibleCache() {
    final result = _result;
    if (result == null) {
      _visibleEntries = const [];
      _existingPaths = const {};
      return;
    }
    final existing = <String>{};
    final visible = <DataDirEntry>[];
    for (final entry in result.sortedEntries) {
      if (entry.path.isNotEmpty && Directory(entry.path).existsSync()) {
        existing.add(entry.path);
        visible.add(entry);
        for (final sub in entry.subEntries) {
          if (sub.path.isNotEmpty && Directory(sub.path).existsSync()) {
            existing.add(sub.path);
          }
        }
      }
    }
    _visibleEntries = visible;
    _existingPaths = existing;
  }

  Future<void> _runScan() async {
    setState(() {
      _loading = true;
      _progress = const ScanProgress(percent: 0, message: '准备开始…');
      _error = null;
    });

    try {
      final result = await _dataScanner.scanAll(
        onProgress: (progress) {
          if (!mounted) return;
          setState(() => _progress = progress);
        },
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _rebuildVisibleCache();
        _progress = const ScanProgress(percent: 100, message: '扫描完成');
      });
      ScanCache.save(result);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    String? trailing;
    if (_result != null) {
      final parts = <String>[
        '${_visibleEntries.length} 项目',
        _result!.totalSizeHuman,
      ];
      final scanned = _formatScannedAt(_result!.scannedAt);
      if (scanned != null) parts.add(scanned);
      trailing = parts.join(' · ');
    }

    return Padding(
      padding: const EdgeInsets.all(MimoMetrics.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            icon: Icons.pie_chart_outline,
            title: '目录占用报告',
            trailing: trailing,
            action: ActionButton(
              label: _hasCache ? '重新扫描' : '开始扫描',
              icon: Icons.refresh,
              loading: _loading,
              onPressed: _loading ? null : _runScan,
            ),
          ),
          const SizedBox(height: 16),
          if (_loading && _progress != null)
            ProgressPanel(progress: _progress!),
          if (_error != null) ErrorPanel(message: _error!),
          Expanded(child: _buildResult()),
        ],
      ),
    );
  }

  Widget _buildResult() {
    if (_result == null && !_loading) {
      return const EmptyPanel(hint: '点击右上角「开始扫描」分析磁盘占用情况');
    }

    if (_result == null) return const SizedBox.shrink();

    if (_visibleEntries.isEmpty) {
      return EmptyPanel(
        title: '还没有安装？',
        hint: '本机没有可统计的 Android 开发目录',
        actionLabel: '去安装',
        actionIcon: Icons.download_outlined,
        onAction: () => widget.onNavigateTab?.call('download'),
      );
    }

    return ListView(
      children: [
        for (final entry in _visibleEntries)
          _StorageEntryTile(entry: entry, existingPaths: _existingPaths),
      ],
    );
  }
}

String? _formatScannedAt(String scannedAt) {
  if (scannedAt.isEmpty) return null;
  final parsed = DateTime.tryParse(scannedAt);
  if (parsed == null) return null;
  final local = parsed.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.month)}-${two(local.day)} ${two(local.hour)}:${two(local.minute)}';
}

class _StorageEntryTile extends StatelessWidget {
  const _StorageEntryTile({
    required this.entry,
    required this.existingPaths,
  });

  final DataDirEntry entry;
  final Set<String> existingPaths;
  static const _sizeWidth = 80.0;
  static const _actionWidth = 28.0;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final pathExists = existingPaths.contains(entry.path);
    final hasDetail = entry.notes.isNotEmpty || entry.subEntries.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(MimoMetrics.radius),
        border: Border.all(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        childrenPadding: EdgeInsets.zero,
        title: Row(
          children: [
            MimoDot(
              tone: entry.isOrphan
                  ? MimoTone.danger
                  : entry.isActive
                  ? MimoTone.ok
                  : MimoTone.muted,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                entry.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (entry.isOrphan) ...[
              const SizedBox(width: 8),
              const MimoChip(label: '残留', tone: MimoTone.danger),
            ],
            if (entry.isActive && entry.activeSource.isNotEmpty) ...[
              const SizedBox(width: 8),
              MimoChip(label: entry.activeSource),
            ],
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            entry.path,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: MimoFont.latin,
              fontFamilyFallback: MimoFont.fallback,
              fontSize: 11.5,
              color: c.ink3,
            ),
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              entry.exists ? entry.sizeHuman : '—',
              style: TextStyle(
                fontFamily: MimoFont.latin,
                fontFamilyFallback: MimoFont.fallback,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: entry.exists ? c.ink : c.ink3,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (pathExists) ...[
              const SizedBox(width: 8),
              FolderButton(onTap: () => openInExplorer(entry.path)),
            ],
          ],
        ),
        children: [
          Divider(height: 1, color: c.border),
          Container(
            color: c.surface2,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (pathExists) ...[
                  Row(
                    children: [
                      Expanded(child: OpenFolderRow(path: entry.path)),
                      const SizedBox(width: 4),
                      CopyButton(value: entry.path),
                    ],
                  ),
                  if (hasDetail) const SizedBox(height: 10),
                ],
                if (entry.notes.isNotEmpty) ...[
                  const MimoMicroLabel('说明'),
                  const SizedBox(height: 2),
                  SelectableText(
                    entry.notes,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: c.ink2),
                  ),
                  if (entry.subEntries.isNotEmpty) const SizedBox(height: 10),
                ],
                if (entry.subEntries.isNotEmpty) ...[
                  const MimoMicroLabel('子目录'),
                  const SizedBox(height: 6),
                  for (final sub in entry.subEntries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          if (sub.path.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: CopyButton(value: sub.path),
                            ),
                          Expanded(
                            child: SelectableText(
                              sub.name,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.ink),
                            ),
                          ),
                          SizedBox(
                            width: _sizeWidth,
                            child: SelectableText(
                              sub.exists ? sub.sizeHuman : '—',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontFamily: MimoFont.latin,
                                fontFamilyFallback: MimoFont.fallback,
                                fontSize: 12,
                                color: sub.exists ? c.ink : c.ink3,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(
                            width: _actionWidth,
                            child: existingPaths.contains(sub.path)
                                ? FolderButton(
                                    onTap: () => openInExplorer(sub.path),
                                  )
                                : null,
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
