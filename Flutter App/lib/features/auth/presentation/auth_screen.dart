import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/billora_palette.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/glass/ambient_background.dart';
import '../../../core/widgets/glass/glass_surface.dart';
import '../data/auth_repository.dart';

/// Sign in and create account. It never navigates: `SessionScope` replaces
/// this screen when the session changes.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _creating = false;
  bool _showPassword = false;
  bool _busy = false;
  String? _error;
  String? _notice;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _toggleMode() => setState(() {
        _creating = !_creating;
        _error = null;
        _notice = null;
      });

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    final auth = ref.read(authRepositoryProvider)!;
    final email = _email.text.trim();
    try {
      if (!_creating) {
        await auth.signIn(email: email, password: _password.text);
      } else if (!await auth.signUp(email: email, password: _password.text)) {
        if (!mounted) return;
        setState(() {
          _creating = false;
          _notice = 'Check $email for a confirmation link, then sign in.';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = messageFor(e));
    } finally {
      // After a sign-in this screen has usually been replaced already.
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Space.gutter),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: GlassCard(
                padding: const EdgeInsets.all(Space.xl),
                child: Form(
                  key: _formKey,
                  child: AutofillGroup(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text('Billora',
                              style: context.text.headlineLarge),
                        ),
                        const SizedBox(height: Space.xs),
                        Text(
                          _creating
                              ? 'Create an account for your shop'
                              : 'Sign in to your khata',
                          style: context.text.bodyMedium
                              ?.copyWith(color: context.palette.textMuted),
                        ),
                        const SizedBox(height: Space.xl),
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          autofillHints: const [AutofillHints.email],
                          decoration: const InputDecoration(labelText: 'Email'),
                          validator: Validators.email,
                        ),
                        const SizedBox(height: Space.m),
                        TextFormField(
                          controller: _password,
                          obscureText: !_showPassword,
                          autofillHints: [
                            _creating
                                ? AutofillHints.newPassword
                                : AutofillHints.password
                          ],
                          decoration: InputDecoration(
                            labelText: 'Password',
                            suffixIcon: IconButton(
                              tooltip: _showPassword
                                  ? 'Hide password'
                                  : 'Show password',
                              icon: Icon(_showPassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined),
                              onPressed: () => setState(
                                  () => _showPassword = !_showPassword),
                            ),
                          ),
                          validator: _creating
                              ? Validators.newPassword
                              : (v) => (v == null || v.isEmpty)
                                  ? 'Password is required'
                                  : null,
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        if (_error ?? _notice case final message?) ...[
                          const SizedBox(height: Space.m),
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              message,
                              style: context.text.bodyMedium?.copyWith(
                                  color: _error == null
                                      ? context.colors.primary
                                      : context.colors.error),
                            ),
                          ),
                        ],
                        const SizedBox(height: Space.xl),
                        FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: _busy
                              ? SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: context.colors.onPrimary),
                                )
                              : Text(_creating ? 'Create account' : 'Sign in'),
                        ),
                        const SizedBox(height: Space.s),
                        TextButton(
                          onPressed: _busy ? null : _toggleMode,
                          child: Text(_creating
                              ? 'Already have an account? Sign in'
                              : 'New here? Create an account'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
