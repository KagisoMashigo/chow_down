import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../sync/account.dart';
import '../ui/logo.dart';
import '../ui/look.dart';

class SignInPage extends StatefulWidget {
  const SignInPage({super.key});

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _new = false, _busy = false, _show = false;
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// [action] gives true when there's someone signed in.
  Future<void> _do(Future<bool> Function(Account) action) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
    });
    final navigator = Navigator.of(context);
    try {
      if (await action(context.read<Account>()) && mounted) return navigator.pop();
    } on AccountException catch (e) {
      _message = e.message;
    }
    if (mounted) setState(() => _busy = false);
  }

  void _submit() {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _message = 'Enter your email and password');
      return;
    }
    _do((a) async {
      await (_new ? a.create(_email.text, _password.text) : a.signIn(_email.text, _password.text));
      return true;
    });
  }

  void _forgot() {
    if (_email.text.trim().isEmpty) {
      setState(() => _message = 'Enter your email to reset your password');
      return;
    }
    _do((a) async {
      await a.resetPassword(_email.text);
      _message = 'Check your email for a reset link';
      return false;
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: look(Brightness.light),
    child: Scaffold(
      backgroundColor: Accent.leaf.color,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        systemOverlayStyle: overlayOn(Accent.leaf),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: AbsorbPointer(
        absorbing: _busy,
        child: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: _busy ? const ChompingLogo(size: 88) : const Logo(size: 88),
              ),
              const SizedBox(height: 28),
              Text(
                _new ? 'Create account' : 'Sign in',
                style: display(40, weight: FontWeight.w800, color: Colors.white),
              ),
              const SizedBox(height: 24),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: ink,
                  minimumSize: const Size.fromHeight(56),
                ),
                onPressed: () => _do((a) => a.signInWithGoogle()),
                child: const Text('Continue with Google'),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Text(
                  'or use your email',
                  style: TextStyle(color: Colors.white, fontSize: 16),
                ),
              ),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(fillColor: Colors.white, hintText: 'Email'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _password,
                obscureText: !_show,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                autofillHints: [_new ? AutofillHints.newPassword : AutofillHints.password],
                decoration: InputDecoration(
                  fillColor: Colors.white,
                  hintText: 'Password',
                  suffixIcon: IconButton(
                    tooltip: _show ? 'Hide password' : 'Show password',
                    icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                    onPressed: () => setState(() => _show = !_show),
                  ),
                ),
              ),
              if (_message != null)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _message!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(56),
                ),
                onPressed: _submit,
                child: Text(_new ? 'Create account' : 'Sign in'),
              ),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  _Link(
                    _new ? 'Sign in instead' : 'Create an account',
                    () => setState(() {
                      _new = !_new;
                      _message = null;
                    }),
                  ),
                  if (!_new) _Link('Forgot password?', _forgot),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Link extends StatelessWidget {
  const _Link(this.text, this.onTap);

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: Colors.white,
      padding: EdgeInsets.zero,
      textStyle: display(16, weight: FontWeight.w600),
    ),
    onPressed: onTap,
    child: Text(text),
  );
}
