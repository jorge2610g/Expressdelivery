Future<bool> driverProfileComplete(
  Map<String, dynamic>? profile,
  Future<List<Map<String, dynamic>>> Function() loadVehicles,
) async {
  if (profile == null) return false;
  final onboardingCompleted =
      profile['onboarding_completed_at']?.toString().trim().isNotEmpty ?? false;
  final approved = profile['approval_status']?.toString() == 'approved';
  // "approved" es el estado autoritativo del backend. Si el conductor ya
  // fue aprobado, no debemos reabrir el onboarding por datos locales,
  // caché o una migración antigua del vehículo.
  if (approved) return true;

  if (!onboardingCompleted) return false;
  final vehicles = await loadVehicles();
  final activeVehicle = vehicles.any((vehicle) {
    if (vehicle['is_active'] != true) return false;
    return (vehicle['brand']?.toString().trim().isNotEmpty ?? false) &&
        (vehicle['model']?.toString().trim().isNotEmpty ?? false) &&
        (vehicle['plate']?.toString().trim().isNotEmpty ?? false);
  });
  // Para perfiles que todavía no están aprobados sí exigimos que el
  // onboarding haya quedado completo y que exista un vehículo activo.
  return activeVehicle;
}
