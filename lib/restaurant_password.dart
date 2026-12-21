import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/supabase_client.dart';

import 'design/express_tokens.dart';
const int kMerchantMinPasswordLength = 8;

/// Valida la nueva contraseña del comercio. Devuelve el mensaje de error o null si es válida.
String? validateNewMerchantPassword(String password, String confirm) {
  if (password.length < kMerchantMinPasswordLength) {
    return 'La contraseña debe tener al menos $kMerchantMinPasswordLength caracteres.';
  }
  if (password != confirm) return 'Las contraseñas no coinciden.';
  return null;
}

Future<void> _updatePasswordOnServer(String password) async {
  await supabase.auth.updateUser(UserAttributes(password: password));
}

/// Diálogo «Cambiar contraseña» (nueva + confirmar). Sirve para quien recibió una
/// contraseña temporal y para quien llegó por «¿Olvidaste tu contraseña?».
Future<bool> showMerchantPasswordDialog(
  BuildContext context, {
  bool recovery = false,
  Future<void> Function(String password)? onSave,
}) async {
  final done = await showDialog<bool>(
    context: context,
    barrierDismissible: !recovery,
    builder: (_) => MerchantPasswordDialog(
      recovery: recovery,
      onSave: onSave ?? _updatePasswordOnServer,
    ),
  );
  return done == true;
}

class MerchantPasswordDialog extends StatefulWidget {
  const MerchantPasswordDialog({
    super.key,
    required this.onSave,
    this.recovery = false,
  });
  final Future<void> Function(String password) onSave;
  final bool recovery;

  @override
  State<MerchantPasswordDialog> createState() => _MerchantPasswordDialogState();
}

class _MerchantPasswordDialogState extends State<MerchantPasswordDialog> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final problem = validateNewMerchantPassword(_password.text, _confirm.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSave(_password.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e is AuthException && e.message.isNotEmpty
              ? e.message
              : 'No se pudo cambiar la contraseña. Inténtalo de nuevo.';
        });
      }
    }
  }

  Future<void> _signOut() async {
    try {
      await supabase.auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
    if (mounted) Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.recovery ? 'Define tu nueva contraseña' : 'Cambiar contraseña',
    ),
    content: SizedBox(
      width: 380,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _password,
            obscureText: _hide,
            decoration: InputDecoration(
              labelText: 'Nueva contraseña',
              helperText: 'Mínimo $kMerchantMinPasswordLength caracteres',
              suffixIcon: IconButton(
                onPressed: () => setState(() => _hide = !_hide),
                icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _confirm,
            obscureText: _hide,
            onSubmitted: (_) => _save(),
            decoration: const InputDecoration(
              labelText: 'Confirmar contraseña',
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error!, style: const TextStyle(color: ExpressColors.danger)),
            ),
        ],
      ),
    ),
    actions: [
      if (!widget.recovery)
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
      if (widget.recovery)
        TextButton(
          onPressed: _busy ? null : _signOut,
          child: const Text('Cerrar sesión'),
        ),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: Text(_busy ? 'Guardando…' : 'Guardar contraseña'),
      ),
    ],
  );
}
