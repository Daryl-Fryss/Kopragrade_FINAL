import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/access.dart';
import '../providers/providers.dart';
import '../services/access_service.dart';
import '../widgets/common.dart';

/// Privacy entry point. Buyers request access here; farmers approve, reject and revoke it.
class AccessScreen extends ConsumerWidget {
  const AccessScreen({super.key, this.onBackToGrade});

  /// Optional shortcut back to the Grade/Scan destination. Null when the screen is
  /// rendered on its own (for example in a widget test).
  final VoidCallback? onBackToGrade;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    if (user == null) return const SizedBox.shrink();
    return user.isFarmer
        ? _FarmerAccessView(onBackToGrade: onBackToGrade)
        : _BuyerAccessView(onBackToGrade: onBackToGrade);
  }
}

// ---------------------------------------------------------------- shared pieces

({String label, Color color, IconData icon}) _statusStyle(String status) =>
    switch (status) {
      'approved' => (
          label: 'Approved',
          color: KopraPalette.leaf,
          icon: Icons.verified_user_outlined,
        ),
      'pending' => (
          label: 'Pending',
          color: KopraPalette.amber,
          icon: Icons.hourglass_top_rounded,
        ),
      'rejected' => (
          label: 'Rejected',
          color: KopraPalette.danger,
          icon: Icons.block_outlined,
        ),
      _ => (
          label: 'Revoked',
          color: KopraPalette.muted,
          icon: Icons.link_off,
        ),
    };

class _StatusChip extends StatelessWidget {
  const _StatusChip(this.status);
  final String status;

  @override
  Widget build(BuildContext context) {
    final style = _statusStyle(status);
    return StatusPill(
      label: style.label,
      color: style.color,
      icon: style.icon,
    );
  }
}

class _Initials extends StatelessWidget {
  const _Initials(this.name);
  final String name;

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+'));
    final initials =
        parts.take(2).map((p) => p.isEmpty ? '' : p[0]).join().toUpperCase();
    return Container(
      height: 42,
      width: 42,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: KopraPalette.leafTint,
        shape: BoxShape.circle,
      ),
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 13,
          color: KopraPalette.leafDark,
        ),
      ),
    );
  }
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(88, 44),
            backgroundColor: destructive ? KopraPalette.danger : null,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

Widget _errorView(Object error, VoidCallback retry) => Center(
      child: Padding(
        padding: const EdgeInsets.all(KopraSpace.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ErrorBanner(ApiException.from(error).message),
              const SizedBox(height: KopraSpace.lg),
              OutlinedButton(onPressed: retry, child: const Text('Try again')),
            ],
          ),
        ),
      ),
    );

// ------------------------------------------------------------------ buyer view

enum _BuyerTab { farmers, requests }

class _BuyerAccessView extends ConsumerStatefulWidget {
  const _BuyerAccessView({this.onBackToGrade});

  final VoidCallback? onBackToGrade;

  @override
  ConsumerState<_BuyerAccessView> createState() => _BuyerAccessViewState();
}

