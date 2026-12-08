import 'dart:async';

import 'package:flutter/material.dart';

import 'package:androidstudiowinhelper/core/diagnostics/checks/adb_path_check.dart';
import 'package:androidstudiowinhelper/core/diagnostics/checks/cross_validation_check.dart';
import 'package:androidstudiowinhelper/core/diagnostics/checks/gradle_check.dart';
import 'package:androidstudiowinhelper/core/diagnostics/checks/jdk_check.dart';
import 'package:androidstudiowinhelper/core/diagnostics/checks/network_check.dart';
import 'package:androidstudiowinhelper/core/diagnostics/checks/runtime_check.dart';
import 'package:androidstudiowinhelper/core/diagnostics/checks/sdk_check.dart';
import 'package:androidstudiowinhelper/core/diagnostics/diagnostic_orchestrator.dart';
import 'package:androidstudiowinhelper/core/diagnostics/diagnostic_result.dart';
import 'package:androidstudiowinhelper/core/diagnostics/mirror_source.dart';
import 'package:androidstudiowinhelper/core/scan_cache.dart';
import 'package:androidstudiowinhelper/pages/shared_widgets.dart';
import 'package:androidstudiowinhelper/ui/mimo_tokens.dart';
import 'package:androidstudiowinhelper/ui/mimo_widgets.dart';

class DiagnosticsTab extends StatefulWidget {
  const DiagnosticsTab({
    super.key,
    this.onNavigateTab,
    this.onStatusesUpdated,
  });

  /// 由父级提供，用于跳转到其他 Tab（传入 relatedTabId）
  final void Function(String tabId)? onNavigateTab;

  /// 当诊断状态刷新后通知父级更新顶部状态栏
  final void Function(Map<String, DiagnosticStatus> statuses)?
  onStatusesUpdated;

  @override
  State<DiagnosticsTab> createState() => _DiagnosticsTabState();
}

class _DiagnosticsTabState extends State<DiagnosticsTab> {
  late final DiagnosticOrchestrator _orchestrator;
  late final NetworkCheck _networkCheck;

  List<DiagnosticResult> _results = [];
  bool _quickLoading = false;
  bool _fullLoading = false;
  bool _mirrorLoading = false;
  String? _error;

  // 镜像测试结果
  List<MirrorTestResult> _mirrorResults = [];
  String? _currentMirror;
  bool? _googleReachable;

  // 记录每个 check 的展开状态
  final Map<String, bool> _expanded = {};

  @override
  void initState() {
    super.initState();
    _networkCheck = NetworkCheck();
    _orchestrator = DiagnosticOrchestrator(
      checks: [
        JdkCheck(),
        SdkCheck(),
        GradleCheck(),
        AdbPathCheck(),
        RuntimeCheck(),
        _networkCheck,
        CrossValidationCheck(),
      ],
    );
    // 加载缓存与当前镜像，并立即执行快速检查
    _currentMirror = _networkCheck.readCurrentMirror();
    _loadCachedStatuses();
    _runQuickCheck();
  }

  void _loadCachedStatuses() {
    final cached = ScanCache.loadDiagnosticsStatus();
    if (cached != null && cached.isNotEmpty) {
      // 用缓存构造占位结果，以便快速展示上一次状态
      _results = cached.entries.map((e) {
        final check = _orchestrator.checks.firstWhere(
          (c) => c.checkId == e.key,
          orElse: () => _orchestrator.checks.first,
        );
        return DiagnosticResult(
          checkId: e.key,
          title: check.title,
          status: e.value,
        );
      }).toList();
    }
  }

