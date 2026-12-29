import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:provider/provider.dart';

import '../data/api_client.dart';
import '../data/chat_store.dart';
import '../data/session.dart';
import '../navigation.dart';
import '../theme/app_theme.dart';
import '../widgets/busy_button.dart';
import '../widgets/colour_picker.dart';
import '../widgets/dialogs.dart';
import '../widgets/form_problem.dart';
import '../widgets/glass.dart';
import '../widgets/pages.dart';
import '../widgets/panels.dart';
import '../widgets/people_picker.dart';
import '../widgets/profile_header.dart';
import '../widgets/theme_picker.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final me = context.select<ChatStore, User>((store) => store.me);
    final session = context.watch<Session>();
    final isPlainDemo = session.isDemo && session.cloudUser == null;
    return MainPage(
      title: 'You',
      actions: [
        GlassButton(
          label: 'Edit profile',
          icon: CupertinoIcons.pencil,
          onPressed: () => openPage<void>(context, const EditProfileScreen()),
        ),
      ],
      children: [
        ProfileHeader(me),
        const SizedBox(height: 26),
        Panel(
          padding: const EdgeInsets.all(14),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text('Appearance', style: context.text.titleMedium),
            ),
            const ThemePicker(),
          ],
        ),
        const SizedBox(height: 14),
        Panel(
          children: [
            if (!session.isDemo)
              SettingsRow(
                icon: CupertinoIcons.lock_fill,
                colour: const Color(0xFF4A63C8),
                label: 'Change password',
                onTap: () =>
                    openPage<void>(context, const ChangePasswordScreen()),
              ),
            SettingsRow(
              icon: CupertinoIcons.hand_raised_fill,
              colour: const Color(0xFFB4632F),
              label: 'Blocked people',
              onTap: () => openPage<void>(context, const BlockedScreen()),
            ),
            SettingsRow(
              icon: CupertinoIcons.info_circle_fill,
              colour: const Color(0xFF55657F),
              label: 'About GMU Message',
              onTap: () => openPage<void>(context, const AboutScreen()),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Panel(
          children: [
            SettingsRow(
              icon: CupertinoIcons.square_arrow_right,
              colour: const Color(0xFF1B7F78),
              label: isPlainDemo ? 'Leave the demo' : 'Sign out',
              onTap: () => _signOut(context, session),
            ),
            if (!session.isDemo)
              SettingsRow(
                icon: CupertinoIcons.trash_fill,
                colour: const Color(0xFFB3261E),
                label: 'Delete account',
                isDestructive: true,
                onTap: () =>
                    openPage<void>(context, const DeleteAccountScreen()),
              ),
            if (session.cloudUser != null)
              SettingsRow(
                icon: CupertinoIcons.trash_fill,
                colour: const Color(0xFFB3261E),
                label: 'Delete account',
                isDestructive: true,
                onTap: () => _deleteCloudAccount(context, session),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _signOut(BuildContext context, Session session) async {
    final isPlainDemo = session.isDemo && session.cloudUser == null;
    final isSure = await confirm(
      context,
      title: isPlainDemo ? 'Leave the demo?' : 'Sign out?',
      body: session.isDemo
          ? 'Everything you did in the chats is erased.'
          : 'Your messages stay on the server. Anything still waiting to be '
                'sent is lost.',
      action: isPlainDemo ? 'Leave the demo' : 'Sign out',
    );
    if (isSure) await session.signOut();
  }

  Future<void> _deleteCloudAccount(
    BuildContext context,
    Session session,
  ) async {
    final isSure = await confirm(
      context,
      title: 'Delete your account?',
      body: '${session.cloudUser!.email} is removed for good.',
      action: 'Delete account',
    );
    if (isSure && context.mounted) {
      await attempt(context, session.deleteCloudAccount);
    }
  }
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const _version = '1.0.0';

  @override
  Widget build(BuildContext context) => GlassPage(
    title: 'About',
    body: PageBody(
      children: [
        const SizedBox(height: 12),
        Center(
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(26),
            child: Image.asset(
              'assets/icon.png',
              width: 104,
              height: 104,
              excludeFromSemantics: true,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'GMU Message',
          textAlign: TextAlign.center,
          style: context.text.headlineMedium,
        ),
        Text(
          'Version $_version',
          textAlign: TextAlign.center,
          style: context.text.bodySmall,
        ),
        const SizedBox(height: 6),
        Text(
          'Designed and built by neonjava, software developer',
          textAlign: TextAlign.center,
          style: context.text.bodyMedium,
        ),
        const SizedBox(height: 24),
        Panel(
          padding: const EdgeInsets.all(18),
          children: [
            Text('Privacy', style: context.text.titleMedium),
            const SizedBox(height: 6),
            Text(
              'Chats are private to their members, but not end-to-end '
              'encrypted: whoever runs the server can read them. Do not share '
              'passwords or other secrets here.',
              style: context.text.bodyMedium,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Panel(
          children: [
            SettingsRow(
              icon: CupertinoIcons.doc_text_fill,
              colour: const Color(0xFF55657F),
              label: 'Open source licences',
              onTap: () => openPage<void>(
                context,
                Theme(
                  // This page comes with Flutter and draws no wallpaper.
                  data: Theme.of(context).copyWith(
                    scaffoldBackgroundColor: Theme.of(context).canvasColor,
                  ),
                  child: const LicensePage(
                    applicationName: 'GMU Message',
                    applicationVersion: _version,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final User _me = context.read<ChatStore>().me;
  late final _name = TextEditingController(text: _me.displayName);
  late final _headline = TextEditingController(text: _me.headline);
  late final _about = TextEditingController(text: _me.about);
  late final _fields = Listenable.merge([_name, _headline, _about]);
  late var _colour = _me.colour;
  String? _problem;

  @override
  void dispose() {
    _name.dispose();
    _headline.dispose();
    _about.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _problem = null);
    if (!_form.currentState!.validate()) return;
    final navigator = Navigator.of(context);
    try {
      await context.read<ChatStore>().updateProfile(
        displayName: _name.text,
        headline: _headline.text,
        about: _about.text,
        colour: _colour,
      );
      navigator.pop();
    } on Exception catch (error) {
      if (mounted) setState(() => _problem = describeError(error));
    }
  }

  @override
  Widget build(BuildContext context) => GlassPage(
    title: 'Edit profile',
    body: Form(
      key: _form,
      child: PageBody(
        children: [
          ListenableBuilder(
            listenable: _fields,
            builder: (context, _) => ProfileHeader(
              User(
                id: _me.id,
                username: _me.username,
                displayName: _name.text,
                headline: _headline.text,
                about: _about.text.trim(),
                colour: _colour,
              ),
            ),
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Your name'),
            textCapitalization: TextCapitalization.words,
            validator: (value) => Validate.displayName(value!),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _headline,
            decoration: const InputDecoration(labelText: 'Headline (optional)'),
            validator: (value) => Validate.optional(value!, Limits.headlineMax),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _about,
            decoration: const InputDecoration(labelText: 'About (optional)'),
            textCapitalization: TextCapitalization.sentences,
            minLines: 1,
            maxLines: 3,
            validator: (value) => Validate.optional(value!, Limits.aboutMax),
          ),
          const SizedBox(height: 14),
          AvatarColourPicker(
            selected: _colour,
            onSelected: (colour) => setState(() => _colour = colour),
          ),
          const SizedBox(height: 14),
          FormProblem(_problem),
          BusyButton(label: 'Save changes', onPressed: _save),
        ],
      ),
    ),
  );
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  String? _problem;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _problem = null);
    if (!_form.currentState!.validate()) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<ChatStore>().api.changePassword(
        _current.text,
        _next.text,
      );
      navigator.pop();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Password changed. Other devices were signed out'),
        ),
      );
    } on Exception catch (error) {
      if (mounted) setState(() => _problem = describeError(error));
    }
  }

  @override
  Widget build(BuildContext context) => GlassPage(
    title: 'Change password',
    body: Form(
      key: _form,
      child: PageBody(
        children: [
          PasswordField(
            controller: _current,
            label: 'Current password',
            autofillHint: AutofillHints.password,
            validator: (value) =>
                value!.isEmpty ? 'Enter your current password' : null,
          ),
          const SizedBox(height: 14),
          PasswordField(
            controller: _next,
            label: 'New password',
            helper: 'At least ${Limits.passwordMin} characters',
            autofillHint: AutofillHints.newPassword,
            validator: (value) => Validate.password(value!),
            onSubmitted: _save,
          ),
          const SizedBox(height: 20),
          FormProblem(_problem),
          BusyButton(label: 'Change password', onPressed: _save),
        ],
      ),
    ),
  );
}

class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  final _password = TextEditingController();
  String? _problem;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() => _problem = null);
    try {
      await context.read<Session>().deleteAccount(_password.text);
    } on Exception catch (error) {
      if (mounted) setState(() => _problem = describeError(error));
    }
  }

  @override
  Widget build(BuildContext context) => GlassPage(
    title: 'Delete account',
    body: PageBody(
      children: [
        Text(
          'Your name, profile and sign-in are erased, and you leave every '
          'group. Messages you sent stay with the people you sent them to, '
          'shown as from a deleted account.\n\nThis cannot be undone.',
          style: context.text.bodyLarge,
        ),
        const SizedBox(height: 20),
        PasswordField(
          controller: _password,
          label: 'Your password',
          autofillHint: AutofillHints.password,
        ),
        const SizedBox(height: 20),
        FormProblem(_problem),
        BusyButton(label: 'Delete account', onPressed: _delete),
      ],
    ),
  );
}

class BlockedScreen extends StatelessWidget {
  const BlockedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ChatStore>();
    final blocked = store.contacts.where((u) => store.isBlocked(u.id)).toList();
    return GlassPage(
      title: 'Blocked people',
      body: blocked.isEmpty
          ? const EmptyState(
              icon: CupertinoIcons.hand_raised,
              title: 'Nobody is blocked',
              body: 'You can block someone from their profile.',
            )
          : PageBody(
              children: [
                Panel(
                  children: [
                    for (final user in blocked)
                      PersonTile(
                        user,
                        trailing: TextButton(
                          onPressed: () => attempt(
                            context,
                            () => store.setBlocked(user.id, blocked: false),
                          ),
                          child: const Text('Unblock'),
                        ),
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}
