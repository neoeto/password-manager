import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';

/// Returns whether camera-based QR scanning is supported on the current platform.
///
/// `mobile_scanner` supports Android, iOS, and macOS (and web), while Windows
/// desktop relies on pasting `otpauth://` / `otpauth-migration://` URIs or Base32 keys.
bool isQrCameraSupported() {
  if (kIsWeb) return false;
  return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
}

/// Opens the camera QR scanner and returns the scanned raw QR string if detected.
Future<String?> scanTotpQrCode(BuildContext context) {
  return Navigator.of(context).push<String>(
    MaterialPageRoute<String>(
      builder: (_) => const QrScannerScreen(),
    ),
  );
}

class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({super.key});

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen>
    with WidgetsBindingObserver {
  MobileScannerController? _controller;
  var _handled = false;

  @override
  void initState() {
    super.initState();
    if (isQrCameraSupported()) {
      _controller = MobileScannerController(
        autoStart: true,
        detectionSpeed: DetectionSpeed.noDuplicates,
        formats: const [BarcodeFormat.qrCode],
      );
      WidgetsBinding.instance.addObserver(this);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        unawaited(controller.stop());
      case AppLifecycleState.resumed:
        unawaited(controller.start());
    }
  }

  @override
  void dispose() {
    if (_controller != null) {
      WidgetsBinding.instance.removeObserver(this);
      unawaited(_controller!.dispose());
    }
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw != null && raw.isNotEmpty) {
        _handled = true;
        if (mounted) {
          Navigator.of(context).pop(raw);
        }
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = AppTheme.colorsOf(context);
    final controller = _controller;

    if (controller == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l.totpScannerTitle)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.qr_code_scanner, size: 52, color: colors.muted),
                const SizedBox(height: 16),
                Text(
                  l.totpScannerUnavailable,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.72),
        foregroundColor: Colors.white,
        title: Text(l.totpScannerTitle),
        actions: [
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: controller,
            builder: (context, state, _) {
              final hasTorch = state.torchState != TorchState.unavailable;
              final hasMultipleCameras = (state.availableCameras ?? 0) > 1;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasTorch)
                    IconButton(
                      onPressed: controller.toggleTorch,
                      icon: Icon(
                        state.torchState == TorchState.on
                            ? Icons.flash_on_rounded
                            : Icons.flash_off_rounded,
                        color: state.torchState == TorchState.on
                            ? colors.warning
                            : Colors.white,
                      ),
                    ),
                  if (hasMultipleCameras)
                    IconButton(
                      onPressed: controller.switchCamera,
                      icon: const Icon(
                        Icons.cameraswitch_rounded,
                        color: Colors.white,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
      body: MobileScanner(
        controller: controller,
        onDetect: _onDetect,
        errorBuilder: (context, error) {
          final isPermission =
              error.errorCode == MobileScannerErrorCode.permissionDenied;
          return ColoredBox(
            color: colors.background,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isPermission
                          ? Icons.no_photography_outlined
                          : Icons.videocam_off_outlined,
                      size: 52,
                      color: colors.error,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      isPermission
                          ? l.totpScannerPermissionDenied
                          : l.totpScannerUnavailable,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
        overlayBuilder: (context, constraints) {
          final side = (constraints.biggest.shortestSide * 0.65).clamp(
            180.0,
            280.0,
          );
          final cutout = Rect.fromCenter(
            center: constraints.biggest.center(const Offset(0, -24)),
            width: side,
            height: side,
          );
          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _ScannerOverlayPainter(
                    cutout: cutout,
                    accentColor: colors.primary,
                  ),
                ),
              ),
              Positioned(
                left: 24,
                right: 24,
                top: cutout.bottom + 24,
                child: Text(
                  l.totpScannerHint,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ScannerOverlayPainter extends CustomPainter {
  const _ScannerOverlayPainter({
    required this.cutout,
    required this.accentColor,
  });

  final Rect cutout;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final fullPath = Path()..addRect(Offset.zero & size);
    final holePath = Path()
      ..addRRect(RRect.fromRectAndRadius(cutout, const Radius.circular(18)));
    final overlayPath = Path.combine(
      PathOperation.difference,
      fullPath,
      holePath,
    );

    canvas.drawPath(
      overlayPath,
      Paint()..color = Colors.black.withValues(alpha: 0.56),
    );

    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(cutout, const Radius.circular(18)),
      borderPaint,
    );

    const cornerLength = 26.0;
    const radius = 16.0;
    final cornerPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(cutout.left, cutout.top + cornerLength)
        ..lineTo(cutout.left, cutout.top + radius)
        ..quadraticBezierTo(
          cutout.left,
          cutout.top,
          cutout.left + radius,
          cutout.top,
        )
        ..lineTo(cutout.left + cornerLength, cutout.top),
      cornerPaint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(cutout.right - cornerLength, cutout.top)
        ..lineTo(cutout.right - radius, cutout.top)
        ..quadraticBezierTo(
          cutout.right,
          cutout.top,
          cutout.right,
          cutout.top + radius,
        )
        ..lineTo(cutout.right, cutout.top + cornerLength),
      cornerPaint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(cutout.left, cutout.bottom - cornerLength)
        ..lineTo(cutout.left, cutout.bottom - radius)
        ..quadraticBezierTo(
          cutout.left,
          cutout.bottom,
          cutout.left + radius,
          cutout.bottom,
        )
        ..lineTo(cutout.left + cornerLength, cutout.bottom),
      cornerPaint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(cutout.right - cornerLength, cutout.bottom)
        ..lineTo(cutout.right - radius, cutout.bottom)
        ..quadraticBezierTo(
          cutout.right,
          cutout.bottom,
          cutout.right,
          cutout.bottom - radius,
        )
        ..lineTo(cutout.right, cutout.bottom - cornerLength),
      cornerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ScannerOverlayPainter oldDelegate) {
    return oldDelegate.cutout != cutout ||
        oldDelegate.accentColor != accentColor;
  }
}
