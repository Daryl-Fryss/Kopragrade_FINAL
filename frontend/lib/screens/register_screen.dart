import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/device_notifications.dart';
import '../core/theme.dart';
import '../core/validators.dart';
import '../providers/providers.dart';
import '../widgets/auth_shell.dart';
import '../widgets/common.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String _role = 'farmer';
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authProvider.notifier)
          .register(
            name: _name.text,
            email: _email.text,
            password: _password.text,
            role: _role,
          );
      // Account created: go back to the sign-in screen and tell the user what to do next.
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
      unawaited(DeviceNotifications.showWelcome());
      AppNotification.success(
        'You are registered! Sign in with your email and password to continue.',
      );
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      title: 'Create account',
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Join KopraGrade',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontSize: 30,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Choose how you will use KopraGrade. You can edit these '
                'details later from your profile.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: KopraPalette.muted,
                  height: 1.5,
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _error == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(top: KopraSpace.lg),
                        child: ErrorBanner(_error!),
                      ),
              ),
              const SizedBox(height: KopraSpace.xl),
              Text(
                'Account type',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: KopraSpace.sm),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _RoleCard(
                        role: 'farmer',
                        selected: _role == 'farmer',
                        icon: Icons.agriculture_outlined,
                        title: 'Farmer',
                        text: 'Grade and share samples',
                        onTap: _busy
                            ? null
                            : () => setState(() => _role = 'farmer'),
                      ),
                    ),
                    const SizedBox(width: KopraSpace.md),
                    Expanded(
                      child: _RoleCard(
                        role: 'buyer',
                        selected: _role == 'buyer',
                        icon: Icons.storefront_outlined,
                        title: 'Buyer',
                        text: 'Review shared records',
                        onTap: _busy
                            ? null
                            : () => setState(() => _role = 'buyer'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                decoration: authFieldDecoration(
                  'Full name',
                  icon: Icons.person_outline_rounded,
                ),
                validator: validateName,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                decoration: authFieldDecoration(
                  'Email',
                  icon: Icons.alternate_email_rounded,
                ),
                validator: validateEmail,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _password,
                obscureText: _hide,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
                decoration: authFieldDecoration(
                  'Password (at least 8 characters)',
                  icon: Icons.lock_outline_rounded,
                  suffix: IconButton(
                    tooltip: _hide ? 'Show password' : 'Hide password',
                    icon: Icon(
                      _hide
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                    ),
                    onPressed: () => setState(() => _hide = !_hide),
                  ),
                ),
                validator: validatePassword,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _confirm,
                obscureText: _hide,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                onFieldSubmitted: (_) => _busy ? null : _submit(),
                decoration: authFieldDecoration(
                  'Confirm password',
                  icon: Icons.lock_outline_rounded,
                ),
                validator: (v) => v != _password.text
                    ? 'Passwords do not match.'
                    : null,
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _busy ? null : _submit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  backgroundColor: KopraPalette.leaf,
                  foregroundColor: KopraPalette.paper,
                  elevation: 0,
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: _busy
                      ? const SizedBox(
                          key: ValueKey('register-busy'),
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: KopraPalette.paper,
                          ),
                        )
                      : const Text(
                          'Sign up',
                          key: ValueKey('register-label'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: KopraSpace.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 13,
                    color: KopraPalette.muted,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      'Your account is private until you share a record.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.role,
    required this.selected,
    required this.icon,
    required this.title,
    required this.text,
    required this.onTap,
  });

  final String role;
  final bool selected;
  final IconData icon;
  final String title;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      label: '$title account',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? KopraPalette.leafTint : KopraPalette.paper,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? KopraPalette.leaf : KopraPalette.line,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(KopraSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: selected
                              ? KopraPalette.leaf
                              : KopraPalette.surfaceMuted,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          icon,
                          size: 18,
                          color: selected
                              ? KopraPalette.paper
                              : KopraPalette.muted,
                        ),
                      ),
                      const Spacer(),
                      AnimatedOpacity(
                        opacity: selected ? 1 : 0,
                        duration: const Duration(milliseconds: 150),
                        child: const Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: KopraPalette.leaf,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    text,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      height: 1.35,
                    ),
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
