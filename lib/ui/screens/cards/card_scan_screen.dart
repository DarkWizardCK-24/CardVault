import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cardvault/core/core.dart';
import 'package:cardvault/ui/widgets/widgets.dart';

/// Opens the scanner and returns what was read, or null.
Future<CardScanResult?> scanCard(BuildContext context) =>
    Navigator.push<CardScanResult>(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => const CardScanScreen()));

/// Camera view with a card-shaped guide. One tap takes a still that is read on-device
/// (ML Kit on Android, Apple Vision on iOS) and deleted straight away.
class CardScanScreen extends StatefulWidget {
  const CardScanScreen({super.key});
  @override
  State<CardScanScreen> createState() => _CardScanState();
}

class _CardScanState extends State<CardScanScreen> with WidgetsBindingObserver {
  CameraController? _cam;
  String? _error;
  bool _busy = false, _torch = false;
  CardScanResult? _found;
  String _hint = 'Fit the front of the card inside the frame';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cam?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final c = _cam;
    if (c == null || !c.value.isInitialized) return;
    if (s == AppLifecycleState.inactive || s == AppLifecycleState.paused) {
      c.dispose();
      _cam = null;
    } else if (s == AppLifecycleState.resumed) {
      _start();
    }
  }

  Future<void> _start() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) return setState(() => _error = 'No camera found on this device.');
      final back = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cams.first);
      final c = CameraController(back, ResolutionPreset.veryHigh, enableAudio: false);
      await c.initialize();
      await c.setFlashMode(FlashMode.off);
      try {
        await c.setFocusMode(FocusMode.auto);
      } catch (_) {}
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _cam = c);
    } on CameraException catch (e) {
      setState(() => _error = e.code.contains('Access') || e.code.contains('ermission')
          ? 'Camera access is off. Allow it for CardVault in Settings, or type the details instead.'
          : 'The camera could not start (${e.description ?? e.code}).');
    }
  }

  Future<void> _toggleTorch() async {
    final c = _cam;
    if (c == null) return;
    try {
      await c.setFlashMode(_torch ? FlashMode.off : FlashMode.torch);
      setState(() => _torch = !_torch);
    } catch (_) {}
  }

  Future<void> _capture() async {
    final c = _cam;
    if (c == null || _busy || c.value.isTakingPicture) return;
    HapticFeedback.selectionClick();
    setState(() {
      _busy = true;
      _hint = 'Reading…';
    });
    File? shot;
    try {
      final x = await c.takePicture();
      shot = File(x.path);
      final text = await CardOcr.recognize(x.path);
      final r = CardTextParser.parse(text);
      if (!mounted) return;
      if (r.hasNumber) {
        HapticFeedback.mediumImpact();
        setState(() => _found = r);
      } else {
        HapticFeedback.heavyImpact();
        setState(() => _hint = 'Couldn’t read a valid number — hold steady, avoid glare and try again');
      }
    } catch (_) {
      if (mounted) setState(() => _hint = 'Scan failed — try again');
    } finally {
      try {
        await shot?.delete(); // never keep the photo
      } catch (_) {}
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _cam;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(fit: StackFit.expand, children: [
        if (c != null && c.value.isInitialized)
          ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: c.value.previewSize?.height ?? 1080,
                height: c.value.previewSize?.width ?? 1920,
                child: CameraPreview(c),
              ),
            ),
          ),
        if (_error == null) const IgnorePointer(child: CustomPaint(painter: _FramePainter())),
        SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(children: [
                IconPill(Icons.close_rounded, () => Navigator.pop(context), tooltip: 'Close'),
                const Spacer(),
                Text('Scan card', style: T.h2),
                const Spacer(),
                IconPill(_torch ? Icons.flashlight_off_rounded : Icons.flashlight_on_rounded, _toggleTorch, tooltip: 'Torch', active: _torch),
              ]),
            ),
            const Spacer(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Glass(child: Column(children: [
                  const Icon(Icons.no_photography_outlined, color: C.warn, size: 36),
                  const SizedBox(height: 10),
                  Text(_error!, style: T.body, textAlign: TextAlign.center),
                ])),
              )
            else if (_found != null)
              _ResultPanel(_found!, onUse: () => Navigator.pop(context, _found), onRetry: () => setState(() {
                    _found = null;
                    _hint = 'Fit the front of the card inside the frame';
                  }))
            else ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Text(_hint, style: T.body.copyWith(color: Colors.white), textAlign: TextAlign.center),
              ),
              const SizedBox(height: 22),
              GestureDetector(
                onTap: _capture,
                child: Container(
                  width: 78, height: 78,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4)),
                  padding: const EdgeInsets.all(5),
                  child: Container(
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: C.goldGradient),
                    child: _busy
                        ? const Padding(padding: EdgeInsets.all(22), child: CircularProgressIndicator(strokeWidth: 2.5, color: C.obsidian))
                        : const Icon(Icons.document_scanner_rounded, color: C.obsidian, size: 28),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Text('Read on this device · the photo is deleted immediately', style: T.caption.copyWith(color: Colors.white70), textAlign: TextAlign.center),
              ),
              const SizedBox(height: 28),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _ResultPanel extends StatelessWidget {
  final CardScanResult r;
  final VoidCallback onUse, onRetry;
  const _ResultPanel(this.r, {required this.onUse, required this.onRetry});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Glass(
          tint: [C.charcoal.withValues(alpha: .92), C.obsidian.withValues(alpha: .92)],
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Icon(Icons.verified_rounded, color: C.good, size: 20),
              const SizedBox(width: 8),
              Text('Card read · checksum valid', style: T.h3.copyWith(color: C.good)),
            ]),
            const SizedBox(height: 12),
            Text(groupNumber(r.number), style: T.num(20).copyWith(letterSpacing: 1.4)),
            const SizedBox(height: 8),
            Wrap(spacing: 16, runSpacing: 6, children: [
              _kv('Expiry', r.expMonth == null ? 'Not found' : '${r.expMonth.toString().padLeft(2, '0')}/${r.expYear! % 100}'),
              _kv('Name', r.holder.isEmpty ? 'Not found' : r.holder),
            ]),
            const SizedBox(height: 12),
            Text('Check the digits before saving — CVV and PIN are never scanned.', style: T.caption),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: GoldButton('Rescan', outline: true, onTap: onRetry)),
              const SizedBox(width: 10),
              Expanded(child: GoldButton('Use details', icon: Icons.check_rounded, onTap: onUse)),
            ]),
          ]),
        ).animate().fadeIn(duration: 250.ms).slideY(begin: .15, end: 0),
      );

  Widget _kv(String k, String v) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(k.toUpperCase(), style: T.caption.copyWith(color: C.gold, fontSize: 10.5)),
        Text(v, style: T.body),
      ]);
}

/// Darkens everything outside a credit-card-shaped window.
class _FramePainter extends CustomPainter {
  const _FramePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final w = (size.width * .86).clamp(0, 520).toDouble();
    final h = w / 1.586; // ID-1 card ratio
    final rect = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(size.width / 2, size.height * .42), width: w, height: h), const Radius.circular(18));
    final outside = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(rect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(outside, Paint()..color = Colors.black.withValues(alpha: .58));
    canvas.drawRRect(rect, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = C.gold);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
