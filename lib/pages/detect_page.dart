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
import 'package:androidstudiowinhelper/core/scan_cache.dart';
import 'package:androidstudiowinhelper/pages/diagnostics_tab.dart';
import 'package:androidstudiowinhelper/pages/download_tab.dart';
import 'package:androidstudiowinhelper/pages/env_config_tab.dart';
import 'package:androidstudiowinhelper/pages/hyperv_tab.dart';
import 'package:androidstudiowinhelper/pages/install_tab.dart';
import 'package:androidstudiowinhelper/pages/sdk_setup_tab.dart';
import 'package:androidstudiowinhelper/pages/storage_tab.dart';
import 'package:androidstudiowinhelper/ui/mimo_theme.dart';
import 'package:androidstudiowinhelper/ui/mimo_tokens.dart';
import 'package:androidstudiowinhelper/ui/mimo_widgets.dart';

enum _PageTab {
  install,
  storage,
  download,
  envConfig,
  hyperV,
  sdkSetup,
  diagnostics,
}

/// 顶栏 tab 定义（顺序即导航顺序）
const _navTabs = <(_PageTab, String)>[
  (_PageTab.install, '安装检测'),
  (_PageTab.storage, '磁盘占用'),
  (_PageTab.download, '版本下载'),
  (_PageTab.envConfig, '环境配置'),
  (_PageTab.hyperV, '模拟器环境'),
  (_PageTab.sdkSetup, 'SDK 安装'),
  (_PageTab.diagnostics, '环境诊断'),
];

class DetectPage extends StatefulWidget {
  const DetectPage({super.key});

  @override
  State<DetectPage> createState() => _DetectPageState();
}

class _DetectPageState extends State<DetectPage> {
  _PageTab _activeTab = _PageTab.install;
  final Set<_PageTab> _visited = {_PageTab.install};

  // 启动快速诊断
  Map<String, DiagnosticStatus> _diagStatuses = {};
  bool _diagQuickDone = false;
  bool _hasCachedDiag = false;

  @override
  void initState() {
    super.initState();
    _runStartupDiagnostics();
  }

  void _onDiagStatusesUpdated(Map<String, DiagnosticStatus> statuses) {
    if (!mounted) return;
    setState(() {
      _diagStatuses = Map<String, DiagnosticStatus>.from(statuses);
      _diagQuickDone = true;
      _hasCachedDiag = true;
    });
  }

  Future<void> _runStartupDiagnostics() async {
    // 先加载缓存
    final cached = ScanCache.loadDiagnosticsStatus();
    if (cached != null && cached.isNotEmpty) {
      setState(() {
        _diagStatuses = cached;
        _hasCachedDiag = true;
      });
    }

    // 后台执行快速检查
    try {
      final orchestrator = DiagnosticOrchestrator(
        checks: [
          JdkCheck(),
          SdkCheck(),
          GradleCheck(),
          AdbPathCheck(),
          RuntimeCheck(),
          NetworkCheck(),
          CrossValidationCheck(),
        ],
      );
      final results = await orchestrator.runQuickCheck();
      final map = <String, DiagnosticStatus>{};
      for (final r in results) {
        map[r.checkId] = r.status;
      }
      ScanCache.saveDiagnosticsStatus(map);
      if (!mounted) return;
      setState(() {
        _diagStatuses = map;
        _diagQuickDone = true;
        _hasCachedDiag = true;
      });
    } catch (_) {
      // 快速诊断失败不阻塞主流程，但结束“检查中”状态
      if (!mounted) return;
      setState(() => _diagQuickDone = true);
    }
  }

  void _selectTab(_PageTab tab) {
    setState(() {
      _activeTab = tab;
      _visited.add(tab);
    });
  }

  /// 从 tabId 字符串映射到 _PageTab 枚举
  void _navigateToTab(String tabId) {
    final tab = _tabIdToIndex(tabId);
    if (tab != null) _selectTab(tab);
  }

  static _PageTab? _tabIdToIndex(String tabId) {
    switch (tabId) {
      case 'install':
        return _PageTab.install;
      case 'storage':
        return _PageTab.storage;
      case 'download':
        return _PageTab.download;
      case 'env_config':
        return _PageTab.envConfig;
      case 'hyper_v':
        return _PageTab.hyperV;
      case 'sdk_setup':
        return _PageTab.sdkSetup;
      case 'diagnostics':
        return _PageTab.diagnostics;
      default:
        return null;
    }
  }

  int get _diagErrorCount =>
      _diagStatuses.values.where((s) => s == DiagnosticStatus.error).length;
  int get _diagWarningCount =>
      _diagStatuses.values.where((s) => s == DiagnosticStatus.warning).length;
  bool get _hasDiagIssues => _diagErrorCount > 0 || _diagWarningCount > 0;

  MimoTone get _diagTone {
    if (!_diagQuickDone && !_hasCachedDiag) return MimoTone.muted;
    if (_diagErrorCount > 0) return MimoTone.danger;
    if (_diagWarningCount > 0) return MimoTone.warn;
    return _diagStatuses.isEmpty ? MimoTone.muted : MimoTone.ok;
  }

