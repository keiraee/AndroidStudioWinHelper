import 'dart:async';

import 'package:flutter/material.dart';

import 'package:androidstudiowinhelper/core/installer_path_interceptor.dart';
import 'package:androidstudiowinhelper/ui/mimo_tokens.dart';
import 'package:androidstudiowinhelper/ui/mimo_widgets.dart';

Future<void> showInstallerInterceptPanel({
  required BuildContext context,
  required InstallerPathInterceptor interceptor,
}) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _InstallerInterceptDialog(interceptor: interceptor),
  );
}

class _InstallerInterceptDialog extends StatefulWidget {
  const _InstallerInterceptDialog({required this.interceptor});

  final InstallerPathInterceptor interceptor;

  @override
  State<_InstallerInterceptDialog> createState() =>
      _InstallerInterceptDialogState();
}

class _InstallerInterceptDialogState extends State<_InstallerInterceptDialog> {
  static const _panelHeight = 188.0;

  InstallerInterceptStatus _status = const InstallerInterceptStatus(
    phase: InstallerInterceptPhase.listingPayload,
    message: '正在准备解包…',
  );

  bool _finished = false;
  StreamSubscription<InstallerInterceptStatus>? _sub;

  @override
  void initState() {
    super.initState();
    final last = widget.interceptor.lastStatus;
    if (last != null) {
      _status = last;
      _finished = _isTerminal(last.phase);
    }
    _sub = widget.interceptor.statusStream.listen(
      (status) {
        if (!mounted) return;
        setState(() {
          _status = status;
          _finished = _isTerminal(status.phase);
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() {
          _status = InstallerInterceptStatus(
            phase: InstallerInterceptPhase.error,
            message: '解包异常：$error',
          );
          _finished = true;
        });
      },
      onDone: () {
        if (!mounted || _finished) return;
        final last = widget.interceptor.lastStatus;
        setState(() {
          if (last != null) _status = last;
          _finished = true;
        });
      },
    );
    widget.interceptor.ensureStarted();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  bool _isTerminal(InstallerInterceptPhase phase) {
    return phase == InstallerInterceptPhase.done ||
        phase == InstallerInterceptPhase.cancelled ||
        phase == InstallerInterceptPhase.error;
  }

  bool _isExtractPhase(InstallerInterceptPhase phase) {
    return phase == InstallerInterceptPhase.listingPayload ||
        phase == InstallerInterceptPhase.extracting ||
        phase == InstallerInterceptPhase.deploying ||
        phase == InstallerInterceptPhase.writingRegistry;
  }

  String _phaseLabel(InstallerInterceptPhase phase) {
    return switch (phase) {
      InstallerInterceptPhase.listingPayload => '扫描载荷',
      InstallerInterceptPhase.extracting => '解压中',
      InstallerInterceptPhase.deploying => '部署文件',
      InstallerInterceptPhase.writingRegistry => '注册表/快捷方式',
      InstallerInterceptPhase.installerFinished => '验证安装',
      InstallerInterceptPhase.writingOtherXml => '写入 SDK 配置',
      InstallerInterceptPhase.waitingStudioLaunch ||
      InstallerInterceptPhase.launchingStudio => '启动 Studio',
      InstallerInterceptPhase.studioRunning => 'IDE 首次配置',
      InstallerInterceptPhase.done => '完成',
      InstallerInterceptPhase.error => '失败',
      InstallerInterceptPhase.cancelled => '已取消',
      _ => '进行中',
    };
  }

  String _hintForPhase(InstallerInterceptPhase phase) {
    return switch (phase) {
      InstallerInterceptPhase.listingPayload ||
      InstallerInterceptPhase.extracting ||
      InstallerInterceptPhase.deploying ||
      InstallerInterceptPhase.writingRegistry =>
        r'使用内置 7-Zip 直接解压 NSIS 安装包内的 $_31_ 载荷到指定目录。',
      InstallerInterceptPhase.installerFinished ||
      InstallerInterceptPhase.waitingStudioLaunch ||
      InstallerInterceptPhase.launchingStudio =>
        '解包部署结束后仍需启动 Android Studio 完成首次 SDK 配置。',
      InstallerInterceptPhase.studioRunning ||
      InstallerInterceptPhase.writingOtherXml =>
        'Android Studio 首次启动向导请在 IDE 内完成；本工具已预写 SDK 路径。',
      InstallerInterceptPhase.done => '安装流程已完成。若 IDE 仍提示路径，请确认环境变量后重启 Studio。',
      InstallerInterceptPhase.error => '安装未成功，请查看日志后重试。',
      InstallerInterceptPhase.cancelled => '安装已取消。',
      _ => '',
    };
  }

  Widget _ellipsisText({
    required String text,
    required TextStyle? style,
    int maxLines = 1,
  }) {
    return Text(
      text,
      style: style,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildExtractProgress(ThemeData theme, ColorScheme colorScheme) {
    final c = context.c;
    final percent = _status.extractPercent.clamp(0, 100);
    final hasFileStats = _status.extractTotalFiles > 0;
    final currentFile = _status.extractCurrentFile?.trim() ?? '';
    final targetDir = _status.nsisDirArg?.trim() ?? '';

    return MimoStatusCard(
      title: '解包进度',
      dot: MimoTone.blue,
      status: Text(
        _phaseLabel(_status.phase),
        style: TextStyle(
          fontFamily: MimoFont.latin,
          fontFamilyFallback: MimoFont.fallback,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: c.accent,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: percent > 0 ? percent / 100.0 : null,
              minHeight: 4,
              backgroundColor: c.surface3,
            ),
          ),
          const SizedBox(height: 10),
          SelectableText(
            [
              '$percent%',
              if (hasFileStats)
                '文件 ${_status.extractDoneFiles}/${_status.extractTotalFiles}',
            ].join(' · '),
            style: TextStyle(
              fontFamily: MimoFont.latin,
              fontFamilyFallback: MimoFont.fallback,
              fontSize: 11.5,
              color: c.ink2,
            ),
          ),
          const SizedBox(height: 8),
          MimoMicroLabel('目标目录'),
          SelectableText(
            targetDir.isEmpty ? '—' : targetDir,
            maxLines: 1,
            style: TextStyle(
              fontFamily: MimoFont.latin,
              fontFamilyFallback: MimoFont.fallback,
              fontSize: 11.5,
              color: c.ink2,
            ),
          ),
          const SizedBox(height: 8),
          MimoMicroLabel('当前文件'),
          const SizedBox(height: 2),
          SizedBox(
            height: 44,
            child: SingleChildScrollView(
              child: SelectableText(
                currentFile.isEmpty ? '—' : currentFile,
                style: TextStyle(
                  fontFamily: MimoFont.latin,
                  fontFamilyFallback: MimoFont.fallback,
                  fontSize: 11.5,
                  color: c.ink2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPostInstallChecklist(ThemeData theme, ColorScheme colorScheme) {
    final c = context.c;
    final userHome = _status.androidUserHome?.trim() ?? '';

    return Container(
      width: double.infinity,
      height: _panelHeight,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(MimoMetrics.radius),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '装后配置',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          _checkRow(
            theme: theme,
            colorScheme: colorScheme,
            label: '注册表 InstallLocation',
            ok: _status.registryPrimed ? true : null,
          ),
          _checkRow(
            theme: theme,
            colorScheme: colorScheme,
            label: 'ANDROID_USER_HOME → Sdk_userhome',
            ok: userHome.isNotEmpty ? true : null,
            detail: userHome.isEmpty ? null : userHome,
          ),
          _checkRow(
            theme: theme,
            colorScheme: colorScheme,
            label: 'other.xml + 启动 Studio 首次向导',
            ok: _status.phase == InstallerInterceptPhase.done
                ? true
                : (_finished ? false : null),
          ),
        ],
      ),
    );
  }

  Widget _checkRow({
    required ThemeData theme,
    required ColorScheme colorScheme,
    required String label,
    required bool? ok,
    String? detail,
  }) {
    final c = context.c;
    final IconData icon;
    final Color color;
    if (ok == true) {
      icon = Icons.check_circle_outline;
      color = c.green;
    } else if (ok == false) {
      icon = Icons.error_outline;
      color = c.live;
    } else {
      icon = Icons.hourglass_empty;
      color = c.ink3;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.bodySmall),
                if (detail != null && detail.isNotEmpty)
                  _ellipsisText(
                    text: detail,
                    style: theme.textTheme.bodySmall?.copyWith(color: c.ink3),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final showExtract = _isExtractPhase(_status.phase);
    final showPostChecklist =
        _status.phase == InstallerInterceptPhase.installerFinished ||
        _status.phase == InstallerInterceptPhase.writingOtherXml ||
        _status.phase == InstallerInterceptPhase.waitingStudioLaunch ||
        _status.phase == InstallerInterceptPhase.launchingStudio ||
        _status.phase == InstallerInterceptPhase.studioRunning ||
        _status.phase == InstallerInterceptPhase.done;
    final hint = _hintForPhase(_status.phase);

    return AlertDialog(
      title: const Text('解包安装监视'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 44,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (!_finished)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Icon(
                      _status.phase == InstallerInterceptPhase.done
                          ? Icons.check_circle_outline
                          : _status.phase == InstallerInterceptPhase.error
                          ? Icons.error_outline
                          : Icons.info_outline,
                      color: _status.phase == InstallerInterceptPhase.done
                          ? context.c.green
                          : _status.phase == InstallerInterceptPhase.error
                          ? context.c.live
                          : context.c.ink2,
                      size: 20,
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ellipsisText(
                      text: _status.message,
                      style: theme.textTheme.bodyMedium,
                      maxLines: 2,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 32,
              child: Align(
                alignment: Alignment.centerLeft,
                child: _ellipsisText(
                  text: _status.detail ?? '',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.c.ink3,
                  ),
                  maxLines: 2,
                ),
              ),
            ),
            if (showExtract)
              _buildExtractProgress(theme, colorScheme)
            else if (showPostChecklist)
              _buildPostInstallChecklist(theme, colorScheme)
            else
              SizedBox(height: _panelHeight),
            if (hint.isNotEmpty) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 40,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: _ellipsisText(
                    text: hint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: context.c.ink3,
                    ),
                    maxLines: 2,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            widget.interceptor.stopMonitoring();
            Navigator.of(context).pop();
          },
          child: Text(_finished ? '关闭' : '取消'),
        ),
      ],
    );
  }
}
