import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'location_picker.dart';
import 'map_provider.dart';
import 'money_format.dart';
import 'services/express_service.dart';
import 'whatsapp_ride_intent.dart';

/// Uses the current Express QA accounts, not an account created from a link.
class WhatsAppRideSignInPage extends StatefulWidget {
  const WhatsAppRideSignInPage({super.key});

  @override
  State<WhatsAppRideSignInPage> createState() => _WhatsAppRideSignInPageState();
}

class _WhatsAppRideSignInPageState extends State<WhatsAppRideSignInPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_busy) return;
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || password.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await supabase.auth.signInWithPassword(email: email, password: password);
    } catch (_) {
      if (mounted)
        setState(() => _error = 'No pudimos iniciar sesión. Revisa tus datos.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Express Mototaxi · Prueba')),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: AutofillGroup(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(22),
            children: [
              const Text(
                'Ingresa con tu cuenta de pasajero de Prueba de Express.',
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.username],
                decoration: const InputDecoration(labelText: 'Correo'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: const InputDecoration(labelText: 'Contraseña'),
                onSubmitted: (_) => _signIn(),
              ),
              if (_error case final error?) Text(error),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _busy ? null : _signIn,
                child: Text(_busy ? 'Ingresando…' : 'Ingresar'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class WhatsAppRidePreviewPage extends StatefulWidget {
  final String requestId;
  final Uri returnUri;
  final VoidCallback onExit;

  const WhatsAppRidePreviewPage({
    super.key,
    required this.requestId,
    required this.returnUri,
    required this.onExit,
  });

  @override
  State<WhatsAppRidePreviewPage> createState() =>
      _WhatsAppRidePreviewPageState();
}

class _WhatsAppRidePreviewPageState extends State<WhatsAppRidePreviewPage> {
  final _service = ExpressService();
  late final String _accountId = _service.userId;
  late Future<bool> _access = _load();
  PickedLocation? _from;
  PickedLocation? _to;
  _Quote? _quote;
  Map<String, dynamic>? _request;
  String? _error;
  bool _busy = false;

  Future<bool> _load() async {
    if (!ExpressRuntimeChannel.previewMode || _service.userId != _accountId) {
      return false;
    }
    final me = await _service.myUser(forceRefresh: true);
    if (me?['account_status'] != 'active' || me?['active_mode'] == 'driver') {
      return false;
    }
    final request = await _service.whatsAppPreviewRide(widget.requestId);
    if (mounted) _request = request;
    return true;
  }

  void _checkSession() {
    if (_service.userId != _accountId || !ExpressRuntimeChannel.previewMode) {
      throw StateError('Inicia sesión con una cuenta de pasajero de Prueba.');
    }
  }

  Future<void> _pick(bool origin) async {
    if (_busy || _request != null) return;
    final old = origin ? _from : _to;
    final forbidden = origin ? _to : _from;
    final picked = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          title: origin ? 'Elige el punto de recogida' : 'Elige tu destino',
          countryCode: 'CL',
          initialLatitude: old?.latitude ?? _from?.latitude,
          initialLongitude: old?.longitude ?? _from?.longitude,
          initialLabel: old?.label,
          forbiddenLatitude: forbidden?.latitude,
          forbiddenLongitude: forbidden?.longitude,
        ),
      ),
    );
    if (!mounted || picked == null) return;
    setState(() {
      if (origin) {
        _from = picked;
      } else {
        _to = picked;
      }
      _quote = null;
      _error = null;
    });
  }

  Future<void> _checkLocation(PickedLocation point) async {
    final context = await _service.zoneContext(
      latitude: point.latitude,
      longitude: point.longitude,
      audience: 'passenger',
      persistZone: false,
    );
    final zone = context['zone'];
    if (context['inside_coverage'] != true ||
        zone is! Map ||
        !whatsAppPilotZone(zone)) {
      throw StateError(
        'El origen y el destino deben estar en la zona de Iquique.',
      );
    }
  }

  Future<_Quote> _calculate(PickedLocation from, PickedLocation to) async {
    _checkSession();
    await Future.wait([_checkLocation(from), _checkLocation(to)]);
    final route = await ExpressMapProvider.drivingRoute(
      from: LatLng(from.latitude, from.longitude),
      to: LatLng(to.latitude, to.longitude),
    );
    final meters = route.distanceMeters;
    final seconds = route.durationSeconds;
    if (meters == null ||
        seconds == null ||
        !meters.isFinite ||
        !seconds.isFinite ||
        meters <= 0 ||
        seconds <= 0) {
      throw StateError(
        'No encontramos una ruta. Revisa los puntos en el mapa.',
      );
    }
    final km = meters / 1000;
    final minutes = (seconds / 60).ceil();
    final response = await _service.quoteServiceFareForLocation(
      serviceKey: 'motorcycle',
      distanceKm: km,
      durationMinutes: minutes,
      latitude: from.latitude,
      longitude: from.longitude,
      destinationLatitude: to.latitude,
      destinationLongitude: to.longitude,
    );
    final a =
        (response['minimum_allowed_fare'] ??
        response['recommended_fare'] ??
        response['amount']);
    final amount = num.tryParse(a?.toString() ?? '');
    if (response['ok'] == false ||
        response['currency'] != 'CLP' ||
        amount == null ||
        !amount.isFinite ||
        amount <= 0) {
      throw StateError('No hay una tarifa disponible para este viaje.');
    }
    return _Quote(amount, km, minutes, response);
  }

  Future<void> _submit({required bool confirm}) async {
    if (_busy || _request != null) return;
    final from = _from;
    final to = _to;
    final shown = _quote;
    if (from == null || to == null || (confirm && shown == null)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _checkSession();
      if (confirm) {
        final existing = await _service.whatsAppPreviewRide(widget.requestId);
        if (existing != null) {
          if (mounted) setState(() => _request = existing);
          return;
        }
      }
      final fresh = await _calculate(from, to);
      if (!mounted) return;
      if (!confirm ||
          shown!.amount != fresh.amount ||
          shown.fixed != fresh.fixed) {
        setState(() {
          _quote = fresh;
          if (confirm)
            _error = 'La tarifa cambió. Revísala antes de confirmar.';
        });
        return;
      }
      _checkSession();
      try {
        final request = await _service.createRideRequest(
          previewWhatsAppRequestId: widget.requestId,
          category: 'motorcycle',
          pickupAddress: from.label,
          destinationAddress: to.label,
          pickupLatitude: from.latitude,
          pickupLongitude: from.longitude,
          destinationLatitude: to.latitude,
          destinationLongitude: to.longitude,
          proposedFare: fresh.amount,
          routeDistanceKm: fresh.km,
          routeDurationMinutes: fresh.minutes,
          baseFare: fresh.data['base_amount'] is num
              ? fresh.data['base_amount'] as num
              : null,
          pricingMode: fresh.fixed ? 'fixed' : null,
        );
        if (mounted) setState(() => _request = request);
      } catch (_) {
        // Retry/reload the same link uses the same primary key. A timed-out
        // response or a double confirmation cannot create a second trip.
        _checkSession();
        final existing = await _service.whatsAppPreviewRide(widget.requestId);
        if (existing == null) rethrow;
        if (mounted) setState(() => _request = existing);
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = ExpressRuntimeChannel.userSafeError(
            error,
            fallback: 'No pudimos completar este paso. Intenta de nuevo.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkStatus() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _checkSession();
      final request = await _service.whatsAppPreviewRide(widget.requestId);
      if (mounted && request != null) setState(() => _request = request);
    } catch (_) {
      if (mounted) setState(() => _error = 'No pudimos actualizar el estado.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openExpressTracking() async {
    await launchUrl(
      Uri.https('expressviajes.online', '/'),
      webOnlyWindowName: '_self',
    );
  }

  String get _requestStatus => switch (_request?['status']) {
    'searching' => 'Buscando conductor de Prueba',
    'offers_received' => 'Hay una oferta de un conductor',
    'driver_selected' || 'assigned' || 'accepted' => 'Conductor asignado',
    'cancelled' => 'Solicitud cancelada',
    'expired' => 'La solicitud venció',
    _ => 'Solicitud registrada',
  };

  Future<void> _backToWhatsApp() async {
    await launchUrl(widget.returnUri, webOnlyWindowName: '_self');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Express Mototaxi'),
      actions: [
        TextButton(
          onPressed: _backToWhatsApp,
          child: const Text('Volver a WhatsApp'),
        ),
      ],
    ),
    body: FutureBuilder<bool>(
      future: _access,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'PRUEBA · IQUIQUE',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 10),
                if (snapshot.hasError) ...[
                  const Text('No pudimos cargar el pedido de prueba.'),
                  OutlinedButton(
                    onPressed: () => setState(() => _access = _load()),
                    child: const Text('Reintentar'),
                  ),
                ] else if (snapshot.data != true) ...[
                  const Text(
                    'Este enlace requiere una cuenta de pasajero de Prueba.',
                  ),
                  OutlinedButton(
                    onPressed: widget.onExit,
                    child: const Text('Cambiar cuenta'),
                  ),
                ] else if (_request != null) ...[
                  Text(
                    'Solicitud de prueba registrada',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'No vuelvas a confirmar. La solicitud se registró una sola vez.',
                  ),
                  const SizedBox(height: 12),
                  Text(_requestStatus),
                  if (_error case final error?) Text(error),
                  TextButton(
                    onPressed: _busy ? null : _checkStatus,
                    child: const Text('Actualizar estado'),
                  ),
                  OutlinedButton(
                    onPressed: _openExpressTracking,
                    child: const Text(
                      'Ver ofertas y seguimiento en Express Web',
                    ),
                  ),
                  FilledButton(
                    onPressed: _backToWhatsApp,
                    child: const Text('Volver a WhatsApp'),
                  ),
                ] else ...[
                  Text(
                    'Pide tu mototaxi',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Selecciona origen y destino. Este pedido solo llega a conductores de Prueba.',
                  ),
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pick(true),
                    icon: const Icon(Icons.trip_origin),
                    label: Text(_from?.label ?? 'Elegir origen'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pick(false),
                    icon: const Icon(Icons.place_outlined),
                    label: Text(_to?.label ?? 'Elegir destino'),
                  ),
                  if (_quote case final quote?)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        quote.fixed ? 'Tarifa fija' : 'Oferta inicial',
                      ),
                      trailing: Text(expressMoney(quote.amount, 'CLP')),
                      subtitle: Text(
                        quote.fixed
                            ? 'Pago en efectivo'
                            : 'El conductor puede contraofertar.',
                      ),
                    ),
                  if (_error case final error?)
                    Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: _busy || _from == null || _to == null
                        ? null
                        : () => _submit(confirm: _quote != null),
                    child: Text(
                      _busy
                          ? 'Un momento…'
                          : _quote == null
                          ? 'Ver tarifa'
                          : 'Confirmar viaje de prueba',
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _Quote {
  final num amount;
  final double km;
  final int minutes;
  final Map<String, dynamic> data;
  const _Quote(this.amount, this.km, this.minutes, this.data);
  bool get fixed => data['price_mode'] == 'fixed';
}
