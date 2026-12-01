import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../widgets/brand_scene.dart';
import '../widgets/common.dart';

/// The brief branded screen shown while a saved session is being checked.
///
/// It is intentionally finite: the progress bar settles at 1.0, so tests and
/// reduced-motion users never sit on an endless spinner.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KopraPalette.leafDeep,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF061A12),
                KopraPalette.leafDark,
                KopraPalette.leaf,
              ],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              const Opacity(opacity: 0.5, child: CopraScene()),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      KopraPalette.leafDeep.withAlpha(120),
                      KopraPalette.leafDeep.withAlpha(70),
                      KopraPalette.leafDeep.withAlpha(210),
                    ],
                  ),
                ),
              ),
              Center(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 650),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, child) => Opacity(
                    opacity: value,
                    child: Transform.scale(
                      scale: 0.97 + 0.03 * value,
                      child: child,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            const Positioned(
                              top: 0,
                              child: GlowArc(width: 270, height: 130),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(13),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withAlpha(14),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withAlpha(28),
                                    ),
                                  ),
                                  child: const CopraArtwork(size: 72),
                                ),
                                const SizedBox(height: 12),
                                const KopraWordmark(
                                  fontSize: 36,
                                  showUnderline: false,
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Copra drying quality, graded with care.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: KopraPalette.paper.withAlpha(185),
                            fontSize: 13,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 30),
                        SizedBox(
                          width: 150,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: 1),
                            duration: const Duration(milliseconds: 1000),
                            curve: Curves.easeOutCubic,
                            builder: (context, value, child) => ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: value,
                                minHeight: 3,
                                backgroundColor: Colors.white.withAlpha(26),
                                color: KopraPalette.sunshine,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Preparing your workspace…',
                          style: TextStyle(
                            color: KopraPalette.paper.withAlpha(110),
                            fontSize: 11,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
