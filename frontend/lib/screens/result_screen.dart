import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../core/api_client.dart';
import '../core/theme.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import '../widgets/secure_photo.dart';

/// Shows one grading: photo, grade, confidence and recommendation (GET /api/gradings/{id}).
class ResultScreen extends ConsumerWidget {
  const ResultScreen({super.key, required this.gradingId, this.againLabel});
  final int gradingId;

  /// When set (right after a scan or an upload), a button with this text closes the result
  /// so the user can grade another sample. History does not set it.
  final String? againLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(gradingProvider(gradingId));
    return Scaffold(
      appBar: AppBar(title: const Text('Grading result')),
      body: SafeArea(
        child: async.when(
          loading: () => const LoadingState(label: 'Loading grading…'),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(KopraSpace.xl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ErrorBanner(ApiException.from(e).message),
                    const SizedBox(height: KopraSpace.lg),
                    OutlinedButton(
                      onPressed: () =>
                          ref.invalidate(gradingProvider(gradingId)),
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          data: (g) {
            final color = gradeColor(g.grade);
            final photo = ClipRRect(
              borderRadius: BorderRadius.circular(KopraRadius.lg),
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: SecurePhoto(
                  g.imageUrl,
                  width: double.infinity,
                  height: double.infinity,
                ),
              ),
            );

            final details = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: KopraSpace.sm,
                  runSpacing: KopraSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    GradeBadge(g.grade, large: true),
                    if (g.needsReview)
                      const StatusPill(
                        label: 'Needs review',
                        color: KopraPalette.amber,
                        icon: Icons.warning_amber_rounded,
                      ),
                  ],
                ),
                if (g.gradeDescription != null) ...[
                  const SizedBox(height: KopraSpace.md),
                  Text(
                    g.gradeDescription ?? '',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
                const SizedBox(height: KopraSpace.xl),
                SurfaceCard(
                  color: KopraPalette.surfaceMuted,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Classification confidence',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const Spacer(),
                          Text(
                            '${g.confidence.toStringAsFixed(1)}%',
                            style: TextStyle(
                              color: color,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: KopraSpace.md),
                      LinearProgressIndicator(
                        value: (g.confidence / 100).clamp(0.0, 1.0),
                        minHeight: 8,
                        color: color,
                        backgroundColor: KopraPalette.line,
                        borderRadius: BorderRadius.circular(KopraRadius.sm),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: KopraSpace.lg),
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.tips_and_updates_outlined,
                            size: 20,
                            color: KopraPalette.leaf,
                          ),
                          const SizedBox(width: KopraSpace.sm),
                          Text(
                            'Recommendation',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                      const SizedBox(height: KopraSpace.sm),
                      Text(
                        g.recommendation ?? 'No recommendation available.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: KopraSpace.lg),
                SurfaceCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _MetaRow(
                        icon: Icons.tag,
                        label: 'Sample code',
                        value: g.sampleCode,
                      ),
                      const Divider(height: 1),
                      _MetaRow(
                        icon: Icons.person_outline,
                        label: g.isBuyerScan ? 'Scanned by' : 'Farmer',
                        value: g.farmerName,
                      ),
                      if (g.isBuyerScan) ...[
                        const Divider(height: 1),
                        const _MetaRow(
                          icon: Icons.visibility_off_outlined,
                          label: 'Visibility',
                          value: 'Only you',
                        ),
                      ],
                      const Divider(height: 1),
                      _MetaRow(
                        icon: Icons.schedule,
                        label: 'Graded on',
                        value: DateFormat(
                          'MMM d, y  h:mm a',
                        ).format(g.classifiedAt),
                      ),
                    ],
                  ),
                ),
                if (againLabel != null) ...[
                  const SizedBox(height: KopraSpace.xl),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.refresh),
                    label: Text(againLabel ?? ''),
                  ),
                ],
              ],
            );

            return LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 880;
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
                          Text(
                            'Sample ${g.sampleCode}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: KopraSpace.xs),
                          Text(
                            'Result for this sample',
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          const SizedBox(height: KopraSpace.xl),
                          if (wide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 5, child: photo),
                                const SizedBox(width: KopraSpace.xl),
                                Expanded(flex: 6, child: details),
                              ],
                            )
                          else ...[
                            photo,
                            const SizedBox(height: KopraSpace.xl),
                            details,
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: KopraSpace.lg,
        vertical: KopraSpace.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: KopraPalette.muted),
          const SizedBox(width: KopraSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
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
