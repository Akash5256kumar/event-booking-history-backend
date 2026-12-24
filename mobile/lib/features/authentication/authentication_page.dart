import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../core/constants/app_config.dart';
import '../../core/network/booking_api.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/history_import_watcher.dart';
import '../../shared/remote_view.dart';
import '../../shared/hub_button.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/motion.dart';
import '../connected_accounts/gmail_login_connect.dart';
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
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 72),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _form,
                child: _SoftInputs(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Reveal(child: Center(child: BrandMark(size: 72))),
                      const SizedBox(height: 64),
                      Reveal(
                        order: 1,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          child: Column(
                            key: ValueKey(_register),
                            children: [
                              Text(
                                _register
                                    ? 'Create your account'
                                    : 'Welcome back',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.headlineLarge?.copyWith(
                                  letterSpacing: -.5,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _register
                                    ? 'Start tracking bookings in seconds'
                                    : 'Sign in to see your bookings',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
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
                                  textCapitalization: TextCapitalization.words,
                                  autofillHints: const [AutofillHints.name],
                                  decoration: const InputDecoration(
                                    hintText: 'Your name',
                                    prefixIcon: Center(
                                      widthFactor: 1,
                                      child: HubSvgIcon(
                                        'navigation/profile',
                                        size: 22,
                                      ),
                                    ),
                                  ),
                                  validator: _required,
                                ),
                              )
                            : const SizedBox(width: double.infinity),
                      ),
                      Reveal(
                        order: 3,
                        child: TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.email],
                          decoration: const InputDecoration(
                            hintText: 'Email address',
                            prefixIcon: Center(
                              widthFactor: 1,
                              child: HubSvgIcon('accounts/email', size: 22),
                            ),
                          ),
                          validator: _required,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Reveal(
                        order: 4,
                        child: TextFormField(
                          controller: _password,
                          obscureText: !_showPassword,
                          autofillHints: const [AutofillHints.password],
                          onFieldSubmitted: (_) =>
                              _register || busy ? null : _submit(),
                          decoration: InputDecoration(
                            hintText: 'Password',
                            prefixIcon: const Icon(
                              Icons.lock_outline_rounded,
                              size: 22,
                            ),
                            suffixIcon: IconButton(
                              onPressed: () => setState(
                                () => _showPassword = !_showPassword,
                              ),
                              tooltip: _showPassword
                                  ? 'Hide password'
                                  : 'Show password',
                              icon: Icon(
                                _showPassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                size: 22,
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
                                    hintText: 'Confirm password',
                                    prefixIcon: Icon(
                                      Icons.verified_user_outlined,
                                      size: 22,
                                    ),
                                  ),
                                  validator: (value) => value != _password.text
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
                        const SizedBox(height: 20),
                      if (state.error case final error?) ...[
                        HubNotice(error, error: true),
                        const SizedBox(height: 14),
                      ],
                      Reveal(
                        order: 5,
                        child: HubPrimaryButton(
                          onPressed: state.loading ? null : _submit,
                          trailingArrow: false,
                          child: state.loading
                              ? SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: scheme.onPrimary,
                                  ),
                                )
                              : Text(_register ? 'Create account' : 'Sign in'),
                        ),
                      ),
                      if (google || apple) ...[
                        const SizedBox(height: 24),
                        Row(
                          children: [
                            const Expanded(child: Divider()),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              child: Text(
                                'or continue with',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const Expanded(child: Divider()),
                          ],
                        ),
                        const SizedBox(height: 24),
                        if (google)
                          Reveal(
                            order: 6,
                            child: _SocialButton(
                              label: 'Continue with Google',
                              mark: SvgPicture.asset(
                                'assets/icons/accounts/google.svg',
                                width: 20,
                                height: 20,
                                excludeFromSemantics: true,
                              ),
                              onPressed: busy
                                  ? null
                                  : () => _social(google: true),
                            ),
                          ),
                        if (google && apple) const SizedBox(height: 12),
                        if (apple)
                          Reveal(
                            order: 6,
                            child: _SocialButton(
                              label: 'Continue with Apple',
                              mark: const Icon(Icons.apple, size: 24),
                              onPressed: busy
                                  ? null
                                  : () => _social(google: false),
                            ),
                          ),
                      ],
                      const SizedBox(height: 28),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            _register
                                ? 'Already have an account?'
                                : 'New to Tracely?',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          TextButton(
                            onPressed: state.loading
                                ? null
                                : () => setState(() => _register = !_register),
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
        if (!mounted) return;
        final bloc = context.read<AuthenticationBloc>();
        final gmail = GmailLoginConnect(
          api: bloc.api,
          imports: context.read<HistoryImportWatcher>(),
          navigator: Navigator.of(context, rootNavigator: true),
          messenger: ScaffoldMessenger.of(context),
        );
        bloc.add(SubmitCredentials('/auth/social/google', {'id_token': token}));
        final result = await bloc.stream.firstWhere((state) => !state.loading);
        // The login page closes once signed in; the offer runs on the root
        // navigator so it can still show its sheet.
        if (result.user != null) unawaited(gmail.offer(account));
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

/// Borderless, softly filled inputs for the sign-in form.
class _SoftInputs extends StatelessWidget {
  const _SoftInputs({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fill = theme.extension<AppPalette>()!.cardSurface;
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          filled: true,
          fillColor: fill,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 18,
          ),
          border: border(Colors.transparent),
          enabledBorder: border(Colors.transparent),
          focusedBorder: border(scheme.primary, 1.5),
          errorBorder: border(scheme.error),
          focusedErrorBorder: border(scheme.error, 1.5),
        ),
      ),
      child: child,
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Pressable(
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: scheme.surface,
          foregroundColor: scheme.onSurface,
          minimumSize: const Size.fromHeight(56),
          side: BorderSide(color: scheme.outlineVariant, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: theme.textTheme.titleSmall?.copyWith(fontSize: 16),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [mark, const SizedBox(width: 12), Text(label)],
        ),
      ),
    );
  }
}
