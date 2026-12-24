/// Cómo se nombra al comercio en los textos del portal: los supermercados
/// (`category_key == 'markets'`) dicen «supermercado»; las empresas de envíos
/// (`companies`), «empresa»; el resto, «restaurante».
/// Sin categoría conocida (p. ej. en el login) se usa el texto neutro «comercio».
bool isMarketCategory(String? categoryKey) => categoryKey == 'markets';

/// Empresa que solo pide repartidores para sus paquetes: no tiene menú.
bool isCompanyCategory(String? categoryKey) => categoryKey == 'companies';

/// Palabra en minúscula: «restaurante», «supermercado» o «empresa».
/// Con [neutral] (categoría aún desconocida) devuelve «comercio».
String merchantNoun(String? categoryKey, {bool neutral = false}) {
  if (neutral) return 'comercio';
  if (isCompanyCategory(categoryKey)) return 'empresa';
  return isMarketCategory(categoryKey) ? 'supermercado' : 'restaurante';
}

/// Con la primera letra en mayúscula: «Restaurante» / «Supermercado» / «Empresa».
String merchantNounCap(String? categoryKey, {bool neutral = false}) {
  final n = merchantNoun(categoryKey, neutral: neutral);
  return n[0].toUpperCase() + n.substring(1);
}

/// Con artículo definido: «el restaurante» / «el supermercado» / «la empresa».
String merchantNounThe(String? categoryKey, {bool neutral = false}) =>
    '${!neutral && isCompanyCategory(categoryKey) ? 'la' : 'el'} '
    '${merchantNoun(categoryKey, neutral: neutral)}';

/// Con «de» y artículo: «del restaurante» / «de la empresa».
String merchantNounOf(String? categoryKey) => isCompanyCategory(categoryKey)
    ? 'de la empresa'
    : 'del ${merchantNoun(categoryKey)}';

/// Textos de «Solicitar repartidor» y «Mis solicitudes». Una empresa manda un paquete a un
/// destinatario; un local, un pedido a un cliente. Solo para textos fijos: nunca pasar por
/// aquí lo que escribió una persona.
String courierWording(String text, String? categoryKey) {
  if (!isCompanyCategory(categoryKey)) return text;
  const words = {
    'pedido': 'paquete',
    'pedidos': 'paquetes',
    'cliente': 'destinatario',
    'clientes': 'destinatarios',
  };
  return text.replaceAllMapped(
      RegExp(r'\b(pedidos?|clientes?)\b', caseSensitive: false), (m) {
    final from = m[0]!;
    final to = words[from.toLowerCase()]!;
    return from[0] == from[0].toUpperCase()
        ? to[0].toUpperCase() + to.substring(1)
        : to;
  });
}
