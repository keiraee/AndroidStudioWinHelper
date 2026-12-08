import 'package:flutter/material.dart';

import 'package:androidstudiowinhelper/core/sdk_setup_manager.dart';
import 'package:androidstudiowinhelper/pages/shared_widgets.dart';
import 'package:androidstudiowinhelper/ui/mimo_tokens.dart';
import 'package:androidstudiowinhelper/ui/mimo_widgets.dart';

class SdkSetupTab extends StatefulWidget {
  const SdkSetupTab({super.key});

  @override
  State<SdkSetupTab> createState() => _SdkSetupTabState();
}

class _SdkSetupTabState extends State<SdkSetupTab> {
  final _sdkSetupManager = SdkSetupManager();
  final _sdkProxyController = TextEditingController();

  bool _loading = false;
  int _percent = 0;
  String _message = '';
  String? _error;
  String _mirror = 'flutter';
  SdkPackageInfo? _packageInfo;
  SdkActionResult? _actionResult;
  SdkStatus? _sdkStatus;
  final Set<String> _selectedPackages = {};

  @override
  void initState() {
    super.initState();
    _detectSdkStatus();
  }

  @override
  void dispose() {
    _sdkProxyController.dispose();
    super.dispose();
  }

  void _detectSdkStatus() {
    final status = SdkSetupManager.quickStatus();
    setState(() => _sdkStatus = status);
    _loadPackages();
  }

