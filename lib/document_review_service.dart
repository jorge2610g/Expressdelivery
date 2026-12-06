import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Estado NEUTRAL de la revisión de documentos del conductor. Nunca dice por qué
/// ni revela datos de otra cuenta.
class DocumentReviewStatus {
  const DocumentReviewStatus({
    this.enabled = false,
    this.underReview = false,
    this.blocksOnline = false,
  });

  final bool enabled;
  final bool underReview;
  final bool blocksOnline;

  factory DocumentReviewStatus.fromJson(dynamic raw) {
    final map = raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{};
    return DocumentReviewStatus(
      enabled: map['enabled'] == true,
      underReview: map['under_review'] == true,
      blocksOnline: map['blocks_online'] == true,
    );
  }
}

const documentReviewConsentText = 'Leemos tu documento para verificar tu identidad.';
const documentReviewPendingTitle = 'Estamos revisando tus documentos';
const documentReviewPendingText =
    'Te avisaremos cuando termine. Mientras tanto puedes seguir usando la app.';
const documentReviewOnlineBlockedText =
    'Estamos revisando tus documentos. Te avisaremos cuando termine.';

typedef DocumentReviewRpc = Future<dynamic> Function(String name);
typedef DocumentReviewInvoker = Future<dynamic> Function(String name, Map<String, dynamic> body);

/// Lee el estado. Sin conexión o sin la función en el servidor: todo apagado
/// (nunca se bloquea ni se avisa a nadie por un error).
Future<DocumentReviewStatus> loadDocumentReviewStatus({DocumentReviewRpc? rpc}) async {
  try {
    final call = rpc ?? (String name) => Supabase.instance.client.rpc(name);
    if (rpc == null && Supabase.instance.client.auth.currentSession == null) {
      return const DocumentReviewStatus();
    }
    return DocumentReviewStatus.fromJson(await call('my_document_review_status_v1'));
  } catch (error) {
    debugPrint('Express document review status failed: $error');
    return const DocumentReviewStatus();
  }
}

/// Pide al servidor que lea los documentos pendientes de este conductor. Va en
/// segundo plano: no hace esperar al conductor y cualquier error se ignora.
void kickDocumentReview({DocumentReviewInvoker? invoker}) {
  unawaited(() async {
    try {
      final call = invoker ??
          (String name, Map<String, dynamic> body) =>
              Supabase.instance.client.functions.invoke(name, body: body);
      if (invoker == null && Supabase.instance.client.auth.currentSession == null) return;
      await call('document-review-run', const <String, dynamic>{});
    } catch (error) {
      debugPrint('Express document review run failed: $error');
    }
  }());
}

/// ¿El servidor rechazó ponerse en línea por la revisión de documentos?
bool isDocumentReviewPendingError(Object error) {
  final text = error is PostgrestException
      ? '${error.hint} ${error.details} ${error.message}'
      : error.toString();
  return text.contains('document_review_pending') ||
      text.toLowerCase().contains('revisando tus documentos');
}

/// Guarda el tipo de carnet elegido ('new' o 'old'). Nunca lanza: si falla, la lectura sigue con el frente.
Future<void> saveIdentityCardType(String type) async {
  try {
    if (Supabase.instance.client.auth.currentSession == null) return;
    await Supabase.instance.client
        .rpc('set_my_identity_card_type_v1', params: {'p_type': type});
  } catch (_) {}
}
