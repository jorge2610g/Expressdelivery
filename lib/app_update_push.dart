import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/supabase_client.dart';
import 'platform_support.dart';

/// Notificación «Nueva actualización»: al tocarla, si la versión instalada es anterior se abre Google Play;
/// si ya está actualizada, solo se abre la app (no se hace nada más).
const String expressPlayStoreUrl =
    'https://play.google.com/store/apps/details?id=com.express.usuario1';

/// Build objetivo de un `deep_link` «app_update/<build>», o `null` si no lo es.
int? appUpdateTargetBuild(String? deepLink) {
  final parts = deepLink?.split('/') ?? const <String>[];
  if (parts.length != 2 || parts.first != 'app_update') return null;
  return int.tryParse(parts.last);
}

/// ¿Hay que llevar al usuario a la tienda? Solo si su build instalado es menor al publicado.
bool appUpdateNeedsStore(int installedBuild, int targetBuild) =>
    installedBuild > 0 && installedBuild < targetBuild;

/// Abre la tienda (Google Play o, en iPhone, la App Store) si el teléfono tiene una
/// versión anterior. Devuelve `true` si abrió la tienda.
Future<bool> openStoreIfOutdated(String? deepLink) async {
  if (kIsWeb) return false;
  final target = appUpdateTargetBuild(deepLink);
  if (target == null) return false;
  final info = await PackageInfo.fromPlatform();
  final installed = int.tryParse(info.buildNumber) ?? 0;
  if (expressIsIOS) return _openAppStoreIfOutdated(installed);
  if (!appUpdateNeedsStore(installed, target)) return false;
  return launchUrl(
    Uri.parse(expressPlayStoreUrl),
    mode: LaunchMode.externalApplication,
  );
}

/// En iPhone manda la versión publicada para iOS, no la del aviso (que puede ser
/// la de Android). Sin dirección de la App Store no se hace nada.
Future<bool> _openAppStoreIfOutdated(int installed) async {
  try {
    final raw = await supabase.rpc(
      'latest_app_release',
      params: {'p_platform': 'ios'},
    );
    if (raw is! Map) return false;
    final store = expressAppStoreUri(raw['play_store_url']);
    final published = int.tryParse(raw['build_number']?.toString() ?? '') ?? 0;
    if (store == null || !appUpdateNeedsStore(installed, published)) return false;
    return await launchUrl(store, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
