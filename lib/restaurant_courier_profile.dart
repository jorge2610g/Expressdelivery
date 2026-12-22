import 'package:flutter/material.dart';

import 'design/express_skeleton.dart';
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'design/express_tokens.dart';
import 'restaurant_location_picker.dart';
import 'money_format.dart';
import 'restaurant_ui.dart';

Future<dynamic> _rpc(String fn, Map<String, dynamic> params) => supabase.rpc(
      fn,
      params: {...params, 'p_channel': ExpressRuntimeChannel.name},
    );

String _err(Object e) => ExpressRuntimeChannel.userSafeError(e,
    fallback: 'No se pudo completar la acción. Intenta de nuevo.');

/// Perfil de un local que solo usa «Solicitar repartidor»: nombre, correo, costo del
/// delivery y la ubicación predeterminada desde donde sale el repartidor.
class RestaurantCourierProfilePage extends StatefulWidget {
  const RestaurantCourierProfilePage({
    super.key,
    required this.merchantId,
    this.debugProfile,
    this.debugEmail,
  });
  final String merchantId;

  /// Solo para pruebas y capturas: datos fijos, sin llamadas al servidor.
  final Map<String, dynamic>? debugProfile;
  final String? debugEmail;

  @override
  State<RestaurantCourierProfilePage> createState() =>
      _RestaurantCourierProfilePageState();
}

class _RestaurantCourierProfilePageState
    extends State<RestaurantCourierProfilePage> {
  Map<String, dynamic>? _p;
  String? _error;

  bool get _canEdit {
    final role = _p?['role']?.toString();
    return role == 'owner' || role == 'manager';
  }

  String get _country =>
      (_p?['country_code']?.toString() ?? 'BO').toLowerCase();

  String get _email {
    if (widget.debugEmail != null) return widget.debugEmail!;
    try {
      return supabase.auth.currentUser?.email ?? '—';
    } catch (_) {
      return '—';
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.debugProfile != null) {
      _apply(widget.debugProfile!);
      return;
    }
    _load();
  }

  @override
  void dispose() {
    super.dispose();
  }

  void _apply(Map<String, dynamic> p) {
    _p = p;
  }

  Future<void> _load() async {
    setState(() {
      _p = null;
      _error = null;
    });
    try {
      final raw = await _rpc(
          'marketplace_merchant_profile', {'p_merchant_id': widget.merchantId});
      if (!mounted) return;
      setState(() {
        _apply(Map<String, dynamic>.from(raw as Map));
      });
    } catch (e) {
      if (mounted) setState(() => _error = _err(e));
    }
  }

  Widget _info(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
                color: ExpressColors.blueInk, borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, size: 20, color: RUi.blue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  style: const TextStyle(fontSize: 12.5, color: ExpressColors.textMuted)),
              const SizedBox(height: 1),
              Text(value,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            ]),
          ),
        ]),
      );

  String _deliveryCost(Map<String, dynamic> p) {
    final currency = p['currency']?.toString() ?? 'BOB';
    final flat = double.tryParse(p['courier_flat_fare']?.toString() ?? '');
    if (p['courier_pricing'] == 'flat' && flat != null && flat > 0) {
      return '${expressMoney(flat, currency)} por envío (precio fijo)';
    }
    return 'Se calcula por la ruta: distancia y tiempo';
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null) {
      if (_error == null) return const ExpressSkeleton(ExpressSkeletonKind.form);
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar')),
        ]),
      );
    }
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 900;
      final data = RCard(
        margin: EdgeInsets.only(bottom: wide ? 0 : 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Datos del local',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          _info(Icons.storefront_outlined, 'Nombre del local', p['name']?.toString() ?? '—'),
          _info(Icons.mail_outline, 'Correo', _email),
          _info(Icons.delivery_dining_rounded, 'Costo del delivery', _deliveryCost(p)),
          const SizedBox(height: 6),
          const Text(
              'El nombre y el costo del delivery los define Express. Si necesitas cambiarlos, escríbenos desde Soporte.',
              style: TextStyle(fontSize: 12, color: ExpressColors.textMuted)),
        ]),
      );
      final location = RCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Ubicación predeterminada del local',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(
              _canEdit
                  ? 'Desde aquí sale el repartidor. Busca la dirección o toca el mapa para marcar el punto.'
                  : 'Solo el dueño o el encargado pueden cambiar la ubicación.',
              style: const TextStyle(color: ExpressColors.textMuted, fontSize: 13)),
          const SizedBox(height: 14),
          RestaurantLocationPicker(
            merchantId: widget.merchantId,
            countryCode: _country,
            canEdit: _canEdit,
            initialAddress: p['address']?.toString(),
            initialLatitude: double.tryParse(p['latitude']?.toString() ?? ''),
            initialLongitude: double.tryParse(p['longitude']?.toString() ?? ''),
            buttonLabel: 'Guardar ubicación',
            successMessage: 'Ubicación guardada.',
            placeholderMap: widget.debugProfile != null,
          ),
        ]),
      );
      return RPage(maxWidth: 1180, children: [
        const RSectionTitle('Mi local', sub: 'Datos con los que solicitas repartidores.'),
        if (wide)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 380, child: data),
            const SizedBox(width: 18),
            Expanded(child: location),
          ])
        else ...[data, location],
      ]);
    });
  }
}
