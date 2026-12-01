import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api_client.dart';
import '../core/config.dart';
import '../core/platform_info.dart';
import '../core/theme.dart';
import '../core/validators.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import '../widgets/transitions.dart';
import 'result_screen.dart';
import 'scan_screen.dart';

/// Farmers: grade copra. Phones get "Scan Copra" (live camera) AND "Upload Photo";
/// PCs and laptops get "Upload Photo" only. Both go to the same grading API.
///
/// The request runs two server stages: copra detection first, quality grading second.
/// The redesign keeps that honesty: the progress strip reflects the real request
/// lifecycle, and a rejected photo is never graded or saved as history.
class UploadScreen extends ConsumerStatefulWidget {
  const UploadScreen({super.key});

  @override
  ConsumerState<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends ConsumerState<UploadScreen> {
  final _picker = ImagePicker();
  Uint8List? _bytes;
  String? _kind; // 'jpg' or 'png'
  String? _fileName;
  String? _error;
  bool _busy = false;
  String _stage = 'Checking image for copra...';
  Timer? _stageTimer;

  @override
  void dispose() {
    _stageTimer?.cancel();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() => _error = null);
    try {
      // On a phone this opens the gallery / file picker, on a PC the file chooser.
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 90,
      );
      if (file == null) return; // the user cancelled
      final bytes = await file.readAsBytes();
      final kind = detectImageKind(bytes);
      if (kind == null) {
        setState(() => _error = 'Please choose a JPG or PNG photo.');
        return;
      }
      if (bytes.length > AppConfig.maxImageBytes) {
        setState(
          () => _error =
              'That photo is too large (max 5 MB). Please choose a smaller one.',
        );
        return;
      }
      setState(() {
        _bytes = bytes;
        _kind = kind;
        _fileName = file.name;
      });
    } catch (_) {
      setState(() => _error = 'Could not open the photo. Please try again.');
    }
  }

  void _openScanner() {
    setState(() => _error = null);
    Navigator.of(context).push(
      kopraPageRoute(const ScanScreen(), style: KopraRouteStyle.slideUp),
    );
  }

  void _clear() => setState(() {
        _bytes = null;
        _kind = null;
        _fileName = null;
        _error = null;
      });

  Future<void> _grade() async {
    final bytes = _bytes;
    final kind = _kind;
    if (bytes == null || kind == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _stage = 'Checking image for copra...';
    });
    // The server runs two stages in one request: copra detection, then quality grading.
    // This only changes the message so the user knows what is happening.
    _stageTimer?.cancel();
    _stageTimer = Timer(const Duration(milliseconds: 2500), () {
      if (mounted && _busy) setState(() => _stage = 'Grading quality...');
    });
    try {
      final grading =
          await ref.read(gradingServiceProvider).upload(bytes, kind);
      if (!mounted) return;
      setState(() {
        _bytes = null;
        _kind = null;
        _fileName = null;
      });
      await Navigator.of(context).push(
        kopraPageRoute(
          ResultScreen(
            gradingId: grading.id,
            againLabel: 'Upload Another Photo',
          ),
          style: KopraRouteStyle.fade,
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).message);
    } finally {
      _stageTimer?.cancel();
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _notCopra => (_error ?? '').startsWith('Copra Not Detected!');

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 860;
        final compact = constraints.maxWidth < 600;
        final isBuyer = ref.watch(authProvider).user?.isBuyer ?? false;
        final pagePadding = compact ? 16.0 : 28.0;

        final workspace = _PhotoWorkspace(
          bytes: _bytes,
          fileName: _fileName,
          busy: _busy,
          stage: _stage,
          error: _error,
          notCopra: _notCopra,
          phone: isPhoneDevice,
          onPick: _pick,
          onScan: _openScanner,
          onClear: _clear,
          onGrade: _grade,
        );
        const guide = _GuidePanel();

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            pagePadding,
            compact ? 20 : 26,
            pagePadding,
            32,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeader(
                    eyebrow: 'A clearer look at your harvest',
                    title: 'Grade your copra',
                    subtitle: isBuyer
                        ? 'Scan or choose a photo to grade your own copra. Your '
                            'scans are private and kept separate from shared '
                            'farmer records.'
                        : 'Every photo is checked for copra before its drying '
                            'quality is graded.',
                    actions: wide
                        ? const OutlinePill(
                            label: 'One photo. Clearer quality.',
                            icon: Icons.center_focus_strong_outlined,
                          )
                        : null,
                  ),
                  _HeroCard(
                    phone: isPhoneDevice,
                    wide: wide,
                    busy: _busy,
                    onPick: _pick,
                    onScan: _openScanner,
                  ),
                  const SizedBox(height: KopraSpace.lg),
                  _ProgressStrip(
                    hasPhoto: _bytes != null,
                    busy: _busy,
                    stage: _stage,
                    failed: _error != null,
                  ),
                  const SizedBox(height: KopraSpace.xl),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 7, child: workspace),
                        const SizedBox(width: KopraSpace.xl),
                        const Expanded(flex: 5, child: guide),
                      ],
                    )
                  else ...[
                    workspace,
                    const SizedBox(height: KopraSpace.xl),
                    guide,
                  ],
                  const SizedBox(height: KopraSpace.xl),
                  const _PhotoTipsCard(),
                  const SizedBox(height: KopraSpace.xl),
                  Text(
                    'From a clearer photo to a better-informed harvest.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: KopraPalette.muted,
                        ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------------ hero card

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.phone,
    required this.wide,
    required this.busy,
    required this.onPick,
    required this.onScan,
  });

  final bool phone;
  final bool wide;
  final bool busy;
  final Future<void> Function() onPick;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final primary = FilledButton.icon(
      onPressed: busy ? null : () => onPick(),
      style: FilledButton.styleFrom(
        backgroundColor: KopraPalette.sunshine,
        foregroundColor: KopraPalette.leafDeep,
        disabledBackgroundColor: KopraPalette.sunshine.withAlpha(120),
        disabledForegroundColor: KopraPalette.leafDeep.withAlpha(150),
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KopraRadius.md),
        ),
      ),
      icon: const Icon(Icons.upload_outlined, size: 19),
      label: Text(phone ? 'Upload Photo' : 'Upload a photo'),
    );
    final secondary = OutlinedButton.icon(
      onPressed: busy ? null : onScan,
      style: OutlinedButton.styleFrom(
        foregroundColor: KopraPalette.paper,
        disabledForegroundColor: KopraPalette.paper.withAlpha(110),
        side: BorderSide(color: KopraPalette.paper.withAlpha(110)),
        minimumSize: const Size(0, 50),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KopraRadius.md),
        ),
      ),
      icon: const Icon(Icons.camera_alt_outlined, size: 19),
      label: const Text('Scan Copra'),
    );

    final buttons = phone
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              secondary,
              const SizedBox(height: KopraSpace.md),
              primary,
            ],
          )
        : Row(children: [primary]);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [KopraPalette.sidebar, KopraPalette.leafDark],
        ),
        borderRadius: BorderRadius.circular(KopraRadius.xl),
      ),
      child: Padding(
        padding: EdgeInsets.all(wide ? 30 : 24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.center_focus_strong_outlined,
                        size: 18,
                        color: KopraPalette.sunshine,
                      ),
                      SizedBox(width: KopraSpace.sm),
                      Flexible(
                        child: Text(
                          'PHOTO-BASED QUALITY GRADING',
                          style: TextStyle(
                            color: KopraPalette.paper,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: KopraSpace.lg),
                  Text(
                    'Start with one clear photo',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: KopraPalette.paper,
                          fontSize: wide ? 30 : 26,
                          height: 1.15,
                        ),
                  ),
                  const SizedBox(height: KopraSpace.md),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 470),
                    child: Text(
                      'Bring your copra into focus. Upload a photo or use your '
                      'camera to take a closer look.',
                      style: TextStyle(
                        color: KopraPalette.paper.withAlpha(205),
                        fontSize: 14.5,
                        height: 1.55,
                      ),
                    ),
                  ),
                  const SizedBox(height: KopraSpace.xl),
                  buttons,
                  const SizedBox(height: KopraSpace.lg),
                  Text(
                    'JPG or PNG · Up to 5 MB · One clear photo.',
                    style: TextStyle(
                      color: KopraPalette.paper.withAlpha(150),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            if (wide) ...[
              const SizedBox(width: KopraSpace.xl),
              const _HeroCoconut(size: 230),
            ],
          ],
        ),
      ),
    );
  }
}

