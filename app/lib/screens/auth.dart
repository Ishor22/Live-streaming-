import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/images.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'shell.dart';

/// Where to go after signing in: the originally requested page, else back.
void finishLogin(BuildContext context, String? from) {
  if (from != null && from.startsWith('/')) {
    context.go(from);
  } else if (context.canPop()) {
    context.pop(true);
  } else {
    context.go('/');
  }
}

String? validEmail(String? v) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v?.trim() ?? '') ? null : 'Enter a valid email';
String? validPassword(String? v) => (v?.length ?? 0) < 8 ? 'Use at least 8 characters' : null;
String? validUsername(String? v) =>
    RegExp(r'^[a-zA-Z0-9_.]{3,24}$').hasMatch(v?.trim() ?? '') ? null : '3–24 letters, numbers, dots or underscores';

class PasswordField extends StatefulWidget {
  const PasswordField({super.key, required this.controller, required this.hint, this.validator, this.onSubmitted});
  final TextEditingController controller;
  final String hint;
  final String? Function(String?)? validator;
  final VoidCallback? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    obscureText: _hidden,
    validator: widget.validator,
    autofillHints: const [AutofillHints.password],
    onFieldSubmitted: (_) => widget.onSubmitted?.call(),
    decoration: InputDecoration(
      hintText: widget.hint,
      prefixIcon: const Icon(Icons.lock_outline_rounded),
      suffixIcon: IconButton(
        tooltip: _hidden ? 'Show password' : 'Hide password',
        icon: Icon(_hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined),
        onPressed: () => setState(() => _hidden = !_hidden),
      ),
    ),
  );
}

