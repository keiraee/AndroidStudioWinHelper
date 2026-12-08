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
  ScanProgress? _progress;
  String? _error;

  bool get _hasCache => _result != null;

  @override
  void initState() {
    super.initState();
    _result = ScanCache.load();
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
        '${_result!.foundCount} 项目',
        _result!.totalSizeHuman,
      ];
      final scanned = _formatScannedAt(_result!.scannedAt);
      if (scanned != null) parts.add(scanned);
      trailing = parts.join(' · ');
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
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
      return const EmptyPanel(
        hint: '点击右上角「开始扫描」分析磁盘占用情况',
      );
    }

    if (_result == null) return const SizedBox.shrink();

    final visibleEntries = _result!.sortedEntries
        .where((e) => e.path.isNotEmpty && Directory(e.path).existsSync())
        .toList();

    if (visibleEntries.isEmpty) {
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
        for (final entry in visibleEntries) _StorageEntryTile(entry: entry),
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
  const _StorageEntryTile({required this.entry});

  final DataDirEntry entry;
  static const _sizeWidth = 80.0;
  static const _actionWidth = 28.0;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: MimoPanel(
        title: entry.label,
        dot: entry.isOrphan ? MimoTone.danger : null,
        meta: entry.isActive && entry.activeSource.isNotEmpty
            ? MimoMicroLabel(entry.activeSource, color: c.ink2)
            : null,
        action: Text(
          entry.exists ? entry.sizeHuman : '—',
          style: TextStyle(
            fontFamily: MimoFont.latin,
            fontFamilyFallback: MimoFont.fallback,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: entry.exists ? c.ink : c.ink3,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SelectableText(
            entry.path,
            maxLines: 1,
            style: TextStyle(
              fontFamily: MimoFont.latin,
              fontFamilyFallback: MimoFont.fallback,
              fontSize: 11.5,
              color: c.ink2,
            ),
          ),
        ),
        footer: entry.path.isEmpty || !Directory(entry.path).existsSync()
            ? null
            : _buildFooter(context, entry),
      ),
    );
  }

  Widget _buildFooter(BuildContext context, DataDirEntry entry) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (entry.notes.isNotEmpty) ...[
          MimoMicroLabel('说明'),
          const SizedBox(height: 2),
          SelectableText(
            entry.notes,
            style: TextStyle(fontSize: 12, color: c.ink2),
          ),
          const SizedBox(height: 8),
        ],
        if (entry.subEntries.isNotEmpty) ...[
          MimoMicroLabel('子目录'),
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
                      style: TextStyle(fontSize: 12, color: c.ink),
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
                      ),
                    ),
                  ),
                  SizedBox(
                    width: _actionWidth,
                    child: sub.path.isNotEmpty &&
                            Directory(sub.path).existsSync()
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
    );
  }
}

class _CategoryIcon extends StatelessWidget {
  const _CategoryIcon({required this.category});

  final String category;

  @override
  Widget build(BuildContext context) {
    final icon = switch (category) {
      'config' => Icons.settings_outlined,
      'cache' => Icons.storage_outlined,
      'log' => Icons.article_outlined,
      'android' => Icons.android,
      'gradle' => Icons.build_outlined,
      'sdk' => Icons.developer_mode,
      _ => Icons.folder_outlined,
    };

    return Icon(icon, color: Theme.of(context).colorScheme.primary);
  }
}