/// A subtle coconut illustration with thin decorative orbit lines. It is purely
/// decorative and is hidden on smaller screens.
class _HeroCoconut extends StatelessWidget {
  const _HeroCoconut({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size.square(size),
                painter: const _OrbitPainter(),
              ),
              CopraArtwork(size: size * 0.6),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  const _OrbitPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = KopraPalette.paper.withAlpha(30);

    canvas.drawCircle(center, radius * 0.96, line);
    canvas.drawCircle(center, radius * 0.7, line);
    canvas.drawCircle(center, radius * 0.44, line);

    final gold = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..color = KopraPalette.sunshine.withAlpha(120);
    final arc = Rect.fromCircle(center: center, radius: radius * 0.82);
    canvas.drawArc(arc, -math.pi * 0.9, math.pi * 0.42, false, gold);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * 0.54),
      math.pi * 0.12,
      math.pi * 0.34,
      false,
      gold,
    );

    canvas.drawCircle(
      Offset(center.dx + radius * 0.68, center.dy - radius * 0.55),
      3,
      Paint()..color = KopraPalette.sunshine.withAlpha(190),
    );
    canvas.drawCircle(
      Offset(center.dx - radius * 0.76, center.dy + radius * 0.38),
      2,
      Paint()..color = KopraPalette.paper.withAlpha(150),
    );
  }

  @override
  bool shouldRepaint(covariant _OrbitPainter oldDelegate) => false;
}

