import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/device_notifications.dart';
import '../core/theme.dart';
import '../core/validators.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import '../widgets/password_dialogs.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _contact;
  bool _busy = false;
  bool _notifyBusy = false;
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

  Future<void> _enableNotifications() async {
    setState(() => _notifyBusy = true);
    final ok = await DeviceNotifications.showTestNotification();
    if (!mounted) return;
    setState(() => _notifyBusy = false);
    if (ok) {
      AppNotification.success('Device notifications are enabled.');
    } else {
      AppNotification.warning(
        'Notifications were not enabled. Allow them in your browser or phone settings and try again.',
      );
    }
  }

  Future<void> _logout() async {
    final sure = await confirmLogout(context);
    if (sure) await ref.read(authProvider.notifier).logout();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    if (user == null) return const SizedBox.shrink();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        KopraSpace.xl,
        KopraSpace.lg,
        KopraSpace.xl,
        KopraSpace.xxl,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(
                eyebrow: 'Account',
                title: user.name,
                subtitle: user.isFarmer
                    ? 'Farmer account · your samples and access requests'
                    : 'Buyer account · your private scans and shared farmer records',
              ),
              SurfaceCard(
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
                          StatusPill(
                            label: user.isFarmer ? 'Farmer' : 'Buyer',
                            color: KopraPalette.leaf,
                            icon: user.isFarmer
                                ? Icons.agriculture_outlined
                                : Icons.storefront_outlined,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: KopraSpace.xxl),
              const SectionHeading(
                'Personal details',
                subtitle:
                    'Your name is shown to the other side of an access request.',
              ),
              Form(
                key: _formKey,
                child: SurfaceCard(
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
                'Notifications',
                subtitle:
                    'Get an alert on this device when a grading finishes.',
              ),
              SurfaceCard(
                child: Row(
                  children: [
                    const Icon(
                      Icons.notifications_active_outlined,
                      color: KopraPalette.leafDark,
                    ),
                    const SizedBox(width: KopraSpace.md),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Device notifications'),
                          SizedBox(height: 2),
                          Text(
                            'Works on this phone, tablet or browser. The app asks for permission once.',
                            style: TextStyle(
                              color: KopraPalette.muted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: KopraSpace.md),
                    OutlinedButton.icon(
                      onPressed: _notifyBusy ? null : _enableNotifications,
                      icon: _notifyBusy
                          ? const SizedBox(
                              height: 16,
                              width: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.notifications_none, size: 18),
                      label: const Text('Enable'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: KopraSpace.xxl),
              const SectionHeading(
                'Security',
                subtitle: 'Change the password you use to sign in.',
              ),
              SurfaceCard(
                child: Row(
                  children: [
                    const Icon(
                      Icons.lock_outline,
                      color: KopraPalette.leafDark,
                    ),
                    const SizedBox(width: KopraSpace.md),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Password'),
                          SizedBox(height: 2),
                          Text(
                            'You will be signed out after changing it.',
                            style: TextStyle(
                              color: KopraPalette.muted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => showChangePasswordDialog(context),
                      icon: const Icon(Icons.lock_reset, size: 18),
                      label: const Text('Change password'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: KopraSpace.xxl),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _logout,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: KopraPalette.danger,
                    side: const BorderSide(color: KopraPalette.danger),
                  ),
                  icon: const Icon(Icons.logout, size: 18),
                  label: const Text('Log out'),
                ),
              ),
            ],
          ),
        ),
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
      height: 56,
      width: 56,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: KopraPalette.leafTint,
        shape: BoxShape.circle,
      ),
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: const TextStyle(
          color: KopraPalette.leafDark,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
