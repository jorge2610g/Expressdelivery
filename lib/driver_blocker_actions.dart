/// A dónde debe llevar el acceso directo de un requisito pendiente del
/// conductor, para que no tenga que buscar la pantalla.
enum DriverBlockerAction { plans, documents }

/// Los textos vienen de driverRegistrationMissingItems.
DriverBlockerAction driverBlockerActionFor(String item) {
  final text = item.trim().toLowerCase();
  if (text.startsWith('suscripci') || text.startsWith('plan')) {
    return DriverBlockerAction.plans;
  }
  return DriverBlockerAction.documents;
}

String driverBlockerActionLabel(DriverBlockerAction action) => switch (action) {
      DriverBlockerAction.plans => 'Ver planes',
      DriverBlockerAction.documents => 'Ir a mis documentos',
    };

/// Un aviso con su propio título y descripción según el motivo del bloqueo:
/// suscripción y documentos no comparten texto.
class DriverBlockerNotice {
  final DriverBlockerAction action;
  final String title;
  final String message;

  /// Detalle por línea (vacío para la suscripción: el mensaje basta).
  final List<String> items;
  const DriverBlockerNotice({
    required this.action,
    required this.title,
    required this.message,
    this.items = const [],
  });
}

/// Primero se atienden los documentos; la suscripción se avisa aparte cuando
/// ya no falta ninguno.
DriverBlockerNotice driverBlockerNoticeFor(List<String> missing) {
  final docs = missing
      .where((e) => driverBlockerActionFor(e) == DriverBlockerAction.documents)
      .toList();
  if (docs.isNotEmpty) {
    return DriverBlockerNotice(
      action: DriverBlockerAction.documents,
      title: 'Completa tu registro',
      message: 'Para conectarte te falta lo siguiente:',
      items: docs,
    );
  }
  return const DriverBlockerNotice(
    action: DriverBlockerAction.plans,
    title: 'No tienes una suscripción activa',
    message:
        'Para conectarte y recibir viajes necesitas un plan activo. Elige uno y empieza a trabajar.',
  );
}
