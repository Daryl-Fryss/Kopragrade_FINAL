import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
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
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: KopraSpace.sm),
              Text(
                'Create your farmer or buyer account. You can change these '
                'details later from your profile.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: KopraPalette.muted,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: KopraSpace.lg),
                ErrorBanner(_error ?? ''),
              ],
              const SizedBox(height: KopraSpace.xl),
              Text(
                'Account type',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: KopraSpace.sm),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: 'farmer',
                    label: Text('Farmer'),
                    icon: Icon(Icons.agriculture_outlined),
                  ),
                  ButtonSegment(
                    value: 'buyer',
                    label: Text('Buyer'),
                    icon: Icon(Icons.storefront_outlined),
                  ),
                ],
                selected: {_role},
                onSelectionChanged: _busy
                    ? null
                    : (selection) => setState(() => _role = selection.first),
              ),
              const SizedBox(height: KopraSpace.xl),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: validateName,
              ),
              const SizedBox(height: KopraSpace.lg),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: validateEmail,
              ),
              const SizedBox(height: KopraSpace.lg),
              TextFormField(
                controller: _password,
                obscureText: _hide,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
                decoration: InputDecoration(
                  labelText: 'Password (at least 8 characters)',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: _hide ? 'Show password' : 'Hide password',
                    icon: Icon(
                      _hide ? Icons.visibility : Icons.visibility_off,
                    ),
                    onPressed: () => setState(() => _hide = !_hide),
                  ),
                ),
                validator: validatePassword,
              ),
              const SizedBox(height: KopraSpace.lg),
              TextFormField(
                controller: _confirm,
                obscureText: _hide,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                onFieldSubmitted: (_) => _busy ? null : _submit(),
                decoration: const InputDecoration(
                  labelText: 'Confirm password',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
                validator: (v) => v != _password.text
                    ? 'Passwords do not match.'
                    : null,
              ),
              const SizedBox(height: KopraSpace.xl),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Sign up'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
