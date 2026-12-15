import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../auth/auth_service.dart';
import '../localization/app_strings.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    required this.onRegister,
    required this.onToggleTheme,
    required this.onToggleLocale,
    super.key,
  });

  final VoidCallback onRegister;
  final VoidCallback onToggleTheme;
  final VoidCallback onToggleLocale;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _passwordVisible = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value, AppStrings strings) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return strings.text('emailRequired');
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return strings.text('emailInvalid');
    }
    return null;
  }

  Future<void> _submit() async {
    final strings = AppStrings.of(context);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final credential = await AuthService.signIn(
        email: _email.text,
        password: _password.text,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => AccountScreen(user: credential.user!),
        ),
      );
    } on FirebaseNotReadyException {
      if (mounted) showAppMessage(context, strings.text('firebaseUnavailable'));
    } on FirebaseAuthException catch (error) {
      if (mounted) showAppMessage(context, strings.authError(error.code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _forgotPassword() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ResetPasswordScreen(
          onToggleTheme: widget.onToggleTheme,
          onToggleLocale: widget.onToggleLocale,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return _AuthPage(
      onToggleTheme: widget.onToggleTheme,
      onToggleLocale: widget.onToggleLocale,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const BrandHeading(),
            const SizedBox(height: 34),
            Text(
              strings.text('loginTitle'),
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              strings.text('loginSubtitle'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 26),
            AuthTextField(
              controller: _email,
              label: strings.text('email'),
              icon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              validator: (value) => _validateEmail(value, strings),
            ),
            const SizedBox(height: 14),
            AuthTextField(
              controller: _password,
              label: strings.text('password'),
              icon: Icons.lock_outline_rounded,
              obscureText: !_passwordVisible,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              validator: (value) => (value == null || value.isEmpty)
                  ? strings.text('passwordRequired')
                  : null,
              suffix: IconButton(
                onPressed: () =>
                    setState(() => _passwordVisible = !_passwordVisible),
                icon: Icon(
                  _passwordVisible
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                ),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: _forgotPassword,
                child: Text(strings.text('forgotPassword')),
              ),
            ),
            const SizedBox(height: 10),
            PrimaryButton(
              label: strings.text('login'),
              onPressed: _submit,
              busy: _busy,
            ),
            const SizedBox(height: 24),
            _AccountPrompt(
              leading: strings.text('noAccount'),
              action: strings.text('signup'),
              onPressed: widget.onRegister,
            ),
          ],
        ),
      ),
    );
  }
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({
    required this.onLogin,
    required this.onToggleTheme,
    required this.onToggleLocale,
    super.key,
  });

  final VoidCallback onLogin;
  final VoidCallback onToggleTheme;
  final VoidCallback onToggleLocale;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _busy = false;
  bool _acceptedTerms = false;
  bool _passwordVisible = false;
  bool _confirmPasswordVisible = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value, AppStrings strings) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return strings.text('emailRequired');
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return strings.text('emailInvalid');
    }
    return null;
  }

  Future<void> _submit() async {
    final strings = AppStrings.of(context);
    if (!_formKey.currentState!.validate()) return;
    if (!_acceptedTerms) {
      showAppMessage(context, strings.text('termsRequired'));
      return;
    }
    setState(() => _busy = true);
    try {
      final credential = await AuthService.register(
        name: _name.text,
        email: _email.text,
        password: _password.text,
      );
      if (!mounted) return;
      showAppMessage(context, strings.text('registered'));
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => AccountScreen(user: credential.user!),
        ),
      );
    } on FirebaseNotReadyException {
      if (mounted) showAppMessage(context, strings.text('firebaseUnavailable'));
    } on FirebaseAuthException catch (error) {
      if (mounted) showAppMessage(context, strings.authError(error.code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return _AuthPage(
      onToggleTheme: widget.onToggleTheme,
      onToggleLocale: widget.onToggleLocale,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const BrandHeading(),
            const SizedBox(height: 30),
            Text(
              strings.text('registerTitle'),
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              strings.text('registerSubtitle'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 22),
            AuthTextField(
              controller: _name,
              label: strings.text('name'),
              icon: Icons.person_outline_rounded,
              textInputAction: TextInputAction.next,
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? strings.text('nameRequired')
                  : null,
            ),
            const SizedBox(height: 12),
            AuthTextField(
              controller: _email,
              label: strings.text('email'),
              icon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              validator: (value) => _validateEmail(value, strings),
            ),
            const SizedBox(height: 12),
            AuthTextField(
              controller: _password,
              label: strings.text('password'),
              icon: Icons.lock_outline_rounded,
              obscureText: !_passwordVisible,
              textInputAction: TextInputAction.next,
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return strings.text('passwordRequired');
                }
                if (value.length < 8) return strings.text('passwordShort');
                return null;
              },
              suffix: IconButton(
                onPressed: () =>
                    setState(() => _passwordVisible = !_passwordVisible),
                icon: Icon(
                  _passwordVisible
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                ),
              ),
            ),
            const SizedBox(height: 12),
            AuthTextField(
              controller: _confirmPassword,
              label: strings.text('confirmPassword'),
              icon: Icons.lock_reset_rounded,
              obscureText: !_confirmPasswordVisible,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              validator: (value) => value != _password.text
                  ? strings.text('passwordsMismatch')
                  : null,
              suffix: IconButton(
                onPressed: () => setState(
                  () => _confirmPasswordVisible = !_confirmPasswordVisible,
                ),
                icon: Icon(
                  _confirmPasswordVisible
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                ),
              ),
            ),
            const SizedBox(height: 10),
            _TermsAgreement(
              accepted: _acceptedTerms,
              onChanged: (value) =>
                  setState(() => _acceptedTerms = value ?? false),
            ),
            const SizedBox(height: 18),
            PrimaryButton(
              label: strings.text('signup'),
              onPressed: _submit,
              busy: _busy,
            ),
            const SizedBox(height: 20),
            _AccountPrompt(
              leading: strings.text('haveAccount'),
              action: strings.text('login'),
              onPressed: widget.onLogin,
            ),
          ],
        ),
      ),
    );
  }
}

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({
    required this.onToggleTheme,
    required this.onToggleLocale,
    super.key,
  });

  final VoidCallback onToggleTheme;
  final VoidCallback onToggleLocale;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _busy = false;
  bool _emailRequested = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final strings = AppStrings.of(context);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await AuthService.sendPasswordReset(_email.text);
      if (!mounted) return;
      setState(() => _emailRequested = true);
    } on FirebaseNotReadyException {
      if (mounted) showAppMessage(context, strings.text('firebaseUnavailable'));
    } on FirebaseAuthException catch (error) {
      if (mounted) showAppMessage(context, strings.authError(error.code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return _AuthPage(
      onToggleTheme: widget.onToggleTheme,
      onToggleLocale: widget.onToggleLocale,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: strings.text('back'),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                const SizedBox(width: 4),
                Text(strings.text('back')),
              ],
            ),
            const SizedBox(height: 24),
            const Center(child: BrandMark(size: 78)),
            const SizedBox(height: 26),
            Text(
              strings.text('forgotTitle'),
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Text(
              strings.text('forgotSubtitle'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            if (_emailRequested) ...[
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.primary.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: .28),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.mark_email_read_outlined,
                      color: AppTheme.teal,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        strings.text('resetSent'),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 28),
            AuthTextField(
              controller: _email,
              label: strings.text('email'),
              icon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              validator: (value) {
                final email = value?.trim() ?? '';
                if (email.isEmpty) return strings.text('emailRequired');
                if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                  return strings.text('emailInvalid');
                }
                return null;
              },
            ),
            const SizedBox(height: 18),
            PrimaryButton(
              label: strings.text(
                _emailRequested ? 'resendReset' : 'sendReset',
              ),
              onPressed: _submit,
              busy: _busy,
            ),
          ],
        ),
      ),
    );
  }
}

