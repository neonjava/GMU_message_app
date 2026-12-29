import 'package:flutter/material.dart';

import '../data/server_address.dart';
import '../theme/app_theme.dart';

/// The server address. Once one is known, it folds down to a single line,
/// because hardly anyone needs to change it.
class ServerField extends StatefulWidget {
  const ServerField({super.key, required this.controller});

  final TextEditingController controller;

  @override
  State<ServerField> createState() => _ServerFieldState();
}

class _ServerFieldState extends State<ServerField> {
  late var _isOpen = widget.controller.text.isEmpty;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: _isOpen
        ? TextFormField(
            controller: widget.controller,
            keyboardType: TextInputType.url,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            validator: (value) => ServerAddress.parse(value!).problem,
            decoration: const InputDecoration(
              labelText: 'Server address',
              hintText: '192.168.1.5:8080',
              helperText: 'Ask whoever runs your server',
            ),
          )
        : Row(
            children: [
              Expanded(
                child: Text(
                  'Server: ${widget.controller.text}',
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall,
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _isOpen = true),
                child: const Text('Change'),
              ),
            ],
          ),
  );
}
