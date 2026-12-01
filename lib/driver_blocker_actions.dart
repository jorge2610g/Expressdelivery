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
