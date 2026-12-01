import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import 'access_screen.dart';
import 'history_screen.dart';
import 'profile_screen.dart';
import 'upload_screen.dart';

class _Tab {
  const _Tab(this.label, this.icon, this.page, {this.showAccessBadge = false});
  final String label;
  final IconData icon;
  final Widget page;
  final bool showAccessBadge;
}

/// Main screen after login.
///
/// Farmers: Grade / Access / History / Profile.
/// Buyers:  Scan / Farmers / Gradings / Profile.
/// Buyers can grade their own photos; those scans are private and listed under the
/// "My samples" view of Gradings, separate from farmers' shared records.
/// Desktop and tablet get a navigation rail; phones keep the bottom navigation bar.
/// The access destination carries a badge with the number of requests still open.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _index = 0;

  void _select(int index) {
    setState(() => _index = index);
    // Pending counts can change while another tab is open (the other side acts);
    // refresh the badge whenever the user navigates.
    ref.invalidate(accessSummaryProvider);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    if (user == null) return const SizedBox.shrink();

    final summary = ref.watch(accessSummaryProvider).valueOrNull;
    final pending = user.isFarmer
        ? (summary?.pendingIncoming ?? 0)
        : (summary?.pendingOutgoing ?? 0);

    final tabs = <_Tab>[
      if (user.isFarmer) ...[
        const _Tab('Grade', Icons.add_a_photo_outlined, UploadScreen()),
        const _Tab(
          'Access',
          Icons.lock_person_outlined,
          AccessScreen(),
          showAccessBadge: true,
        ),
        const _Tab('History', Icons.inventory_2_outlined, HistoryScreen()),
      ] else ...[
        const _Tab('Scan', Icons.add_a_photo_outlined, UploadScreen()),
        const _Tab(
          'Farmers',
          Icons.agriculture_outlined,
          AccessScreen(),
          showAccessBadge: true,
        ),
        const _Tab('Gradings', Icons.inventory_2_outlined, HistoryScreen()),
      ],
      const _Tab('Profile', Icons.person_outline, ProfileScreen()),
    ];
    final index = _index.clamp(0, tabs.length - 1);

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= KopraBreakpoints.medium;
        final extended = constraints.maxWidth >= KopraBreakpoints.wide;

        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                const Flexible(child: BrandHeader(compact: true)),
                if (useRail && constraints.maxWidth >= 760) ...[
                  const SizedBox(width: KopraSpace.lg),
                  Container(width: 1, height: 22, color: KopraPalette.line),
                  const SizedBox(width: KopraSpace.lg),
                  Flexible(
                    child: Text(
                      tabs[index].label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: KopraPalette.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              _RoleChip(
                isFarmer: user.isFarmer,
                compact: constraints.maxWidth < KopraBreakpoints.compact,
              ),
              const SizedBox(width: KopraSpace.lg),
            ],
          ),
          body: SafeArea(
            top: false,
            child: useRail
                ? Row(
                    children: [
                      NavigationRail(
                        extended: extended,
                        minWidth: 88,
                        minExtendedWidth: 216,
                        selectedIndex: index,
                        onDestinationSelected: _select,
                        groupAlignment: -0.9,
                        destinations: [
                          for (final t in tabs)
                            NavigationRailDestination(
                              icon: _NavIcon(
                                icon: t.icon,
                                count: t.showAccessBadge ? pending : 0,
                              ),
                              selectedIcon: _NavIcon(
                                icon: t.icon,
                                count: t.showAccessBadge ? pending : 0,
                              ),
                              label: Text(t.label),
                            ),
                        ],
                      ),
                      const VerticalDivider(width: 1, thickness: 1),
                      Expanded(
                        child: _TabBody(
                          index: index,
                          child: tabs[index].page,
                        ),
                      ),
                    ],
                  )
                : _TabBody(index: index, child: tabs[index].page),
          ),
          bottomNavigationBar: useRail
              ? null
              : NavigationBar(
                  selectedIndex: index,
                  animationDuration: const Duration(milliseconds: 240),
                  onDestinationSelected: _select,
                  destinations: [
                    for (final t in tabs)
                      NavigationDestination(
                        icon: _NavIcon(
                          icon: t.icon,
                          count: t.showAccessBadge ? pending : 0,
                        ),
                        selectedIcon: _NavIcon(
                          icon: t.icon,
                          count: t.showAccessBadge ? pending : 0,
                        ),
                        label: t.label,
                        tooltip: t.showAccessBadge && pending > 0
                            ? '$pending request${pending == 1 ? '' : 's'} waiting'
                            : t.label,
                      ),
                  ],
                ),
        );
      },
    );
  }
}

class _NavIcon extends StatelessWidget {
  const _NavIcon({required this.icon, required this.count});

  final IconData icon;
  final int count;

  @override
  Widget build(BuildContext context) {
    final child = Icon(icon);
    if (count <= 0) return child;
    return Badge(
      label: Text('$count'),
      backgroundColor: KopraPalette.danger,
      textColor: KopraPalette.paper,
      child: child,
    );
  }
}

/// A soft fade-and-rise when the user changes tabs.
class _TabBody extends StatelessWidget {
  const _TabBody({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final offset = Tween<Offset>(
          begin: const Offset(0, 0.015),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: offset, child: child),
        );
      },
      child: KeyedSubtree(key: ValueKey(index), child: child),
    );
  }
}

class _RoleChip extends StatelessWidget {
  const _RoleChip({required this.isFarmer, this.compact = false});

  final bool isFarmer;

  /// Phones show only the role icon so the title keeps its space; the tooltip and
  /// semantics label still explain the role.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final label = isFarmer ? 'Signed in as a farmer' : 'Signed in as a buyer';
    final chip = Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 11,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: KopraPalette.leafTint,
        borderRadius: BorderRadius.circular(KopraRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isFarmer ? Icons.agriculture_outlined : Icons.storefront_outlined,
            size: 16,
            color: KopraPalette.leaf,
          ),
          if (!compact) ...[
            const SizedBox(width: 6),
            Text(
              isFarmer ? 'Farmer' : 'Buyer',
              style: const TextStyle(
                color: KopraPalette.leafDark,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
    return Tooltip(
      message: label,
      child: Semantics(label: label, child: chip),
    );
  }
}
