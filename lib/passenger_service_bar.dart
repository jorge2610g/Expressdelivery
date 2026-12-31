import 'parcel_wording.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'design/passenger_palette.dart';

/// Servicios del inicio del pasajero, en el orden normal. El orden guardado en
/// el panel (`landing.service_bar_order`) sigue mandando.
const List<String> passengerServiceBarOrder = [
  'ride',
  'delivery',
  'restaurants',
  'markets',
];

const Map<String, String> passengerServiceBarLabels = {
  'ride': 'Viajes',
  'restaurants': 'Restaurante',
  'delivery': 'Envíos',
  'markets': 'Súper',
};

/// Nombre de un servicio tal como se muestra: en Panamá «Envíos» es «Mandados».
String? passengerServiceBarLabel(String? key) => key == 'delivery'
    ? parcelNounsCap()
    : passengerServiceBarLabels[key];

/// Resultado puro de «qué servicios están en Muy pronto y cuál es el inicial».
class PassengerServiceBarState {
  /// Claves de servicio de la barra que están en «Muy pronto».
  final Set<String> soon;

  /// Primer servicio que no está en «Muy pronto» (orden Viajes, Envíos,
  /// Restaurante, Súper); null si todos lo están.
  final String? initial;

  /// Claves que se dibujan en la barra: las que NO están en «Muy pronto», en el
  /// orden elegido en el panel.
  final List<String> visible;

  const PassengerServiceBarState({
    required this.soon,
    required this.initial,
    this.visible = const [],
  });
}

/// [modules] es `landing['modules']`. [marketModules] es
/// `landing['market_modules']` (`restaurants` / `markets` con `active`,
/// `coming_soon` o `hidden`, según la zona y el entorno de la cuenta); null si el
/// servidor es viejo y no lo manda: entonces solo cuenta el módulo `market`.
PassengerServiceBarState passengerServiceBarState(
  List<Map<String, dynamic>> modules, {
  Map<String, dynamic>? marketModules,
  List<String>? order,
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
  final visible = [
    for (final key in _normalizedOrder(order))
      if (!soon.contains(key)) key,
  ];
  return PassengerServiceBarState(
    soon: soon,
    initial: visible.isEmpty ? null : visible.first,
    visible: visible,
  );
}

/// Orden válido: claves conocidas sin repetir; las que falten van al final en
/// el orden normal. Null o vacío: orden normal.
List<String> _normalizedOrder(List<String>? order) {
  final out = <String>[];
  for (final key in order ?? const <String>[]) {
    if (passengerServiceBarOrder.contains(key) && !out.contains(key)) {
      out.add(key);
    }
  }
  for (final key in passengerServiceBarOrder) {
    if (!out.contains(key)) out.add(key);
  }
  return out;
}

/// Orden de la barra elegido en el panel (`landing.service_bar_order`).
List<String> passengerServiceBarOrderOf(Map<String, dynamic>? data) {
  final landing = data?['landing'];
  final raw = landing is Map ? landing['service_bar_order'] : null;
  return _normalizedOrder(
    raw is List ? raw.map((e) => e.toString()).toList() : null,
  );
}

/// Estados de Restaurante y Supermercado del aterrizaje (`market_modules`).
Map<String, dynamic>? passengerMarketModulesOf(Map<String, dynamic>? data) {
  final landing = data?['landing'];
  final raw = landing is Map ? landing['market_modules'] : null;
  return raw is Map ? Map<String, dynamic>.from(raw) : null;
}

/// Restaurante y Súper que el panel puso en «Muy pronto» en esta ciudad. Solo
/// ese estado: lo oculto o apagado no se nombra.
List<String> passengerSoonServicesOf(Map<String, dynamic>? data) {
  final states = passengerMarketModulesOf(data);
  if (states == null) return const [];
  return [
    for (final key in passengerServiceBarOrderOf(data))
      if ((key == 'restaurants' || key == 'markets') &&
          states[key]?.toString() == 'coming_soon')
        key,
  ];
}

/// Módulo del shell (`ride`, `delivery`, `market`) que atiende cada servicio.
String passengerServiceBarModule(String key) => switch (key) {
      'ride' => 'ride',
      'delivery' => 'delivery',
      _ => 'market',
    };

/// Si la barra inferior se ve: se oculta al deslizar para ver más abajo y vuelve
/// al deslizar hacia arriba.
class PassengerBarScroll extends ValueNotifier<bool> {
  PassengerBarScroll() : super(true);

  bool onScroll(UserScrollNotification notification) {
    if (axisDirectionToAxis(notification.metrics.axisDirection) !=
        Axis.vertical) {
      return false;
    }
    if (notification.direction == ScrollDirection.forward) {
      value = true;
    } else if (notification.direction == ScrollDirection.reverse &&
        notification.metrics.maxScrollExtent >
            notification.metrics.minScrollExtent) {
      value = false;
    }
    return false;
  }
}

/// Deja que las pantallas sepan si la barra se ve, para bajar lo que flota
/// encima de ella (por ejemplo, «Ver carrito»).
class PassengerBarScope extends InheritedNotifier<PassengerBarScroll> {
  const PassengerBarScope({
    super.key,
    required PassengerBarScroll scroll,
    required super.child,
  }) : super(notifier: scroll);

  /// `true` también cuando no hay barra que se oculte.
  static bool visibleOf(BuildContext context) =>
      MediaQuery.of(context).accessibleNavigation ||
      (context
              .dependOnInheritedWidgetOfExactType<PassengerBarScope>()
              ?.notifier
              ?.value ??
          true);
}

/// Algo que flota sobre la barra inferior: baja a su lugar cuando se oculta.
class PassengerAboveBar extends StatelessWidget {
  final Widget child;
  const PassengerAboveBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final visible = PassengerBarScope.visibleOf(context);
    return AnimatedPadding(
      padding: EdgeInsets.only(
        bottom: visible
            ? passengerBarInset(context) - 4
            : 16 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      child: child,
    );
  }
}

/// Mueve la barra fuera de la pantalla según [scroll]. Al cambiar [page] vuelve
/// a verse. Con lector de pantalla la barra no se oculta.
class PassengerBarAutoHide extends StatefulWidget {
  final PassengerBarScroll scroll;
  final Object page;
  final Widget child;
  const PassengerBarAutoHide({
    super.key,
    required this.scroll,
    required this.page,
    required this.child,
  });

  @override
  State<PassengerBarAutoHide> createState() => _PassengerBarAutoHideState();
}

class _PassengerBarAutoHideState extends State<PassengerBarAutoHide> {
  void _changed() => setState(() {});

  void _show() {
    widget.scroll.removeListener(_changed);
    widget.scroll.value = true;
    widget.scroll.addListener(_changed);
  }

  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void didUpdateWidget(PassengerBarAutoHide oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page) _show();
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final visible = widget.scroll.value || media.accessibleNavigation;
    return AnimatedSlide(
      offset: visible ? Offset.zero : const Offset(0, 1.2),
      duration: media.disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      child: widget.child,
    );
  }
}

