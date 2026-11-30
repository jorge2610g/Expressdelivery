import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/supabase_client.dart';

/// Etapas del viaje en las que se ofrece WhatsApp: el conductor va en camino o
/// ya llegó. Con el pasajero a bordo ya no hace falta.
const Set<String> tripWhatsAppStatuses = {
  'driver_assigned',
  'driver_arriving',
  'driver_waiting',
};

/// El botón de WhatsApp solo existe en viajes de pasajeros y en esas etapas.
bool tripWhatsAppAvailable({required String? status, required bool isParcel}) =>
    !isParcel && tripWhatsAppStatuses.contains(status);

/// Mensaje que se abre ya escrito en WhatsApp, según quién escribe y la etapa.
String? tripWhatsAppMessage({
  required bool asDriver,
  required String? status,
  required String name,
}) {
  if (!tripWhatsAppStatuses.contains(status)) return null;
  final who = name.trim();
  final arrived = status == 'driver_waiting';
  if (asDriver) {
    final soy = who.isEmpty ? 'soy tu conductor' : 'soy $who, tu conductor';
    return arrived
        ? 'Hola, buenas, $soy. Estoy en tu ubicación.'
        : 'Hola, buenas, $soy. Ya estoy en camino.';
  }
  final soy = who.isEmpty ? 'soy tu pasajero' : 'soy $who, tu pasajero';
  return arrived
      ? 'Hola, buenas, $soy. Ya voy.'
      : 'Hola, buenas, $soy. Te espero en el punto de recogida.';
}

/// Enlace de WhatsApp con el mensaje escrito. Solo números del teléfono
/// (formato internacional); null si no hay un número usable.
Uri? tripWhatsAppUri(String? phone, String message) {
  final digits = (phone ?? '').replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length < 8) return null;
  return Uri.https('wa.me', '/$digits', {'text': message});
}

String _firstName(String? full) {
  final text = (full ?? '').trim();
  if (text.isEmpty) return '';
  return text.split(RegExp(r'\s+')).first;
}

/// Abre WhatsApp con la otra persona del viaje y el mensaje de la etapa.
Future<void> openTripWhatsApp(
  BuildContext context,
  Map<String, dynamic> trip, {
  required bool asDriver,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String text) =>
      messenger.showSnackBar(SnackBar(content: Text(text)));
  try {
    final tripId = trip['id']?.toString() ?? '';
    final status = trip['status']?.toString();
    final row = await supabase.rpc(
      'trip_counterpart_phone',
      params: {'p_trip_id': tripId},
    );
    final phone = row is Map ? row['phone']?.toString() : null;
    final uid = supabase.auth.currentUser?.id;
    String? myName;
    if (uid != null) {
      final me = await supabase
          .from('users')
          .select('full_name')
          .eq('id', uid)
          .maybeSingle();
      myName = me?['full_name']?.toString();
    }
    final message = tripWhatsAppMessage(
      asDriver: asDriver,
      status: status,
      name: _firstName(myName),
    );
    final uri = message == null ? null : tripWhatsAppUri(phone, message);
    if (uri == null) {
      say('No tenemos un número de WhatsApp para esta persona. Usa el chat.');
      return;
    }
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) say('No se pudo abrir WhatsApp.');
  } catch (_) {
    say('No se pudo abrir WhatsApp. Usa el chat del viaje.');
  }
}
