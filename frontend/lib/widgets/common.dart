import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Keeps content a readable width and centred on large screens.
class ResponsiveBody extends StatelessWidget {
  const ResponsiveBody({
    super.key,
    required this.child,
    this.maxWidth = 980,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Page title block with an optional eyebrow and right-aligned actions.
///
/// The actions move below the text on narrow screens so nothing overlaps or gets cut off.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.eyebrow,
    this.actions,
  });

  final String title;
  final String? subtitle;
  final String? eyebrow;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (eyebrow != null) ...[
          Text(
            eyebrow!.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: KopraPalette.leaf,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  letterSpacing: 0.9,
                ),
          ),
          const SizedBox(height: KopraSpace.xs),
        ],
        Text(title, style: Theme.of(context).textTheme.headlineMedium),
        if (subtitle != null) ...[
          const SizedBox(height: KopraSpace.sm),
          Text(
            subtitle!,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: KopraPalette.muted,
                ),
          ),
        ],
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (actions == null) {
          return Padding(
            padding: const EdgeInsets.only(bottom: KopraSpace.xl),
            child: text,
          );
        }
        if (constraints.maxWidth < 620) {
          return Padding(
            padding: const EdgeInsets.only(bottom: KopraSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                text,
                const SizedBox(height: KopraSpace.lg),
                Align(alignment: Alignment.centerLeft, child: actions!),
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: KopraSpace.xl),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: text),
              const SizedBox(width: KopraSpace.xl),
              actions!,
            ],
          ),
        );
      },
    );
  }
}

/// A white surface with one consistent border/radius for every panel in the app.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(KopraSpace.lg),
    this.margin,
    this.onTap,
    this.color,
    this.borderColor,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    return Card(
      color: color ?? KopraPalette.paper,
      margin: margin ?? EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KopraRadius.lg),
        side: BorderSide(color: borderColor ?? KopraPalette.line),
      ),
      child: onTap == null
          ? content
          : Semantics(
              button: true,
              label: semanticLabel,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(KopraRadius.lg),
                child: content,
              ),
            ),
    );
  }
}

enum NoticeTone { info, success, warning, error }

/// Inline message used for errors, privacy notes and success confirmations.
class NoticeBanner extends StatelessWidget {
  const NoticeBanner(
    this.message, {
    super.key,
    this.tone = NoticeTone.info,
    this.title,
    this.action,
  });

