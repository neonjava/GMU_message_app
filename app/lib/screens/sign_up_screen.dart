import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:provider/provider.dart';

import '../data/api_client.dart';
import '../data/server_address.dart';
import '../data/session.dart';
import '../navigation.dart';
import '../widgets/busy_button.dart';
import '../widgets/colour_picker.dart';
import '../widgets/form_problem.dart';
import '../widgets/pages.dart';
import '../widgets/profile_header.dart';
import '../widgets/server_field.dart';

/// Shows the profile taking shape while it is filled in.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _form = GlobalKey<FormState>();
  late final _server = TextEditingController(
    text: context.read<Session>().serverAddress,
  );
  final _name = TextEditingController();
  final _headline = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  late final _previewFields = Listenable.merge([_name, _headline, _username]);
  var _colour = Random().nextInt(Limits.colourCount);
  String? _problem;

  @override
  void dispose() {
    for (final field in [_server, _name, _headline, _username, _password]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _problem = null);
    if (!_form.currentState!.validate()) return;
    try {
      await context.read<Session>().signUp(
        ServerAddress.parse(_server.text).uri!,
        username: _username.text,
        password: _password.text,
        displayName: _name.text,
        headline: _headline.text,
        colour: _colour,
      );
    } on Exception catch (error) {
      if (mounted) setState(() => _problem = describeError(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = ListenableBuilder(
      listenable: _previewFields,
      builder: (context, _) => ProfileHeader(
        User(
          id: '',
          username: Validate.username(_username.text) == null
              ? _username.text
              : '',
          displayName: _name.text,
          headline: _headline.text,
          colour: _colour,
        ),
      ),
    );
    final fields = [
      ServerField(controller: _server),
      TextFormField(
        controller: _name,
        decoration: const InputDecoration(labelText: 'Your name'),
        textCapitalization: TextCapitalization.words,
        autofillHints: const [AutofillHints.name],
        textInputAction: TextInputAction.next,
        validator: (value) => Validate.displayName(value!),
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _headline,
        decoration: const InputDecoration(
          labelText: 'Headline (optional)',
          hintText: 'Product designer',
        ),
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        validator: (value) => Validate.optional(value!, Limits.headlineMax),
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _username,
        decoration: const InputDecoration(
          labelText: 'Username',
          helperText: 'How people find you',
        ),
        autocorrect: false,
        autofillHints: const [AutofillHints.newUsername],
        textInputAction: TextInputAction.next,
        inputFormatters: [
          TextInputFormatter.withFunction(
            (_, next) => next.copyWith(text: next.text.toLowerCase()),
          ),
        ],
        validator: (value) => Validate.username(value!),
      ),
      const SizedBox(height: 14),
      PasswordField(
        controller: _password,
        label: 'Password',
        helper: 'At least ${Limits.passwordMin} characters',
        autofillHint: AutofillHints.newPassword,
        validator: (value) => Validate.password(value!),
        onSubmitted: _submit,
      ),
      const SizedBox(height: 14),
      AvatarColourPicker(
        selected: _colour,
        onSelected: (colour) => setState(() => _colour = colour),
      ),
      const SizedBox(height: 14),
      FormProblem(_problem),
      BusyButton(label: 'Create account', onPressed: _submit),
    ];
    return GlassPage(
      title: 'Create account',
      body: Form(
        key: _form,
        child: AutofillGroup(
          child: isWide(context)
              ? Row(
                  children: [
                    Expanded(child: Center(child: preview)),
                    Expanded(child: PageBody(children: fields)),
                  ],
                )
              : PageBody(
                  children: [preview, const SizedBox(height: 24), ...fields],
                ),
        ),
      ),
    );
  }
}