class AccountScreen extends StatefulWidget {
  const AccountScreen({required this.user, super.key});

  final User user;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool _busy = false;

  Future<void> _signOut() async {
    final strings = AppStrings.of(context);
    setState(() => _busy = true);
    try {
      await AuthService.signOut();
      if (mounted) Navigator.of(context).pop();
    } on FirebaseNotReadyException {
      if (mounted) showAppMessage(context, strings.text('firebaseUnavailable'));
    } on FirebaseAuthException catch (error) {
      if (mounted) showAppMessage(context, strings.authError(error.code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final userName = widget.user.displayName?.trim();
    return Scaffold(
      body: AuthBackground(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BrandMark(size: 96),
                  const SizedBox(height: 24),
                  Text(
                    strings.text('accountReady'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${strings.text('signedInAs')} ${userName?.isNotEmpty == true ? userName : widget.user.email ?? ''}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 32),
                  PrimaryButton(
                    label: strings.text('signOut'),
                    icon: Icons.logout_rounded,
                    busy: _busy,
                    onPressed: _signOut,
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

class _AuthPage extends StatelessWidget {
  const _AuthPage({
    required this.child,
    required this.onToggleTheme,
    required this.onToggleLocale,
  });

  final Widget child;
  final VoidCallback onToggleTheme;
  final VoidCallback onToggleLocale;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AuthBackground(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight > 38
                      ? constraints.maxHeight - 38
                      : 0,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Align(
                          alignment: AlignmentDirectional.topEnd,
                          child: DisplayOptions(
                            onToggleTheme: onToggleTheme,
                            onToggleLocale: onToggleLocale,
                          ),
                        ),
                        const SizedBox(height: 20),
                        child,
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AccountPrompt extends StatelessWidget {
  const _AccountPrompt({
    required this.leading,
    required this.action,
    required this.onPressed,
  });

  final String leading;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          leading,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: AppTheme.teal,
            padding: const EdgeInsets.symmetric(horizontal: 6),
          ),
          child: Text(
            action,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _TermsAgreement extends StatelessWidget {
  const _TermsAgreement({required this.accepted, required this.onChanged});

  final bool accepted;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final style = Theme.of(context).textTheme.bodySmall;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Checkbox(
          value: accepted,
          onChanged: onChanged,
          activeColor: AppTheme.teal,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        ),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${strings.text('termsPrefix')} ', style: style),
              Text(
                strings.text('terms'),
                style: style?.copyWith(
                  color: AppTheme.teal,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(' ${strings.text('and')} ', style: style),
              Text(
                strings.text('privacy'),
                style: style?.copyWith(
                  color: AppTheme.teal,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
