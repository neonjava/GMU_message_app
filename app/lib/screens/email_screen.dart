import 'package:flutter/material.dart';
import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:provider/provider.dart';

import '../data/api_client.dart';
import '../data/session.dart';
import '../widgets/busy_button.dart';
import '../widgets/form_problem.dart';
import '../widgets/pages.dart';

/// Registering or signing in with an email address.
class EmailScreen extends StatefulWidget {
  const EmailScreen({super.key});

  @override
  State<EmailScreen> createState() => _EmailScreenState();
}

class _EmailScreenState extends State<EmailScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _isNew = true;
  String? _problem;

  @override
  void dispose() {
    for (final field in [_name, _email, _password]) {
      field.dispose();
    }
    super.dispose();
  }

  static String? _checkEmail(String? value) =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value!.trim())
      ? null
      : 'Enter your email address';

  Future<void> _submit() async {
    setState(() => _problem = null);
    if (!_form.currentState!.validate()) return;
    final session = context.read<Session>();
    final (email, password) = (_email.text.trim(), _password.text);
    await _try(
      () => session.signInToCloud(
        (accounts) => _isNew
            ? accounts.register(
                name: _name.text.trim(),
                email: email,
                password: password,
              )
            : accounts.signIn(email: email, password: password),
      ),
    );
  }

  Future<void> _reset() async {
    final problem = _checkEmail(_email.text);
    if (problem != null) return setState(() => _problem = problem);
    final messenger = ScaffoldMessenger.of(context);
    await _try(() async {
      await context.read<Session>().accounts!.sendPasswordReset(
        _email.text.trim(),
      );
      messenger.showSnackBar(
        const SnackBar(
          content: Text('If this email has an account, a link is on its way'),
        ),
      );
    });
  }

  Future<void> _try(Future<void> Function() action) async {
    try {
      await action();
    } on Exception catch (error) {
      if (mounted) setState(() => _problem = describeError(error));
    }
  }

  @override
  Widget build(BuildContext context) => GlassPage(
    title: _isNew ? 'Create account' : 'Sign in',
    body: Form(
      key: _form,
      child: AutofillGroup(
        child: PageBody(
          children: [
            if (_isNew) ...[
              TextFormField(
                key: const ValueKey('name'),
                controller: _name,
                decoration: const InputDecoration(labelText: 'Your name'),
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                textInputAction: TextInputAction.next,
                validator: (value) => Validate.displayName(value!),
              ),
              const SizedBox(height: 14),
            ],
            TextFormField(
              key: const ValueKey('email'),
              controller: _email,
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
              validator: _checkEmail,
            ),
            const SizedBox(height: 14),
            PasswordField(
              key: const ValueKey('password'),
              controller: _password,
              label: 'Password',
              helper: _isNew
                  ? 'At least ${Limits.passwordMin} characters'
                  : null,
              autofillHint: _isNew
                  ? AutofillHints.newPassword
                  : AutofillHints.password,
              validator: (value) => _isNew
                  ? Validate.password(value!)
                  : value!.isEmpty
                  ? 'Enter your password'
                  : null,
              onSubmitted: _submit,
            ),
            const SizedBox(height: 20),
            FormProblem(_problem),
            BusyButton(
              label: _isNew ? 'Create account' : 'Sign in',
              onPressed: _submit,
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => setState(() {
                _isNew = !_isNew;
                _problem = null;
              }),
              child: Text(
                _isNew ? 'I already have an account' : 'Create a new account',
              ),
            ),
            if (!_isNew)
              BusyButton(
                label: 'Forgot password?',
                look: ButtonLook.plain,
                onPressed: _reset,
              ),
          ],
        ),
      ),
    ),
  );
}
