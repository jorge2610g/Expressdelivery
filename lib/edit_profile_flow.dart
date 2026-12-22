import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'edit_profile_dialog.dart';
import 'phone_country_location.dart';
import 'services/express_service.dart';
import 'whatsapp_verification_gate.dart';

String _digits(String? value) => (value ?? '').replaceAll(RegExp(r'\D'), '');

/// Resultado de guardar «Editar perfil» del pasajero.
class ProfileSaveOutcome {
  /// Texto de error para mostrar dentro de la ventana (no la cierra).
  final String? error;

  /// Aviso para mostrar al cerrar la ventana (puede ser nulo).
  final String? notice;
  const ProfileSaveOutcome({this.error, this.notice});
}

const String profileInvalidText = 'Escribe un nombre y un teléfono válidos.';
const String profileSaveFailedText = 'No se pudo guardar tu perfil.';
const String profilePendingReviewText =
    'Solicitud enviada. Se aplicará cuando la administración la apruebe.';

/// Guarda nombre y teléfono de «Editar perfil» (pasajero) con las reglas de
/// 4.21 de la especificación:
///  * errores en texto para mostrarlos dentro de la ventana;
///  * «Perfil actualizado.» al guardar; si no cambió nada, solo se cierra;
///  * un número nuevo sobre uno ya guardado se verifica por WhatsApp. El
///    nombre se guarda ANTES de abrir la verificación (solo si el número no
///    está en uso), así que cerrarla no lo pierde:
///    «Nombre actualizado. Tu número sigue siendo el mismo.»;
///  * el primer teléfono de la cuenta se guarda directo;
///  * el nombre de un conductor aprobado sigue yendo a revisión.
Future<ProfileSaveOutcome> saveProfileEdit(
  BuildContext context,
  ExpressService service,
  ExpressProfileEdit edit, {
  required Map<String, dynamic>? user,
  Future<bool> Function(BuildContext context, String newPhone)? verifier,
}) async {
  final name = edit.name.trim();
  final phone = expressNormalizeWithDial(edit.dial, edit.phone.trim());
  if (name.isEmpty || !RegExp(r'^\+?[0-9]{7,15}$').hasMatch(phone)) {
    return const ProfileSaveOutcome(error: profileInvalidText);
  }
  final currentName = user?['full_name']?.toString() ?? '';
  final currentPhone = user?['phone']?.toString();
  final nameChanged = name != currentName.trim();
  final hasPhone = _digits(currentPhone).isNotEmpty;
  final phoneChanged = _digits(phone) != _digits(currentPhone);
  if (!nameChanged && !phoneChanged) return const ProfileSaveOutcome();

  try {
    if (!phoneChanged || !hasPhone) {
      final applied = await service.updateProfile(
        fullName: nameChanged ? name : null,
        phone: phoneChanged ? phone : null,
      );
      return ProfileSaveOutcome(
        notice: applied ? 'Perfil actualizado.' : profilePendingReviewText,
      );
    }

    // Falla antes de gastar un envío si el número ya es de otra cuenta.
    if (await service.phoneIsRegistered(phone)) {
      return const ProfileSaveOutcome(
        error: PhoneAlreadyRegisteredException.message,
      );
    }
    var nameApplied = true;
    if (nameChanged) {
      nameApplied = await service.updateProfile(fullName: name);
    }
    if (!context.mounted) return const ProfileSaveOutcome();
    final changed =
        await (verifier ??
            (c, p) => changePhoneWithWhatsApp(
              c,
              p,
              currentPhone: currentPhone ?? '',
            ))(context, phone);
    if (!changed) {
      return ProfileSaveOutcome(
        notice: nameChanged
            ? (nameApplied
                  ? 'Nombre actualizado. Tu número sigue siendo el mismo.'
                  : profilePendingReviewText)
            : 'Tu número sigue siendo el mismo.',
      );
    }
    return ProfileSaveOutcome(
      notice: nameApplied ? 'Perfil actualizado.' : profilePendingReviewText,
    );
  } on PhoneAlreadyRegisteredException {
    return const ProfileSaveOutcome(
      error: PhoneAlreadyRegisteredException.message,
    );
  } catch (_) {
    return const ProfileSaveOutcome(error: profileSaveFailedText);
  }
}

/// Abre «Editar perfil» del pasajero y guarda. Devuelve `true` si algo cambió
/// (para que quien llama refresque el Perfil). Los avisos salen al cerrar.
Future<bool> editPassengerProfile(
  BuildContext context,
  ExpressService service,
  Map<String, dynamic>? user,
) async {
  final dial = await expressProfileInitialDial(Supabase.instance.client, user);
  if (!context.mounted) return false;
  ProfileSaveOutcome? last;
  final messenger = ScaffoldMessenger.of(context);
  final result = await showExpressEditProfileDialog(
    context,
    initialName: user?['full_name']?.toString() ?? '',
    initialPhone: expressProfileLocalPhone(user?['phone']?.toString(), dial),
    initialDial: dial,
    passenger: true,
    onSubmit: (edit) async {
      // El contexto de la ventana sigue vivo mientras se verifica el número.
      final outcome = await saveProfileEdit(context, service, edit, user: user);
      last = outcome;
      return outcome.error;
    },
  );
  if (result == null) return false;
  final notice = last?.notice;
  if (notice != null) messenger.showSnackBar(SnackBar(content: Text(notice)));
  return notice != null;
}
