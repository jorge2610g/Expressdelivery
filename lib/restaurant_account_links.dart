import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;
import 'package:url_launcher/url_launcher.dart';

import 'core/session_closed_guard.dart';
import 'core/supabase_client.dart';
import 'design/express_skeleton.dart';

/// Páginas de Express Aliados en la web (`web/aliados/`). Son las mismas que declara Google Play.
final Uri kMerchantPrivacyUrl = Uri.parse(
  'https://expressviajes.online/aliados/privacidad/',
);
final Uri kMerchantDeleteAccountUrl = Uri.parse(
  'https://expressviajes.online/aliados/eliminar-cuenta/',
);

typedef MerchantLinkOpener = Future<bool> Function(Uri uri);

Future<bool> _openOutside(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Abre una página de la cuenta; si el teléfono no puede, dice dónde encontrarla.
Future<void> openMerchantAccountPage(
  BuildContext context,
  Uri uri, {
  MerchantLinkOpener? open,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  var opened = false;
  try {
    opened = await (open ?? _openOutside)(uri);
  } catch (_) {}
  if (!opened) {
    messenger?.showSnackBar(
      SnackBar(content: Text('No se pudo abrir. Entra a ${uri.host}${uri.path}')),
    );
  }
}

/// Sin sesión: «Eliminar mi cuenta» explica qué pasa y abre la página donde se pide.
/// Aquí no se borra nada: Express comprueba quién lo pide y revisa pedidos y cobros antes.
Future<void> showMerchantDeleteAccountDialog(
  BuildContext context, {
  MerchantLinkOpener? open,
}) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Eliminar mi cuenta'),
      content: const SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Se eliminan tu acceso, el perfil del local, el menú, las fotos '
                'y tus cuentas de cobro.',
              ),
              SizedBox(height: 10),
              Text(
                'Los registros de pedidos y cobros se guardan solo el tiempo '
                'que exijan la contabilidad o la ley.',
              ),
              SizedBox(height: 10),
              Text(
                'Antes de pedirlo, termina los pedidos en curso y revisa tus '
                'cobros pendientes. Te avisaremos cuando esté eliminada, en un '
                'máximo de 30 días.',
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Pedir eliminación'),
        ),
      ],
    ),
  );
  if (go == true && context.mounted) {
    await openMerchantAccountPage(context, kMerchantDeleteAccountUrl, open: open);
  }
}

/// Llamada a la Edge Function `merchant-account-delete`.
typedef MerchantAccountCall =
    Future<Map<String, dynamic>> Function(Map<String, dynamic> body);

Future<Map<String, dynamic>> _callServer(Map<String, dynamic> body) async {
  final response = await supabase.functions.invoke(
    'merchant-account-delete',
    body: body,
  );
  return Map<String, dynamic>.from(response.data as Map);
}

/// Con sesión: revisa la cuenta, borra al confirmar y sale con [onDeleted], el
/// cierre de sesión del portal.
Future<void> showMerchantAccountDeletion(
  BuildContext context, {
  required Future<void> Function() onDeleted,
  MerchantAccountCall? call,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final deleted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _DeleteAccountDialog(call: call ?? _callServer),
  );
  if (deleted != true) return;
  try {
    await onDeleted();
  } catch (_) {
    // La cuenta ya no existe en el servidor: la salida local es lo que importa.
  } finally {
    SessionClosedGuard.instance.expectingClose = false;
  }
  messenger?.showSnackBar(
    const SnackBar(content: Text('Tu cuenta fue eliminada.')),
  );
}

/// Acceso discreto para las pantallas con sesión y sin panel (sin local o en revisión).
class MerchantDeleteAccountButton extends StatelessWidget {
  const MerchantDeleteAccountButton({
    super.key,
    required this.onDeleted,
    this.call,
  });
  final Future<void> Function() onDeleted;
  final MerchantAccountCall? call;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => showMerchantAccountDeletion(
      context,
      onDeleted: onDeleted,
      call: call,
    ),
    child: const Text('Eliminar mi cuenta'),
  );
}

/// Qué falta para poder eliminar la cuenta, dicho para el dueño del local.
String merchantDeleteBlockText(Map<String, dynamic> block) {
  final local = block['merchant']?.toString() ?? 'Tu local';
  final count = int.tryParse('${block['count']}') ?? 0;
  return switch (block['code']) {
    'active_orders' when count == 1 =>
      'Tienes 1 pedido en curso en $local. Termínalo primero.',
    'active_orders' when count > 1 =>
      'Tienes $count pedidos en curso en $local. Termínalos primero.',
    'active_orders' => 'Tienes pedidos en curso en $local. Termínalos primero.',
    'active_couriers' =>
      '$local tiene envíos o repartidores en curso. Espera a que terminen.',
    'pending_settlement' =>
      '$local tiene cobros pendientes con Express. Revísalos en Pagos.',
    'pending_refund' =>
      '$local tiene una devolución sin resolver. Escribe a soporte@expressviajes.online.',
    'active_trip' =>
      'Tienes un viaje, envío o pedido en curso en Express. Termínalo primero.',
    'wallet_balance' =>
      'Tu billetera de Express tiene saldo o un retiro pendiente. '
          'Escribe a soporte@expressviajes.online.',
    'admin' =>
      'Las cuentas de administrador se eliminan escribiendo a soporte@expressviajes.online.',
    'support_access' =>
      'Esta es una cuenta de acceso del panel y no se puede eliminar.',
    _ => 'Hay algo pendiente en tu cuenta. Escribe a soporte@expressviajes.online.',
  };
}

