import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:androidstudiowinhelper/core/android_studio_detector.dart';
import 'package:androidstudiowinhelper/core/app_settings.dart';
import 'package:androidstudiowinhelper/core/download/reachability.dart';
import 'package:androidstudiowinhelper/core/download_license_consent.dart';
import 'package:androidstudiowinhelper/core/download_manager.dart';
import 'package:androidstudiowinhelper/core/format_utils.dart';
import 'package:androidstudiowinhelper/core/models/android_studio_install.dart';
import 'package:androidstudiowinhelper/core/models/download_task.dart';
import 'package:androidstudiowinhelper/core/models/scan_progress.dart';
import 'package:androidstudiowinhelper/core/models/studio_version.dart';
import 'package:androidstudiowinhelper/core/platform_utils.dart';
import 'package:androidstudiowinhelper/core/scan_cache.dart';
import 'package:androidstudiowinhelper/core/studio_version_service.dart';
import 'package:androidstudiowinhelper/core/version/install_upgrade.dart';
import 'package:androidstudiowinhelper/core/version/version_catalog.dart';
import 'package:androidstudiowinhelper/pages/download_progress_card.dart';
import 'package:androidstudiowinhelper/core/as_first_run_sdk_config.dart';
import 'package:androidstudiowinhelper/core/install_session.dart';
import 'package:androidstudiowinhelper/core/installer_path_interceptor.dart';
import 'package:androidstudiowinhelper/core/log_manager.dart';
import 'package:androidstudiowinhelper/core/powershell_runner.dart';
import 'package:androidstudiowinhelper/core/script_locator.dart';
import 'package:androidstudiowinhelper/core/seven_zip_locator.dart';
import 'package:androidstudiowinhelper/pages/install_env_wizard.dart';
import 'package:androidstudiowinhelper/pages/installer_intercept_panel.dart';
import 'package:androidstudiowinhelper/pages/shared_widgets.dart';
import 'package:androidstudiowinhelper/ui/mimo_tokens.dart';
import 'package:androidstudiowinhelper/ui/mimo_widgets.dart';

class DownloadTab extends StatefulWidget {
  const DownloadTab({super.key});

  @override
  State<DownloadTab> createState() => _DownloadTabState();
}

enum _DownloadPane { catalog, downloading, completed }

class _DownloadTabState extends State<DownloadTab> {
  final _versionService = StudioVersionService();
  final _downloadManager = DownloadManager();
  final _reachability = Reachability();
  late final AppSettings _settings;

  bool _loading = false;
  bool _probingArchive = false;
  bool _probingDownload = false;
  bool _archiveFailed = false;
  List<StudioVersion>? _versions;
  ScanProgress? _progress;
  String? _error;
  List<String>? _warnings;
  String? _selectedChannel = VersionCatalog.defaultChannel;
  int? _selectedYear;
  bool _showHistory = false;
  _DownloadPane _pane = _DownloadPane.catalog;
  ProbeResult? _archiveProbe;
  ProbeResult? _downloadProbe;
  final Set<String> _copyLinkKeys = {};
  String? _checkingKey;
  AndroidStudioDetectionResult? _detection;

