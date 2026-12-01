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

/// The screen after sign-in: a greeting, a large scan/upload card, then the
/// full grading workflow and the drying-quality guide.
///
/// Farmers: grade copra. Phones get "Scan copra" (live camera) and
/// "Upload"; PCs and laptops get "Upload a photo" only. Both go to the same
/// grading API. The request runs two server stages: copra detection first,
/// quality grading second. A rejected photo is never graded or saved.
class UploadScreen extends ConsumerStatefulWidget {
  const UploadScreen({super.key});

  @override
  ConsumerState<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends ConsumerState<UploadScreen> {
  final _picker = ImagePicker();
  Uint8List? _bytes;
  String? _kind; // 'jpg' or 'png'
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
      });
    } catch (_) {
      setState(() => _error = 'Could not open the photo. Please try again.');
    }
  }

  void _openScanner() {
    setState(() => _error = null);
    Navigator.of(
      context,
    ).push(kopraPageRoute(const ScanScreen(), style: KopraRouteStyle.slideUp));
  }

  void _clear() => setState(() {
    _bytes = null;
    _kind = null;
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
      final grading = await ref.read(gradingServiceProvider).upload(bytes, kind);
      if (!mounted) return;
      setState(() {
        _bytes = null;
        _kind = null;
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
    final user = ref.watch(authProvider).user;
    final isBuyer = user?.isBuyer ?? false;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 940;
        final panel = _GradePanel(
          bytes: _bytes,
          busy: _busy,
          error: _error,
          notCopra: _notCopra,
          stage: _stage,
          onPick: _pick,
          onClear: _clear,
          onGrade: _grade,
        );
        const guide = _GuidePanel();

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            KopraSpace.xl,
            KopraSpace.lg,
            KopraSpace.xl,
            KopraSpace.xxl,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1060),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _DashboardIntro(
                    name: user?.name ?? '',
                    isBuyer: isBuyer,
                  ),
                  const SizedBox(height: KopraSpace.lg),
                  _DashboardHero(
                    isBuyer: isBuyer,
                    phone: isPhoneDevice,
                    busy: _busy,
                    onScan: _openScanner,
                    onPick: () {
                      _pick();
                    },
                  ),
                  const SizedBox(height: KopraSpace.lg),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 7, child: panel),
                        const SizedBox(width: KopraSpace.lg),
                        const Expanded(flex: 5, child: guide),
                      ],
                    )
                  else ...[
                    panel,
                    const SizedBox(height: KopraSpace.lg),
                    guide,
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DashboardIntro extends StatelessWidget {
  const _DashboardIntro({required this.name, required this.isBuyer});

  final String name;
  final bool isBuyer;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final first = trimmed.isEmpty ? 'there' : trimmed.split(RegExp(r'\s+')).first;
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 18
        ? 'Good afternoon'
        : 'Good evening';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                '$greeting, $first',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: KopraPalette.muted,
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
            ),
            const SizedBox(width: KopraSpace.sm),
            _RolePill(isBuyer: isBuyer),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          isBuyer ? 'Grade your own copra' : 'Ready to grade your copra?',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 4),
        Text(
          isBuyer
              ? 'Scan or upload a sample. Your own grades stay private and '
                    'separate from shared farmer records.'
              : 'One photo is all it takes. We check for copra first, then '
                    'grade the drying quality.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: KopraPalette.muted,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

class _RolePill extends StatelessWidget {
  const _RolePill({required this.isBuyer});

  final bool isBuyer;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: KopraPalette.leafTint,
        borderRadius: BorderRadius.circular(KopraRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isBuyer ? Icons.storefront_outlined : Icons.agriculture_outlined,
            size: 12,
            color: KopraPalette.leaf,
          ),
          const SizedBox(width: 4),
          Text(
            isBuyer ? 'Buyer' : 'Farmer',
            style: const TextStyle(
              color: KopraPalette.leafDark,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// The large dark card that mirrors the reference home screen's hero card.
class _DashboardHero extends StatelessWidget {
  const _DashboardHero({
    required this.isBuyer,
    required this.phone,
    required this.busy,
    required this.onScan,
    required this.onPick,
  });

  final bool isBuyer;
  final bool phone;
  final bool busy;
  final VoidCallback onScan;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - value)),
          child: child,
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [KopraPalette.leafDark, KopraPalette.leaf],
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: KopraPalette.leafDark.withAlpha(40),
              blurRadius: 26,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        padding: const EdgeInsets.all(KopraSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final showArt = constraints.maxWidth >= 300;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isBuyer ? 'YOUR OWN SAMPLE' : 'NEW SAMPLE',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: KopraPalette.sunshine,
                                  letterSpacing: 1.4,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isBuyer ? 'Scan a sample' : 'Start with a photo',
                            style: const TextStyle(
                              color: KopraPalette.paper,
                              fontSize: 22,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'We check for copra first, then grade the drying '
                            'quality.',
                            style: TextStyle(
                              color: KopraPalette.paper.withAlpha(190),
                              fontSize: 12.5,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (showArt) ...[
                      const SizedBox(width: KopraSpace.md),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withAlpha(16),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withAlpha(30),
                          ),
                        ),
                        child: const CopraArtwork(size: 64),
                      ),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: KopraSpace.lg),
            if (phone)
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: busy ? null : onScan,
                      style: FilledButton.styleFrom(
                        backgroundColor: KopraPalette.sunshine,
                        foregroundColor: KopraPalette.leafDeep,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      icon: const Icon(
                        Icons.center_focus_strong_rounded,
                        size: 19,
                      ),
                      label: const Text('Scan copra'),
                    ),
                  ),
                  const SizedBox(width: KopraSpace.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: busy ? null : onPick,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: KopraPalette.paper,
                        minimumSize: const Size.fromHeight(48),
                        side: BorderSide(
                          color: KopraPalette.paper.withAlpha(90),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      icon: const Icon(
                        Icons.photo_library_outlined,
                        size: 18,
                      ),
                      label: const Text('Upload'),
                    ),
                  ),
                ],
              )
            else
              FilledButton.icon(
                onPressed: busy ? null : onPick,
                style: FilledButton.styleFrom(
                  backgroundColor: KopraPalette.sunshine,
                  foregroundColor: KopraPalette.leafDeep,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                icon: const Icon(Icons.upload_file_outlined, size: 19),
                label: const Text('Upload a photo'),
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  Icons.verified_user_outlined,
                  size: 13,
                  color: KopraPalette.paper.withAlpha(120),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'JPG or PNG · up to 5 MB · checked for copra before grading',
                    style: TextStyle(
                      color: KopraPalette.paper.withAlpha(120),
                      fontSize: 10.5,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GradePanel extends StatelessWidget {
  const _GradePanel({
    required this.bytes,
    required this.busy,
    required this.error,
    required this.notCopra,
    required this.stage,
    required this.onPick,
    required this.onClear,
    required this.onGrade,
  });

  final Uint8List? bytes;
  final bool busy;
  final String? error;
  final bool notCopra;
  final String stage;
  final Future<void> Function() onPick;
  final VoidCallback onClear;
  final Future<void> Function() onGrade;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = bytes != null;
    return SurfaceCard(
      padding: const EdgeInsets.all(KopraSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null) ...[
            if (notCopra)
              _DetectionErrorCard(
                message: error ?? '',
                onChooseAnother: busy
                    ? null
                    : () {
                        onPick();
                      },
              )
            else
              ErrorBanner(error ?? ''),
            const SizedBox(height: KopraSpace.lg),
          ],
          _PhotoFrame(bytes: bytes, busy: busy),
          const SizedBox(height: KopraSpace.lg),
          if (busy) ...[
            _StageProgress(stage: stage),
            const SizedBox(height: KopraSpace.lg),
          ],
          if (!hasPhoto) ...[
            Text(
              'Use the buttons above to add a sample.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ] else ...[
            FilledButton.icon(
              onPressed: busy ? null : onGrade,
              icon: busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.analytics_outlined),
              label: Text(
                busy
                    ? (stage.startsWith('Checking')
                          ? 'Checking for copra...'
                          : 'Grading quality...')
                    : 'Grade this copra',
              ),
            ),
            const SizedBox(height: KopraSpace.md),
            OutlinedButton.icon(
              onPressed: busy ? null : onClear,
              icon: const Icon(Icons.close),
              label: const Text('Choose a different photo'),
            ),
          ],
        ],
      ),
    );
  }
}

