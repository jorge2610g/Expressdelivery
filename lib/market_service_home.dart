part of 'express_delivery_v2_page.dart';

/// Inicio propio de un servicio del Market (Restaurantes, Supermercado):
/// buscador, banners, categorías con foto y secciones. Todo lo configura el
/// panel por servicio (`merchant_category_key`) y llega de
/// `marketplace_service_home_v1`. Si una parte no está configurada, no se
/// muestra y la pantalla queda como la lista de locales de siempre.

/// Locales que tienen la etiqueta [tagKey] (`tag_keys` del comercio). Sin
/// etiqueta elegida devuelve la lista completa.
List<Map<String, dynamic>> marketFilterMerchantsByTag(
  List<Map<String, dynamic>> merchants,
  String? tagKey,
) {
  final wanted = tagKey?.trim().toLowerCase() ?? '';
  if (wanted.isEmpty) return merchants;
  return merchants.where((merchant) {
    final tags = merchant['tag_keys'];
    if (tags is! List) return false;
    return tags.any((tag) => tag.toString().trim().toLowerCase() == wanted);
  }).toList();
}

/// Nombre corto del servicio para el buscador («Buscar en Restaurantes»).
String marketServiceSearchHint(String? categoryKey, String? name) {
  final label = (name ?? '').trim();
  if (label.isNotEmpty) return 'Buscar en $label';
  return categoryKey == 'markets'
      ? 'Buscar en Supermercado'
      : 'Buscar en Restaurantes';
}
