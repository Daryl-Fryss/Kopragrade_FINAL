import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'common.dart';

/// Shared frame for sign-in and registration.
///
/// Wide windows get a brand panel beside a focused form. Phones keep one column with the
/// form first, so the fields are never pushed off screen by decorative content.
class AuthShell extends StatelessWidget {
  const AuthShell({super.key, this.title, required this.child});

  /// Optional short title shown above the form on wide windows (for example "Create account").
  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final canGoBack = Navigator.of(context).canPop();
    return Scaffold(
      backgroundColor: KopraPalette.canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= KopraBreakpoints.medium;
            if (!wide) {
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  KopraSpace.xl,
                  KopraSpace.lg,
                  KopraSpace.xl,
                  KopraSpace.xxl,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _CompactTopBar(canGoBack: canGoBack),
                        const SizedBox(height: KopraSpace.xl),
                        SurfaceCard(
                          padding: const EdgeInsets.all(KopraSpace.xl),
                          child: child,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Expanded(flex: 5, child: _BrandPanel()),
                Expanded(
                  flex: 6,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: KopraSpace.xxl,
                      vertical: 40,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (canGoBack) ...[
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  onPressed: () => Navigator.of(context).pop(),
                                  icon: const Icon(
                                    Icons.arrow_back,
                                    size: 18,
                                  ),
                                  label: const Text('Back'),
                                ),
                              ),
                              const SizedBox(height: KopraSpace.lg),
                            ] else
                              const SizedBox(height: 48),
                            if (title != null) ...[
                              Text(
                                title!.toUpperCase(),
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: KopraPalette.leaf,
                                      letterSpacing: 1,
                                    ),
                              ),
                              const SizedBox(height: KopraSpace.sm),
                            ],
                            child,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CompactTopBar extends StatelessWidget {
  const _CompactTopBar({required this.canGoBack});
  final bool canGoBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (canGoBack)
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back),
          )
        else
          const SizedBox.shrink(),
        const Spacer(),
        const BrandHeader(compact: true),
      ],
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    const white = KopraPalette.paper;
    return ColoredBox(
      color: KopraPalette.leafDark,
      child: SafeArea(
        right: false,
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: KopraPalette.paper,
                          borderRadius: BorderRadius.circular(
                            KopraRadius.lg,
                          ),
                        ),
                        child: const CopraArtwork(size: 44),
                      ),
                      const SizedBox(width: KopraSpace.md),
                      const Text(
                        'KopraGrade',
                        style: TextStyle(
                          color: white,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 56),
                  const Text(
                    'Copra quality,\ngraded with care.',
                    style: TextStyle(
                      color: white,
                      fontSize: 34,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(height: KopraSpace.lg),
                  Text(
                    'A simple grading record for farmers and the buyers they '
                    'choose to work with.',
                    style: TextStyle(
                      color: white.withAlpha(200),
                      fontSize: 15,
                      height: 1.55,
                    ),
                  ),
                  const SizedBox(height: 40),
                  const _BrandPoint(
                    icon: Icons.center_focus_strong_outlined,
                    title: 'Consistent grading',
                    text: 'The same model scores every sample.',
                  ),
                  const SizedBox(height: KopraSpace.lg),
                  const _BrandPoint(
                    icon: Icons.lock_outline,
                    title: 'Private by default',
                    text: 'Buyers see records only after you approve.',
                  ),
                  const SizedBox(height: KopraSpace.lg),
                  const _BrandPoint(
                    icon: Icons.devices_outlined,
                    title: 'Works everywhere',
                    text: 'Phone, tablet or desktop, with one account.',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandPoint extends StatelessWidget {
  const _BrandPoint({
    required this.icon,
    required this.title,
    required this.text,
  });

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: KopraPalette.sunshine, size: 22),
        const SizedBox(width: KopraSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: KopraPalette.paper,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                text,
                style: TextStyle(
                  color: KopraPalette.paper.withAlpha(180),
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
