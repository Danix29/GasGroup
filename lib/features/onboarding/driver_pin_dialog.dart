import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/pin_hasher.dart';

/// Prompts for the 4-digit driver PIN when [pinHash] is configured.
///
/// Returns `true` immediately if no PIN is configured or after a matching PIN
/// is submitted, and `false` if the user cancels or dismisses the dialog.
Future<bool> showDriverPinDialog(
  BuildContext context, {
  required String groupId,
  required String? pinHash,
}) async {
  if (pinHash == null || pinHash.isEmpty) {
    return true;
  }

  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _DriverPinDialog(
      groupId: groupId,
      pinHash: pinHash,
    ),
  );
  return result ?? false;
}

class _DriverPinDialog extends StatefulWidget {
  const _DriverPinDialog({
    required this.groupId,
    required this.pinHash,
  });

  final String groupId;
  final String pinHash;

  @override
  State<_DriverPinDialog> createState() => _DriverPinDialogState();
}

class _DriverPinDialogState extends State<_DriverPinDialog> {
  final TextEditingController _pinController = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  void _submit() {
    final pin = _pinController.text.trim();
    if (pin.length != 4) {
      setState(() {
        _errorText = 'Introduce los 4 dígitos del PIN';
      });
      return;
    }

    if (!PinHasher.verifyPin(pin, widget.groupId, widget.pinHash)) {
      setState(() {
        _errorText = 'PIN incorrecto';
      });
      return;
    }

    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AlertDialog(
      icon: Icon(
        Icons.lock_outline_rounded,
        color: colorScheme.primary,
      ),
      title: const Text('PIN de conductor'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Introduce el PIN de 4 dígitos para continuar.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _pinController,
            autofocus: true,
            obscureText: true,
            maxLength: 4,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
            ],
            decoration: InputDecoration(
              labelText: 'PIN de 4 dígitos',
              counterText: '',
              errorText: _errorText,
              prefixIcon: const Icon(Icons.pin_outlined),
            ),
            onChanged: (_) {
              if (_errorText != null) {
                setState(() => _errorText = null);
              }
            },
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Desbloquear'),
        ),
      ],
    );
  }
}
