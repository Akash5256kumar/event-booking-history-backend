import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../core/constants/app_config.dart';
import '../../core/network/booking_api.dart';
import '../../shared/remote_view.dart';
import '../../shared/hub_widgets.dart';
import 'authentication_bloc.dart';

class AuthenticationPage extends StatefulWidget {
  const AuthenticationPage({super.key});

  @override
  State<AuthenticationPage> createState() => _AuthenticationPageState();
}

class _AuthenticationPageState extends State<AuthenticationPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _register = false;
  bool _showPassword = false;
  bool _socialBusy = false;
  static Future<void>? _googleInitialization;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AuthenticationBloc>().state;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _AuthHero(),
                    const SizedBox(height: 24),
                    Text(
                      _register ? 'Create your account' : 'Welcome back',
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                    if (!_register) ...[
                      const SizedBox(height: 5),
                      Text(
                        'Sign in to see your bookings',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 20),
                    if (_register) ...[
                      TextFormField(
                        controller: _name,
                        decoration: const InputDecoration(
                          labelText: 'Name',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        validator: _required,
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email address',
                        prefixIcon: Icon(Icons.alternate_email),
                      ),
                      validator: _required,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password,
                      obscureText: !_showPassword,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          onPressed: () =>
                              setState(() => _showPassword = !_showPassword),
                          tooltip: _showPassword
                              ? 'Hide password'
                              : 'Show password',
                          icon: Icon(
                            _showPassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                        ),
                      ),
                      validator: _required,
                    ),
                    if (_register) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _confirmation,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Confirm password',
                        ),
                        validator: (value) => value != _password.text
                            ? 'Passwords must match.'
                            : _required(value),
                      ),
                    ],
                    if (state.error case final error?) ...[
                      const SizedBox(height: 12),
                      HubNotice(error, error: true),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: state.loading ? null : _submit,
                      child: state.loading
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(_register ? 'Create account' : 'Sign in'),
                    ),
                    TextButton(
                      onPressed: state.loading
                          ? null
                          : () => setState(() => _register = !_register),
                      child: Text(
                        _register
                            ? 'Already have an account? Sign in'
                            : 'Create an account',
                      ),
                    ),
                    if (AppConfig.googleSignInEnabled &&
                        AppConfig.googleServerClientId.isNotEmpty)
                      OutlinedButton(
                        onPressed: state.loading || _socialBusy
                            ? null
                            : () => _social(google: true),
                        child: const Text('Sign in with Google'),
                      ),
                    if (AppConfig.appleSignInAvailable)
                      OutlinedButton(
                        onPressed: state.loading || _socialBusy
                            ? null
                            : () => _social(google: false),
                        child: const Text('Sign in with Apple'),
                      ),
                    if (!_register)
                      TextButton(
                        onPressed: state.loading
                            ? null
                            : () => showDialog<void>(
                                context: context,
                                builder: (_) => _ResetDialog(
                                  api: context.read<BookingApi>(),
                                  address: _email.text.trim(),
                                ),
                              ),
                        child: const Text('Forgot password?'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _social({required bool google}) async {
    setState(() => _socialBusy = true);
    try {
      if (google) {
        final googleSignIn = GoogleSignIn.instance;
        await (_googleInitialization ??= googleSignIn.initialize(
          clientId: AppConfig.googleIosClientId.isEmpty
              ? null
              : AppConfig.googleIosClientId,
          serverClientId: AppConfig.googleServerClientId,
        ));
        final account = await googleSignIn.authenticate();
        final token = account.authentication.idToken;
        if (token == null) {
          throw const ApiFailure('Google could not verify your identity.');
        }
        if (mounted) {
          context.read<AuthenticationBloc>().add(
            SubmitCredentials('/auth/social/google', {'id_token': token}),
          );
        }
      } else {
        final credential = await SignInWithApple.getAppleIDCredential(
          scopes: [
            AppleIDAuthorizationScopes.email,
            AppleIDAuthorizationScopes.fullName,
          ],
        );
        final token = credential.identityToken;
        if (token == null) {
          throw const ApiFailure('Apple could not verify your identity.');
        }
        final name = [
          credential.givenName,
          credential.familyName,
        ].whereType<String>().join(' ');
        if (mounted) {
          context.read<AuthenticationBloc>().add(
            SubmitCredentials('/auth/social/apple', {
              'identity_token': token,
              if (name.isNotEmpty) 'name': name,
            }),
          );
        }
      }
    } on GoogleSignInException catch (error) {
      if (mounted && error.code != GoogleSignInExceptionCode.canceled) {
        showMessage(context, 'Google sign-in could not be completed.');
      }
    } on SignInWithAppleAuthorizationException catch (error) {
      if (mounted && error.code != AuthorizationErrorCode.canceled) {
        showMessage(context, 'Apple sign-in could not be completed.');
      }
    } on ApiFailure catch (error) {
      if (mounted) showMessage(context, error.message);
    } finally {
      if (mounted) setState(() => _socialBusy = false);
    }
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Required' : null;

  void _submit() {
    if (!_form.currentState!.validate()) return;
    context.read<AuthenticationBloc>().add(
      SubmitCredentials(_register ? '/auth/register' : '/auth/login', {
        'email': _email.text.trim(),
        'password': _password.text,
        if (_register) 'name': _name.text.trim(),
        if (_register) 'password_confirmation': _confirmation.text,
      }),
    );
  }
}

class _AuthHero extends StatelessWidget {
  const _AuthHero();

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(26),
    child: Stack(
      children: [
        Positioned.fill(
          child: Image.asset(
            'assets/images/airport_banner.jpg',
            fit: BoxFit.cover,
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF11102A).withValues(alpha: .93),
                  const Color(0xFF282050).withValues(alpha: .18),
                ],
                stops: const [0.0, 1.0],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BrandMark(size: 42),
              const SizedBox(height: 36),
              Text(
                AppConfig.appName,
                style: Theme.of(
                  context,
                ).textTheme.displayMedium?.copyWith(color: Colors.white),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ResetDialog extends StatefulWidget {
  const _ResetDialog({required this.api, required this.address});
  final BookingApi api;
  final String address;

  @override
  State<_ResetDialog> createState() => _ResetDialogState();
}

class _ResetDialogState extends State<_ResetDialog> {
  late final _email = TextEditingController(text: widget.address);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _sent = false;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Reset password'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _email,
            readOnly: _sent,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email'),
          ),
          if (_sent) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Email code'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'New password'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirmation,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Confirm password'),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: Text(_sent ? 'Reset password' : 'Send code'),
      ),
    ],
  );

  Future<void> _submit() async {
    setState(() => _busy = true);
    await perform(context, () async {
      await widget.api.request(
        _sent ? '/auth/reset-password' : '/auth/forgot-password',
        method: 'POST',
        data: {
          'email': _email.text.trim(),
          if (_sent) ...{
            'code': _code.text.trim(),
            'password': _password.text,
            'password_confirmation': _confirmation.text,
          },
        },
      );
      if (!mounted) return;
      if (_sent) {
        Navigator.pop(context);
        showMessage(
          context,
          'Password updated. Sign in with your new password.',
        );
      } else {
        setState(() => _sent = true);
      }
    });
    if (mounted) setState(() => _busy = false);
  }
}
