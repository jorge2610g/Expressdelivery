import 'package:flutter/material.dart';

import 'design/express_tokens.dart';

/// Barra inferior de servicios del pasajero (interruptor por alcance
/// `passenger_service_bar_enabled`). Reemplaza a Inicio/Historial/Pagos/Perfil.
///
/// Claves de servicio de la barra, en el orden en que se dibujan.
const List<String> passengerServiceBarOrder = [
  'ride',
  'restaurants',
  'delivery',
  'markets',
];

const Map<String, String> passengerServiceBarLabels = {
  'ride': 'Viajes',
  'restaurants': 'Restaurante',
  'delivery': 'Envíos',
  'markets': 'Supermercado',
};

const Map<String, IconData> passengerServiceBarIcons = {
  'ride': Icons.directions_car_rounded,
  'restaurants': Icons.restaurant_rounded,
  'delivery': Icons.inventory_2_rounded,
  'markets': Icons.local_grocery_store_rounded,
};

/// Resultado puro de «qué servicios están en Muy pronto y cuál es el inicial».
class PassengerServiceBarState {
  /// Claves de servicio de la barra que están en «Muy pronto».
  final Set<String> soon;

  /// Primer servicio que no está en «Muy pronto» (orden Viajes, Restaurante,
  /// Envíos, Supermercado); null si todos lo están.
  final String? initial;

  const PassengerServiceBarState({required this.soon, required this.initial});
}

/// [modules] es `landing['modules']`. [marketModules] es
/// `landing['market_modules']` (`restaurants` / `markets` con `active`,
/// `coming_soon` o `hidden`, según la zona y el entorno de la cuenta); null si el
/// servidor es viejo y no lo manda: entonces solo cuenta el módulo `market`.
PassengerServiceBarState passengerServiceBarState(
  List<Map<String, dynamic>> modules, {
  Map<String, dynamic>? marketModules,
}) {
  Map<String, dynamic>? find(String key) {
    for (final row in modules) {
      if (row['module_key']?.toString() == key) return row;
    }
    return null;
  }

  bool moduleSoon(String key) {
    final row = find(key);
    return row == null || row['coming_soon'] == true;
  }

  bool marketSoon(String key) {
    if (moduleSoon('market')) return true;
    if (marketModules == null) return false;
    return marketModules[key]?.toString() != 'active';
  }

  final soon = <String>{
    if (moduleSoon('ride')) 'ride',
    if (marketSoon('restaurants')) 'restaurants',
    if (moduleSoon('delivery')) 'delivery',
    if (marketSoon('markets')) 'markets',
  };
  String? initial;
  for (final key in passengerServiceBarOrder) {
    if (!soon.contains(key)) {
      initial = key;
      break;
    }
  }
  return PassengerServiceBarState(soon: soon, initial: initial);
}

/// Estados de Restaurante y Supermercado del aterrizaje (`market_modules`).
Map<String, dynamic>? passengerMarketModulesOf(Map<String, dynamic>? data) {
  final landing = data?['landing'];
  final raw = landing is Map ? landing['market_modules'] : null;
  return raw is Map ? Map<String, dynamic>.from(raw) : null;
}

/// Módulo del shell (`ride`, `delivery`, `market`) que atiende cada servicio.
String passengerServiceBarModule(String key) => switch (key) {
      'ride' => 'ride',
      'delivery' => 'delivery',
      _ => 'market',
    };

class PassengerServiceBar extends StatelessWidget {
  final String selectedKey;
  final Set<String> soon;
  final ValueChanged<String> onSelect;

  const PassengerServiceBar({
    super.key,
    required this.selectedKey,
    required this.soon,
    required this.onSelect,
  });

  void _comingSoon(BuildContext context, String name) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('$name llega muy pronto.'),
        duration: const Duration(seconds: 2),
      ));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        child: Container(
          key: const ValueKey('passenger-service-bar'),
          height: 72,
          decoration: BoxDecoration(
            color: ExpressColors.surface,
            borderRadius: BorderRadius.circular(36),
            boxShadow: const [
              BoxShadow(
                color: ExpressOverlay.blackA1F,
                blurRadius: 16,
                offset: Offset(0, -4),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: [
              for (final key in passengerServiceBarOrder)
                Expanded(child: _item(context, key)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, String key) {
    final name = passengerServiceBarLabels[key]!;
    final isSoon = soon.contains(key);
    final active = !isSoon && key == selectedKey;
    final color = active ? ExpressColors.blue : ExpressColors.textSoft;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          key: ValueKey('passenger-service-$key'),
          borderRadius: BorderRadius.circular(30),
          onTap: () {
            if (isSoon) {
              _comingSoon(context, name);
              return;
            }
            onSelect(key);
          },
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(passengerServiceBarIcons[key], size: 22, color: color),
              const SizedBox(height: 2),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: ExpressType.family,
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                  decoration:
                      isSoon ? TextDecoration.lineThrough : TextDecoration.none,
                ),
              ),
              if (isSoon)
                Text(
                  'Muy pronto',
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: ExpressType.family,
                    fontSize: 9,
                    fontWeight: FontWeight.w500,
                    color: ExpressColors.textSoft,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Botón redondo de cuenta (ícono persona, 44 px) que abre directamente el Perfil.
class PassengerAccountButton extends StatelessWidget {
  final VoidCallback onPressed;
  const PassengerAccountButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ExpressColors.surface,
      shape: const CircleBorder(),
      elevation: 3,
      shadowColor: ExpressOverlay.blackA1F,
      child: InkWell(
        key: const ValueKey('passenger-account-button'),
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(
            Icons.person_rounded,
            size: 24,
            color: ExpressColors.blue,
            semanticLabel: 'Mi cuenta',
          ),
        ),
      ),
    );
  }
}