String _names(List<String> names) => names.length < 2
    ? names.join()
    : '${names.sublist(0, names.length - 1).join(', ')} y ${names.last}';

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({required this.call});
  final MerchantAccountCall call;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _confirm = TextEditingController();
  Map<String, dynamic>? _check;
  String? _error;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _check = null;
      _error = null;
    });
    try {
      final check = await widget.call({'action': 'check'});
      if (check['can_delete'] is! bool) throw const FormatException();
      if (mounted) setState(() => _check = check);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo revisar tu cuenta.');
    }
  }

  Future<void> _delete() async {
    if (_deleting || _confirm.text.trim() != 'ELIMINAR') return;
    setState(() {
      _deleting = true;
      _error = null;
    });
    // El borrado cierra la sesión en el servidor: que no se anuncie como cierre ajeno.
    SessionClosedGuard.instance.expectingClose = true;
    try {
      final result = await widget.call({
        'action': 'delete',
        'confirm': 'ELIMINAR',
      });
      if (result['deleted'] != true) throw const FormatException();
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      SessionClosedGuard.instance.expectingClose = false;
      if (!mounted) return;
      setState(() => _deleting = false);
      // Apareció algo pendiente desde la revisión: se vuelve a revisar.
      if (error is FunctionException && error.status == 409) return _load();
      setState(() => _error = 'No se pudo eliminar. Inténtalo otra vez.');
    }
  }

  List<String> _list(String key) => [
    for (final name in (_check?[key] as List? ?? const [])) name.toString(),
  ];

  @override
  Widget build(BuildContext context) {
    final check = _check;
    final blocked = check != null && check['can_delete'] != true;
    final allowed = check != null && !blocked;
    return PopScope(
      canPop: !_deleting,
      child: AlertDialog(
        scrollable: true,
        title: Text(
          blocked ? 'Todavía no puedes eliminarla' : 'Eliminar mi cuenta',
        ),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: check == null ? _waiting() : _result(blocked),
          ),
        ),
        actions: [
          if (blocked)
            FilledButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Entendido'),
            )
          else
            TextButton(
              onPressed: _deleting
                  ? null
                  : () => Navigator.of(context).pop(false),
              child: const Text('Cancelar'),
            ),
          if (check == null && _error != null)
            FilledButton(onPressed: _load, child: const Text('Reintentar')),
          if (allowed)
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
              ),
              onPressed: _deleting || _confirm.text.trim() != 'ELIMINAR'
                  ? null
                  : _delete,
              child: _deleting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Eliminar definitivamente'),
            ),
        ],
      ),
    );
  }

  List<Widget> _waiting() => [
    if (_error != null)
      Text(_error!)
    else
      const ExpressSkeleton.inline(ExpressSkeletonKind.list, count: 2),
  ];

  List<Widget> _result(bool blocked) {
    if (blocked) {
      return [
        for (final block in (_check!['blocks'] as List? ?? const []))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline_rounded, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    merchantDeleteBlockText(
                      Map<String, dynamic>.from(block as Map),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ];
    }
    final closes = _list('closes_merchants');
    final keeps = _list('keeps_merchants');
    return [
      const Text(
        'No se puede deshacer.',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 10),
      if (closes.isEmpty)
        const Text('Se elimina tu acceso.')
      else ...[
        Text('${closes.length == 1 ? 'Se cierra' : 'Se cierran'} ${_names(closes)}.'),
        const SizedBox(height: 10),
        const Text(
          'Se eliminan tu acceso, el perfil del local, el menú, las fotos '
          'y tus cuentas de cobro.',
        ),
      ],
      if (keeps.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text(
          '${_names(keeps)} ${keeps.length == 1 ? 'seguirá' : 'seguirán'} '
          'funcionando con su equipo.',
        ),
      ],
      if (_check!['also_express'] == true) ...[
        const SizedBox(height: 10),
        const Text(
          'También se elimina tu cuenta de Express con este mismo correo.',
        ),
      ],
      const SizedBox(height: 10),
      const Text(
        'Los registros de pedidos y cobros se guardan solo el tiempo '
        'que exijan la contabilidad o la ley.',
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _confirm,
        enabled: !_deleting,
        autocorrect: false,
        textCapitalization: TextCapitalization.characters,
        decoration: const InputDecoration(
          labelText: 'Escribe ELIMINAR para confirmar',
        ),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _delete(),
      ),
      if (_error != null) ...[
        const SizedBox(height: 8),
        Text(_error!, style: const TextStyle(color: Color(0xFFDC2626))),
      ],
    ];
  }
}

/// Los dos accesos en la pantalla de ingreso, para quien no puede o no quiere entrar.
class MerchantAccountLinks extends StatelessWidget {
  const MerchantAccountLinks({super.key, this.open});
  final MerchantLinkOpener? open;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    children: [
      TextButton(
        onPressed: () =>
            openMerchantAccountPage(context, kMerchantPrivacyUrl, open: open),
        child: const Text('Política de privacidad'),
      ),
      TextButton(
        onPressed: () => showMerchantDeleteAccountDialog(context, open: open),
        child: const Text('Eliminar mi cuenta'),
      ),
    ],
  );
}
