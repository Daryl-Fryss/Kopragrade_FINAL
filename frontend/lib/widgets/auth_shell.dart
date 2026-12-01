import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import 'brand_scene.dart';

/// A soft, filled field used by the sign-in and registration sheets.
InputDecoration authFieldDecoration(
  String label, {
  IconData? icon,
  Widget? suffix,
  String? helper,
}) {
  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );

  return InputDecoration(
    labelText: label,
    helperText: helper,
    prefixIcon: icon == null ? null : Icon(icon, size: 20),
    suffixIcon: suffix,
    filled: true,
    fillColor: KopraPalette.surfaceMuted,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    border: border(Colors.transparent, 0),
    enabledBorder: border(KopraPalette.line, 1),
    focusedBorder: border(KopraPalette.leaf, 1.5),
    errorBorder: border(KopraPalette.danger, 1),
    focusedErrorBorder: border(KopraPalette.danger, 1.5),
    labelStyle: const TextStyle(color: KopraPalette.muted, fontSize: 14),
    floatingLabelStyle: const TextStyle(
      color: KopraPalette.leaf,
      fontWeight: FontWeight.w600,
    ),
    prefixIconColor: KopraPalette.muted,
    suffixIconColor: KopraPalette.muted,
  );
}

/// Shared frame for sign-in and registration.
///
/// Phones get an illustrated dark hero with a white rounded sheet that scrolls
/// independently. Wide windows get the same hero as a side panel beside a
/// focused white form card. Both layouts share one form widget, so validation
/// and submission behave the same everywhere.
class AuthShell extends StatelessWidget {
  const AuthShell({super.key, this.title, required this.child});

  /// Optional short title shown above the form on wide windows.
  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final canGoBack = Navigator.of(context).canPop();
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: KopraPalette.leafDeep,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 900;
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Expanded(
                    flex: 5,
                    child: AuthHero(compact: false, canGoBack: false),
                  ),
                  Expanded(
                    flex: 6,
                    child: _WidePane(
                      title: title,
                      canGoBack: canGoBack,
                      child: child,
                    ),
                  ),
                ],
              );
            }

            final heroHeight = keyboard > 0
                ? 0.0
                : (constraints.maxHeight * 0.36).clamp(230.0, 320.0);

            return Column(
              children: [
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  clipBehavior: Clip.hardEdge,
                  child: heroHeight == 0
                      ? const SizedBox(width: double.infinity)
                      : SizedBox(
                          height: heroHeight,
                          width: double.infinity,
                          child: AuthHero(
                            compact: true,
                            canGoBack: canGoBack,
                          ),
                        ),
                ),
                Expanded(
                  child: _AuthSheet(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(
                        24,
                        26,
                        24,
                        28 + bottomInset,
                      ),
                      child: _AuthFormEntrance(child: child),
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

class _AuthSheet extends StatelessWidget {
  const _AuthSheet({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: KopraPalette.paper,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(38),
            blurRadius: 30,
            offset: const Offset(0, -10),
          ),
        ],
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: KopraPalette.line,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _WidePane extends StatelessWidget {
  const _WidePane({
    required this.title,
    required this.canGoBack,
    required this.child,
  });

  final String? title;
  final bool canGoBack;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: KopraPalette.canvas,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 48,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 456),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (canGoBack) ...[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => Navigator.of(context).pop(),
                            icon:
                                const Icon(Icons.arrow_back_rounded, size: 18),
                            label: const Text('Back to sign in'),
                          ),
                        ),
                        const SizedBox(height: KopraSpace.sm),
                      ] else
                        const SizedBox(height: 28),
                      if (title != null) ...[
                        Text(
                          title!.toUpperCase(),
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: KopraPalette.leaf,
                                    letterSpacing: 1.4,
                                  ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      _AuthFormEntrance(child: _WideFormCard(child: child)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WideFormCard extends StatelessWidget {
  const _WideFormCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: KopraPalette.paper,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: KopraPalette.line),
        boxShadow: [
          BoxShadow(
            color: KopraPalette.ink.withAlpha(14),
            blurRadius: 46,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// The dark illustrated panel used by both auth layouts.
class AuthHero extends StatelessWidget {
  const AuthHero({
    super.key,
    required this.compact,
    required this.canGoBack,
  });

  final bool compact;
  final bool canGoBack;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final side = compact ? 20.0 : 40.0;

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          CopraScene(
            alignment: compact ? Alignment.bottomCenter : Alignment.centerRight,
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  KopraPalette.leafDeep.withAlpha(110),
                  Colors.transparent,
                  KopraPalette.leafDeep.withAlpha(240),
                ],
                stops: const [0, 0.45, 1],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              side,
              topInset + (compact ? 14 : 28),
              side,
              compact ? 18 : 40,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (context, rowConstraints) => Row(
                    children: [
                      if (canGoBack) ...[
                        const _HeroBackButton(),
                        const SizedBox(width: 10),
                      ],
                      KopraWordmark(
                        fontSize: compact ? 20 : 26,
                        showUnderline: !compact,
                      ),
                      const Spacer(),
                      if (!compact && rowConstraints.maxWidth >= 560)
                        const _HeroBadge(
                          icon: Icons.verified_user_outlined,
                          label: 'For farmers and buyers',
                        ),
                    ],
                  ),
                ),
                const Spacer(),
                Text(
                  'Copra quality,\ngraded with care.',
                  style: TextStyle(
                    color: KopraPalette.paper,
                    fontSize: compact ? 22 : 38,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    letterSpacing: compact ? -0.4 : -1,
                  ),
                ),
                SizedBox(height: compact ? 4 : 12),
                Text(
                  compact
                      ? 'A photo in. A clear grade out.'
                      : 'A simple grading record for farmers and the buyers '
                          'they choose to work with.',
                  style: TextStyle(
                    color: KopraPalette.paper.withAlpha(190),
                    fontSize: compact ? 11.5 : 15,
                    height: 1.5,
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(height: 30),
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroBackButton extends StatelessWidget {
  const _HeroBackButton();

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Back',
      child: Material(
        color: Colors.white.withAlpha(26),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => Navigator.of(context).pop(),
          child: const SizedBox(
            width: 38,
            height: 38,
            child: Icon(
              Icons.arrow_back_rounded,
              color: KopraPalette.paper,
              size: 20,
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroBadge extends StatelessWidget {
  const _HeroBadge({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(20),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withAlpha(36)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: KopraPalette.sunshine),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: KopraPalette.paper.withAlpha(220),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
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
        Icon(icon, color: KopraPalette.sunshine, size: 20),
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
                  color: KopraPalette.paper.withAlpha(178),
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

class _AuthFormEntrance extends StatelessWidget {
  const _AuthFormEntrance({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