/// Shared busy/error handling for the auth forms.
mixin SubmitState<T extends StatefulWidget> on State<T> {
  final formKey = GlobalKey<FormState>();
  bool busy = false;

  Future<void> submit(Future<void> Function() action) async {
    if (busy || !formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      await action();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.from});
  final String? from;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SubmitState {
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _login() => submit(() async {
    await context.read<Session>().login(_email.text.trim(), _password.text);
    if (mounted) finishLogin(context, widget.from);
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(
      children: [
        const Positioned.fill(child: CustomPaint(painter: _Waves())),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Form(
                  key: formKey,
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Center(child: Logo(size: 80)),
                        const SizedBox(height: 22),
                        const Text(
                          'Welcome Back',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Sign in to continue',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Color(0xFFCFCBDB)),
                        ),
                        const SizedBox(height: 28),
                        TextFormField(
                          controller: _email,
                          validator: validEmail,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            hintText: 'Email Address',
                            prefixIcon: Icon(Icons.mail_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: 14),
                        PasswordField(
                          controller: _password,
                          hint: 'Password',
                          validator: (v) => (v ?? '').isEmpty ? 'Enter your password' : null,
                          onSubmitted: _login,
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () => context.push('/forgot'),
                            child: const Text('Forgot password?'),
                          ),
                        ),
                        const SizedBox(height: 4),
                        PrimaryButton(label: 'Login', busy: busy, onPressed: _login),
                        const SizedBox(height: 22),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text("Don't have an account?"),
                            TextButton(
                              onPressed: () => context.pushReplacement(
                                Uri(path: '/register', queryParameters: {'from': ?widget.from}).toString(),
                              ),
                              child: const Text(
                                'Register',
                                style: TextStyle(color: AppColors.accentText, decoration: TextDecoration.underline),
                              ),
                            ),
                          ],
                        ),
                        TextButton(
                          onPressed: () => context.canPop() ? context.pop(false) : context.go('/'),
                          child: const Text('Continue as guest', style: TextStyle(color: AppColors.muted)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Waves extends CustomPainter {
  const _Waves();

  @override
  void paint(Canvas canvas, Size s) {
    final paint = Paint()..color = const Color(0x55391A78);
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(s.width * .55, 0)
        ..quadraticBezierTo(s.width * .25, s.height * .04, 0, s.height * .17)
        ..close(),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(s.width, s.height)
        ..lineTo(s.width * .4, s.height)
        ..quadraticBezierTo(s.width * .85, s.height * .95, s.width, s.height * .82)
        ..close(),
      paint,
    );
  }

  @override
  bool shouldRepaint(_Waves old) => false;
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, this.from});
  final String? from;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> with SubmitState {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String? _avatar;
  ImageProvider? _preview;

  @override
  void dispose() {
    for (final c in [_name, _username, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1024);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final encoded = await toUploadJpeg(bytes);
      if (!mounted) return;
      if (encoded == null) return showMessage(context, 'That image could not be read');
      setState(() {
        _avatar = encoded;
        _preview = MemoryImage(bytes);
      });
    } catch (_) {
      if (mounted) showMessage(context, 'Could not open your photos');
    }
  }

  void _register() => submit(() async {
    await context.read<Session>().register({
      'displayName': _name.text.trim(),
      'username': _username.text.trim(),
      'email': _email.text.trim(),
      'password': _password.text,
      'avatar': ?_avatar,
    });
    if (mounted) finishLogin(context, widget.from);
  });

  void _open(String path) {
    final base = context.read<Session>().api.baseUrl;
    launchUrl(Uri.parse('$base$path'), mode: LaunchMode.externalApplication).ignore();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Create Account')),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: formKey,
              child: Column(
                children: [
                  const Text('Join our community', style: TextStyle(color: Color(0xFFCFCBDB))),
                  const SizedBox(height: 16),
                  Semantics(
                    button: true,
                    label: 'Choose profile picture',
                    child: GestureDetector(
                      onTap: _pick,
                      child: Stack(
                        children: [
                          CircleAvatar(
                            radius: 46,
                            backgroundColor: const Color(0xFF3D4270),
                            foregroundImage: _preview,
                            child: const Icon(Icons.person, size: 56),
                          ),
                          const Positioned(
                            right: 0,
                            bottom: 0,
                            child: CircleAvatar(
                              radius: 15,
                              backgroundColor: AppColors.surfaceHigh,
                              child: Icon(Icons.camera_alt, size: 16),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  TextFormField(
                    controller: _name,
                    maxLength: 50,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    validator: (v) => (v ?? '').trim().isEmpty ? 'Enter your name' : null,
                    decoration: const InputDecoration(
                      counterText: '',
                      hintText: 'Full Name',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _username,
                    autocorrect: false,
                    textInputAction: TextInputAction.next,
                    validator: validUsername,
                    decoration: const InputDecoration(
                      hintText: 'Username',
                      prefixIcon: Icon(Icons.alternate_email_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    validator: validEmail,
                    decoration: const InputDecoration(
                      hintText: 'Email Address',
                      prefixIcon: Icon(Icons.mail_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  PasswordField(controller: _password, hint: 'Password', validator: validPassword),
                  const SizedBox(height: 12),
                  PasswordField(
                    controller: _confirm,
                    hint: 'Confirm Password',
                    validator: (v) => v != _password.text ? 'Passwords do not match' : null,
                    onSubmitted: _register,
                  ),
                  const SizedBox(height: 18),
                  PrimaryButton(label: 'Register', busy: busy, onPressed: _register),
                  const SizedBox(height: 14),
                  const Text(
                    'By registering, you agree to our',
                    style: TextStyle(fontSize: 12, color: Color(0xFFCFCBDB)),
                  ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TextButton(
                        onPressed: () => _open('/terms'),
                        child: const Text('Terms', style: TextStyle(fontSize: 12)),
                      ),
                      const Text('&'),
                      TextButton(
                        onPressed: () => _open('/privacy'),
                        child: const Text('Privacy Policy', style: TextStyle(fontSize: 12)),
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
  );
}

/// Two steps: request a code by email, then set a new password with it.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> with SubmitState {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  void _next() => submit(() async {
    final api = context.read<Session>().api;
    if (!_sent) {
      await api.post('/auth/forgot-password', {'email': _email.text.trim()});
      if (mounted) setState(() => _sent = true);
    } else {
      await api.post('/auth/reset-password', {
        'email': _email.text.trim(),
        'code': _code.text.trim(),
        'password': _password.text,
      });
      if (!mounted) return;
      showMessage(context, 'Password changed. Please sign in.');
      context.pop();
    }
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Reset password')),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _sent
                    ? 'If an account exists for that email, we sent a 6-digit code. It expires in 15 minutes.'
                    : 'Enter your email and we will send you a reset code.',
                style: const TextStyle(color: AppColors.muted, height: 1.4),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _email,
                readOnly: _sent,
                keyboardType: TextInputType.emailAddress,
                validator: validEmail,
                decoration: const InputDecoration(
                  hintText: 'Email Address',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                ),
              ),
              if (_sent) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  validator: (v) => (v ?? '').trim().length == 6 ? null : 'Enter the 6-digit code',
                  decoration: const InputDecoration(
                    counterText: '',
                    hintText: '6-digit code',
                    prefixIcon: Icon(Icons.pin_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                PasswordField(controller: _password, hint: 'New password', validator: validPassword),
              ],
              const SizedBox(height: 20),
              PrimaryButton(label: _sent ? 'Change password' : 'Send code', busy: busy, onPressed: _next),
            ],
          ),
        ),
      ),
    ),
  );
}
