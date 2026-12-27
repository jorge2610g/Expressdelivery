import 'business_hours.dart';

/// Lógica pura de la tienda estilo supermercado (comercios con
/// `category_key == 'markets'`). Sin widgets: se prueba sola.

/// Máximo de productos en cada fila horizontal; el resto va en «Ver todo».
const int kMarketRowLimit = 12;

/// Solo los comercios `markets` usan el diseño de supermercado.
bool isMarketStoreMerchant(Map<dynamic, dynamic>? merchant) =>
    merchant?['category_key']?.toString() == 'markets';

double _num(Object? v) {
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString() ?? '') ?? 0;
}

DateTime? _date(Object? v) {
  if (v == null) return null;
  return DateTime.tryParse(v.toString());
}

/// Precio y oferta de un producto en un momento dado.
class MarketPriceInfo {
  const MarketPriceInfo({
    required this.current,
    required this.regular,
    required this.onOffer,
    required this.percent,
    required this.label,
  });

  /// Precio que paga el cliente.
  final double current;

  /// Precio de lista (el que se muestra tachado cuando hay oferta).
  final double regular;
  final bool onOffer;

  /// Descuento en % (0 si no hay oferta).
  final int percent;

  /// Texto de la insignia: la etiqueta del comercio o «-X%»; vacío si no hay.
  final String label;
}

/// `promo_price < price` y la fecha de [now] dentro de la ventana
/// `promo_start_at` / `promo_end_at` (cada extremo vacío no limita).
bool marketPromoWindowActive(Map<dynamic, dynamic> p, {DateTime? now}) {
  final at = (now ?? DateTime.now()).toUtc();
  final price = _num(p['price']);
  if (p['promo_price'] == null) return false;
  final promo = _num(p['promo_price']);
  if (promo >= price) return false;
  final from = _date(p['promo_start_at'])?.toUtc();
  final to = _date(p['promo_end_at'])?.toUtc();
  if (from != null && at.isBefore(from)) return false;
  if (to != null && at.isAfter(to)) return false;
  return true;
}

MarketPriceInfo marketPriceInfo(Map<dynamic, dynamic> p, {DateTime? now}) {
  final price = _num(p['price']);
  final double current;
  final double regular;
  if (p['effective_price'] != null) {
    // El servidor manda el precio que se cobra: manda sobre el cálculo local.
    current = _num(p['effective_price']);
    regular = price;
  } else {
    final compare = _num(p['compare_at_price']);
    current = marketPromoWindowActive(p, now: now)
        ? _num(p['promo_price'])
        : price;
    regular = compare > price ? compare : price;
  }
  final onOffer = regular > 0 && current < regular - 0.0001;
  final percent = onOffer ? (((regular - current) / regular) * 100).round() : 0;
  final custom = p['promo_label']?.toString().trim() ?? '';
  // Sin oferta vigente no hay insignia (ni etiqueta vencida).
  final label = !onOffer
      ? ''
      : (custom.isNotEmpty ? custom : (percent > 0 ? '-$percent%' : ''));
  return MarketPriceInfo(
    current: current,
    regular: regular,
    onOffer: onOffer,
    percent: percent,
    label: label,
  );
}

/// «Ofertas del día»: productos con promoción vigente o `compare_at_price > price`.
/// Mayor descuento primero.
List<Map<String, dynamic>> marketOffers(
  Iterable<Map<String, dynamic>> products, {
  DateTime? now,
}) {
  final out = <(Map<String, dynamic>, int)>[];
  for (final p in products) {
    final info = marketPriceInfo(p, now: now);
    if (info.onOffer) out.add((p, info.percent));
  }
  out.sort((a, b) => b.$2.compareTo(a.$2));
  return [for (final e in out) e.$1];
}

/// «Los más vendidos»: destacados primero y luego `sold_count` descendente.
/// Desempata por nombre para que el orden sea estable.
List<Map<String, dynamic>> marketBestSellers(
  Iterable<Map<String, dynamic>> products,
) {
  final list = products.toList();
  list.sort((a, b) {
    final fa = a['is_featured'] == true ? 1 : 0;
    final fb = b['is_featured'] == true ? 1 : 0;
    if (fa != fb) return fb.compareTo(fa);
    final sold = _num(b['sold_count']).compareTo(_num(a['sold_count']));
    if (sold != 0) return sold;
    return (a['name']?.toString() ?? '').toLowerCase().compareTo(
      (b['name']?.toString() ?? '').toLowerCase(),
    );
  });
  return list;
}

/// Productos por categoría: `category_id` -> productos, en el orden recibido.
Map<String, List<Map<String, dynamic>>> marketGroupByCategory(
  Iterable<Map<String, dynamic>> products,
) {
  final out = <String, List<Map<String, dynamic>>>{};
  for (final p in products) {
    final id = p['category_id']?.toString();
    if (id == null || id.isEmpty) continue;
    out.putIfAbsent(id, () => []).add(p);
  }
  return out;
}

/// Categorías activas que tienen productos, por `sort_order` y nombre.
List<Map<String, dynamic>> marketVisibleCategories(
  Iterable<Map<String, dynamic>> categories,
  Map<String, List<Map<String, dynamic>>> byCategory,
) {
  final list = [
    for (final c in categories)
      if (c['active'] != false &&
          (byCategory[c['id']?.toString()] ?? const []).isNotEmpty)
        c,
  ];
  list.sort((a, b) {
    final o = _num(a['sort_order']).compareTo(_num(b['sort_order']));
    if (o != 0) return o;
    return (a['name']?.toString() ?? '').toLowerCase().compareTo(
      (b['name']?.toString() ?? '').toLowerCase(),
    );
  });
  return list;
}

String _fold(String s) {
  const from = 'áàäâéèëêíìïîóòöôúùüûñ';
  const to = 'aaaaeeeeiiiioooouuuun';
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString().trim();
}

/// Búsqueda en vivo dentro de la tienda: nombre, descripción y etiquetas, sin
/// distinguir mayúsculas ni tildes.
List<Map<String, dynamic>> marketSearch(
  Iterable<Map<String, dynamic>> products,
  String query,
) {
  final q = _fold(query);
  if (q.isEmpty) return products.toList();
  return [
    for (final p in products)
      if (_fold(p['name']?.toString() ?? '').contains(q) ||
          _fold(p['description']?.toString() ?? '').contains(q) ||
          (p['tags'] is List &&
              (p['tags'] as List).any((t) => _fold(t.toString()).contains(q))))
        p,
  ];
}

/// Hora de cierre del tramo abierto ahora («22:00»), o null si no hay horario
/// o ahora está cerrado según el horario.
String? marketOpenUntil(Object? businessHours, {DateTime? now}) {
  final at = now ?? DateTime.now();
  final hours = parseBusinessHours(businessHours);
  final today = hours[businessHourDayKeys[at.weekday - 1]] ?? const [];
  final yesterday =
      hours[businessHourDayKeys[(at.weekday + 5) % 7]] ?? const [];
  final minutes = at.hour * 60 + at.minute;
  int? toMinutes(String s) {
    final parts = s.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return h * 60 + m;
  }

  // De madrugada puede seguir abierto el tramo que empezó ayer.
  for (final r in yesterday) {
    final from = toMinutes(r.from);
    final to = toMinutes(r.to);
    if (from == null || to == null) continue;
    if (to < from && minutes < to) return r.to;
  }
  for (final r in today) {
    final from = toMinutes(r.from);
    final to = toMinutes(r.to);
    if (from == null || to == null) continue;
    final overnight = to < from;
    if (minutes >= from && (overnight || minutes < to)) return r.to;
  }
  return null;
}
