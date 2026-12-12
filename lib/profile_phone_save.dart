import 'package:flutter/material.dart';

import 'services/express_service.dart';
import 'whatsapp_verification_gate.dart';

String _digits(String? value) => (value ?? '').replaceAll(RegExp(r'\D'), '');

/// Guarda nombre y teléfono de «Editar perfil».
///
/// Un teléfono NUEVO sobre uno ya guardado se verifica por WhatsApp antes de
/// aplicarse (el servidor ya no permite cambiarlo directo). El primer teléfono
/// se guarda sin verificar. Pasajero y conductor cambian el número igual; solo
/// el nombre de un conductor aprobado sigue siendo una solicitud. Devuelve:
///  * `true`  todo quedó aplicado;
///  * `false` quedó una solicitud pendiente de la administración;
///  * `null`  la persona cerró la verificación del número y no cambió nada.
Future<bool?> saveProfileWithPhoneVerification(
  BuildContext context,
  ExpressService service, {
  required String fullName,
  required String phone,
  required String? currentName,
  required String? currentPhone,
  Future<bool> Function(BuildContext context, String newPhone)? verifier,
}) async {
  final hasPhone = _digits(currentPhone).isNotEmpty;
  final phoneChanged = _digits(phone) != _digits(currentPhone);

  if (!phoneChanged || !hasPhone) {
    return service.updateProfile(
      fullName: fullName,
      phone: phoneChanged ? phone : null,
    );
  }

  // Falla antes de gastar un envío si el número ya es de otra cuenta.
  if (await service.phoneIsRegistered(phone)) {
    throw const PhoneAlreadyRegisteredException();
  }
  if (!context.mounted) return null;
  final changed =
      await (verifier ??
          (c, p) => changePhoneWithWhatsApp(
            c,
            p,
            currentPhone: currentPhone ?? '',
          ))(context, phone);
  if (!changed) return null;
  if (fullName.trim().isNotEmpty && fullName != (currentName ?? '')) {
    // El nombre de un conductor aprobado sigue pasando por revisión.
    return service.updateProfile(fullName: fullName);
  }
  return true;
}