  Future<void> _loadPackages() async {
    setState(() {
      _loading = true;
      _percent = 0;
      _error = null;
      _message = '正在查询包列表...';
    });
    try {
      final info = await _sdkSetupManager.listPackages(
        sdkDir: _sdkStatus?.sdkDir,
        mirror: _mirror,
        proxy: _sdkProxyController.text.trim().isEmpty
            ? null
            : _sdkProxyController.text.trim(),
      );
      if (!mounted) return;
      final installedPaths = info.installed.map((p) => p.path).toSet();
      setState(() {
        _packageInfo = info;
        _sdkStatus = SdkSetupManager.quickStatus();
        _selectedPackages.removeAll(installedPaths);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '查询失败: $e';
        _message = '查询失败';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirmUninstall(InstalledPackage pkg) async {
    if (_loading) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认卸载 SDK 组件'),
        content: Text('确定要卸载 ${pkg.displayTitle}（${pkg.path}）吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认卸载'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runAction('uninstall', [pkg.path]);
  }

  Future<void> _runAction(String action, List<String> pkgs) async {
    if (_loading || pkgs.isEmpty) return;
    setState(() {
      _loading = true;
      _percent = 0;
      _error = null;
      _message = action == 'install' ? '正在安装...' : '正在卸载...';
      _actionResult = null;
    });
    try {
      final result = action == 'install'
          ? await _sdkSetupManager.install(
              packages: pkgs,
              sdkDir: _sdkStatus?.sdkDir,
              mirror: _mirror,
              proxy: _sdkProxyController.text.trim().isEmpty
                  ? null
                  : _sdkProxyController.text.trim(),
              onProgress: (pct, msg) {
                if (!mounted) return;
                setState(() {
                  _percent = pct;
                  _message = msg;
                });
              },
            )
          : await _sdkSetupManager.uninstall(
              packages: pkgs,
              sdkDir: _sdkStatus?.sdkDir,
              onProgress: (pct, msg) {
                if (!mounted) return;
                setState(() {
                  _percent = pct;
                  _message = msg;
                });
              },
            );
      if (!mounted) return;
      setState(() {
        _actionResult = result;
        _message = result.message;
        if (action == 'install' && result.success) {
          _selectedPackages.removeAll(pkgs);
        }
      });
      await _loadPackages();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '操作失败: $e';
        _message = '操作失败';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _sdkStatus;
    final info = _packageInfo;

    return Padding(
      padding: const EdgeInsets.all(MimoMetrics.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            icon: Icons.build_outlined,
            title: 'SDK 管理',
            trailing: status?.sdkDir,
            action: ActionButton(
              label: '刷新',
              icon: Icons.refresh,
              loading: _loading,
              onPressed: _loading ? null : _detectSdkStatus,
            ),
          ),
          const SizedBox(height: 16),
          if (_loading)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: MimoStatusCard(
                title: 'SDK 管理',
                dot: MimoTone.blue,
                status: Text(
                  _percent > 0 ? '$_percent%' : '进行中',
                  style: TextStyle(
                    fontFamily: MimoFont.latin,
                    fontFamilyFallback: MimoFont.fallback,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: context.c.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: _percent > 0 ? _percent / 100 : null,
                        minHeight: 4,
                        backgroundColor: context.c.surface3,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SelectableText(
                      _message,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: context.c.ink2),
                    ),
                  ],
                ),
              ),
            ),
          if (_error != null) ErrorPanel(message: _error!),
          if (_actionResult != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: MimoPanel(
                title: _actionResult!.success ? '操作成功' : '操作失败',
                dot: _actionResult!.success ? MimoTone.ok : MimoTone.danger,
                tint: _actionResult!.success
                    ? mimoTint(context, MimoTone.ok)
                    : mimoTint(context, MimoTone.danger),
                child: SelectableText(
                  _actionResult!.message,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: context.c.ink),
                ),
              ),
            ),
          if (info != null)
            _buildPackageManager(info, status)
          else if (!_loading)
            Expanded(
              child: EmptyPanel(
                title: '未获取到 SDK 包列表',
                hint: '请检查 SDK 路径与网络配置后点击「刷新」重试',
                actionLabel: '重新查询',
                actionIcon: Icons.refresh,
                onAction: _detectSdkStatus,
              ),
            ),
          if (_selectedPackages.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: context.c.surface2,
                borderRadius: BorderRadius.circular(MimoMetrics.radius),
                border: Border.all(color: context.c.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '已选择 ${_selectedPackages.length} 个 SDK 组件',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.c.ink,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _loading
                        ? null
                        : () => setState(() => _selectedPackages.clear()),
                    child: const Text('清空'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _loading
                        ? null
                        : () =>
                              _runAction('install', _selectedPackages.toList()),
                    icon: const Icon(Icons.download, size: 16),
                    label: Text('安装选中 (${_selectedPackages.length})'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPackageManager(SdkPackageInfo info, SdkStatus? status) {
    final categories = <String, List<String>>{};
    for (final pkg in info.available) {
      final cat = pkg.split(';').first;
      categories.putIfAbsent(cat, () => []);
      categories[cat]!.add(pkg);
    }
    final installedPaths = info.installed.map((p) => p.path).toSet();

    return Expanded(
      child: ListView(
        children: [
          _buildSdkInfoCard(status, info),
          const SizedBox(height: 10),
          if (info.installed.isNotEmpty) ...[
            _sectionTitle('已安装 (${info.installed.length})'),
            for (final pkg in info.installed)
              _InstalledPackageTile(
                package: pkg,
                disabled: _loading,
                onUninstall: () => _confirmUninstall(pkg),
              ),
            const SizedBox(height: 16),
          ],
          _sectionTitle('可用包（勾选后安装）'),
          const SizedBox(height: 8),
          _buildNetworkConfigCard(),
          const SizedBox(height: 10),
          _buildQuickInstallCard(installedPaths),
          const SizedBox(height: 10),
          for (final entry in categories.entries)
            _PackageCategoryCard(
              category: entry.key,
              packages: entry.value,
              installed: installedPaths,
              selected: _selectedPackages,
              disabled: _loading,
              onToggle: (pkg, sel) {
                setState(() {
                  if (sel) {
                    _selectedPackages.add(pkg);
                  } else {
                    _selectedPackages.remove(pkg);
                  }
                });
              },
            ),
        ],
      ),
    );
  }

  Widget _buildSdkInfoCard(SdkStatus? status, SdkPackageInfo info) {
    if (status == null) return const SizedBox.shrink();
    final readyCount = status.components.values.where((v) => v).length;
    final totalCount = status.components.length;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: MimoStatusCard(
        title: 'SDK 环境概览',
        dot: status.hasJava && readyCount > 0
            ? MimoTone.ok
            : status.hasJava
            ? MimoTone.warn
            : MimoTone.danger,
        strip: MimoKvStrip(
          items: [
            MimoKv(
              label: 'JAVA 运行时',
              value: status.hasJava ? '已就绪' : '未检测到',
              tone: status.hasJava ? MimoTone.ok : MimoTone.danger,
            ),
            MimoKv(
              label: '核心组件',
              value: '$readyCount / $totalCount',
              tone: readyCount == totalCount ? MimoTone.ok : MimoTone.warn,
            ),
            MimoKv(
              label: '已安装包',
              value: '${info.installed.length}',
              suffix: '项',
            ),
          ],
        ),
        footer: Row(
          children: [
            Expanded(
              child: SelectableText(
                status.sdkDir,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: MimoFont.latin,
                  fontFamilyFallback: MimoFont.fallback,
                  fontSize: 11.5,
                  color: context.c.ink2,
                ),
              ),
            ),
            const SizedBox(width: 6),
            CopyButton(value: status.sdkDir),
            const SizedBox(width: 4),
            FolderButton(onTap: () => openInExplorer(status.sdkDir)),
          ],
        ),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final entry in status.components.entries)
              MimoChip(
                label: entry.key,
                tone: entry.value ? MimoTone.ok : MimoTone.muted,
              ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MimoMicroLabel(title),
    );
  }

  Widget _buildNetworkConfigCard() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: MimoPanel(
        title: '下载源',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _mirror,
              isDense: true,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'flutter',
                  child: Text('Flutter CDN (推荐)'),
                ),
                DropdownMenuItem(value: 'tencent', child: Text('腾讯云')),
                DropdownMenuItem(value: 'bfsu', child: Text('北外镜像')),
                DropdownMenuItem(value: 'official', child: Text('Google 官方')),
              ],
              onChanged: _loading
                  ? null
                  : (v) => setState(() => _mirror = v ?? 'flutter'),
            ),
            const SizedBox(height: 12),
            MimoMicroLabel('代理地址（可选）'),
            const SizedBox(height: 4),
            TextField(
              controller: _sdkProxyController,
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                border: OutlineInputBorder(),
                hintText: '留空不使用代理',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickInstallCard(Set<String> installedPaths) {
    final quickPkgs = [
      ('platform-tools', 'ADB'),
      ('emulator', '模拟器'),
      ('build-tools;36.0.0', 'Build Tools'),
      ('platforms;android-36', 'Platform 36'),
      ('sources;android-36', 'Sources'),
      ('extras;google;Android_Emulator_Hypervisor_Driver', 'AEHD'),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: MimoPanel(
        title: '快速安装核心包',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (key, label) in quickPkgs)
              Builder(
                builder: (context) {
                  final installed = installedPaths.contains(key);
                  return MimoChip(
                    label: installed ? '$label (已装)' : label,
                    tone: installed ? MimoTone.ok : null,
                    selected: !installed && _selectedPackages.contains(key),
                    onTap: (_loading || installed)
                        ? null
                        : () {
                            setState(() {
                              if (_selectedPackages.contains(key)) {
                                _selectedPackages.remove(key);
                              } else {
                                _selectedPackages.add(key);
                              }
                            });
                          },
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _InstalledPackageTile extends StatelessWidget {
  final InstalledPackage package;
  final bool disabled;
  final VoidCallback onUninstall;

  const _InstalledPackageTile({
    required this.package,
    required this.disabled,
    required this.onUninstall,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: MimoPanel(
        title: package.displayTitle,
        dot: MimoTone.ok,
        action: Tooltip(
          message: '卸载',
          child: InkWell(
            onTap: disabled ? null : onUninstall,
            borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.delete_outline,
                size: 16,
                color: disabled ? c.ink3 : c.live,
              ),
            ),
          ),
        ),
        child: package.path.isNotEmpty
            ? SelectableText(
                '${package.path}  ${package.version}',
                maxLines: 1,
                style: TextStyle(
                  fontFamily: MimoFont.latin,
                  fontFamilyFallback: MimoFont.fallback,
                  fontSize: 11.5,
                  color: c.ink2,
                ),
              )
            : null,
      ),
    );
  }
}

class _PackageCategoryCard extends StatelessWidget {
  final String category;
  final List<String> packages;
  final Set<String> installed;
  final Set<String> selected;
  final bool disabled;
  final void Function(String pkg, bool selected) onToggle;

  const _PackageCategoryCard({
    required this.category,
    required this.packages,
    required this.installed,
    required this.selected,
    required this.disabled,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final selectedCount = packages.where(selected.contains).length;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(MimoMetrics.radius),
        border: Border.all(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        title: Row(
          children: [
            Expanded(
              child: Text(
                category,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (selectedCount > 0) ...[
              MimoChip(label: '已选 $selectedCount', tone: MimoTone.blue),
              const SizedBox(width: 8),
            ],
            MimoMicroLabel('${packages.length} 项'),
          ],
        ),
        children: [
          Divider(height: 1, color: c.border),
          const SizedBox(height: 4),
          for (final pkg in packages)
            Builder(
              builder: (context) {
                final isInstalled = installed.contains(pkg);
                final isSelected = selected.contains(pkg);
                return InkWell(
                  onTap: (disabled || isInstalled)
                      ? null
                      : () => onToggle(pkg, !isSelected),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: isInstalled
                              ? const Center(
                                  child: MimoDot(tone: MimoTone.ok, size: 8),
                                )
                              : Checkbox(
                                  value: isSelected,
                                  onChanged: disabled
                                      ? null
                                      : (v) => onToggle(pkg, v ?? false),
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            pkg,
                            style: TextStyle(
                              fontFamily: MimoFont.latin,
                              fontFamilyFallback: MimoFont.fallback,
                              fontSize: 12,
                              color: isInstalled ? c.green : c.ink,
                            ),
                          ),
                        ),
                      ],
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
