import 'dart:async';

import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/billora_palette.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/glass/glass_surface.dart';
import '../../../core/widgets/pressable.dart';
import '../application/billing_controllers.dart';

/// Capture photos of the counter → checkout. Each photo is sent to YOLOv8 as
/// soon as it's taken; its thumbnail shows when the result is in.
///
/// The [CameraController] is owned by this `State`, not by Riverpod: it's a
/// native resource whose lifetime must follow the widget *and* the app
/// lifecycle (released when the app is backgrounded or another route
/// covers the camera, re-acquired on return).
class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key});

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen>
    with WidgetsBindingObserver {
  CameraController? _camera;
  Object? _cameraError;
  bool _coveredByRoute = false;

  /// The permission prompt sends the app inactive → resumed while the first
  /// `initialize()` is still in flight; this prevents a second, racing init.
  bool _initializing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _camera?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _releaseCamera();
    } else if (state == AppLifecycleState.resumed &&
        _camera == null &&
        !_coveredByRoute) {
      _initCamera();
    }
  }

  Future<void> _initCamera() async {
    if (_initializing) return;
    _initializing = true;
    setState(() => _cameraError = null);
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw CameraException('NoCamera', 'No camera found on this device.');
      }
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      // `medium` (~720×480) rather than `high`: the server runs YOLOv8 at
      // imgsz=480, so extra pixels are downscaled away after costing upload
      // time on shop Wi-Fi.
      final controller =
          CameraController(back, ResolutionPreset.medium, enableAudio: false);
      await controller.initialize();
      if (!mounted || _coveredByRoute) {
        await controller.dispose();
        return;
      }
      setState(() => _camera = controller);
    } catch (e) {
      if (mounted) setState(() => _cameraError = e);
    } finally {
      _initializing = false;
    }
  }

  void _releaseCamera() {
    final camera = _camera;
    if (camera == null) return;
    setState(() => _camera = null);
    camera.dispose();
  }

  Future<void> _capture() async {
    final camera = _camera;
    if (camera == null ||
        !camera.value.isInitialized ||
        camera.value.isTakingPicture) return;
    try {
      final photo = await camera.takePicture();
      unawaited(HapticFeedback.lightImpact());
      ref.read(scanControllerProvider.notifier).addPhoto(photo);
    } on CameraException catch (e) {
      if (mounted) setState(() => _cameraError = e);
    }
  }

  Future<void> _detect() async {
    final ok = await ref.read(scanControllerProvider.notifier).detect();
    if (ok && mounted) await _openCheckout();
  }

  Future<void> _openCheckout({bool manual = false}) async {
    if (manual) ref.read(cartControllerProvider.notifier).clear();
    _coveredByRoute = true;
    _releaseCamera();
    await context.push(Routes.checkout);
    _coveredByRoute = false;
    if (mounted) await _initCamera();
  }

  @override
  Widget build(BuildContext context) {
    final scan = ref.watch(scanControllerProvider);
    final p = context.palette;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            _Preview(
                camera: _camera, error: _cameraError, onRetry: _initCamera),
            // Top bar
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(Space.l),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Row(
                    children: [
                      GlassSurface(
                        blur: true,
                        borderRadius: BorderRadius.circular(Radii.pill),
                        shadow: false,
                        child: IconButton(
                          tooltip: 'Close scanner',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => context.pop(),
                        ),
                      ),
                      const Spacer(),
                      GlassSurface(
                        blur: true,
                        borderRadius: BorderRadius.circular(Radii.pill),
                        shadow: false,
                        padding: const EdgeInsets.symmetric(
                            horizontal: Space.l, vertical: Space.m),
                        child: Text(
                          scan.photos.isEmpty
                              ? 'Photograph the items'
                              : '${scan.photos.length} photo${scan.photos.length == 1 ? '' : 's'}',
                          style: context.text.labelLarge,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Bottom controls
            Align(
              alignment: Alignment.bottomCenter,
              child: SafeArea(
                minimum: const EdgeInsets.all(Space.l),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: GlassSurface(
                    blur: true,
                    borderRadius: BorderRadius.circular(Radii.xl),
                    padding: const EdgeInsets.all(Space.l),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (scan.visibleError case final error?) ...[
                          _ErrorBanner(message: messageFor(error)),
                          const SizedBox(height: Space.m),
                        ],
                        if (scan.photos.isNotEmpty) ...[
                          _Thumbnails(
                              photos: scan.photos, enabled: !scan.isDetecting),
                          const SizedBox(height: Space.l),
                        ],
                        if (scan.isDetecting)
                          _DetectingIndicator(count: scan.identifyingCount)
                        else
                          Row(
                            children: [
                              Expanded(
                                child: TextButton(
                                  onPressed: () => _openCheckout(manual: true),
                                  child: const Text('Bill manually',
                                      textAlign: TextAlign.center),
                                ),
                              ),
                              _Shutter(
                                  onPressed: _camera == null ? null : _capture),
                              Expanded(
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: p.violet,
                                      foregroundColor: Colors.white),
                                  onPressed:
                                      scan.photos.isEmpty ? null : _detect,
                                  child: const Text('Continue'),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview(
      {required this.camera, required this.error, required this.onRetry});

  final CameraController? camera;
  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      final denied = error is CameraException &&
          (error as CameraException).code.startsWith('CameraAccess');
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Space.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography_outlined,
                  color: Colors.white70, size: 48),
              const SizedBox(height: Space.l),
              Text(
                denied
                    ? 'Camera access is off. Allow it in Settings, or bill manually.'
                    : 'The camera couldn\'t start. You can still bill manually.',
                textAlign: TextAlign.center,
                style: context.text.bodyLarge?.copyWith(color: Colors.white),
              ),
              const SizedBox(height: Space.l),
              OutlinedButton(
                  onPressed: onRetry, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
    final c = camera;
    if (c == null || !c.value.isInitialized) {
      return const Center(
          child: CircularProgressIndicator(color: Colors.white70));
    }
    final size = c.value.previewSize;
    // Preview sizes are reported in landscape; swap for portrait and cover.
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: size?.height ?? 1,
          height: size?.width ?? 1,
          child: CameraPreview(c),
        ),
      ),
    );
  }
}

class _Shutter extends StatelessWidget {
  const _Shutter({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: 'Take photo',
      excludeSemantics: true,
      child: Pressable(
        scale: 0.9,
        child: GestureDetector(
          onTap: onPressed,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: Space.l),
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 4),
            ),
            padding: const EdgeInsets.all(4),
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: onPressed == null ? Colors.white38 : Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Thumbnails extends ConsumerWidget {
  const _Thumbnails({required this.photos, required this.enabled});

  final List<ScanPhoto> photos;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      height: 64,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: photos.length,
        separatorBuilder: (_, __) => const SizedBox(width: Space.s),
        itemBuilder: (context, i) => Stack(
          clipBehavior: Clip.none,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(Radii.s),
              // Decode at thumbnail size: a 720p JPEG decoded at full size
              // costs ~1.3 MB of image cache per thumbnail.
              child: Image.file(File(photos[i].file.path),
                  width: 64, height: 64, fit: BoxFit.cover, cacheWidth: 192),
            ),
            Positioned(
              left: Space.xs,
              bottom: Space.xs,
              child: _PhotoStatus(photo: photos[i], number: i + 1),
            ),
            if (enabled)
              Positioned(
                top: -8,
                right: -8,
                child: IconButton.filledTonal(
                  tooltip: 'Remove photo ${i + 1}',
                  visualDensity: VisualDensity.compact,
                  iconSize: 14,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => ref
                      .read(scanControllerProvider.notifier)
                      .removePhoto(photos[i].id),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Badge on a thumbnail: a spinner while the photo is being identified, then
/// the number of items found, or an error icon.
class _PhotoStatus extends StatelessWidget {
  const _PhotoStatus({required this.photo, required this.number});

  final ScanPhoto photo;
  final int number;

  @override
  Widget build(BuildContext context) {
    final found = photo.result?.totalObjects ?? 0;
    final (String label, Widget child) = switch (photo) {
      ScanPhoto(isIdentifying: true) => (
          'Photo $number: identifying',
          const SizedBox.square(
            dimension: 14,
            child:
                CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
          ),
        ),
      ScanPhoto(error: _?) => (
          'Photo $number: failed',
          const Icon(Icons.error_outline_rounded,
              color: Colors.white, size: 16),
        ),
      _ => (
          'Photo $number: $found item${found == 1 ? '' : 's'} found',
          Text(
            '$found',
            style: context.text.labelLarge?.copyWith(color: Colors.white),
          ),
        ),
    };
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Container(
        height: 24,
        constraints: const BoxConstraints(minWidth: 24),
        padding: const EdgeInsets.symmetric(horizontal: Space.xs),
        decoration: BoxDecoration(
          color: Colors.black87,
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
        child: Center(widthFactor: 1, child: child),
      ),
    );
  }
}

class _DetectingIndicator extends StatelessWidget {
  const _DetectingIndicator({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.m),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(
                  strokeWidth: 2.4, color: context.palette.violet),
            ),
            const SizedBox(width: Space.m),
            Flexible(
              child: Text(
                count == 0
                    ? 'Preparing the bill…'
                    : 'Identifying items in $count photo${count == 1 ? '' : 's'}…',
                style: context.text.titleMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final coral = context.palette.coral;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(Space.m),
        decoration: BoxDecoration(
          color: coral.withOpacity(0.12),
          borderRadius: BorderRadius.circular(Radii.s),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, color: coral, size: 20),
            const SizedBox(width: Space.m),
            Expanded(child: Text(message, style: context.text.bodyMedium)),
          ],
        ),
      ),
    );
  }
}
