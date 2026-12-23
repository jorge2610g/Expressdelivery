import 'package:flutter/material.dart';

import 'design/passenger_palette.dart';
import 'passenger_service_bar.dart';

/// Selector «Restaurante | Súper» de la portada, para las ciudades sin Viajes
/// ni Envíos. Cada uno conserva su propia portada.
class MarketCategorySwitch extends StatelessWidget {
  final List<String> categories;
  final String selected;
  final ValueChanged<String> onSelect;
  const MarketCategorySwitch({
    super.key,
    required this.categories,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Container(
          height: 52,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: PassengerPalette.soft(context),
            borderRadius: BorderRadius.circular(26),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final key in categories) Expanded(child: _item(context, key)),
            ],
          ),
        ),
      );

  Widget _item(BuildContext context, String key) {
    final active = key == selected;
    final color = active
        ? PassengerPalette.accent(context)
        : PassengerPalette.muted(context);
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: active ? PassengerPalette.surface(context) : Colors.transparent,
        elevation: active ? 1 : 0,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          key: ValueKey('market-switch-$key'),
          borderRadius: BorderRadius.circular(22),
          onTap: active ? null : () => onSelect(key),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    key == 'markets'
                        ? Icons.shopping_basket_rounded
                        : Icons.restaurant_rounded,
                    size: 18,
                    color: color,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    passengerServiceBarLabels[key] ?? key,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
