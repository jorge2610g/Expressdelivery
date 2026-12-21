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

/// Parte alta del inicio del servicio: buscador, banners y categorías.
class MarketServiceHomeHeader extends StatelessWidget {
  const MarketServiceHomeHeader({
    super.key,
    required this.searchHint,
    this.showSearch = true,
    required this.banners,
    required this.categories,
    required this.selectedTag,
    required this.onTag,
    required this.searchMerchants,
    required this.searchProducts,
    required this.onMerchant,
    required this.onProduct,
  });

  final String searchHint;

  /// Solo se muestra si el inicio del servicio está habilitado y trae contenido.
  final bool showSearch;
  final List<Map<String, dynamic>> banners;

  /// Categorías del servicio (`tag_key`, `name`, `image_url`).
  final List<Map<String, dynamic>> categories;
  final String? selectedTag;

  /// Se llama con la etiqueta tocada, o con null al tocar la elegida otra vez.
  final ValueChanged<String?> onTag;
  final List<Map<String, dynamic>> searchMerchants;
  final List<Map<String, dynamic>> searchProducts;
  final ValueChanged<Map<String, dynamic>> onMerchant;
  final ValueChanged<Map<String, dynamic>> onProduct;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showSearch)
          _DeliverySearchBar(
            hint: searchHint,
            merchants: searchMerchants,
            products: searchProducts,
            onMerchant: onMerchant,
            onProduct: onProduct,
          ),
        if (banners.isNotEmpty) ...[
          if (showSearch) const SizedBox(height: 14),
          _DBannerCarousel(banners: banners),
        ],
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 16),
          SizedBox(
            height: 76 + MediaQuery.textScalerOf(context).scale(28),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final category = categories[index];
                final key = category['tag_key']?.toString() ?? '';
                return _MarketServiceCategoryCircle(
                  label: category['name']?.toString() ?? 'Categoría',
                  imageUrl: category['image_url']?.toString(),
                  selected: selectedTag != null && selectedTag == key,
                  onTap: () => onTag(selectedTag == key ? null : key),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// Círculo con foto y nombre. Sin foto muestra la inicial.
class _MarketServiceCategoryCircle extends StatelessWidget {
  const _MarketServiceCategoryCircle({
    required this.label,
    required this.imageUrl,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String? imageUrl;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final url = imageUrl?.trim() ?? '';
    final initial = label.trim().isEmpty
        ? '?'
        : label.trim().substring(0, 1).toUpperCase();
    final fallback = Center(
      child: Text(
        initial,
        style: TextStyle(
          color: _dBrand(context),
          fontSize: 24,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: SizedBox(
        width: 78,
        child: Column(
          children: [
            Container(
              width: 62,
              height: 62,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: _dBrandSoft(context),
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? _dBrand(context) : Colors.transparent,
                  width: 2.5,
                ),
              ),
              child: url.isEmpty
                  ? fallback
                  : Image.network(
                      url,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => fallback,
                    ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? _dBrand(context) : _dText(context),
                fontSize: 11.5,
                height: 1.1,
                fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