class _BuyerAccessViewState extends ConsumerState<_BuyerAccessView> {
  _BuyerTab _tab = _BuyerTab.farmers;
  final _search = TextEditingController();
  String _query = '';
  Timer? _debounce;
  final Set<int> _busy = <int>{};

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  Future<void> _ask(AccessService service, FarmerDirectoryEntry farmer) async {
    final message = await showDialog<String>(
      context: context,
      builder: (_) => _RequestDialog(farmerName: farmer.name),
    );
    if (message == null || !mounted) return;

    setState(() => _busy.add(farmer.userId));
    try {
      await service.requestAccess(farmerId: farmer.userId, message: message);
      if (!mounted) return;
      AppNotification.success(
        'Request sent to ${farmer.name}. You will see their records after they approve.',
      );
      ref.invalidate(farmerDirectoryProvider(_query));
      ref.invalidate(myRequestsProvider);
      ref.invalidate(accessSummaryProvider);
    } catch (e) {
      if (mounted) AppNotification.error(ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy.remove(farmer.userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(accessServiceProvider);
    return ResponsiveBody(
      maxWidth: 1020,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              KopraSpace.xl,
              KopraSpace.lg,
              KopraSpace.xl,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  eyebrow: 'A clearer look at your harvest',
                  title: 'Farmer access',
                  subtitle: 'Copra records are private. Ask a farmer first.',
                  actions: widget.onBackToGrade == null
                      ? null
                      : _BackToGradeAction(widget.onBackToGrade!),
                ),
                const SizedBox(height: KopraSpace.lg),
                SegmentedButton<_BuyerTab>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: _BuyerTab.farmers,
                      label: Text('Find farmers'),
                      icon: Icon(Icons.agriculture_outlined),
                    ),
                    ButtonSegment(
                      value: _BuyerTab.requests,
                      label: Text('My requests'),
                      icon: Icon(Icons.outbox_outlined),
                    ),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (value) =>
                      setState(() => _tab = value.first),
                ),
                const SizedBox(height: KopraSpace.md),
              ],
            ),
          ),
          Expanded(
            child: switch (_tab) {
              _BuyerTab.farmers => _farmers(service),
              _BuyerTab.requests => _requests(),
            },
          ),
        ],
      ),
    );
  }

  Widget _farmers(AccessService service) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            KopraSpace.xl,
            0,
            KopraSpace.xl,
            KopraSpace.md,
          ),
          child: TextField(
            controller: _search,
            onChanged: (value) {
              setState(() {}); // show/hide the clear button immediately
              _onSearch(value);
            },
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search farmers by name',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                    ),
            ),
          ),
        ),
        Expanded(
          child: ref.watch(farmerDirectoryProvider(_query)).when(
                loading: () => const LoadingState(label: 'Loading farmers…'),
                error: (e, _) => _errorView(
                  e,
                  () => ref.invalidate(farmerDirectoryProvider(_query)),
                ),
                data: (page) {
                  if (page.items.isEmpty) {
                    return EmptyState(
                      icon: Icons.search_off,
                      title: _query.isEmpty
                          ? 'No farmers registered yet'
                          : 'No matching farmers',
                      message: _query.isEmpty
                          ? 'When a farmer creates an account, they appear here.'
                          : 'Try a different name or clear the search.',
                    );
                  }
                  return RefreshIndicator(
                    onRefresh: () async {
                      ref.invalidate(farmerDirectoryProvider(_query));
                      await ref.read(farmerDirectoryProvider(_query).future);
                    },
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(
                        KopraSpace.xl,
                        0,
                        KopraSpace.xl,
                        KopraSpace.xxl,
                      ),
                      itemCount: page.items.length,
                      itemBuilder: (context, i) {
                        final farmer = page.items[i];
                        final busy = _busy.contains(farmer.userId);
                        return SurfaceCard(
                          margin: const EdgeInsets.only(
                            bottom: KopraSpace.sm,
                          ),
                          child: Row(
                            children: [
                              _Initials(farmer.name),
                              const SizedBox(width: KopraSpace.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      farmer.name,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleSmall,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      switch (farmer.requestStatus) {
                                        'pending' =>
                                          'Waiting for the farmer to decide',
                                        'approved' =>
                                          'You can view this farmer\'s records',
                                        'rejected' => 'Request was rejected',
                                        'revoked' => 'Access was revoked',
                                        _ => 'No access requested yet',
                                      },
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: KopraSpace.sm),
                              if (farmer.requestStatus != null &&
                                  farmer.requestStatus != 'rejected' &&
                                  farmer.requestStatus != 'revoked')
                                _StatusChip(farmer.requestStatus!)
                              else
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 44),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    textStyle: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  onPressed:
                                      busy ? null : () => _ask(service, farmer),
                                  child: busy
                                      ? const SizedBox(
                                          height: 16,
                                          width: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Text(
                                          farmer.requestStatus == null
                                              ? 'Request'
                                              : 'Ask again',
                                        ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
        ),
      ],
    );
  }

  Widget _requests() {
    return ref.watch(myRequestsProvider).when(
          loading: () => const LoadingState(label: 'Loading requests…'),
          error: (e, _) =>
              _errorView(e, () => ref.invalidate(myRequestsProvider)),
          data: (page) {
            if (page.items.isEmpty) {
              return const EmptyState(
                icon: Icons.outbox_outlined,
                title: 'No access requests yet',
                message:
                    'Open "Find farmers" and request access to the farmer you buy from.',
              );
            }
            return RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(myRequestsProvider);
                await ref.read(myRequestsProvider.future);
              },
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(
                  KopraSpace.xl,
                  0,
                  KopraSpace.xl,
                  KopraSpace.xxl,
                ),
                itemCount: page.items.length,
                itemBuilder: (context, i) =>
                    _RequestCard(page.items[i], isBuyer: true),
              ),
            );
          },
        );
  }
}

class _RequestDialog extends StatefulWidget {
  const _RequestDialog({required this.farmerName});
  final String farmerName;

  @override
  State<_RequestDialog> createState() => _RequestDialogState();
}

class _RequestDialogState extends State<_RequestDialog> {
  final _message = TextEditingController();

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Request access from ${widget.farmerName}?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'They will see your name and email, and can approve, reject or later revoke this request.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: KopraSpace.lg),
          TextField(
            controller: _message,
            maxLength: 255,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Message (optional)',
              hintText: 'Tell the farmer who you are and why you need access.',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
          onPressed: () => Navigator.pop(context, _message.text.trim()),
          child: const Text('Send request'),
        ),
      ],
    );
  }
}