/// Pestaña de la barra flotante.
typedef PassengerTab = ({String label, IconData icon, IconData activeIcon});

/// Barra inferior flotante del pasajero: Inicio, Billetera, Historial y Perfil.
/// Flota sobre el contenido; las pantallas dejan [passengerBarClearance] libres.
class PassengerTabBar extends StatelessWidget {
  /// Posición elegida según [tabs]; -1 = ninguna.
  final int selected;
  final ValueChanged<int> onSelect;

  /// Pestañas que se muestran; el conductor usa las suyas.
  final List<PassengerTab> items;
  const PassengerTabBar({
    super.key,
    this.items = tabs,
    required this.selected,
    required this.onSelect,
  });

  static const List<PassengerTab> tabs = [
    (
      label: 'Inicio',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    (
      label: 'Billetera',
      icon: Icons.account_balance_wallet_outlined,
      activeIcon: Icons.account_balance_wallet_rounded,
    ),
    (
      label: 'Historial',
      icon: Icons.history_rounded,
      activeIcon: Icons.history_rounded,
    ),
    (
      label: 'Perfil',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        child: Container(
          key: const ValueKey('passenger-tab-bar'),
          height: 72,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: PassengerPalette.surface(context),
            borderRadius: BorderRadius.circular(36),
            boxShadow: const [
              BoxShadow(
                color: Color(0x26000000),
                blurRadius: 18,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(child: _tab(context, i)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, int i) {
    final tab = items[i];
    final active = i == selected;
    final color = active
        ? PassengerPalette.accent(context)
        : PassengerPalette.muted(context);
    return Semantics(
      selected: active,
      button: true,
      child: Material(
        color: active
            ? PassengerPalette.accentSoft(context)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          key: ValueKey('passenger-tab-$i'),
          borderRadius: BorderRadius.circular(30),
          onTap: () => onSelect(i),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(active ? tab.activeIcon : tab.icon, size: 22, color: color),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  tab.label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
