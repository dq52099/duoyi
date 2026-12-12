import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_update_ui_copy.dart';
import '../core/design_tokens.dart';
import '../core/i18n.dart';
import '../services/app_update_installer.dart';
import '../services/app_update_service.dart';
import 'brand_background.dart';
import 'surface_components.dart';

class ForceUpdateGate extends StatefulWidget {
  const ForceUpdateGate({super.key});

  @override
  State<ForceUpdateGate> createState() => _ForceUpdateGateState();
}

class _ForceUpdateGateState extends State<ForceUpdateGate> {
  final ScrollController _notesScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    I18n.localeListenable.addListener(_onLocaleChanged);
  }

  void _onLocaleChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_onLocaleChanged);
    _notesScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final updater = context.watch<AppUpdateService>();
    if (!updater.mustUpdate) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isDefaultBrand =
        surfaceStyle == AppSurfaceStyle.ios ||
        surfaceStyle == AppSurfaceStyle.obsidian;
    final notes = updater.latestNotesForDisplay;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(
                alpha: theme.brightness == Brightness.dark ? 0.16 : 0.08,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: colorScheme.primary.withValues(alpha: 0.22),
                width: 0.5,
              ),
            ),
            child: Icon(
              updater.downloading
                  ? Icons.downloading_rounded
                  : updater.hasDownloadedInstaller
                  ? Icons.verified_outlined
                  : Icons.system_update_alt_rounded,
              size: 34,
              color: colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          AppUpdateUiCopy.requiredTitle(),
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontSize: DesignTokens.fontSizeXl,
            fontWeight: DesignTokens.fontWeightSemibold,
            height: 1.28,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          AppUpdateUiCopy.requiredDescription(),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontSize: DesignTokens.fontSizeBase,
            fontWeight: DesignTokens.fontWeightRegular,
            height: 1.55,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        UpdateVersionCard(
          updater: updater,
          currentLabel: AppUpdateUiCopy.currentVersionLabel(),
          latestLabel: AppUpdateUiCopy.latestVersionLabel(),
          minimumLabel: AppUpdateUiCopy.minimumVersionLabel(),
          installerLabel: AppUpdateUiCopy.installerLabel(),
        ),
        if (notes.isNotEmpty) ...[
          const SizedBox(height: 20),
          UpdateReleaseNotes(
            heading: AppUpdateUiCopy.notesHeading(),
            notes: notes,
            controller: _notesScrollController,
          ),
        ],
        if (updater.error != null) ...[
          const SizedBox(height: 12),
          UpdateErrorCard(message: updater.error!),
        ],
        if (updater.latestUrl == null && !updater.hasDownloadedInstaller) ...[
          const SizedBox(height: 12),
          AppInfoBanner(
            icon: Icons.link_off_outlined,
            title: AppUpdateUiCopy.installerUnavailableTitle(),
            message: AppUpdateUiCopy.installerUnavailableMessage(),
            color: colorScheme.error,
          ),
        ] else if (!AppUpdateInstaller.supportsInstall) ...[
          const SizedBox(height: 12),
          AppInfoBanner(
            icon: Icons.install_mobile_outlined,
            title: AppUpdateUiCopy.unsupportedPlatformTitle(),
            message: AppUpdateUiCopy.unsupportedPlatformMessage(),
            color: colorScheme.primary,
          ),
        ],
        if (updater.downloading || updater.installing) ...[
          const SizedBox(height: 16),
          UpdateProgressCard(
            updater: updater,
            label: updater.installing
                ? AppUpdateUiCopy.openingInstaller()
                : updater.downloadProgress == null
                ? AppUpdateUiCopy.downloading()
                : AppUpdateUiCopy.downloadProgress(
                    updater.downloadProgress! * 100,
                  ),
          ),
        ] else if (updater.hasDownloadedInstaller) ...[
          const SizedBox(height: 16),
          Center(
            child: UpdateStatusPill(
              icon: Icons.check_circle_outline_rounded,
              label: AppUpdateUiCopy.downloadedReadyHint(),
            ),
          ),
        ],
        const SizedBox(height: 20),
        _ForceUpdateActions(updater: updater),
      ],
    );

    return Positioned.fill(
      child: PopScope(
        canPop: false,
        child: Material(
          color: colorScheme.surface,
          child: BrandBackground(
            overlayOpacity: 0.42,
            child: ColoredBox(
              color: theme.scaffoldBackgroundColor.withValues(
                alpha: isDefaultBrand ? 0.9 : 0.18,
              ),
              child: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    primary: false,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 24,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: content,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ForceUpdateActions extends StatelessWidget {
  const _ForceUpdateActions({required this.updater});

  final AppUpdateService updater;

  @override
  Widget build(BuildContext context) {
    final canInstall =
        (updater.latestUrl != null || updater.hasDownloadedInstaller) &&
        AppUpdateInstaller.supportsInstall;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(DesignTokens.radiusControlIos),
    );
    final labelStyle = Theme.of(context).textTheme.labelLarge?.copyWith(
      fontWeight: DesignTokens.fontWeightMedium,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: shape,
            textStyle: labelStyle,
          ),
          onPressed: canInstall && !updater.busy
              ? () async {
                  await updater.downloadAndInstallLatest();
                }
              : null,
          icon: Icon(
            updater.hasDownloadedInstaller
                ? Icons.install_mobile_rounded
                : Icons.download_for_offline_outlined,
          ),
          label: Text(
            updater.hasDownloadedInstaller
                ? AppUpdateUiCopy.installDownloaded()
                : AppUpdateUiCopy.downloadAndInstall(),
            textAlign: TextAlign.center,
          ),
        ),
        if (updater.downloading) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              shape: shape,
              textStyle: labelStyle,
            ),
            onPressed: updater.cancelDownload,
            icon: const Icon(Icons.close_rounded, size: 18),
            label: Text(
              AppUpdateUiCopy.cancelDownload(),
              textAlign: TextAlign.center,
            ),
          ),
        ] else if (!updater.installing) ...[
          const SizedBox(height: 10),
          Center(
            child: TextButton.icon(
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 44),
                shape: shape,
                textStyle: labelStyle,
              ),
              onPressed: updater.busy
                  ? null
                  : () async {
                      await updater.checkNow();
                    },
              icon: updater.checking
                  ? const SizedBox.square(
                      dimension: 14,
                      child: CircularProgressIndicator(strokeWidth: 1.5),
                    )
                  : const Icon(Icons.refresh_rounded, size: 18),
              label: Text(
                updater.checking
                    ? AppUpdateUiCopy.checkingUpdate()
                    : AppUpdateUiCopy.recheckUpdate(),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

const _cardRadius = BorderRadius.all(
  Radius.circular(DesignTokens.radiusCardIos),
);
const _tabularFigures = [FontFeature.tabularFigures()];

Border _hairline(BuildContext context) {
  final color = appSurfaceStyleOf(context) == AppSurfaceStyle.ios
      ? DesignTokens.paperHairline
      : Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.35);
  return Border.all(color: color, width: 0.5);
}

/// Shared by the full-screen gate and the update dialog.
class UpdateVersionCard extends StatelessWidget {
  const UpdateVersionCard({
    super.key,
    required this.updater,
    required this.currentLabel,
    required this.latestLabel,
    this.minimumLabel,
    this.installerLabel,
    this.status,
  });

  final AppUpdateService updater;
  final String currentLabel;
  final String latestLabel;
  final String? minimumLabel;
  final String? installerLabel;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final labelStyle = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
      fontWeight: DesignTokens.fontWeightRegular,
    );
    final versionStyle = theme.textTheme.titleMedium?.copyWith(
      fontSize: DesignTokens.fontSizeLg,
      fontWeight: DesignTokens.fontWeightMedium,
      fontFeatures: _tabularFigures,
      height: 1.3,
      color: cs.onSurface,
    );
    final metadataStyle = theme.textTheme.bodyMedium?.copyWith(
      color: cs.onSurface,
      fontWeight: DesignTokens.fontWeightRegular,
      fontFeatures: _tabularFigures,
      height: 1.45,
    );
    final showMinimum =
        minimumLabel != null && updater.minimumSupportedVersion != null;
    final showInstaller =
        installerLabel != null && updater.latestAssetName != null;
    final fileSize = updater.latestFileSizeBytes;

    final viewportWidth = MediaQuery.sizeOf(context).width;
    final stacked =
        viewportWidth < 340 || MediaQuery.textScalerOf(context).scale(14) > 20;

    Widget version(String label, Text value) {
      final caption = Text(
        label,
        style: labelStyle,
        textAlign: stacked ? TextAlign.start : TextAlign.center,
      );
      if (stacked) {
        return Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 2,
          children: [caption, value],
        );
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [caption, const SizedBox(height: 4), value],
      );
    }

    Widget metadata(String label, Widget value) {
      final caption = Text(label, style: labelStyle);
      if (stacked) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [caption, const SizedBox(height: 2), value],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 2, child: caption),
          const SizedBox(width: 12),
          Expanded(flex: 5, child: value),
        ],
      );
    }

    final current = version(
      currentLabel,
      Text(
        updater.currentVersion,
        textAlign: stacked ? TextAlign.start : TextAlign.center,
        style: versionStyle,
      ),
    );
    final latest = version(
      latestLabel,
      Text(
        updater.latestVersion ?? AppUpdateUiCopy.unconfiguredVersion(),
        textAlign: stacked ? TextAlign.start : TextAlign.center,
        style: versionStyle?.copyWith(
          color: cs.primary,
          fontWeight: DesignTokens.fontWeightSemibold,
        ),
      ),
    );

    return AppSurfaceCard(
      borderRadius: _cardRadius,
      border: _hairline(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (stacked) ...[
            current,
            const SizedBox(height: 8),
            latest,
          ] else
            Row(
              children: [
                Expanded(child: current),
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: cs.primary.withValues(alpha: 0.08),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 16,
                      color: cs.primary,
                    ),
                  ),
                ),
                Expanded(child: latest),
              ],
            ),
          if (status != null) ...[
            const SizedBox(height: 10),
            Center(child: UpdateStatusPill(label: status!)),
          ],
          if (showMinimum || showInstaller)
            Divider(
              height: 20,
              thickness: 0.5,
              color: cs.outlineVariant.withValues(alpha: 0.35),
            ),
          if (showMinimum)
            metadata(
              minimumLabel!,
              Text(updater.minimumSupportedVersion!, style: metadataStyle),
            ),
          if (showMinimum && showInstaller) const SizedBox(height: 8),
          if (showInstaller)
            metadata(
              installerLabel!,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _breakableUpdateValue(updater.latestAssetName!),
                    style: metadataStyle,
                  ),
                  if (fileSize != null) ...[
                    const SizedBox(height: 4),
                    UpdateStatusPill(
                      label: AppUpdateUiCopy.formatByteSize(fileSize),
                      color: cs.onSurfaceVariant,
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

final _versionHeading = RegExp(r'^#\s+[vV]?\d+(?:\.\d+)+(?:[-+][\w.+-]+)?$');
final _changelogFooter = RegExp(
  r'^(?:\*\*Full Changelog\*\*|Full Changelog):',
  caseSensitive: false,
);
final _notesRule = RegExp(r'^(?:-{3,}|\*{3,})$');
final _notesHeading = RegExp(r'^(#{1,6})\s+(.+?)(?:\s+#+)?$');
final _notesBullet = RegExp(r'^[-*•]\s+');
final _notesInline = RegExp(
  r'(\*\*|__)(?<strong>.+?)\1'
  r'|`(?<code>[^`]+)`'
  r'|\[(?<label>[^\[\]]+)\]\((?:[^()]|\([^()]*\))+\)',
);

/// Keep the whole changelog selectable, including headings and list markers.
TextSpan _buildReleaseNotesSpan(
  String raw, {
  required TextStyle baseStyle,
  required Color headingColor,
  required Color accentColor,
  required Color mutedColor,
  required Color codeBg,
}) {
  final lines = raw.replaceAll('\r\n', '\n').split('\n').map((line) {
    final text = line.trim();
    return _notesRule.hasMatch(text) ? '' : text;
  }).toList();

  bool hasText(String line) => line.isNotEmpty;
  var first = lines.indexWhere(hasText);
  if (first < 0) return const TextSpan();
  var last = lines.lastIndexWhere(hasText);
  // Remove only redundant metadata. Keep a version or footer on its own.
  while (last > first && _changelogFooter.hasMatch(lines[last])) {
    last = lines.lastIndexWhere(hasText, last - 1);
  }
  if (first < last && _versionHeading.hasMatch(lines[first])) first++;

  final spans = <TextSpan>[];
  void appendInline(String text, TextStyle style) {
    var start = 0;
    for (final match in _notesInline.allMatches(text)) {
      if (match.start > start) {
        spans.add(
          TextSpan(text: text.substring(start, match.start), style: style),
        );
      }
      final strong = match.namedGroup('strong');
      final code = match.namedGroup('code');
      if (strong != null) {
        appendInline(
          strong,
          style.copyWith(
            fontWeight: DesignTokens.fontWeightSemibold,
            color: headingColor,
          ),
        );
      } else if (code != null) {
        spans.add(
          TextSpan(
            text: code,
            style: style.copyWith(
              fontWeight: DesignTokens.fontWeightMedium,
              color: accentColor,
              backgroundColor: codeBg,
            ),
          ),
        );
      } else {
        appendInline(
          match.namedGroup('label')!,
          style.copyWith(color: accentColor),
        );
      }
      start = match.end;
    }
    if (start < text.length) {
      spans.add(TextSpan(text: text.substring(start), style: style));
    }
  }

  final bullet = TextSpan(
    text: '• ',
    style: baseStyle.copyWith(
      color: accentColor,
      fontWeight: DesignTokens.fontWeightSemibold,
    ),
  );
  final paragraphGap = TextSpan(
    text: '\n',
    style: baseStyle.copyWith(height: 0.5),
  );
  for (var i = first; i <= last; i++) {
    final line = lines[i];
    if (line.isEmpty) continue;
    final heading = _notesHeading.firstMatch(line);
    if (spans.isNotEmpty) {
      spans.add(const TextSpan(text: '\n'));
      if (heading != null || lines[i - 1].isEmpty) {
        spans.add(paragraphGap);
      }
    }
    if (heading != null) {
      final headingSize = switch (heading[1]!.length) {
        1 => DesignTokens.fontSizeLg,
        2 => DesignTokens.fontSizeMd,
        _ => DesignTokens.fontSizeSection,
      };
      appendInline(
        heading[2]!,
        baseStyle.copyWith(
          fontSize: headingSize,
          fontWeight: DesignTokens.fontWeightSemibold,
          color: headingColor,
          height: 1.45,
        ),
      );
    } else if (_notesBullet.firstMatch(line) case final bulletMatch?) {
      spans.add(bullet);
      appendInline(line.substring(bulletMatch.end), baseStyle);
    } else {
      appendInline(
        line,
        _changelogFooter.hasMatch(line)
            ? baseStyle.copyWith(color: mutedColor)
            : baseStyle,
      );
    }
  }
  return TextSpan(style: baseStyle, children: spans);
}

class UpdateReleaseNotes extends StatelessWidget {
  const UpdateReleaseNotes({
    super.key,
    required this.heading,
    required this.notes,
    required this.controller,
    this.compact = false,
  });

  final String heading;
  final String notes;
  final ScrollController controller;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final content = _buildReleaseNotesSpan(
      notes,
      baseStyle: theme.textTheme.bodyMedium!.copyWith(
        fontSize: DesignTokens.fontSizeBase,
        fontWeight: DesignTokens.fontWeightRegular,
        height: compact ? 1.58 : 1.62,
        color: cs.onSurface,
      ),
      headingColor: cs.onSurface,
      // Keep the accent readable even on the tinted inline code background.
      accentColor: Color.lerp(cs.primary, cs.onSurface, 0.20)!,
      mutedColor: cs.onSurfaceVariant,
      codeBg: cs.primary.withValues(alpha: 0.06),
    );
    if (content.children == null) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.auto_awesome_outlined, size: 16, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                heading,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: DesignTokens.fontSizeSection,
                  fontWeight: DesignTokens.fontWeightMedium,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: compact ? 240 : 260),
          child: AppSurfaceCard(
            padding: EdgeInsets.all(compact ? 14 : 16),
            borderRadius: _cardRadius,
            border: _hairline(context),
            elevation: 1,
            color: Color.alphaBlend(
              cs.surfaceContainerHighest.withValues(alpha: 0.24),
              cs.surface,
            ),
            child: Scrollbar(
              controller: controller,
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  scrollbars: false,
                ),
                child: SingleChildScrollView(
                  controller: controller,
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: SelectableText.rich(content),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class UpdateProgressCard extends StatelessWidget {
  const UpdateProgressCard({
    super.key,
    required this.updater,
    required this.label,
  });

  final AppUpdateService updater;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final downloading = updater.downloading && !updater.installing;
    final received = updater.downloadedBytes;
    final total = updater.downloadTotalBytes;
    final speed = updater.downloadSpeedBytesPerSecond;
    final showBytes = downloading && (received > 0 || total != null);
    final eta = showBytes
        ? AppUpdateUiCopy.formatEta(
            receivedBytes: received,
            totalBytes: total,
            speedBytesPerSecond: speed,
          )
        : null;
    final detailStyle = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
      fontWeight: DesignTokens.fontWeightRegular,
      fontFeatures: _tabularFigures,
    );

    return AppSurfaceCard(
      borderRadius: _cardRadius,
      color: cs.primary.withValues(alpha: isDark ? 0.14 : 0.06),
      border: Border.all(color: cs.primary.withValues(alpha: 0.2), width: 0.5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: DesignTokens.fontWeightMedium,
                  fontFeatures: _tabularFigures,
                ),
              ),
              if (downloading && speed != null && speed > 0)
                UpdateStatusPill(
                  label: AppUpdateUiCopy.formatTransferSpeed(speed),
                ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(DesignTokens.radiusPill),
            child: LinearProgressIndicator(
              value: downloading ? updater.downloadProgress : null,
              minHeight: 8,
              backgroundColor: cs.primary.withValues(alpha: 0.14),
            ),
          ),
          if (showBytes) ...[
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  total == null
                      ? AppUpdateUiCopy.formatByteSize(received)
                      : '${AppUpdateUiCopy.formatByteSize(received)} / '
                            '${AppUpdateUiCopy.formatByteSize(total)}',
                  style: detailStyle,
                ),
                if (eta != null) Text(eta, style: detailStyle),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class UpdateStatusPill extends StatelessWidget {
  const UpdateStatusPill({
    super.key,
    required this.label,
    this.icon,
    this.color,
  });

  final String label;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = color ?? theme.colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: foreground.withValues(
          alpha: theme.brightness == Brightness.dark ? 0.16 : 0.09,
        ),
        borderRadius: BorderRadius.circular(DesignTokens.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: foreground, size: 16),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: foreground,
                fontWeight: DesignTokens.fontWeightMedium,
                fontFeatures: _tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class UpdateErrorCard extends StatelessWidget {
  const UpdateErrorCard({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return AppSurfaceCard(
      padding: const EdgeInsets.all(12),
      borderRadius: _cardRadius,
      color: cs.errorContainer.withValues(
        alpha: theme.brightness == Brightness.dark ? 0.28 : 0.45,
      ),
      border: Border.all(color: cs.error.withValues(alpha: 0.16), width: 0.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, size: 20, color: cs.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurface,
                height: 1.5,
                fontWeight: DesignTokens.fontWeightRegular,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _breakableUpdateValue(String value) {
  final trimmed = value.trim();
  if (trimmed.length <= 24) return trimmed;
  final buffer = StringBuffer();
  var runLength = 0;
  for (final codePoint in trimmed.runes) {
    final char = String.fromCharCode(codePoint);
    buffer.write(char);
    runLength += 1;
    if (_isUpdateValueBreakPoint(char) || runLength >= 16) {
      buffer.write('\u{200B}');
      runLength = 0;
    }
  }
  return buffer.toString();
}

bool _isUpdateValueBreakPoint(String char) {
  return switch (char) {
    '-' || '_' || '.' || '/' || '+' => true,
    _ => false,
  };
}