// ------------------------------------------------------------ progress strip

class _ProgressStrip extends StatelessWidget {
  const _ProgressStrip({
    required this.hasPhoto,
    required this.busy,
    required this.stage,
    required this.failed,
  });

  final bool hasPhoto;
  final bool busy;
  final String stage;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    // Only the photo choice is known to be complete. Sentinel stages stay
    // "active" until the server actually answers; nothing is marked complete
    // from a timer or an optimistic assumption.
    final active =
        busy ? (stage.startsWith('Grading') ? 2 : 1) : (hasPhoto ? 1 : 0);
    const labels = ['Choose photo', 'Copra check', 'Drying grade'];

    return Semantics(
      label: 'Step ${active + 1} of 3: ${labels[active]}. '
          '${hasPhoto ? 'A photo is selected.' : 'No photo selected yet.'}',
      child: SurfaceCard(
        color: KopraPalette.warmPaper,
        borderColor: KopraPalette.oliveLine,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _StripStep(
                number: '01',
                label: labels[0],
                done: hasPhoto,
                active: active == 0,
                failed: false,
              ),
            ),
            const _StripConnector(),
            Expanded(
              child: _StripStep(
                number: '02',
                label: labels[1],
                done: false,
                active: active == 1,
                failed: failed && hasPhoto && !busy,
              ),
            ),
            const _StripConnector(),
            Expanded(
              child: _StripStep(
                number: '03',
                label: labels[2],
                done: false,
                active: active == 2,
                failed: false,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StripConnector extends StatelessWidget {
  const _StripConnector();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
      child: Container(
        width: 14,
        height: 1,
        color: KopraPalette.oliveLine,
      ),
    );
  }
}

class _StripStep extends StatelessWidget {
  const _StripStep({
    required this.number,
    required this.label,
    required this.done,
    required this.active,
    required this.failed,
  });

  final String number;
  final String label;
  final bool done;
  final bool active;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final color = failed
        ? KopraPalette.danger
        : (done || active ? KopraPalette.leaf : KopraPalette.muted);
    final filled = done || active;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: filled ? color : KopraPalette.exampleTint,
            shape: BoxShape.circle,
            border: Border.all(
              color: filled ? color : KopraPalette.oliveLine,
            ),
          ),
          child: done
              ? const Icon(
                  Icons.check_rounded,
                  size: 15,
                  color: KopraPalette.paper,
                )
              : Text(
                  number,
                  style: TextStyle(
                    color: filled ? KopraPalette.paper : KopraPalette.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontSize: 12,
            height: 1.25,
            fontWeight: filled ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------ photo workspace

class _PhotoWorkspace extends StatelessWidget {
  const _PhotoWorkspace({
    required this.bytes,
    required this.fileName,
    required this.busy,
    required this.stage,
    required this.error,
    required this.notCopra,
    required this.phone,
    required this.onPick,
    required this.onScan,
    required this.onClear,
    required this.onGrade,
  });

  final Uint8List? bytes;
  final String? fileName;
  final bool busy;
  final String stage;
  final String? error;
  final bool notCopra;
  final bool phone;
  final Future<void> Function() onPick;
  final VoidCallback onScan;
  final VoidCallback onClear;
  final Future<void> Function() onGrade;

  ({String label, Color color, IconData icon}) get _status {
    if (busy) {
      return stage.startsWith('Grading')
          ? (
              label: 'Grading quality',
              color: KopraPalette.amber,
              icon: Icons.hourglass_top_rounded,
            )
          : (
              label: 'Checking for copra',
              color: KopraPalette.amber,
              icon: Icons.hourglass_top_rounded,
            );
    }
    if (error != null) {
      return (
        label: 'Needs attention',
        color: KopraPalette.danger,
        icon: Icons.error_outline,
      );
    }
    if (bytes != null) {
      return (
        label: 'Photo selected',
        color: KopraPalette.leaf,
        icon: Icons.check_circle_outline,
      );
    }
    return (
      label: 'Ready when you are',
      color: KopraPalette.muted,
      icon: Icons.circle_outlined,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = bytes != null;
    final status = _status;

    return SurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: KopraSpace.md,
            runSpacing: KopraSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Your photo workspace',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              StatusPill(
                label: status.label,
                color: status.color,
                icon: status.icon,
              ),
            ],
          ),
          const SizedBox(height: KopraSpace.lg),
          _PhotoPreview(
            bytes: bytes,
            busy: busy,
            onChooseAnother: onClear,
          ),
          if (hasPhoto && (fileName ?? '').isNotEmpty) ...[
            const SizedBox(height: KopraSpace.md),
            _FileRow(
              fileName: fileName ?? 'Selected photo',
              busy: busy,
              onRemove: onClear,
            ),
          ],
          const SizedBox(height: KopraSpace.md),
          const _PrivacyNote(),
          if (error != null) ...[
            const SizedBox(height: KopraSpace.lg),
            if (notCopra)
              _DetectionErrorCard(
                message: error ?? '',
                onChooseAnother: busy ? null : onClear,
              )
            else
              ErrorBanner(error ?? ''),
          ],
          if (busy) ...[
            const SizedBox(height: KopraSpace.lg),
            _StageProgress(stage: stage),
          ],
          if (hasPhoto) ...[
            const SizedBox(height: KopraSpace.lg),
            FilledButton.icon(
              onPressed: busy ? null : () => onGrade(),
              style: FilledButton.styleFrom(
                backgroundColor: KopraPalette.leaf,
                foregroundColor: KopraPalette.paper,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(KopraRadius.md),
                ),
              ),
              icon: busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: KopraPalette.paper,
                      ),
                    )
                  : const Icon(Icons.analytics_outlined, size: 19),
              label: Text(
                busy
                    ? (stage.startsWith('Checking')
                        ? 'Checking for copra…'
                        : 'Grading quality…')
                    : 'Grade this copra',
              ),
            ),
            const SizedBox(height: KopraSpace.md),
            OutlinedButton.icon(
              onPressed: busy ? null : onClear,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(KopraRadius.md),
                ),
              ),
              icon: const Icon(Icons.swap_horiz_rounded, size: 19),
              label: const Text('Choose another photo'),
            ),
          ] else ...[
            const SizedBox(height: KopraSpace.md),
            if (phone) ...[
              OutlinedButton.icon(
                onPressed: busy ? null : onScan,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KopraRadius.md),
                  ),
                ),
                icon: const Icon(Icons.camera_alt_outlined, size: 19),
                label: const Text('Scan Copra'),
              ),
              const SizedBox(height: KopraSpace.sm),
            ],
            TextButton.icon(
              onPressed: busy ? null : () => onPick(),
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                foregroundColor: KopraPalette.leaf,
              ),
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 19),
              label: const Text('Choose a photo'),
            ),
          ],
        ],
      ),
    );
  }
}

