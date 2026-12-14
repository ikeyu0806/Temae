import 'package:flutter/foundation.dart';

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../features/attention/widgets/attention_badge.dart';
import '../../../features/pane_context/gcp_info.dart';
import '../../../features/pane_context/git_info.dart';
import '../../../features/pane_context/lang_info.dart';
import '../../../features/pane_context/pane_context.dart';
import '../../../shared/session/attention.dart';
import '../../../shared/theme/temae_palette.dart';
import '../../../shared/theme/temae_theme.dart';

/// The line above each terminal: folder, branch, languages, the AI's
/// attention and GCP login.
class PaneHeader extends StatelessWidget {
  const PaneHeader({
    super.key,
    required this.pane,
    required this.attention,
    this.onClose,
  });

  final PaneContext pane;
  final ValueListenable<Attention> attention;

  /// Closes the pane; the tab goes with its last pane.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final pal = TemaePalette.of(context);
    return ListenableBuilder(
      listenable: pane,
      builder: (context, _) {
        final cwd = pane.shell.cwd;
        return Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: pal.surface,
            border: Border(bottom: BorderSide(color: pal.border)),
          ),
          child: Row(
            children: [
              // Folder, branch and languages: clipped, never overflowing,
              // when the window is narrow.
              Expanded(
                child: ClipRect(
                  child: UnconstrainedBox(
                    alignment: Alignment.centerLeft,
                    constrainedAxis: Axis.vertical,
                    clipBehavior: Clip.hardEdge,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (cwd != null)
                          Tooltip(
                            message: cwd,
                            child: Text(
                              _folderLabel(cwd),
                              style: minchoStyle(
                                pal.ink,
                                fontSize: 14,
                                weight: FontWeight.w600,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        if (pane.git != null) ...[
                          const SizedBox(width: 14),
                          _GitChip(info: pane.git!, pal: pal),
                        ],
                        for (final lang in pane.langs) ...[
                          const SizedBox(width: 12),
                          _LangChip(info: lang, pal: pal),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              AttentionBadge(attention: attention),
              const SizedBox(width: 10),
              if (pane.gcp != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: _GcpChip(info: pane.gcp!, pal: pal),
                ),
              if (onClose != null) ...[
                const SizedBox(width: 10),
                _CloseButton(pal: pal, onTap: onClose!),
              ],
            ],
          ),
        );
      },
    );
  }

  static String _folderLabel(String cwd) {
    final home = Platform.environment['HOME'];
    if (home != null && cwd == home) return '~';
    return p.basename(cwd);
  }
}

class _GitChip extends StatelessWidget {
  const _GitChip({required this.info, required this.pal});

  final GitInfo info;
  final TemaePalette pal;

  @override
  Widget build(BuildContext context) {
    final dirty = info.changed + info.untracked;
    return Tooltip(
      message: [
        info.detached ? 'HEAD は ${info.branch} を指しています' : 'ブランチ ${info.branch}',
        if (info.changed > 0) '変更 ${info.changed}',
        if (info.untracked > 0) '未追跡 ${info.untracked}',
        if (info.conflicts > 0) '衝突 ${info.conflicts}',
        if (info.ahead > 0) '未プッシュ ${info.ahead}',
        if (info.behind > 0) '未取り込み ${info.behind}',
      ].join('\n'),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.call_split, size: 13, color: pal.accentText),
          const SizedBox(width: 4),
          Text(info.branch, style: monoStyle(pal.accentText)),
          if (dirty > 0) ...[
            const SizedBox(width: 6),
            Text('●$dirty', style: monoStyle(pal.warning, fontSize: 11)),
          ],
          if (info.conflicts > 0) ...[
            const SizedBox(width: 6),
            Text(
              '衝突${info.conflicts}',
              style: monoStyle(pal.failure, fontSize: 11),
            ),
          ],
          if (info.ahead > 0) ...[
            const SizedBox(width: 6),
            Text(
              '↑${info.ahead}',
              style: monoStyle(pal.textMuted, fontSize: 11),
            ),
          ],
          if (info.behind > 0) ...[
            const SizedBox(width: 4),
            Text(
              '↓${info.behind}',
              style: monoStyle(pal.textMuted, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
}

class _LangChip extends StatelessWidget {
  const _LangChip({required this.info, required this.pal});

  final LangInfo info;
  final TemaePalette pal;

  @override
  Widget build(BuildContext context) {
    final color = info.mismatched ? pal.warning : pal.textSecondary;
    final label = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: info.name,
            style: TextStyle(fontSize: 12, color: color),
          ),
          if (info.version != null)
            TextSpan(
              text: ' ${info.version}',
              style: monoStyle(color, fontSize: 11.5),
            ),
        ],
      ),
    );
    final tip = [
      if (info.version == null) '${info.name} が PATH に見つかりません',
      if (info.pinned != null) 'プロジェクトの指定: ${info.pinned}',
      if (info.mismatched) '指定と違うバージョンが動いています',
    ];
    return tip.isEmpty ? label : Tooltip(message: tip.join('\n'), child: label);
  }
}

class _GcpChip extends StatelessWidget {
  const _GcpChip({required this.info, required this.pal});

  final GcpInfo info;
  final TemaePalette pal;

  @override
  Widget build(BuildContext context) {
    final prod = info.looksProduction;
    final fg = prod ? pal.warning : pal.textSecondary;
    return Tooltip(
      message: [
        '構成 ${info.configName}',
        if (info.account != null) 'アカウント ${info.account}',
        if (info.project != null) 'プロジェクト ${info.project}',
        if (info.region != null) 'リージョン ${info.region}',
        if (prod) '本番環境のようです',
      ].join('\n'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: prod
            ? BoxDecoration(
                color: pal.warningBg,
                borderRadius: BorderRadius.circular(10),
              )
            : null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              prod ? Icons.warning_amber_rounded : Icons.cloud_outlined,
              size: 14,
              color: fg,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                info.project ?? '（プロジェクト未設定）',
                overflow: TextOverflow.ellipsis,
                style: monoStyle(fg, fontSize: 11.5),
              ),
            ),
            if (info.account != null) ...[
              const SizedBox(width: 6),
              Text(
                _shortAccount(info.account!),
                style: TextStyle(fontSize: 11.5, color: pal.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _shortAccount(String account) {
    final at = account.indexOf('@');
    return at > 0 ? account.substring(0, at) : account;
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.pal, required this.onTap});

  final TemaePalette pal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'ペインを閉じる（⌘W）',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Icon(Icons.close, size: 15, color: pal.textMuted),
        ),
      ),
    );
  }
}