// ----------------------------------------------------------------- farmer view

enum _FarmerTab { requests, buyers }

class _FarmerAccessView extends ConsumerStatefulWidget {
  const _FarmerAccessView({this.onBackToGrade});

  final VoidCallback? onBackToGrade;

  @override
  ConsumerState<_FarmerAccessView> createState() => _FarmerAccessViewState();
}

class _FarmerAccessViewState extends ConsumerState<_FarmerAccessView> {
  _FarmerTab _tab = _FarmerTab.requests;
  final Set<int> _busy = <int>{};

  void _refreshAll() {
    ref.invalidate(incomingRequestsProvider);
    ref.invalidate(authorizedBuyersProvider);
    ref.invalidate(accessSummaryProvider);
  }

  Future<void> _decide(AccessRequestInfo request, bool approve) async {
    final name = request.buyer.name;
    final sure = await _confirm(
      context,
      title: approve ? 'Approve $name?' : 'Reject $name?',
      message: approve
          ? 'They will be able to view all of your copra photos and grading results until you revoke access.'
          : 'They will not see your records. They can send another request later.',
      confirmLabel: approve ? 'Approve' : 'Reject',
      destructive: !approve,
    );
    if (!sure || !mounted) return;

    setState(() => _busy.add(request.requestId));
    try {
      await ref.read(accessServiceProvider).respond(request.requestId, approve);
      if (!mounted) return;
      AppNotification.success(
        approve ? 'Access approved for $name.' : 'Request from $name rejected.',
      );
      _refreshAll();
    } catch (e) {
      if (mounted) AppNotification.error(ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy.remove(request.requestId));
    }
  }