class _PhotoPreview extends StatelessWidget {
  const _PhotoPreview({
    required this.bytes,
    required this.busy,
    required this.onChooseAnother,
  });

  final Uint8List? bytes;
  final bool busy;
  final VoidCallback onChooseAnother;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = (constraints.maxWidth * 0.64).clamp(220.0, 330.0);
        final content = bytes == null
            ? _EmptyPreview(height: height)
            : Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(
                    bytes!,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    semanticLabel: 'Selected copra photo preview',
                    errorBuilder: (_, __, ___) => _ImageFailure(
                      onChooseAnother: busy ? null : onChooseAnother,
                    ),
                  ),
                  if (busy)
                    ColoredBox(
                      color: KopraPalette.scanScrim.withAlpha(130),
                      child: const Center(
                        child: SizedBox(
                          height: 30,
                          width: 30,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.6,
                            color: KopraPalette.paper,
                          ),
                        ),
                      ),
                    ),
                ],
              );

        return SizedBox(
          height: height,
          child: _DashedFrame(
            radius: KopraRadius.lg,
            color: bytes == null
                ? KopraPalette.strongLine
                : KopraPalette.oliveLine,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(KopraRadius.lg - 2),
              child: ColoredBox(
                color: bytes == null
                    ? KopraPalette.exampleTint
                    : KopraPalette.canvas,
                child: content,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EmptyPreview extends StatelessWidget {
  const _EmptyPreview({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final compact = height < 300;
    final artwork = compact ? 56.0 : 100.0;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CopraArtwork(size: artwork),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: KopraPalette.paper.withAlpha(200),
              borderRadius: BorderRadius.circular(KopraRadius.pill),
            ),
            child: const Text(
              'Illustrative example',
              style: TextStyle(
                color: KopraPalette.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Your next grade starts here',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 2),
          Text(
            'Choose a photo to see it in this workspace.',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  height: 1.4,
                ),
          ),
        ],
      ),
    );
  }
}

class _ImageFailure extends StatelessWidget {
  const _ImageFailure({required this.onChooseAnother});

  final VoidCallback? onChooseAnother;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(KopraSpace.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.broken_image_outlined,
              size: 30,
              color: KopraPalette.muted,
            ),
            const SizedBox(height: KopraSpace.sm),
            Text(
              'This photo could not be displayed. Please choose another one.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (onChooseAnother != null) ...[
              const SizedBox(height: KopraSpace.sm),
              TextButton(
                onPressed: onChooseAnother,
                child: const Text('Choose another photo'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.fileName,
    required this.busy,
    required this.onRemove,
  });

  final String fileName;
  final bool busy;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: KopraPalette.canvas,
        borderRadius: BorderRadius.circular(KopraRadius.md),
        border: Border.all(color: KopraPalette.line),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.image_outlined,
            size: 18,
            color: KopraPalette.leaf,
          ),
          const SizedBox(width: KopraSpace.sm),
          Expanded(
            child: Text(
              fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          IconButton(
            tooltip: 'Remove photo',
            onPressed: busy ? null : onRemove,
            style: IconButton.styleFrom(
              minimumSize: const Size(44, 44),
              foregroundColor: KopraPalette.muted,
            ),
            icon: const Icon(Icons.close, size: 19),
          ),
        ],
      ),
    );
  }
}

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.lock_outline,
          size: 16,
          color: KopraPalette.muted,
        ),
        const SizedBox(width: KopraSpace.sm),
        Expanded(
          child: Text(
            'Your photo stays in this preview until you choose to grade it. '
            'Grading sends it to KopraGrade for copra checking and quality '
            'analysis, and the result is saved to your history.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: KopraPalette.muted,
                ),
          ),
        ),
      ],
    );
  }
}

