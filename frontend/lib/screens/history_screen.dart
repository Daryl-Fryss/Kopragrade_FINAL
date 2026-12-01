import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../core/config.dart';
import '../core/theme.dart';
import '../models/grading.dart';
import '../providers/history_controller.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import '../widgets/secure_photo.dart';
import '../widgets/transitions.dart';
import 'result_screen.dart';

/// Farmers see their own gradings. Buyers have two separate lists: their own scans
/// (private to them) and records from farmers who approved their access. The API keeps
/// the two scopes apart, and the photos stay protected too.
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String value) {
    setState(() {}); // show/hide the clear icon immediately
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      final isBuyer = ref.read(authProvider).user?.isBuyer ?? false;
      final scope = isBuyer
          ? ref.read(historyScopeProvider)
          : HistoryScope.own;
      ref.read(historyProvider(scope).notifier).setQuery(value);
    });
  }

  void _clearSearch(HistoryController controller) {
    _debounce?.cancel();
    _search.clear();
    controller.setQuery('');
    setState(() {});
  }

  void _clearFilters(HistoryController controller) {
    _debounce?.cancel();
    _search.clear();
    controller.clearFilters();
    setState(() {});
  }

  Future<void> _pickRange(HistoryState s) async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: now,
      initialDateRange: s.range,
      helpText: 'Filter gradings by date',
    );
    if (picked != null) {
      final isBuyer = ref.read(authProvider).user?.isBuyer ?? false;
      final scope = isBuyer ? ref.read(historyScopeProvider) : HistoryScope.own;
      ref.read(historyProvider(scope).notifier).setRange(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBuyer = ref.watch(authProvider).user?.isBuyer ?? false;
    final selected = ref.watch(historyScopeProvider);
    final scope = isBuyer ? selected : HistoryScope.own;
    final own = scope == HistoryScope.own;
    final state = ref.watch(historyProvider(scope));
    final controller = ref.read(historyProvider(scope).notifier);
    final day = DateFormat('MMM d');

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            KopraSpace.xl,
            KopraSpace.lg,
            KopraSpace.xl,
            0,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1020),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeader(
                    eyebrow: !isBuyer
                        ? 'Records'
                        : own
                        ? 'My scans'
                        : 'Shared with you',
                    title: !isBuyer
                        ? 'Your grading history'
                        : own
                        ? 'My copra scans'
                        : 'Shared copra gradings',
                    subtitle: !isBuyer
                        ? 'Every sample you have graded, newest first.'
                        : own
                        ? 'Photos you scanned yourself. Only you can see these records.'
                        : 'Only records from farmers who approved your access request.',
                  ),
                  if (isBuyer) ...[
                    const SizedBox(height: KopraSpace.md),
                    SegmentedButton<HistoryScope>(
                      segments: const [
                        ButtonSegment(
                          value: HistoryScope.own,
                          icon: Icon(Icons.person_outline, size: 18),
                          label: Text('My samples'),
                        ),
                        ButtonSegment(
                          value: HistoryScope.farmers,
                          icon: Icon(Icons.agriculture_outlined, size: 18),
                          label: Text('Farmers'),
                        ),
                      ],
                      selected: {scope},
                      showSelectedIcon: false,
                      onSelectionChanged: (value) {
                        _debounce?.cancel();
                        _search.clear();
                        ref.read(historyScopeProvider.notifier).state =
                            value.first;
                      },
                    ),
                  ],
                  const SizedBox(height: KopraSpace.md),
                  _FilterBar(
                    state: state,
                    controller: controller,
                    searchController: _search,
                    onSearchChanged: _onSearch,
                    onClearSearch: () => _clearSearch(controller),
                    onClearFilters: () => _clearFilters(controller),
                    rangeLabel: state.range == null
                        ? 'Any date'
                        : '${day.format(state.range?.start ?? DateTime.now())} – '
                              '${day.format(state.range?.end ?? DateTime.now())}',
                    onPickRange: () => _pickRange(state),
                  ),
                  if (state.error != null && state.items.isNotEmpty) ...[
                    const SizedBox(height: KopraSpace.md),
                    NoticeBanner(
                      state.error ?? '',
                      tone: NoticeTone.error,
                      action: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: controller.refresh,
                          child: const Text('Try again'),
                        ),
                      ),
                    ),
                  ],
                  if (state.items.isNotEmpty) ...[
                    const SizedBox(height: KopraSpace.md),
                    Text(
                      '${state.total} grading${state.total == 1 ? '' : 's'}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: KopraSpace.md),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: _body(context, state, controller, isBuyer: isBuyer, own: own),
        ),
      ],
    );
  }

  Widget _body(
    BuildContext context,
    HistoryState state,
    HistoryController controller, {
    required bool isBuyer,
    required bool own,
  }) {
    if (state.loading && state.items.isEmpty) {
      return const LoadingState(label: 'Loading gradings…');
    }
    if (state.error != null && state.items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(KopraSpace.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ErrorBanner(state.error ?? ''),
                const SizedBox(height: KopraSpace.lg),
                OutlinedButton(
                  onPressed: controller.refresh,
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (state.items.isEmpty) {
      if (state.hasFilters) {
        return EmptyState(
          icon: Icons.filter_alt_off_outlined,
          title: 'No results match these filters',
          message: 'Try another grade or date range, or clear the filters.',
          action: OutlinedButton(
            onPressed: () => _clearFilters(controller),
            child: const Text('Clear filters'),
          ),
        );
      }
      if (isBuyer && own) {
        return const EmptyState(
          icon: Icons.document_scanner_outlined,
          title: 'No scans yet',
          message:
              'Open the Scan tab and upload a photo of dried copra. Your scans '
              'are private to you and appear here only for your account.',
        );
      }
      if (isBuyer) {
        return const EmptyState(
          icon: Icons.lock_outline,
          title: 'No shared gradings yet',
          message:
              'Copra records are private. Open the Farmers tab, request access '
              'from a farmer, and their gradings will appear here after approval.',
        );
      }
      return const EmptyState(
        icon: Icons.inventory_2_outlined,
        title: 'No gradings yet',
        message:
            'Open the Grade tab and upload a photo of dried copra to create '
            'your first record.',
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1020),
        child: RefreshIndicator(
          onRefresh: controller.refresh,
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(
              KopraSpace.xl,
              0,
              KopraSpace.xl,
              KopraSpace.xxl,
            ),
            itemCount: state.items.length + (state.hasMore ? 1 : 0),
            itemBuilder: (context, i) {
              if (i == state.items.length) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: KopraSpace.sm),
                  child: state.loadingMore
                      ? const LoadingState(label: 'Loading more…')
                      : OutlinedButton(
                          onPressed: controller.loadMore,
                          child: const Text('Load more'),
                        ),
                );
              }
              return _HistoryTile(
                state.items[i],
                showFarmer: isBuyer && !own,
              );
            },
          ),
        ),
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.state,
    required this.controller,
    required this.searchController,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onClearFilters,
    required this.rangeLabel,
    required this.onPickRange,
  });

  final HistoryState state;
  final HistoryController controller;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final VoidCallback onClearFilters;
  final String rangeLabel;
  final VoidCallback onPickRange;

  @override
  Widget build(BuildContext context) {
    final grade = Container(
      padding: const EdgeInsets.symmetric(horizontal: KopraSpace.md),
      decoration: BoxDecoration(
        color: KopraPalette.paper,
        borderRadius: BorderRadius.circular(KopraRadius.sm),
        border: Border.all(color: KopraPalette.line),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: state.grade,
          isExpanded: true,
          hint: const Text('All grades'),
          borderRadius: BorderRadius.circular(KopraRadius.md),
          onChanged: controller.setGrade,
          style: Theme.of(context).textTheme.bodyMedium,
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('All grades'),
            ),
            ...AppConfig.grades.map(
              (g) => DropdownMenuItem<String?>(
                value: g,
                child: Text(g),
              ),
            ),
          ],
        ),
      ),
    );
    final date = OutlinedButton.icon(
      onPressed: onPickRange,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
      ),
      icon: const Icon(Icons.date_range_outlined, size: 18),
      label: Text(
        rangeLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    final search = TextField(
      controller: searchController,
      onChanged: onSearchChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search sample code or farmer',
        prefixIcon: const Icon(Icons.search, size: 20),
        suffixIcon: searchController.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                onPressed: onClearSearch,
                icon: const Icon(Icons.close, size: 18),
              ),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 14,
        ),
      ),
    );
    final clear = state.hasFilters
        ? TextButton(
            onPressed: onClearFilters,
            child: const Text('Clear filters'),
          )
        : null;

    return SurfaceCard(
      padding: const EdgeInsets.symmetric(
        horizontal: KopraSpace.md,
        vertical: KopraSpace.sm,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 760;
          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                search,
                const SizedBox(height: KopraSpace.sm),
                Row(
                  children: [
                    Expanded(child: grade),
                    const SizedBox(width: KopraSpace.sm),
                    Expanded(child: date),
                  ],
                ),
                if (clear != null)
                  Align(alignment: Alignment.centerRight, child: clear),
              ],
            );
          }
          return Row(
            children: [
              Expanded(flex: 4, child: search),
              const SizedBox(width: KopraSpace.md),
              SizedBox(width: 170, child: grade),
              const SizedBox(width: KopraSpace.sm),
              date,
              if (clear != null) ...[
                const SizedBox(width: KopraSpace.sm),
                clear,
              ],
            ],
          );
        },
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile(this.g, {required this.showFarmer});
  final Grading g;
  final bool showFarmer;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      margin: const EdgeInsets.only(bottom: KopraSpace.sm),
      padding: EdgeInsets.zero,
      onTap: () => Navigator.of(context).push(
        kopraPageRoute(ResultScreen(gradingId: g.id)),
      ),
      semanticLabel: 'Open grading ${g.sampleCode}',
      child: Padding(
        padding: const EdgeInsets.all(KopraSpace.md),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(KopraRadius.sm),
              child: SecurePhoto(g.imageUrl, height: 76, width: 76),
            ),
            const SizedBox(width: KopraSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    g.sampleCode,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: KopraSpace.sm),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: KopraSpace.sm,
                    runSpacing: KopraSpace.xs,
                    children: [
                      GradeBadge(g.grade),
                      if (g.needsReview)
                        const StatusPill(
                          label: 'Needs review',
                          color: KopraPalette.amber,
                          icon: Icons.warning_amber_rounded,
                        ),
                    ],
                  ),
                  const SizedBox(height: KopraSpace.sm),
                  Wrap(
                    spacing: KopraSpace.sm,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        DateFormat('MMM d, y').format(g.classifiedAt),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        '${g.confidence.toStringAsFixed(0)}% confidence',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (showFarmer)
                        Text(
                          g.farmerName,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: KopraSpace.xs),
            const Icon(
              Icons.chevron_right_rounded,
              color: KopraPalette.muted,
            ),
          ],
        ),
      ),
    );
  }
}
