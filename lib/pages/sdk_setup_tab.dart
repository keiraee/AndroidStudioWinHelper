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
      setState(() {
        _packageInfo = info;
        _sdkStatus = SdkSetupManager.quickStatus();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _message = '查询失败: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _runAction(String action, List<String> pkgs) async {
    if (pkgs.isEmpty) return;
    setState(() {
      _loading = true;
      _percent = 0;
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
      });
      await _loadPackages();
    } catch (e) {
      if (!mounted) return;
      setState(() => _message = '操作失败: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _sdkStatus;
    final info = _packageInfo;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            icon: Icons.build_outlined,
            title: 'SDK 管理',
            trailing: status != null ? status.sdkDir : null,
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
                  '$_percent%',
                  style: TextStyle(
                    fontFamily: MimoFont.latin,
                    fontFamilyFallback: MimoFont.fallback,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: context.c.ink,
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
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.c.ink2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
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
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          if (info != null) _buildPackageManager(info, status),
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
    final installedPaths = info.installed.map((p) => p.path).toList();

    return Expanded(
      child: ListView(
        children: [
          _buildSdkInfoCard(status),
          const SizedBox(height: 10),
          if (info.installed.isNotEmpty) ...[
            _sectionTitle('已安装 (${info.installed.length})'),
            for (final pkg in info.installed)
              _InstalledPackageTile(
                package: pkg,
                onUninstall: () => _runAction('uninstall', [pkg.path]),
              ),
            const SizedBox(height: 16),
          ],
          _sectionTitle('可用包（勾选后安装）'),
          const SizedBox(height: 8),
          _buildNetworkConfigCard(),
          const SizedBox(height: 10),
          _buildQuickInstallCard(info),
          const SizedBox(height: 10),
          for (final entry in categories.entries)
            _PackageCategoryCard(
              category: entry.key,
              packages: entry.value,
              installed: installedPaths,
              selected: _selectedPackages,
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
          if (_selectedPackages.isNotEmpty && !_loading)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: ElevatedButton.icon(
                onPressed: () =>
                    _runAction('install', _selectedPackages.toList()),
                icon: const Icon(Icons.download),
                label: Text('安装选中 (${_selectedPackages.length})'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 14,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSdkInfoCard(SdkStatus? status) {
    if (status == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: MimoStatusCard(
        title: 'SDK 路径',
        dot: status.hasJava ? MimoTone.ok : MimoTone.danger,
        strip: MimoKvStrip(
          items: [
            MimoKv(label: '已安装', value: status.hasJava ? '是' : '否'),
          ],
        ),
        footer: SelectableText(
          status.sdkDir,
          style: TextStyle(
            fontFamily: MimoFont.latin,
            fontFamilyFallback: MimoFont.fallback,
            fontSize: 11.5,
            color: context.c.ink2,
          ),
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
              value: _mirror,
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
              onChanged: (v) => setState(() => _mirror = v ?? 'flutter'),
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

  Widget _buildQuickInstallCard(SdkPackageInfo info) {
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
              MimoChip(
                label: label,
                selected: _selectedPackages.contains(key),
                onTap: () {
                  setState(() {
                    if (_selectedPackages.contains(key)) {
                      _selectedPackages.remove(key);
                    } else {
                      _selectedPackages.add(key);
                    }
                  });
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
  final VoidCallback onUninstall;

  const _InstalledPackageTile({
    required this.package,
    required this.onUninstall,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: MimoPanel(
        title: package.displayTitle,
        dot: MimoTone.ok,
        action: Tooltip(
          message: '卸载',
          child: InkWell(
            onTap: onUninstall,
            borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.delete_outline, size: 16, color: c.live),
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
  final List<String> installed;
  final Set<String> selected;
  final void Function(String pkg, bool selected) onToggle;

  const _PackageCategoryCard({
    required this.category,
    required this.packages,
    required this.installed,
    required this.selected,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MimoPanel(
        title: category,
        meta: MimoMicroLabel('${packages.length} 项'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: packages.map((pkg) {
            final isInstalled = installed.contains(pkg);
            final isSelected = selected.contains(pkg);
            return InkWell(
              onTap: isInstalled ? null : () => onToggle(pkg, !isSelected),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: isInstalled
                          ? MimoDot(tone: MimoTone.ok, size: 8)
                          : Checkbox(
                              value: isSelected,
                              onChanged: (v) => onToggle(pkg, v ?? false),
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                            ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SelectableText(
                        pkg,
                        style: TextStyle(
                          fontFamily: MimoFont.latin,
                          fontFamilyFallback: MimoFont.fallback,
                          fontSize: 12,
                          color: isInstalled ? c.green : c.ink,
                        ),
                        softWrap: true,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}