/// Two explicit stages, so it is clear that detection happens before grading.
class _StageProgress extends StatelessWidget {
  const _StageProgress({required this.stage});

  final String stage;

  @override
  Widget build(BuildContext context) {
    final grading = stage.startsWith('Grading');
    return Semantics(
      liveRegion: true,
      label: stage,
      child: SurfaceCard(
        color: KopraPalette.surfaceMuted,
        borderColor: KopraPalette.line,
        padding: const EdgeInsets.all(KopraSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const _StepDot(active: true),
                const SizedBox(width: KopraSpace.sm),
                const Expanded(
                  child: Text(
                    'Copra detection',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: KopraPalette.ink,
                      fontSize: 13,
                    ),
                  ),
                ),
                _StepDot(active: grading),
                const SizedBox(width: KopraSpace.sm),
                Expanded(
                  child: Text(
                    'Quality grade',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: grading ? KopraPalette.ink : KopraPalette.muted,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: KopraSpace.md),
            const LinearProgressIndicator(minHeight: 4),
            const SizedBox(height: KopraSpace.sm),
            Text(
              '$stage  Step ${grading ? '2 of 2' : '1 of 2'} · please keep this '
              'screen open.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 16,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: active ? KopraPalette.leaf : KopraPalette.line,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

/// Shown when stage 1 (copra detection) rejects the photo, with the exact API wording.
class _DetectionErrorCard extends StatelessWidget {
  const _DetectionErrorCard({required this.message, this.onChooseAnother});
  final String message;
  final VoidCallback? onChooseAnother;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(KopraSpace.lg),
        decoration: BoxDecoration(
          color: KopraPalette.dangerTint,
          borderRadius: BorderRadius.circular(KopraRadius.md),
          border: Border.all(color: KopraPalette.danger.withAlpha(80)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.no_photography_outlined, color: KopraPalette.danger),
                SizedBox(width: KopraSpace.sm),
                Expanded(
                  child: Text(
                    'That photo was not graded',
                    style: TextStyle(
                      color: KopraPalette.danger,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: KopraSpace.sm),
            Text(message, style: const TextStyle(color: KopraPalette.ink)),
            if (onChooseAnother != null) ...[
              const SizedBox(height: KopraSpace.md),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  backgroundColor: KopraPalette.danger,
                ),
                onPressed: onChooseAnother,
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: const Text('Choose another photo'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------- drying-quality guide

class _GuidePanel extends StatelessWidget {
  const _GuidePanel();

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Know your drying quality',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: KopraSpace.xs),
          Text(
            'A simple guide to the three drying grades.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: KopraPalette.muted,
                ),
          ),
          const SizedBox(height: KopraSpace.lg),
          const _GuideEntry(
            color: KopraPalette.leaf,
            tint: KopraPalette.wellDriedTint,
            title: 'Well-Dried',
            text: 'Dry, firm flesh with an even cream to light brown color.',
          ),
          const Divider(height: 26),
          const _GuideEntry(
            color: KopraPalette.amber,
            tint: KopraPalette.moderateTint,
            title: 'Moderately Dried',
            text: 'Some moisture may remain. Further drying may be needed.',
          ),
          const Divider(height: 26),
          const _GuideEntry(
            color: KopraPalette.danger,
            tint: KopraPalette.poorTint,
            title: 'Poorly Dried',
            text:
                'Visibly moist or unevenly dried flesh. More drying is needed.',
          ),
          const Divider(height: 26),
          Text(
            'A photo-based estimate, not a moisture measurement or a guarantee '
            'of selling price.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: KopraPalette.muted,
                  height: 1.5,
                ),
          ),
        ],
      ),
    );
  }
}

class _GuideEntry extends StatelessWidget {
  const _GuideEntry({
    required this.color,
    required this.tint,
    required this.title,
    required this.text,
  });

  final Color color;
  final Color tint;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: tint,
            borderRadius: BorderRadius.circular(KopraRadius.lg),
          ),
          child: Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: KopraSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 3),
              Text(
                text,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: KopraPalette.muted,
                      height: 1.5,
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ tips card

class _PhotoTipsCard extends StatelessWidget {
  const _PhotoTipsCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: KopraPalette.leafTint.withAlpha(150),
        borderRadius: BorderRadius.circular(KopraRadius.xl),
        border: Border.all(color: KopraPalette.oliveLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.wb_sunny_outlined,
                size: 20,
                color: KopraPalette.leaf,
              ),
              const SizedBox(width: KopraSpace.sm),
              Expanded(
                child: Text(
                  'A little prep. A clearer photo.',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: KopraSpace.md),
          const Wrap(
            spacing: 26,
            runSpacing: 12,
            children: [
              _CheckTip('Fill the frame'),
              _CheckTip('Use even daylight'),
              _CheckTip('Use dried copra only'),
            ],
          ),
        ],
      ),
    );
  }
}

class _CheckTip extends StatelessWidget {
  const _CheckTip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.check_rounded,
          size: 17,
          color: KopraPalette.leaf,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: KopraPalette.ink,
                ),
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------- dashed frame

class _DashedFrame extends StatelessWidget {
  const _DashedFrame({
    required this.child,
    required this.color,
    required this.radius,
  });

  final Widget child;
  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedBorderPainter(
        color: color,
        radius: radius,
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: child,
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;

    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ),
      );
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      const dash = 6.0;
      const gap = 5.0;
      while (distance < metric.length) {
        canvas.drawPath(
          metric.extractPath(
              distance, math.min(distance + dash, metric.length)),
          paint,
        );
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
