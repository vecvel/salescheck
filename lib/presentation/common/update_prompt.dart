import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/layout/adaptive.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/colors.dart';
import '../../core/update/store_update.dart';
import '../../l10n/gen_l10n/app_localizations.dart';

bool _scheduled = false;
bool _downloadedShowing = false;
bool _downloadedPutOff = false;

/// Checks the store for a newer version a few seconds after the first frame,
/// once per launch, and offers it in a sheet. Call it from the app shell's
/// `initState`; it never blocks and stays quiet on any failure.
void scheduleUpdateCheck(BuildContext context) {
  if (_scheduled) return;
  _scheduled = true;
  final source = currentUpdateSource;
  if (source == UpdateSource.none) return;
  // Widget tests would be left with a pending timer.
  if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    Timer(const Duration(seconds: 4), () {
      if (!context.mounted) return;
      if (source == UpdateSource.play) {
        unawaited(_checkPlay(context));
      } else {
        unawaited(_checkApple(context));
      }
    });
  });
}

Future<void> _checkApple(BuildContext context) async {
  final checker = AppleUpdateChecker.forCurrentPlatform();
  if (checker == null) return;
  final release = await checker.findUpdate();
  if (release == null || !context.mounted) return;
  final l10n = AppLocalizations.of(context);
  final update = await showUpdateSheet(
    context,
    icon: AppIcons.download,
    title: l10n?.appUpdateAvailableTitle ?? 'Update available',
    message:
        l10n?.appUpdateAvailableMessage ??
        'A new version of Salescheck is ready.',
    detail:
        l10n?.appUpdateVersion(release.version) ?? 'Version ${release.version}',
    actionLabel: l10n?.appUpdateAction ?? 'Update',
    laterLabel: l10n?.appUpdateLater ?? 'Later',
  );
  if (update == true) {
    await _openStore(release);
  } else {
    await checker.snooze(release.version);
  }
}

Future<void> _openStore(StoreRelease release) async {
  try {
    if (await launchUrl(
      release.storeAppUrl,
      mode: LaunchMode.externalApplication,
    )) {
      return;
    }
  } catch (_) {}
  try {
    await launchUrl(release.storeUrl, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

Future<void> _checkPlay(BuildContext context) async {
  final play = PlayUpdates();
  play.listen(() {
    if (context.mounted) unawaited(_offerRestart(context, play));
  });
  final state = await play.check();
  if (state == PlayUpdateState.downloaded && context.mounted) {
    await _offerRestart(context, play);
  }
}

/// A Play update finished downloading: offer to restart into it. "Later"
/// holds until the next launch; Play keeps the download.
Future<void> _offerRestart(BuildContext context, PlayUpdates play) async {
  if (_downloadedShowing || _downloadedPutOff) return;
  _downloadedShowing = true;
  final l10n = AppLocalizations.of(context);
  final restart = await showUpdateSheet(
    context,
    icon: AppIcons.download,
    title: l10n?.appUpdateDownloadedTitle ?? 'Update downloaded',
    message:
        l10n?.appUpdateDownloadedMessage ??
        'Restart Salescheck to finish updating.',
    actionLabel: l10n?.appUpdateRestart ?? 'Restart',
    laterLabel: l10n?.appUpdateLater ?? 'Later',
  );
  _downloadedShowing = false;
  if (restart == true) {
    await play.complete();
  } else {
    _downloadedPutOff = true;
  }
}

/// The update sheet: an icon, a title, a line or two and two buttons.
/// Returns true for [actionLabel], false for [laterLabel], null when
/// dismissed.
Future<bool?> showUpdateSheet(
  BuildContext context, {
  required AppIconData icon,
  required String title,
  required String message,
  String? detail,
  required String actionLabel,
  required String laterLabel,
}) {
  return showModalBottomSheet<bool>(
    useRootNavigator: true,
    context: context,
    backgroundColor: context.palette.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      final p = ctx.palette;
      final content = Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 5,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: p.fieldOnPage,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: p.accentInk.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: AppIcon(icon, size: 20, color: p.accentInk),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    key: const Key('update-sheet-title'),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              message,
              style: TextStyle(fontSize: 15, color: p.textSecondary),
            ),
            if (detail != null) ...[
              const SizedBox(height: 4),
              Text(
                detail,
                style: TextStyle(fontSize: 13, color: p.textTertiary),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _SheetButton(
                    key: const Key('update-sheet-later'),
                    label: laterLabel,
                    primary: false,
                    onTap: () => Navigator.pop(ctx, false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SheetButton(
                    key: const Key('update-sheet-action'),
                    label: actionLabel,
                    primary: true,
                    onTap: () => Navigator.pop(ctx, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
      return SafeArea(
        child: Adaptive.isTablet(ctx)
            ? Center(
                heightFactor: 1,
                child: SizedBox(width: 600, child: content),
              )
            : content,
      );
    },
  );
}

class _SheetButton extends StatelessWidget {
  final String label;
  final bool primary;
  final VoidCallback onTap;

  const _SheetButton({
    super.key,
    required this.label,
    required this.primary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: primary ? p.accentDeep : p.fieldOnCard,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: primary ? p.onAccent : p.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