class _PhotoFrame extends StatelessWidget {
  const _PhotoFrame({required this.bytes, required this.busy});

  final Uint8List? bytes;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Keep the sample visible without pushing the primary actions below the
        // fold on shorter laptop screens: cap the 4:3 frame's height.
        final height = math.min(constraints.maxWidth * 3 / 4, 320.0);
        return SizedBox(
          height: height,
          child: Container(
            decoration: BoxDecoration(
              color: KopraPalette.leafTint,
              borderRadius: BorderRadius.circular(KopraRadius.md),
              border: Border.all(color: KopraPalette.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: bytes != null
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.memory(bytes!, fit: BoxFit.cover),
                      if (busy)
                        const ColoredBox(
                          color: KopraPalette.scanScrim,
                          child: Center(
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
                  )
                : LayoutBuilder(
                    builder: (context, constraints) => Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CopraArtwork(size: constraints.maxHeight * 0.38),
                        const SizedBox(height: KopraSpace.md),
                        Text(
                          'Your next sample',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: KopraSpace.xs),
                        Text(
                          'JPG or PNG · Up to 5 MB',
                          style: Theme.of(context).textTheme.bodySmall,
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
                const _StepDot(done: true, active: false),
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
                _StepDot(done: grading, active: !grading),
                const SizedBox(width: KopraSpace.sm),
                Expanded(
                  child: Text(
                    'Quality grade',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: grading
                          ? KopraPalette.ink
                          : KopraPalette.muted,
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
              '$stage  Step ${grading ? '2 of 2' : '1 of 2'} · please keep this screen open.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({required this.done, required this.active});

  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 16,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: done || active ? KopraPalette.leaf : KopraPalette.line,
          shape: BoxShape.circle,
        ),
        child: done && !active
            ? const Icon(Icons.check, size: 11, color: KopraPalette.paper)
            : null,
      ),
    );
  }
}

class _GuidePanel extends StatelessWidget {
  const _GuidePanel();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Drying quality',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: KopraSpace.xs),
              Text(
                'The classifier reports one of these three grades.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: KopraSpace.md),
              const _GradeRow(
                grade: 'Well-Dried',
                text: 'Firm, uniform, ready to sell.',
              ),
              const SizedBox(height: KopraSpace.md),
              const _GradeRow(
                grade: 'Moderately Dried',
                text: 'Partly dried; still needs care.',
              ),
              const SizedBox(height: KopraSpace.md),
              const _GradeRow(
                grade: 'Poorly Dried',
                text: 'Under-dried or damaged; do not sell as well-dried.',
              ),
            ],
          ),
        ),
        const SizedBox(height: KopraSpace.lg),
        const SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Tip(
                icon: Icons.center_focus_strong_outlined,
                title: 'Fill the frame',
                text: 'Use one sample and keep the whole pile in view.',
              ),
              SizedBox(height: KopraSpace.lg),
              _Tip(
                icon: Icons.wb_sunny_outlined,
                title: 'Use even daylight',
                text: 'Avoid heavy shadows, colour casts and blurry photos.',
              ),
              SizedBox(height: KopraSpace.lg),
              _Tip(
                icon: Icons.verified_user_outlined,
                title: 'Dried copra only',
                text: 'Photos without visible copra are rejected before grading.',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GradeRow extends StatelessWidget {
  const _GradeRow({required this.grade, required this.text});

  final String grade;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = gradeColor(grade);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: color.withAlpha(22),
            shape: BoxShape.circle,
            border: Border.all(color: color.withAlpha(80)),
          ),
          child: Icon(gradeIcon(grade), size: 20, color: color),
        ),
        const SizedBox(width: KopraSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                grade,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                text,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Tip extends StatelessWidget {
  const _Tip({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: KopraPalette.leaf),
        const SizedBox(width: KopraSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 2),
              Text(text, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ],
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
