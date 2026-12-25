import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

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

/// «Eliminar mi cuenta»: explica qué pasa y abre la página donde se pide.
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
