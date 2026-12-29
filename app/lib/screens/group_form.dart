import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:gmu_protocol/gmu_protocol.dart';

import '../data/api_client.dart';
import '../theme/app_theme.dart';
import '../widgets/busy_button.dart';
import '../widgets/form_problem.dart';
import '../widgets/pages.dart';
import '../widgets/panels.dart';

/// Name, topic and who may join. Used for new groups and for editing one.
class GroupForm extends StatefulWidget {
  const GroupForm({
    super.key,
    required this.heading,
    required this.button,
    required this.onSubmit,
    this.title = '',
    this.topic = '',
    this.isOpen = false,
  });

  final String heading;
  final String button;
  final String title;
  final String topic;
  final bool isOpen;
  final Future<void> Function(String title, String topic, bool isOpen) onSubmit;

  @override
  State<GroupForm> createState() => _GroupFormState();
}

class _GroupFormState extends State<GroupForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.title);
  late final _topic = TextEditingController(text: widget.topic);
  late var _isOpen = widget.isOpen;
  String? _problem;

  @override
  void dispose() {
    _title.dispose();
    _topic.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _problem = null);
    if (!_form.currentState!.validate()) return;
    try {
      await widget.onSubmit(_title.text, _topic.text, _isOpen);
    } on Exception catch (error) {
      if (mounted) setState(() => _problem = describeError(error));
    }
  }

  @override
  Widget build(BuildContext context) => GlassPage(
    title: widget.heading,
    body: Form(
      key: _form,
      child: PageBody(
        children: [
          TextFormField(
            controller: _title,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Group name'),
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            validator: (value) => Validate.groupTitle(value!),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _topic,
            decoration: const InputDecoration(
              labelText: 'What is it about? (optional)',
            ),
            textCapitalization: TextCapitalization.sentences,
            minLines: 1,
            maxLines: 3,
            validator: (value) =>
                Validate.optional(value!, Limits.groupTopicMax),
          ),
          const SizedBox(height: 14),
          Panel(
            padding: EdgeInsets.zero,
            children: [
              MergeSemantics(
                child: ListTile(
                  onTap: () => setState(() => _isOpen = !_isOpen),
                  contentPadding: const EdgeInsets.fromLTRB(18, 8, 14, 8),
                  title: const Text('Anyone can join'),
                  subtitle: Text(
                    _isOpen
                        ? 'Listed under Discover. New members can read '
                              'everything written so far'
                        : 'Only admins add people. New members see messages '
                              'from then on',
                  ),
                  trailing: CupertinoSwitch(
                    value: _isOpen,
                    activeTrackColor: context.palette.accent,
                    onChanged: (value) => setState(() => _isOpen = value),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          FormProblem(_problem),
          BusyButton(label: widget.button, onPressed: _submit),
        ],
      ),
    ),
  );
}
