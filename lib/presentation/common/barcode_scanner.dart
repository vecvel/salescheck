import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:app_settings/app_settings.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/colors.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import 'barcode_lookup.dart';

/// Whether this device can scan with its camera: the scanner plugin has no
/// Windows or Linux version, so those builds leave the scan buttons out.
bool get barcodeScanningSupported =>
    kIsWeb || !(Platform.isWindows || Platform.isLinux);

/// Opens the camera barcode scanner full screen and resolves to the first
/// code it reads (trimmed), or `null` when the person closes it.
Future<String?> scanBarcode(BuildContext context) {
  return Navigator.of(context, rootNavigator: true).push<String>(
    MaterialPageRoute<String>(
      fullscreenDialog: true,
      builder: (_) => const BarcodeScannerPage(),
    ),
  );
}

/// Full-screen, always-dark camera view with a viewfinder, torch toggle and
/// close button. Pops with the scanned code.
class BarcodeScannerPage extends StatefulWidget {
  const BarcodeScannerPage({super.key});

  @override
  State<BarcodeScannerPage> createState() => _BarcodeScannerPageState();
}

class _BarcodeScannerPageState extends State<BarcodeScannerPage>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final MobileScannerController _controller = MobileScannerController(
    autoStart: false,
    detectionSpeed: DetectionSpeed.normal,
    detectionTimeoutMs: 120,
  );
  final BarcodeReadFilter _filter = BarcodeReadFilter();
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat(reverse: true);

  StreamSubscription<BarcodeCapture>? _subscription;
  bool _done = false;

  /// Set once the app really left the foreground (e.g. to open Settings),
  /// so a denied permission is re-checked on return, but not after the
  /// system permission dialog itself (which only makes the app inactive).
  bool _wasBackgrounded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _listen();
    unawaited(_start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_subscription?.cancel());
    _subscription = null;
    _sweep.dispose();
    unawaited(_controller.dispose());
    super.dispose();
  }

  void _listen() {
    _subscription ??= _controller.barcodes.listen(_onDetect);
  }

  Future<void> _start() async {
    try {
      await _controller.start();
    } on MobileScannerException {
      // Shown through the controller's error state.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final value = _controller.value;
    // Permission dialogs change the lifecycle before the first start ends.
    if (!value.isInitialized || _done) return;

    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _wasBackgrounded = true;
      case AppLifecycleState.resumed:
        final denied =
            value.error?.errorCode == MobileScannerErrorCode.permissionDenied;
        final back = _wasBackgrounded;
        _wasBackgrounded = false;
        if (denied && !back) return;
        _filter.reset();
        _listen();
        unawaited(_start());
      case AppLifecycleState.inactive:
        if (!value.hasCameraPermission) return;
        unawaited(_subscription?.cancel());
        _subscription = null;
        unawaited(_controller.stop());
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done || !mounted) return;
    final code = _filter.add(capture.barcodes.map((b) => b.rawValue));
    if (code == null) return;
    _done = true;
    unawaited(HapticFeedback.mediumImpact());
    unawaited(_controller.stop());
    Navigator.of(context).pop(code);
  }

  void _close() => Navigator.of(context).maybePop();

  /// The viewfinder: a wide box suited to product barcodes, centred a little
  /// above the middle of the preview.
  Rect _windowFor(Size size) {
    final width = math.min(size.width - 64, 320.0);
    final height = math.max(width * 0.62, 150.0);
    final center = Offset(size.width / 2, size.height * 0.45);
    return Rect.fromCenter(center: center, width: width, height: height);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The camera view is always dark, whatever the app theme.
    final darkTheme = theme.copyWith(
      extensions: [
        ...theme.extensions.values.where((e) => e is! AppPalette),
        AppPalette.dark,
      ],
    );
    return Theme(
      data: darkTheme,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Builder(builder: _buildPage),
      ),
    );
  }

  Widget _buildPage(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: palette.page,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final window = _windowFor(constraints.biggest);
          return ValueListenableBuilder<MobileScannerState>(
            valueListenable: _controller,
            builder: (context, state, _) {
              final error = state.error;
              return Stack(
                children: [
                  Positioned.fill(
                    child: MobileScanner(
                      controller: _controller,
                      scanWindow: window,
                      placeholderBuilder: (_) =>
                          ColoredBox(color: palette.page),
                      errorBuilder: (_, _) => ColoredBox(color: palette.page),
                    ),
                  ),
                  if (error == null) ...[
                    Positioned.fill(
                      child: AnimatedBuilder(
                        animation: _sweep,
                        builder: (context, _) => CustomPaint(
                          painter: _ViewfinderPainter(
                            window: window,
                            shade: palette.page.withValues(alpha: 0.62),
                            frame: palette.textPrimary,
                            line: palette.accentInk,
                            progress: Curves.easeInOut.transform(_sweep.value),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 24,
                      right: 24,
                      top: window.bottom + 28,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: palette.card.withValues(alpha: 0.82),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            l10n?.barcodeScanHint ??
                                'Point the camera at a barcode',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: palette.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ] else
                    Positioned.fill(child: _ScannerError(error: error)),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                        child: Row(
                          children: [
                            _RoundTile(
                              key: const Key('scanner-close'),
                              icon: AppIcons.close,
                              semanticLabel: MaterialLocalizations.of(
                                context,
                              ).closeButtonTooltip,
                              onTap: _close,
                            ),
                            Expanded(
                              child: Text(
                                l10n?.scanBarcode ?? 'Scan barcode',
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.3,
                                  color: palette.textPrimary,
                                ),
                              ),
                            ),
                            if (error == null &&
                                state.isRunning &&
                                state.torchState != TorchState.unavailable)
                              _RoundTile(
                                key: const Key('scanner-torch'),
                                icon: AppIcons.flash,
                                semanticLabel: l10n?.flashlight ?? 'Flashlight',
                                selected: state.torchState == TorchState.on,
                                onTap: () =>
                                    unawaited(_controller.toggleTorch()),
                              )
                            else
                              const SizedBox(width: 44, height: 44),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// Shown instead of the preview when the camera cannot start: a denied
/// permission offers a way to Settings.
class _ScannerError extends StatelessWidget {
  final MobileScannerException error;

  const _ScannerError({required this.error});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;

    final title = denied
        ? (l10n?.cameraAccessNeeded ?? 'Camera access needed')
        : (l10n?.scannerUnavailable ??
              'Scanning is not available on this device.');

    return ColoredBox(
      color: palette.page,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 96),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: palette.tint(palette.card),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: AppIcon(
                  AppIcons.camera,
                  size: 30,
                  color: palette.accentInk,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: palette.textPrimary,
                ),
              ),
              if (denied) ...[
                const SizedBox(height: 8),
                Text(
                  l10n?.cameraAccessBody ??
                      'Allow camera access in Settings to scan barcodes.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 24),
                Semantics(
                  button: true,
                  child: GestureDetector(
                    key: const Key('scanner-open-settings'),
                    onTap: () => unawaited(AppSettings.openAppSettings()),
                    child: Container(
                      height: 50,
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: palette.accentDeep,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        l10n?.openSettings ?? 'Open Settings',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: palette.onAccent,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundTile extends StatelessWidget {
  final AppIconData icon;
  final String semanticLabel;
  final VoidCallback onTap;
  final bool selected;

  const _RoundTile({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: selected
                ? palette.accentDeep
                : palette.card.withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(12),
          ),
          child: AppIcon(
            icon,
            size: 21,
            color: selected ? palette.onAccent : palette.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// Dims everything outside [window], draws rounded corner brackets around it
/// and a scan line that sweeps from top ([progress] 0) to bottom (1).
class _ViewfinderPainter extends CustomPainter {
  final Rect window;
  final Color shade;
  final Color frame;
  final Color line;
  final double progress;

  const _ViewfinderPainter({
    required this.window,
    required this.shade,
    required this.frame,
    required this.line,
    required this.progress,
  });

  static const double _radius = 18;
  static const double _arm = 28;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = RRect.fromRectAndRadius(
      window,
      const Radius.circular(_radius),
    );
    final dim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(hole);
    canvas.drawPath(dim, Paint()..color = shade);

    final stroke = Paint()
      ..color = frame
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final l = window.left, t = window.top, r = window.right, b = window.bottom;
    const rad = _radius, arm = _arm;
    final corners = Path()
      // Top left.
      ..moveTo(l, t + arm)
      ..lineTo(l, t + rad)
      ..arcToPoint(Offset(l + rad, t), radius: const Radius.circular(rad))
      ..lineTo(l + arm, t)
      // Top right.
      ..moveTo(r - arm, t)
      ..lineTo(r - rad, t)
      ..arcToPoint(Offset(r, t + rad), radius: const Radius.circular(rad))
      ..lineTo(r, t + arm)
      // Bottom right.
      ..moveTo(r, b - arm)
      ..lineTo(r, b - rad)
      ..arcToPoint(Offset(r - rad, b), radius: const Radius.circular(rad))
      ..lineTo(r - arm, b)
      // Bottom left.
      ..moveTo(l + arm, b)
      ..lineTo(l + rad, b)
      ..arcToPoint(Offset(l, b - rad), radius: const Radius.circular(rad))
      ..lineTo(l, b - arm);
    canvas.drawPath(corners, stroke);

    final inset = 14.0;
    final y = t + inset + (b - t - inset * 2) * progress;
    canvas.drawLine(
      Offset(l + inset, y),
      Offset(r - inset, y),
      Paint()
        ..color = line.withValues(alpha: 0.85)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _ViewfinderPainter old) =>
      old.window != window ||
      old.shade != shade ||
      old.frame != frame ||
      old.line != line ||
      old.progress != progress;
}