  final String message;
  final NoticeTone tone;
  final String? title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final (color, tint, icon) = switch (tone) {
      NoticeTone.info => (
          KopraPalette.leaf,
          KopraPalette.leafTint,
          Icons.info_outline,
        ),
      NoticeTone.success => (
          KopraPalette.leaf,
          KopraPalette.leafTint,
          Icons.check_circle_outline,
        ),
      NoticeTone.warning => (
          KopraPalette.amber,
          KopraPalette.amberTint,
          Icons.warning_amber_rounded,
        ),
      NoticeTone.error => (
          KopraPalette.danger,
          KopraPalette.dangerTint,
          Icons.error_outline,
        ),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(KopraSpace.md),
        decoration: BoxDecoration(
          color: tint,
          borderRadius: BorderRadius.circular(KopraRadius.md),
          border: Border.all(color: color.withAlpha(55)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: KopraSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null) ...[
                    Text(
                      title!,
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                  ],
                  Text(
                    message,
                    style: const TextStyle(
                      color: KopraPalette.ink,
                      height: 1.45,
                    ),
                  ),
                  if (action != null) ...[
                    const SizedBox(height: KopraSpace.sm),
                    action!,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ErrorBanner extends StatelessWidget {
  const ErrorBanner(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) =>
      NoticeBanner(message, tone: NoticeTone.error);
}

/// Small status pill (pending, approved, rejected, revoked).
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(22),
        border: Border.all(color: color.withAlpha(90)),
        borderRadius: BorderRadius.circular(KopraRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// A friendly placeholder for an empty list or a screen with nothing to show yet.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(KopraSpace.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(
                  color: KopraPalette.leafTint,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 30, color: KopraPalette.leaf),
              ),
              const SizedBox(height: KopraSpace.lg),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (message != null) ...[
                const SizedBox(height: KopraSpace.sm),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: KopraPalette.muted,
                      ),
                ),
              ],
              if (action != null) ...[
                const SizedBox(height: KopraSpace.lg),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Centred loading indicator with a short label, used by every list screen.
class LoadingState extends StatelessWidget {
  const LoadingState({super.key, this.label = 'Loading…'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            height: 28,
            width: 28,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(height: KopraSpace.md),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// One messenger for the whole app, so a notification can be shown even right after a
/// screen was closed (for example "you are registered" on the way back to the sign-in screen).
final GlobalKey<ScaffoldMessengerState> appMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

/// The kinds of short notifications (SnackBars) the app shows.
enum NotificationKind { success, info, warning, error }

/// Shows a short notification anywhere in the app, without needing a BuildContext.
///
///     AppNotification.success('You are registered!');
///     AppNotification.warning('Your session has expired. Please sign in again.');
class AppNotification {
  const AppNotification._();

  static void show(
    String message, {
    NotificationKind kind = NotificationKind.info,
    Duration duration = const Duration(seconds: 4),
  }) {
    final messenger = appMessengerKey.currentState;
    if (messenger == null) {
      return; // no screen to show it on (for example in a test)
    }
    // Floating notifications stay a readable width on large screens instead of
    // stretching across the whole desktop window.
    final media = MediaQuery.maybeOf(messenger.context);
    final width = media == null
        ? null
        : math.max(240.0, math.min(560.0, media.size.width - 32));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          width: width,
          duration: duration,
          backgroundColor: _background(kind),
          content: Row(
            children: [
              Icon(_icon(kind), color: KopraPalette.paper, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: KopraPalette.paper,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }

  static void success(String message) =>
      show(message, kind: NotificationKind.success);

  static void info(String message) =>
      show(message, kind: NotificationKind.info);

  static void warning(String message) => show(
        message,
        kind: NotificationKind.warning,
        duration: const Duration(seconds: 5),
      );

  static void error(String message) =>
      show(message, kind: NotificationKind.error);

  static Color _background(NotificationKind kind) => switch (kind) {
        NotificationKind.success => KopraPalette.leaf,
        NotificationKind.info => KopraPalette.ink,
        NotificationKind.warning => KopraPalette.amber,
        NotificationKind.error => KopraPalette.danger,
      };

  static IconData _icon(NotificationKind kind) => switch (kind) {
        NotificationKind.success => Icons.check_circle_outline,
        NotificationKind.info => Icons.info_outline,
        NotificationKind.warning => Icons.warning_amber_rounded,
        NotificationKind.error => Icons.error_outline,
      };
}

class GradeBadge extends StatelessWidget {
  const GradeBadge(this.grade, {super.key, this.large = false});
  final String grade;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final color = gradeColor(grade);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: large ? 14 : 9,
        vertical: large ? 7 : 4,
      ),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        border: Border.all(color: color.withAlpha(130)),
        borderRadius: BorderRadius.circular(KopraRadius.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(gradeIcon(grade), color: color, size: large ? 20 : 14),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              grade,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w700,
                fontSize: large ? 18 : 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Coconut cross-section drawn in Dart; no network or extra asset dependency.
class CopraArtwork extends StatelessWidget {
  const CopraArtwork({super.key, this.size = 132});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _CopraPainter()),
      );
}

class _CopraPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 160, size.height / 160);
    final leaf = Paint()..color = KopraPalette.leaf;
    final leafPath = Path()
      ..moveTo(72, 64)
      ..quadraticBezierTo(67, 12, 137, 20)
      ..quadraticBezierTo(122, 67, 72, 64)
      ..close();
    canvas.drawPath(leafPath, leaf);
    canvas.drawLine(
      const Offset(75, 61),
      const Offset(123, 30),
      Paint()
        ..color = KopraPalette.leafTint
        ..strokeWidth = 2,
    );
    canvas.drawCircle(
      const Offset(30, 32),
      13,
      Paint()..color = KopraPalette.sunshine,
    );
    const outer = Rect.fromLTWH(24, 59, 116, 86);
    canvas.drawOval(outer, Paint()..color = KopraPalette.shell);
    canvas.drawOval(
      const Rect.fromLTWH(29, 56, 106, 74),
      Paint()..color = KopraPalette.flesh,
    );
    canvas.drawOval(
      const Rect.fromLTWH(44, 69, 76, 43),
      Paint()..color = KopraPalette.shell,
    );
    canvas.drawOval(
      const Rect.fromLTWH(49, 72, 66, 35),
      Paint()..color = KopraPalette.leafDark,
    );
    final fiber = Paint()
      ..color = KopraPalette.flesh.withAlpha(100)
      ..strokeWidth = 1.5;
    for (var i = 0; i < 7; i++) {
      final x = 43.0 + i * 12;
      canvas.drawLine(Offset(x, 132), Offset(x + 3, 140), fiber);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CopraPainter oldDelegate) => false;
}

class BrandHeader extends StatelessWidget {
  const BrandHeader({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CopraArtwork(size: 36),
          const SizedBox(width: KopraSpace.sm),
          Flexible(
            child: Text(
              'KopraGrade',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        const CopraArtwork(size: 110),
        const SizedBox(height: KopraSpace.lg),
        Text('KopraGrade', style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: KopraSpace.sm),
        Text(
          'Copra drying quality, graded with care.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: KopraPalette.muted,
              ),
        ),
      ],
    );
  }
}

/// The KopraGrade lockup used by the after-login shell: a circular agricultural
/// mark beside the two-tone wordmark. The light version sits on warm paper; the
/// dark version sits on the leaf sidebar.
class KopraBrandLockup extends StatelessWidget {
  const KopraBrandLockup({
    super.key,
    this.fontSize = 22,
    this.markSize = 40,
    this.onDark = false,
  });

  final double fontSize;
  final double markSize;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final markColor = onDark ? KopraPalette.sunshine : KopraPalette.leaf;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: markSize,
          height: markSize,
          decoration: BoxDecoration(
            color: onDark
                ? KopraPalette.paper.withAlpha(20)
                : KopraPalette.leafTint,
            shape: BoxShape.circle,
            border: Border.all(
              color: onDark
                  ? KopraPalette.paper.withAlpha(34)
                  : KopraPalette.leaf.withAlpha(30),
            ),
          ),
          child: Icon(
            Icons.eco_outlined,
            size: markSize * 0.5,
            color: markColor,
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Kopra',
                  style: TextStyle(
                    color: onDark ? KopraPalette.paper : KopraPalette.ink,
                    fontSize: fontSize,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.7,
                    height: 1.1,
                  ),
                ),
                TextSpan(
                  text: 'Grade',
                  style: TextStyle(
                    color: onDark ? KopraPalette.sunshine : KopraPalette.amber,
                    fontSize: fontSize,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.7,
                    height: 1.1,
                  ),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// The small role pill in the top bar and on the profile header.
class RolePill extends StatelessWidget {
  const RolePill({
    super.key,
    required this.role,
    this.onDark = false,
  });

  /// The real account role ('farmer' or 'buyer').
  final String role;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final farmer = role == 'farmer';
    final label = farmer ? 'Farmer' : 'Buyer';
    final foreground = onDark ? KopraPalette.paper : KopraPalette.leafDark;
    return Semantics(
      label: 'Signed in as a $label',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color:
              onDark ? KopraPalette.paper.withAlpha(18) : KopraPalette.leafTint,
          borderRadius: BorderRadius.circular(KopraRadius.pill),
          border: Border.all(
            color: onDark
                ? KopraPalette.paper.withAlpha(36)
                : KopraPalette.leaf.withAlpha(28),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              farmer ? Icons.agriculture_outlined : Icons.storefront_outlined,
              size: 16,
              color: onDark ? KopraPalette.sunshine : KopraPalette.leaf,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: foreground,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A quiet outlined pill for supporting labels, for example
/// "One photo. Clearer quality." on the grade heading.
class OutlinePill extends StatelessWidget {
  const OutlinePill({
    super.key,
    required this.label,
    this.icon,
    this.color = KopraPalette.leaf,
  });

  final String label;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
      decoration: BoxDecoration(
        color: KopraPalette.paper,
        borderRadius: BorderRadius.circular(KopraRadius.pill),
        border: Border.all(color: color.withAlpha(72)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Backwards-compatible section title used by the history, access and result screens.
class SectionHeading extends StatelessWidget {
  const SectionHeading(
    this.title, {
    super.key,
    this.subtitle,
    this.eyebrow,
    this.actions,
  });

  final String title;
  final String? subtitle;
  final String? eyebrow;
  final Widget? actions;

  @override
  Widget build(BuildContext context) => PageHeader(
        title: title,
        subtitle: subtitle,
        eyebrow: eyebrow,
        actions: actions,
      );
}
