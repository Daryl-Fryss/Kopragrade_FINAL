import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client.dart';
import '../core/theme.dart';
import '../core/validators.dart';
import '../providers/providers.dart';
import '../widgets/auth_shell.dart';
import '../widgets/common.dart';
import '../widgets/password_dialogs.dart';
import '../widgets/transitions.dart';
import 'register_screen.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  static const _rememberKey = 'kopragrade_remember_email';

  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  bool _remember = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadRememberedEmail();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _loadRememberedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_rememberKey);
    if (!mounted || saved == null || saved.isEmpty) return;
    setState(() {
      _email.text = saved;
      _remember = true;
    });
  }

  void _toggleRemember([bool? value]) {
    final next = value ?? !_remember;
    setState(() => _remember = next);
    if (!next) {
      // Clear the saved address immediately, so unticking survives a restart
      // even if the user closes the app without signing in.
      SharedPreferences.getInstance().then(
        (prefs) => prefs.remove(_rememberKey),
      );
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final email = _email.text.trim();
    final remember = _remember;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).login(_email.text, _password.text);
      // The app switches to the home screen by itself. Saving the address is
      // harmless even if this widget is already being disposed.
      final prefs = await SharedPreferences.getInstance();
      if (remember) {
        await prefs.setString(_rememberKey, email);
      } else {
        await prefs.remove(_rememberKey);
      }
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'Welcome',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontSize: 30,
                          letterSpacing: -0.8,
                        ),
                  ),
                  const SizedBox(width: KopraSpace.sm),
                  const _WavingHand(),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Sign in to manage your copra samples and shared gradings.',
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
              const SizedBox(height: KopraSpace.md),
              TextFormField(
                controller: _password,
                obscureText: _hide,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => _busy ? null : _submit(),
                decoration: authFieldDecoration(
                  'Password',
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
                validator: (v) => (v == null || v.isEmpty)
                    ? 'Please enter your password.'
                    : null,
              ),
              const SizedBox(height: KopraSpace.xs),
              Row(
                children: [
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: Checkbox(
                      value: _remember,
                      onChanged: _busy ? null : _toggleRemember,
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  const SizedBox(width: KopraSpace.sm),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _busy ? null : _toggleRemember,
                      child: SizedBox(
                        height: 44,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Remember my email',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: KopraPalette.muted),
                          ),
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed:
                        _busy ? null : () => showForgotPasswordDialog(context),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Forgot password?'),
                  ),
                ],
              ),
              const SizedBox(height: KopraSpace.sm),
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
                          key: ValueKey('login-busy'),
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: KopraPalette.paper,
                          ),
                        )
                      : const Text(
                          'Sign in',
                          key: ValueKey('login-label'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: KopraSpace.xl),
              Row(
                children: [
                  const Expanded(child: Divider()),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: KopraSpace.md,
                    ),
                    child: Text(
                      'New to KopraGrade?',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const Expanded(child: Divider()),
                ],
              ),
              const SizedBox(height: KopraSpace.md),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context).push(
                          kopraPageRoute(
                            const RegisterScreen(),
                            style: KopraRouteStyle.slideRight,
                          ),
                        ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  side: const BorderSide(color: KopraPalette.strongLine),
                  foregroundColor: KopraPalette.ink,
                ),
                child: const Text('Create an account'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A hand that waves once when the sign-in screen appears, then settles.
class _WavingHand extends StatelessWidget {
  const _WavingHand();

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOut,
      builder: (context, value, child) {
        // Three diminishing swings, ending at exactly zero so the layout is
        // stable and tests do not wait on an endless animation.
        final angle = math.sin(value * math.pi * 3) * 0.22 * (1 - value);
        return Transform.rotate(angle: angle, child: child);
      },
      child: const Icon(
        Icons.waving_hand_rounded,
        size: 30,
        color: KopraPalette.amber,
      ),
    );
  }
}