  Future<void> _revoke(AccessRequestInfo request) async {
    final name = request.buyer.name;
    final sure = await _confirm(
      context,
      title: 'Revoke $name\'s access?',
      message:
          'They will immediately stop seeing your copra photos and grading results.',
      confirmLabel: 'Revoke',
      destructive: true,
    );
    if (!sure || !mounted) return;

    setState(() => _busy.add(request.requestId));
    try {
      await ref.read(accessServiceProvider).revoke(request.requestId);
      if (!mounted) return;
      AppNotification.success('Access revoked for $name.');
      _refreshAll();
    } catch (e) {
      if (mounted) AppNotification.error(ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy.remove(request.requestId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(accessSummaryProvider);
    final pending = summary.valueOrNull?.pendingIncoming ?? 0;
    return ResponsiveBody(
      maxWidth: 1020,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              KopraSpace.xl,
              KopraSpace.lg,
              KopraSpace.xl,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  eyebrow: 'A clearer look at your harvest',
                  title: 'Buyer access',
                  subtitle:
                      'You decide who can see your copra samples and results.',
                  actions: widget.onBackToGrade == null
                      ? null
                      : _BackToGradeAction(widget.onBackToGrade!),
                ),
                const SizedBox(height: KopraSpace.md),
                _SummaryStrip(
                  pending: pending,
                  approved: summary.valueOrNull?.approvedBuyers ?? 0,
                ),
                const SizedBox(height: KopraSpace.md),
                SegmentedButton<_FarmerTab>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: _FarmerTab.requests,
                      label: Text(
                        pending > 0 ? 'Requests ($pending)' : 'Requests',
                      ),
                      icon: const Icon(Icons.mark_email_unread_outlined),
                    ),
                    const ButtonSegment(
                      value: _FarmerTab.buyers,
                      label: Text('Authorized'),
                      icon: Icon(Icons.verified_user_outlined),
                    ),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (value) =>
                      setState(() => _tab = value.first),
                ),
                const SizedBox(height: KopraSpace.md),
              ],
            ),
          ),
          Expanded(
            child: switch (_tab) {
              _FarmerTab.requests => _incoming(),
              _FarmerTab.buyers => _buyers(),
            },
          ),
        ],
      ),
    );
  }

  Widget _incoming() {
    return ref.watch(incomingRequestsProvider).when(
          loading: () => const LoadingState(label: 'Loading requests…'),
          error: (e, _) =>
              _errorView(e, () => ref.invalidate(incomingRequestsProvider)),
          data: (page) {
            if (page.items.isEmpty) {
              return const EmptyState(
                icon: Icons.mark_email_read_outlined,
                title: 'No access requests',
                message:
                    'When a buyer asks to view your records, their request appears here.',
              );
            }
            return RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(incomingRequestsProvider);
                await ref.read(incomingRequestsProvider.future);
              },
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(
                  KopraSpace.xl,
                  0,
                  KopraSpace.xl,
                  KopraSpace.xxl,
                ),
                itemCount: page.items.length,
                itemBuilder: (context, i) {
                  final request = page.items[i];
                  final busy = _busy.contains(request.requestId);
                  return _RequestCard(
                    request,
                    isBuyer: false,
                    busy: busy,
                    onApprove:
                        request.isPending ? () => _decide(request, true) : null,
                    onReject: request.isPending
                        ? () => _decide(request, false)
                        : null,
                  );
                },
              ),
            );
          },
        );
  }

  Widget _buyers() {
    return ref.watch(authorizedBuyersProvider).when(
          loading: () =>
              const LoadingState(label: 'Loading authorized buyers…'),
          error: (e, _) =>
              _errorView(e, () => ref.invalidate(authorizedBuyersProvider)),
          data: (page) {
            if (page.items.isEmpty) {
              return const EmptyState(
                icon: Icons.people_outline,
                title: 'No authorized buyers',
                message:
                    'Approved buyers will be listed here. You can revoke access at any time.',
              );
            }
            return RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(authorizedBuyersProvider);
                await ref.read(authorizedBuyersProvider.future);
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  KopraSpace.xl,
                  0,
                  KopraSpace.xl,
                  KopraSpace.xxl,
                ),
                children: [
                  for (final request in page.items)
                    SurfaceCard(
                      margin: const EdgeInsets.only(bottom: KopraSpace.sm),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final compact = constraints.maxWidth < 420;
                          final revoke = _busy.contains(request.requestId)
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : TextButton.icon(
                                  style: TextButton.styleFrom(
                                    foregroundColor: KopraPalette.danger,
                                  ),
                                  onPressed: () => _revoke(request),
                                  icon: const Icon(Icons.link_off, size: 18),
                                  label: const Text('Revoke'),
                                );
                          final details = Row(
                            children: [
                              _Initials(request.buyer.name),
                              const SizedBox(width: KopraSpace.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      request.buyer.name,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleSmall,
                                    ),
                                    if (request.buyer.email != null)
                                      Text(
                                        request.buyer.email!,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    if (request.respondedAt != null)
                                      Text(
                                        'Approved ${DateFormat('MMM d, y').format(request.respondedAt!)}',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                      ),
                                  ],
                                ),
                              ),
                              if (!compact) ...[
                                const SizedBox(width: KopraSpace.sm),
                                revoke,
                              ],
                            ],
                          );
                          if (!compact) return details;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              details,
                              const SizedBox(height: KopraSpace.xs),
                              Align(
                                alignment: Alignment.centerRight,
                                child: revoke,
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
  }
}

class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({required this.pending, required this.approved});
  final int pending;
  final int approved;

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, String value, String label, Color color) =>
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: KopraSpace.md,
              vertical: KopraSpace.md,
            ),
            decoration: BoxDecoration(
              color: KopraPalette.paper,
              borderRadius: BorderRadius.circular(KopraRadius.md),
              border: Border.all(color: KopraPalette.line),
            ),
            child: Row(
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(width: KopraSpace.sm),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: color,
                                  fontWeight: FontWeight.w800,
                                ),
                      ),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

    return Row(
      children: [
        tile(
          Icons.hourglass_top_rounded,
          '$pending',
          'Waiting',
          KopraPalette.amber,
        ),
        const SizedBox(width: KopraSpace.sm),
        tile(
          Icons.verified_user_outlined,
          '$approved',
          'Approved',
          KopraPalette.leaf,
        ),
      ],
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard(
    this.request, {
    required this.isBuyer,
    this.busy = false,
    this.onApprove,
    this.onReject,
  });

  final AccessRequestInfo request;
  final bool isBuyer;
  final bool busy;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  @override
  Widget build(BuildContext context) {
    final person = isBuyer ? request.farmer : request.buyer;
    final when = DateFormat('MMM d, y  h:mm a').format(request.requestedAt);
    return SurfaceCard(
      margin: const EdgeInsets.only(bottom: KopraSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 420;
              final details = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Initials(person.name),
                  const SizedBox(width: KopraSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          person.name,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        if (!isBuyer && (person.email ?? '').isNotEmpty)
                          Text(
                            person.email!,
                            style: Theme.of(context).textTheme.bodySmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        Text(
                          'Requested $when',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: KopraSpace.sm),
                    _StatusChip(request.status),
                  ],
                ],
              );
              if (!compact) return details;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  details,
                  const SizedBox(height: KopraSpace.sm),
                  _StatusChip(request.status),
                ],
              );
            },
          ),
          if ((request.message ?? '').isNotEmpty) ...[
            const SizedBox(height: KopraSpace.md),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(KopraSpace.md),
              decoration: BoxDecoration(
                color: KopraPalette.canvas,
                borderRadius: BorderRadius.circular(KopraRadius.sm),
                border: Border.all(color: KopraPalette.line),
              ),
              child: Text(
                '“${request.message}”',
                style: const TextStyle(fontStyle: FontStyle.italic),
              ),
            ),
          ],
          if (onApprove != null || onReject != null) ...[
            const SizedBox(height: KopraSpace.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy ? null : onReject,
                    child: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: KopraSpace.sm),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: busy ? null : onApprove,
                    child: busy
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Approve'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A small, optional shortcut used by the after-login shell. The screen keeps
/// working without it when rendered on its own.
class _BackToGradeAction extends StatelessWidget {
  const _BackToGradeAction(this.onPressed);

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
      icon: const Icon(Icons.arrow_back_rounded, size: 18),
      label: const Text('Back to Grade'),
    );
  }
}
