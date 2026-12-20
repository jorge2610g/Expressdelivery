/// Cómo se nombra al comercio en los textos del portal: los supermercados
/// (`category_key == 'markets'`) dicen «supermercado»; el resto, «restaurante».
/// Sin categoría conocida (p. ej. en el login) se usa el texto neutro «comercio».
bool isMarketCategory(String? categoryKey) => categoryKey == 'markets';

/// Palabra en minúscula: «restaurante» o «supermercado».
/// Con [neutral] (categoría aún desconocida) devuelve «comercio».
String merchantNoun(String? categoryKey, {bool neutral = false}) {
  if (neutral) return 'comercio';
  return isMarketCategory(categoryKey) ? 'supermercado' : 'restaurante';
}

/// Con la primera letra en mayúscula: «Restaurante» / «Supermercado».
String merchantNounCap(String? categoryKey, {bool neutral = false}) {
  final n = merchantNoun(categoryKey, neutral: neutral);
  return n[0].toUpperCase() + n.substring(1);
}

/// Con artículo definido: «el restaurante» / «el supermercado».
String merchantNounThe(String? categoryKey, {bool neutral = false}) =>
    'el ${merchantNoun(categoryKey, neutral: neutral)}';
