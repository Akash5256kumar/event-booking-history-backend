import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../core/constants/app_config.dart';
import '../../core/network/booking_api.dart';
import '../../shared/remote_view.dart';
import '../../shared/hub_button.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/motion.dart';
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final busy = state.loading || _socialBusy;
    final google =
        AppConfig.googleSignInEnabled &&
        AppConfig.googleServerClientId.isNotEmpty;
    final apple = AppConfig.appleSignInAvailable;
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _LoginHero(),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Reveal(
                          order: 1,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 250),
                            child: Column(
                              key: ValueKey(_register),
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _register
                                      ? 'Create your account'
                                      : 'Welcome back 👋',
                                  style: theme.textTheme.headlineLarge,
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  _register
                                      ? 'Start tracking bookings in seconds'
                                      : 'Sign in to see your bookings',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: _register
                              ? Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: TextFormField(
                                    controller: _name,
                                    textInputAction: TextInputAction.next,
                                    decoration: const InputDecoration(
                                      labelText: 'Name',
                                      prefixIcon: Center(
                                        widthFactor: 1,
                                        child: HubSvgIcon('navigation/profile'),
                                      ),
                                    ),
                                    validator: _required,
                                  ),
                                )
                              : const SizedBox(width: double.infinity),
                        ),
                        Reveal(
                          order: 2,
                          child: TextFormField(
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.email],
                            decoration: const InputDecoration(
                              labelText: 'Email address',
                              prefixIcon: Center(
                                widthFactor: 1,
                                child: HubSvgIcon('accounts/email'),
                              ),
                            ),
                            validator: _required,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Reveal(
                          order: 3,
                          child: TextFormField(
                            controller: _password,
                            obscureText: !_showPassword,
                            autofillHints: const [AutofillHints.password],
                            onFieldSubmitted: (_) =>
                                _register || busy ? null : _submit(),
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: const Icon(
                                Icons.lock_outline_rounded,
                              ),
                              suffixIcon: IconButton(
                                onPressed: () => setState(
                                  () => _showPassword = !_showPassword,
                                ),
                                tooltip: _showPassword
                                    ? 'Hide password'
                                    : 'Show password',
                                icon: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 200),
                                  transitionBuilder: (child, animation) =>
                                      ScaleTransition(
                                        scale: animation,
                                        child: child,
                                      ),
                                  child: Icon(
                                    _showPassword
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                    key: ValueKey(_showPassword),
                                  ),
                                ),
                              ),
                            ),
                            validator: _required,
                          ),
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: _register
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: TextFormField(
                                    controller: _confirmation,
                                    obscureText: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Confirm password',
                                      prefixIcon: Icon(
                                        Icons.verified_user_outlined,
                                      ),
                                    ),
                                    validator: (value) =>
                                        value != _password.text
                                        ? 'Passwords must match.'
                                        : _required(value),
                                  ),
                                )
                              : const SizedBox(width: double.infinity),
                        ),
                        if (!_register)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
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
                          )
                        else
                          const SizedBox(height: 16),
                        if (state.error case final error?) ...[
                          HubNotice(error, error: true),
                          const SizedBox(height: 14),
                        ],
                        Reveal(
                          order: 4,
                          child: HubPrimaryButton(
                            onPressed: state.loading ? null : _submit,
                            trailingArrow: !state.loading,
                            child: state.loading
                                ? const SizedBox.square(
                                    dimension: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    _register ? 'Create account' : 'Sign in',
                                  ),
                          ),
                        ),
                        if (google || apple) ...[
                          const SizedBox(height: 22),
                          Row(
                            children: [
                              const Expanded(child: Divider()),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: Text(
                                  'or continue with',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              const Expanded(child: Divider()),
                            ],
                          ),
                          const SizedBox(height: 14),
                          if (google)
                            _SocialButton(
                              label: 'Sign in with Google',
                              mark: const _GoogleMark(),
                              onPressed: busy
                                  ? null
                                  : () => _social(google: true),
                            ),
                          if (google && apple) const SizedBox(height: 10),
                          if (apple)
                            _SocialButton(
                              label: 'Sign in with Apple',
                              mark: const Icon(Icons.apple, size: 24),
                              onPressed: busy
                                  ? null
                                  : () => _social(google: false),
                            ),
                        ],
                        const SizedBox(height: 18),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              _register
                                  ? 'Already have an account?'
                                  : 'New to SolutionBowl?',
                              style: theme.textTheme.bodySmall,
                            ),
                            TextButton(
                              onPressed: state.loading
                                  ? null
                                  : () =>
                                        setState(() => _register = !_register),
                              child: Text(
                                _register ? 'Sign in' : 'Create an account',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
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

/// Soft orange header with glowing blobs and the travel illustration.
class _LoginHero extends StatelessWidget {
  const _LoginHero();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final top = MediaQuery.paddingOf(context).top;
    Widget blob(double size, double alpha) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: scheme.primary.withValues(alpha: alpha),
      ),
    );
    return Container(
      height: 250 + top,
      margin: const EdgeInsets.only(bottom: 24),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(36)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              scheme.primary.withValues(alpha: .14),
              scheme.surface,
            ),
            Color.alphaBlend(
              scheme.primary.withValues(alpha: .04),
              scheme.surface,
            ),
          ],
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(top: -40, right: -30, child: blob(170, .10)),
          Positioned(bottom: -60, left: -40, child: blob(190, .07)),
          Positioned(top: top + 30, left: 30, child: blob(14, .25)),
          Positioned(top: top + 70, right: 46, child: blob(9, .3)),
          Positioned.fill(
            top: top + 12,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: .88, end: 1),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 900),
              curve: Curves.easeOutBack,
              builder: (_, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: const Padding(
                padding: EdgeInsets.fromLTRB(28, 12, 28, 18),
                child: Image(
                  image: AssetImage('assets/images/travel_onboarding.jpg'),
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({
    required this.label,
    required this.mark,
    required this.onPressed,
  });

  final String label;
  final Widget mark;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Pressable(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
              color: Color(0x122A1A14),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            backgroundColor: scheme.surface,
            foregroundColor: scheme.onSurface,
            minimumSize: const Size.fromHeight(52),
            side: BorderSide(color: scheme.outlineVariant),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [mark, const SizedBox(width: 10), Text(label)],
          ),
        ),
      ),
    );
  }
}

/// Four-colour "G" drawn as text, so no extra asset is needed.
class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) => ShaderMask(
    shaderCallback: (bounds) => const SweepGradient(
      colors: [
        Color(0xFF4285F4),
        Color(0xFF34A853),
        Color(0xFFFBBC05),
        Color(0xFFEA4335),
        Color(0xFF4285F4),
      ],
    ).createShader(bounds),
    child: const Text(
      'G',
      style: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      ),
    ),
  );
}
