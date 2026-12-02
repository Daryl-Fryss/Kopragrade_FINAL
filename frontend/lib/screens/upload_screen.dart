import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api_client.dart';
import '../core/config.dart';
import '../core/device_notifications.dart';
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
/// The UI shows both stages plainly, and a rejected photo is never sent to grading or saved.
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
    Navigator.of(context).push(
      kopraPageRoute(const ScanScreen(), style: KopraRouteStyle.slideUp),
    );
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
      // A device notification means the result is still visible if the user
      // switches to another app while waiting.
      unawaited(
        DeviceNotifications.showGradingResult(
          grade: grading.grade,
          confidence: grading.confidence,
          needsReview: grading.needsReview,
        ),
      );
      ref.invalidate(scanSummaryProvider);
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 940;
        final user = ref.watch(authProvider).user;
        final isBuyer = user?.isBuyer ?? false;
        final showWebSummary = kIsWeb && user != null;
        final panel = _GradePanel(
          bytes: _bytes,
          busy: _busy,
          error: _error,
          notCopra: _notCopra,
          stage: _stage,
          phone: isPhoneDevice,
          onPick: _pick,
          onScan: _openScanner,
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
                  if (showWebSummary) ...[
                    _WebHello(name: user.name),
                    const SizedBox(height: KopraSpace.md),
                    const _ScanSummaryStrip(),
                    const SizedBox(height: KopraSpace.lg),
                  ],
                  PageHeader(
                    eyebrow: isBuyer ? 'My scan' : 'New sample',
                    title: 'Grade your copra',
                    subtitle: isBuyer
                        ? 'Scan or choose a photo to grade your own copra. Your '
                              'scans are private and kept separate from shared '
                              'farmer records.'
                        : isPhoneDevice
                        ? 'Scan a sample with the camera, or choose a photo. '
                              'Every photo is checked for copra before grading.'
                        : 'Choose a photo of your copra sample. Every photo is '
                              'checked for copra before grading.',
                  ),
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

class _GradePanel extends StatelessWidget {
  const _GradePanel({
    required this.bytes,
    required this.busy,
    required this.error,
    required this.notCopra,
    required this.stage,
    required this.phone,
    required this.onPick,
    required this.onScan,
    required this.onClear,
    required this.onGrade,
  });

  final Uint8List? bytes;
  final bool busy;
  final String? error;
  final bool notCopra;
  final String stage;
  final bool phone;
  final Future<void> Function() onPick;
  final VoidCallback onScan;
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
                onChooseAnother: busy ? null : onClear,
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
            if (phone) ...[
              FilledButton.icon(
                onPressed: busy ? null : onScan,
                icon: const Icon(Icons.center_focus_strong),
                label: const Text('Scan Copra'),
              ),
              const SizedBox(height: KopraSpace.md),
              OutlinedButton.icon(
                onPressed: busy ? null : onPick,
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Upload Photo'),
              ),
            ] else
              FilledButton.icon(
                onPressed: busy ? null : onPick,
                icon: const Icon(Icons.upload_file_outlined),
                label: const Text('Upload Photo'),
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
              const Wrap(
                spacing: KopraSpace.sm,
                runSpacing: KopraSpace.sm,
                children: [
                  GradeBadge('Well-Dried'),
                  GradeBadge('Moderately Dried'),
                  GradeBadge('Poorly Dried'),
                ],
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

/// Web-only greeting above the Scan/Grade workspace.
class _WebHello extends StatelessWidget {
  const _WebHello({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final first = name.trim().split(RegExp(r'\s+')).first;
    final greeting = first.isEmpty ? name : first;
    return Text(
      'Hello, $greeting!',
      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w800,
      ),
    );
  }
}

/// Web-only live totals for the user's own samples. Values come from the same
/// history endpoint as the records list; nothing is estimated or invented.
class _ScanSummaryStrip extends ConsumerWidget {
  const _ScanSummaryStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(scanSummaryProvider);
    return summary.when(
      loading: () => const _SummaryGrid(loading: true),
      error: (error, _) => NoticeBanner(
        ApiException.from(error).message,
        tone: NoticeTone.error,
        title: 'Could not load your totals',
        action: Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => ref.invalidate(scanSummaryProvider),
            child: const Text('Try again'),
          ),
        ),
      ),
      data: (value) => _SummaryGrid(
        total: value.total,
        well: value.well,
        moderate: value.moderate,
        poor: value.poor,
      ),
    );
  }
}

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({
    this.loading = false,
    this.total,
    this.well,
    this.moderate,
    this.poor,
  });

  final bool loading;
  final int? total;
  final int? well;
  final int? moderate;
  final int? poor;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _SummaryCard(
        label: 'Total',
        value: total,
        color: KopraPalette.leaf,
        loading: loading,
      ),
      _SummaryCard(
        label: 'Well',
        value: well,
        color: KopraPalette.leaf,
        loading: loading,
      ),
      _SummaryCard(
        label: 'Moderate',
        value: moderate,
        color: KopraPalette.amber,
        loading: loading,
      ),
      _SummaryCard(
        label: 'Poor',
        value: poor,
        color: KopraPalette.danger,
        loading: loading,
      ),
    ];

    return Semantics(
      liveRegion: true,
      label: loading ? 'Loading your sample totals' : null,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 700) {
            return Row(
              children: [
                for (var i = 0; i < cards.length; i++) ...[
                  if (i > 0) const SizedBox(width: KopraSpace.md),
                  Expanded(child: cards[i]),
                ],
              ],
            );
          }
          final width = (constraints.maxWidth - KopraSpace.md) / 2;
          return Wrap(
            spacing: KopraSpace.md,
            runSpacing: KopraSpace.md,
            children: [
              for (final card in cards) SizedBox(width: width, child: card),
            ],
          );
        },
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.color,
    required this.loading,
  });

  final String label;
  final int? value;
  final Color color;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 12,
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: Theme.of(context).textTheme.bodySmall),
                Text(
                  loading ? '—' : '${value ?? 0}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