  @override
  void initState() {
    super.initState();
    _settings = AppSettings.load();
    _detection = ScanCache.loadInstall();
    if (_settings.hasDownloadDirectory) {
      _downloadManager.useDownloadsDir(_settings.downloadDirectory!);
      _downloadManager.recoverFromDisk();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadPage();
      _refreshInstalled();
      InstallSession.clear();
    });
  }

  @override
  void dispose() {
    _versionService.dispose();
    _downloadManager.dispose();
    super.dispose();
  }

  void _syncInstalledCache() {
    final cached = ScanCache.loadInstall();
    if (cached == null || !mounted) return;
    setState(() => _detection = cached);
  }

  Future<void> _refreshInstalled() async {
    _syncInstalledCache();
    if (_detection != null) return;
    try {
      final result = await AndroidStudioDetector().detectAll();
      ScanCache.saveInstall(result);
      if (!mounted) return;
      setState(() => _detection = result);
    } catch (_) {
      // 本机检测失败不影响下载列表
    }
  }

  void _showUpgradeTarget(InstallUpgradeReport report) {
    final latest = report.latest;
    if (latest == null) return;
    setState(() {
      _pane = _DownloadPane.catalog;
      _selectedChannel = latest.channel;
      _selectedYear = null;
      _showHistory = false;
    });
  }

  Future<void> _loadPage() async {
    setState(() {
      _loading = true;
      _probingArchive = true;
      _archiveFailed = false;
      _error = null;
      _warnings = null;
      _progress = const ScanProgress(percent: 10, message: '正在检测归档页…');
    });
    await Future<void>.delayed(Duration.zero);

    final archive = await _reachability.probeArchive();
    if (!mounted) return;
    setState(() {
      _archiveProbe = archive;
      _probingArchive = false;
    });

    if (!archive.ok) {
      setState(() {
        _archiveFailed = true;
        _versions = null;
        _loading = false;
        _progress = null;
      });
      return;
    }

    setState(() {
      _versions ??= ScanCache.loadVersions();
      _progress = const ScanProgress(percent: 40, message: '正在获取版本列表…');
    });
    if (_versions != null) {
      await _downloadManager.recoverFromDisk(_versions!);
    }

    try {
      final result = await _versionService.fetchVersions();
      if (!mounted) return;
      setState(() {
        _versions = result.versions;
        _warnings = result.warnings.isEmpty ? null : result.warnings;
        _progress = const ScanProgress(percent: 80, message: '正在检测下载直链…');
      });
      ScanCache.saveVersions(result.versions);
      await _downloadManager.recoverFromDisk(result.versions);
      _syncInstalledCache();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }

    await _probeDownloadSource();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _progress = const ScanProgress(percent: 100, message: '获取完成');
    });
  }

  Future<void> _probeDownloadSource() async {
    final versions = _versions;
    if (versions == null || versions.isEmpty) return;
    final featured = VersionCatalog.featured(versions);
    final url =
        featured?.downloadUrl ??
        versions
            .where((v) => v.downloadUrl.isNotEmpty)
            .map((v) => v.downloadUrl)
            .firstOrNull;
    if (url == null || url.isEmpty) return;

    setState(() => _probingDownload = true);
    final result = await _reachability.probeDownload(url);
    if (!mounted) return;
    setState(() {
      _downloadProbe = result;
      _probingDownload = false;
    });
  }

  void _handleDownloadAction(StudioVersion v, DownloadAction action) {
    switch (action) {
      case DownloadAction.start:
        _startDownload(v);
      case DownloadAction.pause:
        _downloadManager.pause(v.version);
      case DownloadAction.resume:
        _startDownload(v);
      case DownloadAction.cancel:
        _downloadManager.cancel(v.version);
      case DownloadAction.open:
        _downloadManager.openFile(v.version);
      case DownloadAction.install:
        _runInstallerKey(v.version);
      case DownloadAction.copy:
        _copyUrl(v.downloadUrl);
    }
  }

  Future<void> _runInstallerKey(String versionKey) async {
    final paths = await showInstallEnvWizard(context);
    if (!mounted || paths == null) {
      LogManager.instance.write('Install', '用户取消安装向导 version=$versionKey');
      return;
    }

    LogManager.instance.write(
      'Install',
      '安装向导确认 version=$versionKey paths=$paths',
    );

    final task = _downloadManager.taskFor(versionKey);
    if (task == null || task.state != DownloadState.completed) return;

    if (InstallerPathInterceptor.hasActive) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已有安装路径对齐任务在运行')));
      return;
    }

    try {
      await resolveSevenZip();
      await resolveExtractAndroidStudioScript();

      final resolved = await AsFirstRunSdkConfig.resolvePaths(preferred: paths);
      final installerPath = File(task.filePath).absolute.path;
      if (!File(installerPath).existsSync()) {
        throw StateError('安装包不存在: $installerPath');
      }

      final interceptor = await InstallerPathInterceptor.start(
        versionKey: versionKey,
        workingDirectory: File(task.filePath).parent.path,
        paths: resolved,
        installerExePath: installerPath,
      );

      if (!mounted) return;
      await showInstallerInterceptPanel(
        context: context,
        interceptor: interceptor,
      );
    } catch (e) {
      LogManager.instance.write('Install', '无法开始解包安装: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('无法开始解包安装: ${PowerShellRunner.describeFailure(e)}'),
        ),
      );
    }
  }

  Future<void> _copyUrl(String url) async {
    if (url.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('下载链接已复制')));
  }

  Future<String?> _pickFolder() {
    return FilePicker.getDirectoryPath(dialogTitle: '选择下载文件夹');
  }

  Future<void> _applyDownloadDir(String path) async {
    _settings.setDownloadDirectory(path);
    _downloadManager.useDownloadsDir(path);
    await _downloadManager.recoverFromDisk(_versions ?? const []);
    if (!mounted) return;
    setState(() {});
  }

  Future<bool> _confirmDownloadFolder() async {
    var path = _settings.downloadDirectory;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return AlertDialog(
              title: const Text('选择下载文件夹'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('下载前需要指定安装包保存位置，选好之后才能继续。'),
                  const SizedBox(height: 12),
                  Text(
                    path ?? '尚未配置',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('取消'),
                ),
                OutlinedButton(
                  onPressed: () async {
                    final picked = await _pickFolder();
                    if (picked == null || picked.isEmpty) return;
                    setLocal(() => path = picked);
                  },
                  child: const Text('选择文件夹'),
                ),
                FilledButton(
                  onPressed: (path == null || path!.isEmpty)
                      ? null
                      : () => Navigator.pop(ctx, path),
                  child: const Text('开始下载'),
                ),
              ],
            );
          },
        );
      },
    );
    if (result == null || result.isEmpty) return false;
    await _applyDownloadDir(result);
    return true;
  }

  Future<void> _openDownloadFolder() async {
    if (!_settings.hasDownloadDirectory) {
      if (!mounted) return;
      final goPick = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('还没有配置下载文件夹'),
          content: const Text('需要先选择一个保存位置，才能打开下载文件夹。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('去选择'),
            ),
          ],
        ),
      );
      if (goPick != true) return;
      final picked = await _pickFolder();
      if (picked == null || picked.isEmpty) return;
      await _applyDownloadDir(picked);
    }
    final dir = _settings.downloadDirectory;
    if (dir == null || dir.isEmpty) return;
    await openInExplorer(dir);
  }

  Future<bool> _ensureDownloadFolder() async {
    if (_settings.hasDownloadDirectory) return true;
    return _confirmDownloadFolder();
  }

  Future<void> _changeDownloadFolder() async {
    final picked = await _pickFolder();
    if (picked == null || picked.isEmpty) return;
    await _applyDownloadDir(picked);
  }

  Future<void> _startDownload(StudioVersion v) async {
    if (v.downloadUrl.isEmpty) {
      if (!mounted) return;
      showMimoSnackBar(context, '该版本没有可用的 Windows 下载链接');
      return;
    }

    if (!await _ensureDownloadFolder()) return;
    if (!mounted) return;

    setState(() => _checkingKey = v.version);
    final reachable = await _reachability.verifyDownload(v.downloadUrl);
    if (!mounted) return;
    setState(() => _checkingKey = null);

    if (!reachable) {
      setState(() => _copyLinkKeys.add(v.version));
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('当前无法下载'),
          content: const Text('安装包直链连续 3 次无法访问。可复制链接后用浏览器自行下载。'),
          actions: [
            TextButton(
              onPressed: () {
                _copyUrl(v.downloadUrl);
                Navigator.pop(context);
              },
              child: const Text('复制下载链接'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('确定'),
            ),
          ],
        ),
      );
      return;
    }

    if (!DownloadLicenseConsent.hasAccepted()) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('下载前需同意许可'),
          content: const SingleChildScrollView(
            child: Text(
              'Android Studio 安装包受 Android Software Development Kit '
              'License Agreement 约束。\n\n'
              '继续下载即表示你同意该协议条款（与官网归档页点击 '
              '“I agree to the terms” 等效）。\n\n'
              '协议原文：https://developer.android.com/studio/terms',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('同意并下载'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      await DownloadLicenseConsent.accept();
    }

    _downloadManager.start(
      v.version,
      v.downloadUrl,
      expectedSha256: v.sha256.isEmpty ? null : v.sha256,
    );
  }

  Future<void> _resumeTask(DownloadTask task) async {
    final matched = _versionFor(task.versionKey);
    if (matched != null) {
      await _startDownload(matched);
      return;
    }
    if (!await _ensureDownloadFolder()) return;
    if (!mounted) return;
    if (task.url.isEmpty) {
      showMimoSnackBar(context, '找不到该任务的下载链接，无法续传');
      return;
    }
    _downloadManager.start(task.versionKey, task.url);
  }

  StudioVersion? _versionFor(String key) {
    final versions = _versions;
    if (versions == null) return null;
    for (final v in versions) {
      if (v.version == key) return v;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final channels = _versions == null
        ? const <String>[]
        : VersionCatalog.orderedChannels(_versions!.map((v) => v.channel));
    final years = _versions == null
        ? const <int>[]
        : VersionCatalog.years(_versions!);

    final featured = _versions == null
        ? null
        : VersionCatalog.featured(
            _versions!,
            channel: _selectedChannel,
            year: _selectedYear,
          );
    final listed = _versions == null
        ? const <StudioVersion>[]
        : VersionCatalog.listForDisplay(
            versions: _versions!,
            channel: _selectedChannel,
            year: _selectedYear,
            showHistory: _showHistory,
          );
    final hasMoreHistory =
        _versions != null &&
        VersionCatalog.hasMoreHistory(
          versions: _versions!,
          channel: _selectedChannel,
          year: _selectedYear,
        );
    final channelEmpty =
        _versions != null &&
        VersionCatalog.filtered(
          _versions!,
          channel: _selectedChannel,
          year: _selectedYear,
        ).isEmpty;

    return Padding(
      padding: const EdgeInsets.all(MimoMetrics.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            icon: Icons.download_outlined,
            title: '版本下载',
            trailing: _versions != null ? '${_versions!.length} 个版本' : null,
            action: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton.icon(
                  onPressed: _openDownloadFolder,
                  icon: const Icon(Icons.folder_open, size: 18),
                  label: const Text('打开下载文件夹'),
                ),
                const SizedBox(width: 8),
                ActionButton(
                  label: _versions != null || _archiveFailed ? '重新获取' : '获取版本',
                  icon: Icons.refresh,
                  loading: _loading,
                  onPressed: _loading ? null : _loadPage,
                ),
              ],
            ),
          ),
          if (_settings.hasDownloadDirectory)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      '保存到 ${_settings.downloadDirectory}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: context.c.ink3,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _changeDownloadFolder,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('更改'),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          _buildLatencyRow(),
          _buildInstallUpgradeBanner(),
          _buildFilterBar(channels, years),
          if (_pane == _DownloadPane.catalog && _loading && _progress != null)
            ProgressPanel(progress: _progress!),
          if (_pane == _DownloadPane.catalog && _error != null)
            ErrorPanel(message: _error!),
          if (_pane == _DownloadPane.catalog) _buildSystemVersionBanner(),
          if (_pane == _DownloadPane.catalog && _warnings != null)
            WarningPanel(messages: _warnings!),
          Expanded(
            child: _buildBody(
              featured: featured,
              listed: listed,
              hasMoreHistory: hasMoreHistory,
              channelEmpty: channelEmpty,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar(List<String> channels, List<int> years) {
    final channelItems = <String>['', ...channels];
    final channelValue = channelItems.contains(_selectedChannel ?? '')
        ? (_selectedChannel ?? '')
        : '';
    final yearItems = <int?>[null, ...years];
    final yearValue = yearItems.contains(_selectedYear) ? _selectedYear : null;

    return ListenableBuilder(
      listenable: _downloadManager,
      builder: (context, _) {
        final downloadingCount = _downloadManager.inProgressTasks.length;
        final completedCount = _downloadManager.completedTasks.length;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                MimoSeg<String>(
                  options: [
                    (value: '', label: '全部'),
                    for (final ch in channels)
                      (value: ch, label: channelDisplayName(ch)),
                  ],
                  value: channelValue,
                  onChanged: (value) => setState(() {
                    _pane = _DownloadPane.catalog;
                    _selectedChannel = (value.isEmpty) ? null : value;
                    _showHistory = false;
                  }),
                ),
                const SizedBox(width: 12),
                MimoSeg<int?>(
                  options: [
                    (value: null, label: '全部年份'),
                    for (final year in years) (value: year, label: '$year'),
                  ],
                  value: yearValue,
                  onChanged: (value) => setState(() {
                    _pane = _DownloadPane.catalog;
                    _selectedYear = value;
                    _showHistory = false;
                  }),
                ),
                const SizedBox(width: 12),
                MimoSeg<_DownloadPane>(
                  options: [
                    (value: _DownloadPane.catalog, label: '版本列表'),
                    (
                      value: _DownloadPane.downloading,
                      label: downloadingCount > 0
                          ? '下载中 ($downloadingCount)'
                          : '下载中',
                    ),
                    (
                      value: _DownloadPane.completed,
                      label: completedCount > 0
                          ? '已完成 ($completedCount)'
                          : '已完成',
                    ),
                  ],
                  value: _pane,
                  onChanged: (value) => setState(() => _pane = value),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _goToAllVersions() {
    setState(() {
      _pane = _DownloadPane.catalog;
      _selectedChannel = null;
      _showHistory = false;
    });
  }

  Widget _buildLatencyRow() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _LatencyBadge(
            label: '归档',
            probing: _probingArchive,
            result: _archiveProbe,
          ),
          _LatencyBadge(
            label: '下载',
            probing: _probingDownload,
            result: _downloadProbe,
          ),
        ],
      ),
    );
  }

  Widget _buildInstallUpgradeBanner() {
    final detection = _detection;
    final installs = detection?.installs ?? const <AndroidStudioInstall>[];
    final install =
        detection?.selected ?? (installs.isEmpty ? null : installs.first);
    final report = InstallUpgrade.evaluate(
      install: install,
      catalog: _versions ?? const [],
    );

    final c = context.c;
    final MimoTone dot;
    final String title;
    final String subtitle;
    final bool tappable;

    final installTag = install == null
        ? ''
        : '本机 · ${install.channel.isEmpty ? '安装' : install.channel} · ${report.installedLabel}';

    switch (report.verdict) {
      case UpgradeVerdict.notInstalled:
        dot = MimoTone.muted;
        title = '本机未安装 Android Studio';
        subtitle = '下面列表可直接下载安装包';
        tappable = false;
      case UpgradeVerdict.waitingCatalog:
        dot = MimoTone.muted;
        title = installTag;
        subtitle = '正在获取官方归档，稍后自动对比是否需要升级';
        tappable = false;
      case UpgradeVerdict.unknown:
        dot = MimoTone.muted;
        title = installTag;
        subtitle = '已检测到安装，但版本号无法和归档对比';
        tappable = false;
      case UpgradeVerdict.updateAvailable:
        dot = MimoTone.warn;
        title = installTag;
        subtitle = '可升级到 ${report.latest?.version ?? ''}';
        tappable = report.latest != null;
      case UpgradeVerdict.upToDate:
        dot = MimoTone.ok;
        title = installTag;
        subtitle = '已是当前渠道最新，无需升级';
        tappable = false;
      case UpgradeVerdict.newerThanCatalog:
        dot = MimoTone.blue;
        title = installTag;
        subtitle = '比归档当前最新包还新';
        tappable = false;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: MimoPanel(
        title: title,
        dot: dot,
        action: tappable
            ? MimoChip(
                label: '查看新版',
                icon: Icons.arrow_forward,
                tone: MimoTone.warn,
                onTap: () => _showUpgradeTarget(report),
              )
            : null,
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Text(
          subtitle,
          style: TextStyle(
            fontFamily: MimoFont.latin,
            fontFamilyFallback: MimoFont.fallback,
            fontSize: 12,
            height: 1.4,
            color: c.ink2,
          ),
        ),
      ),
    );
  }

  Widget _buildBody({
    required StudioVersion? featured,
    required List<StudioVersion> listed,
    required bool hasMoreHistory,
    required bool channelEmpty,
  }) {
    return ListenableBuilder(
      listenable: _downloadManager,
      builder: (context, _) {
        if (_pane == _DownloadPane.downloading ||
            _pane == _DownloadPane.completed) {
          return _buildLocalPane();
        }

        if (_archiveFailed) {
          return EmptyPanel(
            icon: Icons.wifi_off_outlined,
            title: '网络出现错误',
            hint: '无法访问 Android Studio 归档页。可打开浏览器前往官方归档。',
            actionLabel: '打开归档页',
            actionIcon: Icons.open_in_browser,
            onAction: () => openUrl(Reachability.archiveFallbackUrl),
          );
        }

        if (_loading && _versions == null) return const SizedBox.shrink();
        if (_versions == null) {
          return const EmptyPanel(hint: '正在获取官方版本列表。也可点击右上角「获取版本」手动重试。');
        }
        if (channelEmpty && featured == null) {
          return const EmptyPanel(hint: '当前渠道或年份下暂无版本。');
        }

        final featuredCount = featured == null ? 0 : 1;
        final extra = hasMoreHistory ? 1 : 0;
        return ListView.builder(
          itemCount: featuredCount + listed.length + extra,
          itemBuilder: (context, index) {
            if (featured != null && index == 0) {
              return _FeaturedVersionCard(
                version: featured,
                downloadTask: _downloadManager.taskFor(featured.version),
                checking: _checkingKey == featured.version,
                showCopyLink: _copyLinkKeys.contains(featured.version),
                onDownloadAction: (action) =>
                    _handleDownloadAction(featured, action),
              );
            }
            final listIndex = index - featuredCount;
            if (listIndex < listed.length) {
              final v = listed[listIndex];
              return _VersionCard(
                version: v,
                downloadTask: _downloadManager.taskFor(v.version),
                checking: _checkingKey == v.version,
                showCopyLink: _copyLinkKeys.contains(v.version),
                onDownloadAction: (action) => _handleDownloadAction(v, action),
              );
            }
            return Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              child: Center(
                child: TextButton(
                  onPressed: () => setState(() => _showHistory = !_showHistory),
                  child: Text(_showHistory ? '收起历史版本' : '显示更多历史版本'),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLocalPane() {
    final inProgress = _downloadManager.inProgressTasks.toList();
    final completed = _downloadManager.completedTasks.toList();
    final downloading = _pane == _DownloadPane.downloading;
    final items = downloading ? inProgress : completed;

    if (inProgress.isEmpty && completed.isEmpty) {
      return EmptyPanel(
        title: '还没有下载？',
        hint: '下载中和已完成的安装包会出现在这里',
        actionLabel: '去下载',
        actionIcon: Icons.download_outlined,
        onAction: _goToAllVersions,
      );
    }

    if (items.isEmpty) {
      return EmptyPanel(
        title: '还没有下载？',
        hint: downloading ? '当前没有进行中的下载' : '下载文件夹里还没有安装包',
        actionLabel: '去下载',
        actionIcon: Icons.download_outlined,
        onAction: _goToAllVersions,
      );
    }

    return ListView(
      children: [
        _ShelfHeader(
          title: downloading ? '下载中' : '已完成',
          subtitle: downloading ? '包含暂停或关闭软件后未完成的任务' : '来自本地下载文件夹中的安装包',
          count: items.length,
        ),
        for (final task in items)
          downloading
              ? _ShelfTaskCard(
                  task: task,
                  onResume: () => _resumeTask(task),
                  onPause: () => _downloadManager.pause(task.versionKey),
                  onCancel: () => _downloadManager.cancel(task.versionKey),
                )
              : _ShelfTaskCard(
                  task: task,
                  onInstall: () => _runInstallerKey(task.versionKey),
                  onOpen: () => _downloadManager.openFile(task.versionKey),
                ),
      ],
    );
  }

  Widget _buildSystemVersionBanner() {
    final info = PlatformUtils.getSystemVersion();
    final buildStr = info['build'] ?? '';
    final build = int.tryParse(buildStr) ?? 0;
    final isWin11 = PlatformUtils.isWindows11();
    final sysLabel = isWin11 ? 'Windows 11' : 'Windows 10';

    if (build == 0) return const SizedBox.shrink();

    final isOld = !PlatformUtils.isWindows10Plus();
    final c = context.c;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isOld ? mimoTint(context, MimoTone.danger) : c.surface2,
        borderRadius: BorderRadius.circular(MimoMetrics.radius),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Icon(
            isOld ? Icons.warning_amber_outlined : Icons.info_outline,
            size: 18,
            color: isOld ? c.live : c.ink,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isOld
                  ? '$sysLabel Build $buildStr — 版本过低，新版 Android Studio (2024.3+) 需要 Win10 2004 (Build 19041) 及以上'
                  : '$sysLabel Build $buildStr — 兼容所有版本',
              style: TextStyle(
                fontFamily: MimoFont.latin,
                fontFamilyFallback: MimoFont.fallback,
                fontSize: 12,
                height: 1.3,
                color: isOld ? c.live : c.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LatencyBadge extends StatelessWidget {
  const _LatencyBadge({
    required this.label,
    required this.probing,
    this.result,
  });

  final String label;
  final bool probing;
  final ProbeResult? result;

  @override
  Widget build(BuildContext context) {
    final bars = result?.signalBars ?? 0;
    final MimoTone? tone;
    final String text;

    if (probing) {
      tone = null;
      text = '检测中';
    } else if (result == null) {
      tone = null;
      text = '未检测';
    } else if (!result!.ok) {
      tone = MimoTone.danger;
      text = '不可用';
    } else {
      tone = bars >= 3
          ? MimoTone.ok
          : bars == 2
          ? MimoTone.warn
          : MimoTone.danger;
      text = '${result!.latencyMs} ms';
    }

    return MimoChip(
      label: '$label $text',
      tone: tone,
      icon: probing ? null : Icons.signal_cellular_4_bar,
    );
  }
}

class _ShelfHeader extends StatelessWidget {
  const _ShelfHeader({
    required this.title,
    required this.subtitle,
    required this.count,
  });

  final String title;
  final String subtitle;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Row(
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(width: 8),
          Text(
            '$count',
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: c.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              subtitle,
              style: TextStyle(fontSize: 12, height: 1.3, color: c.ink2),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShelfTaskCard extends StatelessWidget {
  const _ShelfTaskCard({
    required this.task,
    this.onResume,
    this.onPause,
    this.onCancel,
    this.onInstall,
    this.onOpen,
  });

  final DownloadTask task;
  final VoidCallback? onResume;
  final VoidCallback? onPause;
  final VoidCallback? onCancel;
  final VoidCallback? onInstall;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final title = task.fileName.isNotEmpty ? task.fileName : task.versionKey;
    final isDone = task.state == DownloadState.completed;
    final sizeText = isDone
        ? FormatUtils.bytes(task.totalBytes)
        : '${FormatUtils.bytes(task.downloadedBytes)} / ${FormatUtils.bytes(task.totalBytes)}';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(MimoMetrics.radius),
        border: Border.all(color: c.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              sizeText,
              style: TextStyle(
                fontFamily: MimoFont.latin,
                fontFamilyFallback: MimoFont.fallback,
                fontSize: 12,
                height: 1.3,
                color: c.ink2,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (task.state == DownloadState.error &&
                task.errorMessage.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                '下载失败: ${task.errorMessage}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: MimoFont.latin,
                  fontFamilyFallback: MimoFont.fallback,
                  fontSize: 12,
                  height: 1.3,
                  color: c.live,
                ),
              ),
            ],
            if (!isDone) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: task.totalBytes > 0 ? task.percent : null,
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (isDone) ...[
                  FilledButton.icon(
                    onPressed: onInstall,
                    icon: const Icon(Icons.play_arrow, size: 16),
                    label: const Text('运行安装程序'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: onOpen,
                    icon: const Icon(Icons.folder_open, size: 16),
                    label: const Text('打开文件'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ] else ...[
                  if (task.state == DownloadState.downloading ||
                      task.state == DownloadState.connecting)
                    OutlinedButton.icon(
                      onPressed: onPause,
                      icon: const Icon(Icons.pause, size: 16),
                      label: const Text('暂停'),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                  else
                    FilledButton.icon(
                      onPressed: onResume,
                      icon: const Icon(Icons.play_arrow, size: 16),
                      label: const Text('继续下载'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  TextButton(onPressed: onCancel, child: const Text('取消')),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FeaturedVersionCard extends StatelessWidget {
  const _FeaturedVersionCard({
    required this.version,
    this.downloadTask,
    required this.onDownloadAction,
    this.showCopyLink = false,
    this.checking = false,
  });

  final StudioVersion version;
  final DownloadTask? downloadTask;
  final void Function(DownloadAction action) onDownloadAction;
  final bool showCopyLink;
  final bool checking;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final title = version.codename.isEmpty ? version.version : version.codename;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: mimoTint(context, MimoTone.blue),
        borderRadius: BorderRadius.circular(MimoMetrics.radius),
        border: Border.all(color: c.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '推荐安装',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: c.accent,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Flexible(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: c.surface2,
                    borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
                    border: Border.all(color: c.border),
                  ),
                  child: Text(
                    version.channelLabel,
                    style: TextStyle(fontSize: 11, height: 1.3, color: c.ink2),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              version.version,
              style: TextStyle(fontSize: 12, height: 1.3, color: c.ink2),
            ),
            if (version.buildNumber.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                version.buildNumber,
                style: TextStyle(fontSize: 11, height: 1.3, color: c.ink3),
              ),
            ],
            if (checking) ...[
              const SizedBox(height: 8),
              Text(
                '正在验证下载链接…',
                style: TextStyle(fontSize: 11, height: 1.3, color: c.accent),
              ),
            ],
            const SizedBox(height: 12),
            if (version.downloadUrl.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: DownloadProgressCard(
                  task: downloadTask,
                  onAction: onDownloadAction,
                  hasUrl: version.downloadUrl.isNotEmpty,
                  showCopyLink: showCopyLink,
                  checking: checking,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _VersionCard extends StatelessWidget {
  const _VersionCard({
    required this.version,
    this.downloadTask,
    required this.onDownloadAction,
    this.showCopyLink = false,
    this.checking = false,
  });

  final StudioVersion version;
  final DownloadTask? downloadTask;
  final void Function(DownloadAction action) onDownloadAction;
  final bool showCopyLink;
  final bool checking;

  @override
  Widget build(BuildContext context) {
    final c = context.c;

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
        expandedAlignment: Alignment.centerLeft,
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        leading: Icon(
          switch (version.channel) {
            'release' => Icons.check_circle_outline,
            'beta' => Icons.science_outlined,
            'eap' => Icons.flash_on_outlined,
            'archive' => Icons.history,
            _ => Icons.build_circle_outlined,
          },
          color: switch (version.channel) {
            'release' => c.green,
            'beta' => c.amber,
            'eap' => c.orange,
            'archive' => c.ink3,
            _ => c.accent,
          },
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                version.codename.isEmpty ? version.version : version.codename,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: c.surface2,
                borderRadius: BorderRadius.circular(MimoMetrics.radiusSm),
                border: Border.all(color: c.border),
              ),
              child: Text(
                version.channelLabel,
                style: TextStyle(
                  fontFamily: MimoFont.latin,
                  fontFamilyFallback: MimoFont.fallback,
                  fontSize: 11,
                  height: 1.3,
                  color: c.ink2,
                ),
              ),
            ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              version.version,
              style: TextStyle(
                fontFamily: MimoFont.latin,
                fontFamilyFallback: MimoFont.fallback,
                fontSize: 12,
                height: 1.3,
                color: c.ink2,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              version.buildNumber,
              style: TextStyle(
                fontFamily: MimoFont.latin,
                fontFamilyFallback: MimoFont.fallback,
                fontSize: 11,
                height: 1.3,
                color: c.ink3,
              ),
            ),
          ],
        ),
        children: [
          Divider(height: 1, color: c.border),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (version.releaseNotes.isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.surface2,
                        borderRadius: BorderRadius.circular(MimoMetrics.radius),
                        border: Border.all(color: c.border),
                      ),
                      child: Text(
                        version.releaseNotes,
                        maxLines: 8,
                        overflow: TextOverflow.fade,
                        style: TextStyle(
                          fontFamily: MimoFont.latin,
                          fontFamilyFallback: MimoFont.fallback,
                          fontSize: 12,
                          height: 1.5,
                          color: c.ink,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (checking) ...[
                    Text(
                      '正在验证下载链接…',
                      style: TextStyle(
                        fontFamily: MimoFont.latin,
                        fontFamilyFallback: MimoFont.fallback,
                        fontSize: 11.5,
                        height: 1.3,
                        color: c.accent,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (version.downloadUrl.isNotEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: DownloadProgressCard(
                        task: downloadTask,
                        onAction: onDownloadAction,
                        hasUrl: version.downloadUrl.isNotEmpty,
                        showCopyLink: showCopyLink,
                        checking: checking,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
