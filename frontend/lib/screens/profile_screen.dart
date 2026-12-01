import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/theme.dart';
import '../core/validators.dart';
import '../models/app_user.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import '../widgets/password_dialogs.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key, this.onBackToGrade});

  /// Optional shortcut back to the Grade/Scan destination. Null when the screen
  /// is rendered on its own (for example in a widget test).
  final VoidCallback? onBackToGrade;

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _contact;
  bool _busy = false;
  String? _error;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authProvider).user;
    _name = TextEditingController(text: user?.name ?? '');
    _contact = TextEditingController(text: user?.contact ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _contact.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
      _saved = false;
    });
    try {
      await ref
          .read(authProvider.notifier)
          .updateProfile(name: _name.text, contact: _contact.text);
      if (!mounted) return;
      setState(() => _saved = true);
      AppNotification.success('Profile updated.');
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
          'You will need to sign in again to see your gradings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(88, 44),
              backgroundColor: KopraPalette.danger,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (sure == true) await ref.read(authProvider.notifier).logout();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    if (user == null) return const SizedBox.shrink();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(
                eyebrow: 'A clearer look at your harvest',
                title: 'Profile',
                subtitle:
                    'Your account details, contact information and security.',
                actions: widget.onBackToGrade == null
                    ? null
                    : OutlinedButton.icon(
                        onPressed: widget.onBackToGrade,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: const Text('Back to Grade'),
                      ),
              ),
              _AccountHeader(user: user),
              const SizedBox(height: KopraSpace.xxl),
              const SectionHeading(
                'Personal details',
                subtitle:
                    'Your name is shown to the other side of an access request.',
              ),
              Form(
                key: _formKey,
                child: SurfaceCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null) ...[
                        ErrorBanner(_error ?? ''),
                        const SizedBox(height: KopraSpace.lg),
                      ] else if (_saved) ...[
                        const NoticeBanner(
                          'Your profile is up to date.',
                          tone: NoticeTone.success,
                          title: 'Saved',
                        ),
                        const SizedBox(height: KopraSpace.lg),
                      ],
                      TextFormField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Full name',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        validator: validateName,
                      ),
                      const SizedBox(height: KopraSpace.lg),
                      TextFormField(
                        controller: _contact,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.done,
                        decoration: InputDecoration(
                          labelText: 'Contact info (optional)',
                          helperText: user.isFarmer
                              ? 'Phone number or another way buyers can reach you.'
                              : 'Phone number or another way farmers can reach you.',
                          prefixIcon: const Icon(Icons.phone_outlined),
                        ),
                        validator: validateContact,
                      ),
                      const SizedBox(height: KopraSpace.xl),
                      Align(
                        alignment: Alignment.centerRight,
                        child: SizedBox(
                          width: 200,
                          child: FilledButton(
                            onPressed: _busy ? null : _save,
                            child: _busy
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: KopraPalette.paper,
                                    ),
                                  )
                                : const Text('Save changes'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: KopraSpace.xxl),
              const SectionHeading(
                'Security',
                subtitle: 'Change the password you use to sign in.',
              ),
              SurfaceCard(
                padding: const EdgeInsets.all(20),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 520;
                    final copy = Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: const BoxDecoration(
                            color: KopraPalette.leafTint,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.lock_outline,
                            color: KopraPalette.leafDark,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: KopraSpace.md),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Password',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: KopraPalette.ink,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'You will be signed out after changing it.',
                                style: TextStyle(
                                  color: KopraPalette.muted,
                                  fontSize: 13,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                    final action = OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => showChangePasswordDialog(context),
                      style: OutlinedButton.styleFrom(
                        minimumSize: Size(compact ? 0 : 170, 44),
                      ),
                      icon: const Icon(Icons.lock_reset, size: 18),
                      label: const Text('Change password'),
                    );
                    if (!compact) {
                      return Row(
                        children: [
                          Expanded(child: copy),
                          const SizedBox(width: KopraSpace.lg),
                          action,
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        copy,
                        const SizedBox(height: KopraSpace.lg),
                        action,
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: KopraSpace.xxl),
              SurfaceCard(
                color: KopraPalette.warmPaper,
                padding: const EdgeInsets.all(20),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final action = OutlinedButton.icon(
                      onPressed: _busy ? null : _logout,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: KopraPalette.danger,
                        side: const BorderSide(color: KopraPalette.danger),
                        minimumSize: Size(
                          constraints.maxWidth < 520 ? double.infinity : 0,
                          44,
                        ),
                      ),
                      icon: const Icon(Icons.logout, size: 18),
                      label: const Text('Log out'),
                    );
                    if (constraints.maxWidth < 520) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Sign out of this device.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: KopraSpace.md),
                          action,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Sign out of this device. Your records stay safe.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        const SizedBox(width: KopraSpace.lg),
                        action,
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountHeader extends StatelessWidget {
  const _AccountHeader({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _AccountAvatar(name: user.name),
          const SizedBox(width: KopraSpace.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 2),
                Tooltip(
                  message: user.email,
                  child: Text(
                    user.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: KopraSpace.sm),
                RolePill(role: user.role),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountAvatar extends StatelessWidget {
  const _AccountAvatar({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .take(2)
        .map((part) => part.isEmpty ? '' : part[0])
        .join()
        .toUpperCase();
    return Container(
      height: 60,
      width: 60,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: KopraPalette.leafTint,
        shape: BoxShape.circle,
      ),
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: const TextStyle(
          color: KopraPalette.leafDark,
          fontSize: 19,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