  String get _diagLabel {
    if (!_diagQuickDone && !_hasCachedDiag) return '检查中';
    if (_hasDiagIssues) return '${_diagErrorCount + _diagWarningCount} 个问题';
    if (_diagStatuses.isEmpty) return '未检测';
    return '全部正常';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;

    return Scaffold(
      backgroundColor: c.bg,
      body: Column(
        children: [
          _MimoNavBar(
            active: _activeTab,
            diagTone: _diagTone,
            diagLabel: _diagLabel,
            onSelect: _selectTab,
            onDiagTap: () => _selectTab(_PageTab.diagnostics),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: MimoMetrics.maxContentWidth,
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _keptPage(
                      _PageTab.install,
                      InstallTab(onNavigateTab: _navigateToTab),
                    ),
                    _keptPage(
                      _PageTab.storage,
                      StorageTab(onNavigateTab: _navigateToTab),
                    ),
                    _keptPage(_PageTab.download, const DownloadTab()),
                    _keptPage(_PageTab.envConfig, const EnvConfigTab()),
                    _keptPage(_PageTab.hyperV, const HyperVTab()),
                    _keptPage(_PageTab.sdkSetup, const SdkSetupTab()),
                    _keptPage(
                      _PageTab.diagnostics,
                      DiagnosticsTab(
                        onNavigateTab: _navigateToTab,
                        onStatusesUpdated: _onDiagStatusesUpdated,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _keptPage(_PageTab tab, Widget child) {
    if (!_visited.contains(tab)) return const SizedBox.shrink();
    return Offstage(
      offstage: _activeTab != tab,
      child: TickerMode(enabled: _activeTab == tab, child: child),
    );
  }
}

/// 48px 吸顶导航：品牌点 + 平铺 tab（选中项 2px ink 下划线）+ 右侧遥测格 + ◐
class _MimoNavBar extends StatelessWidget {
  const _MimoNavBar({
    required this.active,
    required this.diagTone,
    required this.diagLabel,
    required this.onSelect,
    required this.onDiagTap,
  });

  final _PageTab active;
  final MimoTone diagTone;
  final String diagLabel;
  final ValueChanged<_PageTab> onSelect;
  final VoidCallback onDiagTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;

    return Container(
      height: MimoMetrics.navHeight,
      decoration: BoxDecoration(
        color: c.bg,
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 1020;
          return Row(
            children: [
              const SizedBox(width: MimoMetrics.gutter - 4),
              const MimoDot(tone: MimoTone.blue, size: 8),
              const SizedBox(width: 8),
              Text(
                'AndroidStudioWinHelper',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(width: 14),
              VerticalDivider(width: 1, thickness: 1, color: c.border),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (tab, label) in _navTabs)
                        _NavTab(
                          label: label,
                          selected: tab == active,
                          tone: tab == _PageTab.diagnostics ? diagTone : null,
                          onTap: () => onSelect(tab),
                        ),
                    ],
                  ),
                ),
              ),
              if (wide) ...[
                VerticalDivider(width: 1, thickness: 1, color: c.border),
                _TelemetryCell(
                  label: '环境诊断',
                  value: diagLabel,
                  tone: diagTone,
                  onTap: onDiagTap,
                ),
                VerticalDivider(width: 1, thickness: 1, color: c.border),
                const SizedBox(width: 8),
                const _ThemeToggle(),
              ] else ...[
                const SizedBox(width: 8),
                const _ThemeToggle(),
              ],
              const SizedBox(width: MimoMetrics.gutter - 8),
            ],
          );
        },
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
    required this.label,
    required this.selected,
    required this.onTap,
    this.tone,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final MimoTone? tone;

  @override
  Widget build(BuildContext context) {
    final c = context.c;

    return InkWell(
      onTap: onTap,
      child: Container(
        height: MimoMetrics.navHeight - 1,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? c.ink : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (tone != null) ...[
              MimoDot(tone: tone!, size: 6),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontFamily: MimoFont.latin,
                fontFamilyFallback: MimoFont.fallback,
                fontSize: 12.5,
                color: selected ? c.ink : c.ink2,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 遥测格：9.5px 灰标签 + 12px 粗值
class _TelemetryCell extends StatelessWidget {
  const _TelemetryCell({
    required this.label,
    required this.value,
    required this.tone,
    this.onTap,
  });

  final String label;
  final String value;
  final MimoTone tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cell = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MimoMicroLabel(label),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontFamily: MimoFont.latin,
              fontFamilyFallback: MimoFont.fallback,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: context.mimo.tone(tone),
            ),
          ),
        ],
      ),
    );

    return onTap == null ? cell : InkWell(onTap: onTap, child: cell);
  }
}

class _ThemeToggle extends StatelessWidget {
  const _ThemeToggle();

  @override
  Widget build(BuildContext context) {
    final c = context.c;

    return Tooltip(
      message: ThemeController.instance.isDark ? '切换到浅色' : '切换到深色',
      child: InkWell(
        onTap: ThemeController.instance.toggle,
        borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
        child: SizedBox(
          width: 28,
          height: 28,
          child: Center(
            child: Text(
              '◐',
              style: TextStyle(
                fontSize: 15,
                height: 1,
                color: c.ink2,
                fontFamilyFallback: const ['Segoe UI Symbol', 'Segoe UI'],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
