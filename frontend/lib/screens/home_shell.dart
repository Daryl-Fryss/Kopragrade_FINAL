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
///
/// Wide windows get the deep-leaf workspace sidebar (216 px when there is room,
/// compact icons on smaller tablets). Phones keep the warm-white bottom bar.
/// The access destination carries a badge with the real number of open requests.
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

    void backToGrade() => _select(0);

    final tabs = <_Tab>[
      if (user.isFarmer) ...[
        const _Tab('Grade', Icons.document_scanner_outlined, UploadScreen()),
        _Tab(
          'Access',
          Icons.lock_outline,
          AccessScreen(onBackToGrade: backToGrade),
          showAccessBadge: true,
        ),
        _Tab(
          'History',
          Icons.history,
          HistoryScreen(onBackToGrade: backToGrade),
        ),
      ] else ...[
        const _Tab('Scan', Icons.document_scanner_outlined, UploadScreen()),
        _Tab(
          'Farmers',
          Icons.agriculture_outlined,
          AccessScreen(onBackToGrade: backToGrade),
          showAccessBadge: true,
        ),
        _Tab(
          'Gradings',
          Icons.history,
          HistoryScreen(onBackToGrade: backToGrade),
        ),
      ],
      _Tab(
        'Profile',
        Icons.person_outline,
        ProfileScreen(onBackToGrade: backToGrade),
      ),
    ];
    final index = _index.clamp(0, tabs.length - 1);

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= KopraBreakpoints.medium;
        final extended = constraints.maxWidth >= KopraBreakpoints.wide;
        final showTagline = constraints.maxWidth >= 760;

        return Scaffold(
          backgroundColor: KopraPalette.canvas,
          appBar: AppBar(
            titleSpacing: 24,
            backgroundColor: KopraPalette.warmPaper,
            title: const KopraBrandLockup(),
            actions: [
              if (showTagline)
                Text(
                  'Made for a better harvest',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: KopraPalette.muted,
                        fontSize: 13.5,
                      ),
                ),
              SizedBox(width: showTagline ? 20 : 0),
              RolePill(role: user.role),
              const SizedBox(width: 20),
            ],
          ),
          body: SafeArea(
            top: false,
            child: useRail
                ? Row(
                    children: [
                      _WorkspaceSidebar(
                        extended: extended,
                        tabs: tabs,
                        selectedIndex: index,
                        pending: pending,
                        onSelect: _select,
                      ),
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
              : _PhoneNavigationBar(
                  index: index,
                  tabs: tabs,
                  pending: pending,
                  onSelect: _select,
                ),
        );
      },
    );
  }
}

/// Deep-leaf desktop workspace rail. A real [NavigationRail] keeps focus,
/// keyboard and screen-reader behaviour, while the surrounding column adds the
/// workspace label and the quiet closing note from the brand.
class _WorkspaceSidebar extends StatelessWidget {
  const _WorkspaceSidebar({
    required this.extended,
    required this.tabs,
    required this.selectedIndex,
    required this.pending,
    required this.onSelect,
  });

  final bool extended;
  final List<_Tab> tabs;
  final int selectedIndex;
  final int pending;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: extended ? 216 : 88,
      color: KopraPalette.sidebar,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 26),
          if (extended)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Text(
                'YOUR WORKSPACE',
                style: TextStyle(
                  color: KopraPalette.paper.withAlpha(150),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                ),
              ),
            )
          else
            Icon(
              Icons.workspaces_outline,
              size: 20,
              color: KopraPalette.paper.withAlpha(140),
            ),
          const SizedBox(height: 10),
          Expanded(
            child: NavigationRail(
              extended: extended,
              minWidth: 88,
              minExtendedWidth: 216,
              backgroundColor: Colors.transparent,
              selectedIndex: selectedIndex,
              onDestinationSelected: onSelect,
              groupAlignment: -1,
              useIndicator: true,
              indicatorColor: KopraPalette.sidebarActive,
              selectedIconTheme: const IconThemeData(
                color: KopraPalette.paper,
                size: 22,
              ),
              unselectedIconTheme: IconThemeData(
                color: KopraPalette.paper.withAlpha(190),
                size: 22,
              ),
              selectedLabelTextStyle: const TextStyle(
                color: KopraPalette.sidebarInk,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
              unselectedLabelTextStyle: TextStyle(
                color: KopraPalette.paper.withAlpha(205),
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
              destinations: [
                for (var i = 0; i < tabs.length; i++)
                  NavigationRailDestination(
                    icon: _NavIcon(
                      icon: tabs[i].icon,
                      count: tabs[i].showAccessBadge ? pending : 0,
                      onDark: true,
                    ),
                    selectedIcon: _NavIcon(
                      icon: tabs[i].icon,
                      count: tabs[i].showAccessBadge ? pending : 0,
                      selected: true,
                      onDark: true,
                    ),
                    label: Text(tabs[i].label),
                  ),
              ],
            ),
          ),
          if (extended) const _SidebarClosingNote(),
          SizedBox(height: extended ? 24 : 16),
        ],
      ),
    );
  }
}

class _SidebarClosingNote extends StatelessWidget {
  const _SidebarClosingNote();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(height: 1, color: KopraPalette.paper.withAlpha(28)),
          const SizedBox(height: 18),
          const Icon(
            Icons.eco_outlined,
            size: 20,
            color: KopraPalette.sunshine,
          ),
          const SizedBox(height: 12),
          Text(
            'Good quality starts\nwith a clear view.',
            style: TextStyle(
              color: KopraPalette.sidebarInk.withAlpha(235),
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'A little clarity.\nA better harvest.',
            style: TextStyle(
              color: KopraPalette.paper.withAlpha(165),
              fontSize: 12.5,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }
}

class _PhoneNavigationBar extends StatelessWidget {
  const _PhoneNavigationBar({
    required this.index,
    required this.tabs,
    required this.pending,
    required this.onSelect,
  });

  final int index;
  final List<_Tab> tabs;
  final int pending;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: KopraPalette.warmPaper,
        border: Border(top: BorderSide(color: KopraPalette.line)),
      ),
      child: NavigationBar(
        backgroundColor: KopraPalette.warmPaper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 72,
        selectedIndex: index,
        animationDuration: const Duration(milliseconds: 240),
        onDestinationSelected: onSelect,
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
                selected: true,
              ),
              label: t.label,
              tooltip: t.showAccessBadge && pending > 0
                  ? '$pending request${pending == 1 ? '' : 's'} waiting'
                  : t.label,
            ),
        ],
      ),
    );
  }
}

class _NavIcon extends StatelessWidget {
  const _NavIcon({
    required this.icon,
    required this.count,
    this.selected = false,
    this.onDark = false,
  });

  final IconData icon;
  final int count;
  final bool selected;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final mark = Icon(icon);
    Widget child = mark;
    if (selected) {
      child = Stack(
        clipBehavior: Clip.none,
        children: [
          mark,
          Positioned(
            right: -7,
            top: -3,
            child: Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: KopraPalette.sunshine,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      );
    }
    if (count <= 0) return child;
    return Badge(
      label: Text('$count'),
      backgroundColor: onDark ? KopraPalette.sunshine : KopraPalette.danger,
      textColor: onDark ? KopraPalette.leafDeep : KopraPalette.paper,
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
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) {
      return KeyedSubtree(key: ValueKey(index), child: child);
    }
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
