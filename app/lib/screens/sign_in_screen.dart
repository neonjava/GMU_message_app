import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/api_client.dart';
import '../data/server_address.dart';
import '../data/session.dart';
import '../navigation.dart';
import '../widgets/busy_button.dart';
import '../widgets/form_problem.dart';
import '../widgets/pages.dart';
import '../widgets/server_field.dart';
import 'sign_up_screen.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _form = GlobalKey<FormState>();
  late final _server = TextEditingController(
    text: context.read<Session>().serverAddress,
  );
  final _username = TextEditingController();
  final _password = TextEditingController();
  String? _problem;

  @override
  void dispose() {
    _server.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _problem = null);
    if (!_form.currentState!.validate()) return;
    try {
      await context.read<Session>().signIn(
        ServerAddress.parse(_server.text).uri!,
        _username.text.trim().toLowerCase(),
        _password.text,
      );
    } on Exception catch (error) {
      if (mounted) setState(() => _problem = describeError(error));
    }
  }

  @override
  Widget build(BuildContext context) => GlassPage(
    title: 'Sign in',
    body: Form(
      key: _form,
      child: AutofillGroup(
        child: PageBody(
          children: [
            ServerField(controller: _server),
            TextFormField(
              controller: _username,
              decoration: const InputDecoration(labelText: 'Username'),
              autofillHints: const [AutofillHints.username],
              autocorrect: false,
              textInputAction: TextInputAction.next,
              validator: (value) =>
                  value!.trim().isEmpty ? 'Enter your username' : null,
            ),
            const SizedBox(height: 14),
            PasswordField(
              controller: _password,
              label: 'Password',
              autofillHint: AutofillHints.password,
              onSubmitted: _submit,
              validator: (value) =>
                  value!.isEmpty ? 'Enter your password' : null,
            ),
            const SizedBox(height: 20),
            FormProblem(_problem),
            BusyButton(label: 'Sign in', onPressed: _submit),
            if (context.read<Session>().accounts != null) ...[
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => openPage<void>(context, const SignUpScreen()),
                child: const Text('Create an account on a server'),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