  Future<void> _runQuickCheck() async {
    if (_quickLoading || _fullLoading) return;
    setState(() {
      _quickLoading = true;
      _error = null;
    });
    try {
      final results = await _orchestrator.runQuickCheck();
      if (!mounted) return;
      setState(() => _results = results);
      _saveCache();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '快速检查失败：$e');
    } finally {
      if (mounted) setState(() => _quickLoading = false);
    }
  }

  Future<void> _runFullScan() async {
    if (_quickLoading || _fullLoading) return;
    setState(() {
      _fullLoading = true;
      _results = [];
      _error = null;
    });
    try {
      await for (final result in _orchestrator.runFullScan()) {
        if (!mounted) return;
        setState(() {
          _results.removeWhere((r) => r.checkId == result.checkId);
          _results.add(result);
        });
      }
      _saveCache();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '深度扫描失败：$e');
    } finally {
      if (mounted) setState(() => _fullLoading = false);
    }
  }

  void _saveCache() {
    final map = <String, DiagnosticStatus>{};
    for (final r in _results) {
      map[r.checkId] = r.status;
    }
    ScanCache.saveDiagnosticsStatus(map);
    widget.onStatusesUpdated?.call(map);
  }

  Future<void> _testMirrors() async {
    setState(() {
      _mirrorLoading = true;
      _mirrorResults = [];
      _googleReachable = null;
      _currentMirror = null;
    });
    try {
      final results = await _networkCheck.testMirrors();
      final googleOk = await _networkCheck.testGoogleSdk();
      final current = _networkCheck.readCurrentMirror();
      if (!mounted) return;
      setState(() {
        _mirrorResults = results;
        _googleReachable = googleOk;
        _currentMirror = current;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '镜像测试失败：$e');
    } finally {
      if (mounted) setState(() => _mirrorLoading = false);
    }
  }

  Future<void> _applyMirror(MirrorSource mirror) async {
    try {
      await _networkCheck.applyMirror(mirror);
      if (!mounted) return;
      showMimoSnackBar(context, '已切换到 ${mirror.name} 镜像源', tone: MimoTone.ok);
      setState(() => _currentMirror = mirror.name);
    } catch (e) {
      if (!mounted) return;
      showMimoSnackBar(context, '应用镜像失败：$e', tone: MimoTone.danger);
    }
  }

  Future<void> _executeFix(FixAction fix) async {
    if (fix.navigateTabId != null) {
      _navigateToTab(fix.navigateTabId);
      return;
    }
    final execute = fix.execute;
    if (execute == null) return;

    if (fix.risk == FixRisk.risky) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('确认操作'),
          content: Text('即将执行：${fix.label}\n\n此操作可能影响系统配置，确认继续？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认执行'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    try {
      await execute();
      if (!mounted) return;
      showMimoSnackBar(context, '已执行：${fix.label}', tone: MimoTone.ok);
      // 修复后重新检查
      await _runQuickCheck();
    } catch (e) {
      if (!mounted) return;
      showMimoSnackBar(context, '执行失败：$e', tone: MimoTone.danger);
    }
  }

  void _navigateToTab(String? tabId) {
    if (tabId == null) return;
    widget.onNavigateTab?.call(tabId);
  }

  @override
  Widget build(BuildContext context) {
    final errorResults = _results
        .where((r) => r.status == DiagnosticStatus.error)
        .toList();
    final warningResults = _results
        .where((r) => r.status == DiagnosticStatus.warning)
        .toList();
    final okResults = _results
        .where((r) => r.status == DiagnosticStatus.ok)
        .toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶部标题栏
          SectionHeader(
            icon: Icons.health_and_safety_outlined,
            title: '环境诊断',
            trailing: _results.isNotEmpty
                ? '${errorResults.length} 错误 · ${warningResults.length} 警告 · ${okResults.length} 正常'
                : null,
            action: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton.icon(
                  onPressed: (_quickLoading || _fullLoading)
                      ? null
                      : _runQuickCheck,
                  icon: _quickLoading
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: context.c.ink3,
                          ),
                        )
                      : const Icon(Icons.bolt, size: 18),
                  label: const Text('快速检查'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: (_quickLoading || _fullLoading)
                      ? null
                      : _runFullScan,
                  icon: _fullLoading
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: context.c.ink3,
                          ),
                        )
                      : const Icon(Icons.radar, size: 18),
                  label: Text(_fullLoading ? '扫描中…' : '深度扫描'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 错误提示
          if (_error != null) ErrorPanel(message: _error!),

          if (_fullLoading)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: MimoStatusCard(
                title: '深度扫描进行中',
                dot: MimoTone.blue,
                status: Text(
                  '${_results.length}/${_orchestrator.checks.length}',
                  style: TextStyle(
                    fontFamily: MimoFont.latin,
                    fontFamilyFallback: MimoFont.fallback,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: context.c.accent,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: _orchestrator.checks.isEmpty
                        ? null
                        : _results.length / _orchestrator.checks.length,
                    minHeight: 4,
                    backgroundColor: context.c.surface3,
                  ),
                ),
              ),
            ),

          // 内容区域
          Expanded(
            child: _results.isEmpty && !_quickLoading && !_fullLoading
                ? EmptyPanel(
                    hint: '暂无诊断结果，点击「快速检查」或「深度扫描」开始诊断。',
                    actionLabel: '重新检查',
                    actionIcon: Icons.refresh,
                    onAction: _runQuickCheck,
                  )
                : ListView(
                    children: [
                      // 错误区
                      if (errorResults.isNotEmpty) ...[
                        _buildSectionLabel(
                          context,
                          icon: Icons.error_outline,
                          title: '错误',
                          count: errorResults.length,
                          tone: MimoTone.danger,
                        ),
                        for (final r in errorResults)
                          _buildResultCard(r, MimoTone.danger),
                        const SizedBox(height: 12),
                      ],
                      // 警告区
                      if (warningResults.isNotEmpty) ...[
                        _buildSectionLabel(
                          context,
                          icon: Icons.warning_amber_rounded,
                          title: '警告',
                          count: warningResults.length,
                          tone: MimoTone.warn,
                        ),
                        for (final r in warningResults)
                          _buildResultCard(r, MimoTone.warn),
                        const SizedBox(height: 12),
                      ],
                      // 正常区
                      if (okResults.isNotEmpty) ...[
                        _buildSectionLabel(
                          context,
                          icon: Icons.check_circle_outline,
                          title: '正常',
                          count: okResults.length,
                          tone: MimoTone.ok,
                        ),
                        for (final r in okResults) _buildOkTile(r),
                        const SizedBox(height: 12),
                      ],

                      // 网络 / 镜像区
                      _buildNetworkSection(),

                      const SizedBox(height: 24),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // ── 区域标题 ──

  Widget _buildSectionLabel(
    BuildContext context, {
    required IconData icon,
    required String title,
    required int count,
    required MimoTone tone,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          MimoDot(tone: tone, size: 8),
          const SizedBox(width: 8),
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: context.mimo.tone(tone),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 10),
          MimoChip(label: '$count', selected: false, tone: tone),
        ],
      ),
    );
  }

  // ── 错误/警告结果卡片 ──

  Widget _buildResultCard(DiagnosticResult result, MimoTone tone) {
    final c = context.c;
    final isExpanded = _expanded[result.checkId] ?? true;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MimoPanel(
        title: result.title,
        dot: tone,
        tint: mimoTint(context, tone),
        action: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (result.relatedTabId != null)
              TextButton.icon(
                onPressed: () => _navigateToTab(result.relatedTabId),
                icon: const Icon(Icons.open_in_new, size: 14),
                label: const Text('前往处理'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            if (result.issues.isNotEmpty)
              InkWell(
                borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
                onTap: () =>
                    setState(() => _expanded[result.checkId] = !isExpanded),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    isExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 18,
                    color: c.ink2,
                  ),
                ),
              ),
          ],
        ),
        child: (!isExpanded || result.issues.isEmpty)
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final issue in result.issues)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: MimoDot(
                              tone: issue.severity == IssueSeverity.error
                                  ? MimoTone.danger
                                  : issue.severity == IssueSeverity.warning
                                  ? MimoTone.warn
                                  : MimoTone.muted,
                              size: 6,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  issue.message,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: c.ink, height: 1.4),
                                ),
                                if (issue.fix != null) ...[
                                  const SizedBox(height: 6),
                                  _buildFixButton(issue.fix!),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  // ── 修复按钮 ──

  Widget _buildFixButton(FixAction fix) {
    final c = context.c;
    final isSafe = fix.risk == FixRisk.safe;

    return SizedBox(
      height: 30,
      child: OutlinedButton.icon(
        onPressed: () => _executeFix(fix),
        icon: Icon(
          isSafe ? Icons.build_outlined : Icons.warning_amber_rounded,
          size: 15,
          color: isSafe ? c.accent : c.live,
        ),
        label: Text(
          fix.label,
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: isSafe ? c.accent : c.live),
        ),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          side: BorderSide(color: isSafe ? c.accent : c.live),
        ),
      ),
    );
  }

  // ── 正常结果行 ──

  Widget _buildOkTile(DiagnosticResult result) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.border)),
        ),
        child: Row(
          children: [
            MimoDot(tone: MimoTone.ok, size: 7),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                result.title,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            MimoChip(label: '正常', tone: MimoTone.ok, selected: false),
          ],
        ),
      ),
    );
  }

  // ── 网络 / 镜像区 ──

  Widget _buildNetworkSection() {
    final c = context.c;

    return MimoPanel(
      title: '网络与镜像源',
      dot: MimoTone.blue,
      action: OutlinedButton.icon(
        onPressed: _mirrorLoading ? null : _testMirrors,
        icon: _mirrorLoading
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.speed, size: 16),
        label: const Text('测试镜像'),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 当前镜像源
          if (_currentMirror != null) ...[
            Row(
              children: [
                MimoDot(tone: MimoTone.ok, size: 7),
                const SizedBox(width: 8),
                Text('当前镜像：', style: Theme.of(context).textTheme.labelMedium),
                Expanded(
                  child: Text(
                    _currentMirror!,
                    style: TextStyle(
                      fontFamily: MimoFont.latin,
                      fontFamilyFallback: MimoFont.fallback,
                      fontSize: 13,
                      color: c.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],

          // Google SDK 状态
          if (_googleReachable != null) ...[
            Row(
              children: [
                MimoDot(
                  tone: _googleReachable! ? MimoTone.ok : MimoTone.danger,
                  size: 7,
                ),
                const SizedBox(width: 8),
                Text(
                  'Google SDK 服务器：',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                Text(
                  _googleReachable! ? '可达' : '不可达',
                  style: TextStyle(
                    color: _googleReachable! ? c.green : c.live,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],

          if (_mirrorResults.isEmpty &&
              _currentMirror == null &&
              _googleReachable == null &&
              !_mirrorLoading)
            Text(
              '点击右上角「测试镜像」检测各国内 Maven 镜像延迟与 Google SDK 连通性。',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: c.ink3),
            ),

          // 镜像源列表（细线表格）
          if (_mirrorResults.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 表头（与行宽严格对齐：dot 7 + gap 8 = 15）
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        const SizedBox(width: 15),
                        const SizedBox(width: 76, child: MimoMicroLabel('镜像源')),
                        const SizedBox(width: 8),
                        const SizedBox(width: 60, child: MimoMicroLabel('延迟')),
                        const SizedBox(width: 8),
                        const Expanded(child: MimoMicroLabel('主机名')),
                        const SizedBox(width: 56),
                      ],
                    ),
                  ),
                  MimoHairline(color: c.border),
                  // 表行
                  for (var i = 0; i < _mirrorResults.length; i++) ...[
                    Builder(
                      builder: (context) {
                        final mr = _mirrorResults[i];
                        final isCurrent = _currentMirror == mr.source.name;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              MimoDot(
                                tone:
                                    mr.reachable ? MimoTone.ok : MimoTone.danger,
                                size: 7,
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 76,
                                child: Text(
                                  mr.source.name,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: c.ink,
                                        fontWeight: FontWeight.w500,
                                      ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 60,
                                child: Text(
                                  mr.reachable ? '${mr.latencyMs}ms' : '超时',
                                  style: TextStyle(
                                    fontFamily: MimoFont.latin,
                                    fontFamilyFallback: MimoFont.fallback,
                                    fontSize: 12,
                                    color: mr.reachable ? c.ink : c.live,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  mr.source.host,
                                  style: TextStyle(
                                    fontFamily: MimoFont.latin,
                                    fontFamilyFallback: MimoFont.fallback,
                                    fontSize: 11.5,
                                    color: c.ink3,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              SizedBox(
                                width: 56,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: isCurrent
                                      ? const MimoMicroLabel('当前')
                                      : mr.reachable
                                      ? TextButton(
                                          onPressed: () =>
                                              _applyMirror(mr.source),
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            minimumSize: Size.zero,
                                            tapTargetSize:
                                                MaterialTapTargetSize
                                                    .shrinkWrap,
                                          ),
                                          child: const Text('应用'),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    if (i < _mirrorResults.length - 1)
                      MimoHairline(color: c.border),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
