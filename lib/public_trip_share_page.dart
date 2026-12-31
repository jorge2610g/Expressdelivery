import 'parcel_wording.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'design/express_skeleton.dart';
import 'core/supabase_client.dart';
import 'express_branding.dart';
import 'map_provider.dart';
import 'money_format.dart';

class PublicTripSharePage extends StatefulWidget {
  final String token;

  /// Solo para pruebas: estado fijo, sin llamadas al servidor ni mapa.
  final Map<String, dynamic>? debugState;

  const PublicTripSharePage({
    super.key,
    required this.token,
    this.debugState,
    this.debugProofUrl,
  });

  /// Solo para pruebas: foto de entrega ya firmada.
  final String? debugProofUrl;

  @override
  State<PublicTripSharePage> createState() => _PublicTripSharePageState();
}

class _PublicTripSharePageState extends State<PublicTripSharePage>
    with WidgetsBindingObserver {
  Timer? _timer;
  final MapController _mapController = MapController();
  bool _userMovedMap = false;
  String _lastFitKey = '';
  Map<String, dynamic>? _state;
  Object? _error;
  bool _loading = true;
  bool _activeInForeground = true;
  int _requestRevision = 0;

  /// Envío entregado: enlace temporal de la foto de entrega (se pide una vez).
  String? _proofUrl;
  bool _proofRequested = false;

  @override
  void initState() {
    super.initState();
    if (widget.debugState != null) {
      _state = widget.debugState;
      _proofUrl = widget.debugProofUrl;
      _loading = false;
      return;
    }
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (_activeInForeground) {
        _refresh(silent: true);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _activeInForeground = state == AppLifecycleState.resumed;
    if (_activeInForeground) {
      _refresh(silent: true);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _mapController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    final revision = ++_requestRevision;
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final raw = await supabase.rpc(
        'get_shared_trip',
        params: {'p_token': widget.token},
      );
      if (!mounted || revision != _requestRevision) return;
      setState(() {
        _state = raw is Map
            ? Map<String, dynamic>.from(raw)
            : <String, dynamic>{'ok': false, 'active': false};
        _error = null;
        _loading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitMap());
      if (_state?['has_proof'] == true && !_proofRequested) _loadProof();
    } catch (error) {
      if (!mounted || revision != _requestRevision) return;
      if (!silent || _state == null) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }


  /// El bucket es privado: la Edge `shipment-proof` comprueba el enlace y firma la foto.
  Future<void> _loadProof() async {
    _proofRequested = true;
    try {
      final response = await supabase.functions
          .invoke('shipment-proof', body: {'token': widget.token});
      final data = response.data;
      final url = data is Map ? data['url']?.toString() : null;
      if (mounted && url != null) setState(() => _proofUrl = url);
    } catch (_) {
      _proofRequested = false;
    }
  }

  /// Mantiene en cuadro al conductor y al punto al que va (recogida o destino).
  /// El mapa ya no se vuelve a crear en cada actualización: se mueve la cámara
  /// solo si el conductor se desplazó, salvo que la persona haya movido el mapa.
  void _fitMap() {
    if (!mounted || _userMovedMap) return;
    final data = _state;
    if (data == null || data['active'] != true) return;
    final status = data['status']?.toString() ?? '';
    final driver = _map(data['driver_location']);
    final target = _map(
        status == 'in_progress' || status == 'emergency'
            ? data['destination']
            : data['pickup']);
    final dLat = _asDouble(driver['latitude']);
    final dLng = _asDouble(driver['longitude']);
    final tLat = _asDouble(target['latitude']);
    final tLng = _asDouble(target['longitude']);
    if (dLat == null || dLng == null) return;
    final key = status +
        dLat.toStringAsFixed(5) +
        dLng.toStringAsFixed(5) +
        (tLat?.toStringAsFixed(5) ?? '') +
        (tLng?.toStringAsFixed(5) ?? '');
    if (key == _lastFitKey) return;
    _lastFitKey = key;
    try {
      if (tLat == null || tLng == null) {
        _mapController.move(LatLng(dLat, dLng), 15.5);
      } else {
        _mapController.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(
                [LatLng(dLat, dLng), LatLng(tLat, tLng)]),
            padding: const EdgeInsets.all(56),
            maxZoom: 17,
          ),
        );
      }
    } catch (_) {}
  }

  /// Texto "ya viene": distancia del conductor al punto de recogida.
  /// En un pedido, con el repartidor ya en camino, mide hasta el punto de entrega.
  static String? _approachLabel(
      String status, Map<String, dynamic> driver, Map<String, dynamic> pickup,
      {bool courier = false}) {
    final delivering = courier && status == 'in_progress';
    if (status != 'driver_assigned' && status != 'driver_arriving' && !delivering) {
      return null;
    }
    final who = courier ? 'El repartidor' : 'El conductor';
    final dLat = _asDouble(driver['latitude']);
    final dLng = _asDouble(driver['longitude']);
    final pLat = _asDouble(pickup['latitude']);
    final pLng = _asDouble(pickup['longitude']);
    if (dLat == null || dLng == null || pLat == null || pLng == null) {
      return null;
    }
    final meters = const Distance().as(
        LengthUnit.Meter, LatLng(dLat, dLng), LatLng(pLat, pLng));
    if (meters < 60) return '$who está llegando${courier && !delivering ? ' al local' : ''}';
    final dist = meters < 1000
        ? meters.round().toString() + ' m'
        : (meters / 1000).toStringAsFixed(1) + ' km';
    final minutes = (meters / 1000 / 25 * 60).ceil().clamp(1, 99);
    return '$who ${courier && !delivering ? 'va al local' : 'viene en camino'} · a ' + dist + ' · ~' +
        minutes.toString() + ' min';
  }

  static double? _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  static Map<String, dynamic> _map(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    return const <String, dynamic>{};
  }

  static String _statusLabel(String status, {bool courier = false}) {
    if (courier) return _courierSteps[_courierStep(status)].$2;
    switch (status) {
      case 'driver_assigned':
        return 'Conductor asignado';
      case 'driver_arriving':
        return 'El conductor va hacia el punto de recogida';
      case 'driver_waiting':
        return 'El conductor llegó al punto de recogida';
      case 'in_progress':
        return 'Viaje en curso';
      case 'emergency':
        return 'Alerta de emergencia activa';
      default:
        return 'Viaje Express';
    }
  }

  /// Pasos del pedido que ve el cliente del local: etiqueta corta y frase.
  static const _courierSteps = [
    ('Va al local', 'El repartidor va al local'),
    ('En el local', 'El repartidor llegó al local'),
    ('En camino', 'Tu pedido va en camino'),
    ('Entregado', 'Tu pedido fue entregado'),
  ];

  static int _courierStep(String status) => switch (status) {
        'driver_waiting' => 1,
        'in_progress' || 'emergency' => 2,
        'completed' => 3,
        _ => 0,
      };

  Widget _courierBar(int step, [List<String>? labels]) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < _courierSteps.length; i++)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : 6),
                child: Column(children: [
                  Container(
                    height: 6,
                    decoration: BoxDecoration(
                      color: i <= step
                          ? const Color(0xFF16A34A)
                          : const Color(0xFFE4E7EC),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    labels?[i] ?? _courierSteps[i].$1,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: i == step ? FontWeight.w800 : FontWeight.w500,
                      color: i <= step
                          ? const Color(0xFF101828)
                          : const Color(0xFF667085),
                    ),
                  ),
                ]),
              ),
            ),
        ],
      );

  /// Invitación al final del seguimiento de un pedido o de un envío.
  Widget _downloadCard([String title = 'Tu pedido, más rápido en Express']) => Card(
        color: const Color(0xFF0B57D0),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF0B57D0),
              ),
              onPressed: () => launchUrl(
                Uri.parse(
                    'https://play.google.com/store/apps/details?id=com.express.usuario1'),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.download_rounded),
              label: const Text('Descarga Express'),
            ),
          ]),
        ),
      );

  /// Pedido entregado o cancelado: el cliente ve cómo terminó, no un «viaje».
  Widget _courierEnded(Map<String, dynamic> data) {
    final delivered = data['status'] == 'completed';
    final merchant = data['merchant_name']?.toString().trim() ?? '';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(24),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(children: [
                      Icon(
                        delivered
                            ? Icons.check_circle_rounded
                            : Icons.cancel_outlined,
                        size: 60,
                        color: delivered
                            ? const Color(0xFF16A34A)
                            : const Color(0xFF667085),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        delivered
                            ? 'Tu pedido fue entregado'
                            : 'El envío se canceló',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (!delivered || merchant.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          delivered
                              ? 'Pedido de $merchant'
                              : 'Consulta con ${merchant.isEmpty ? 'el local' : merchant}.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFF667085)),
                        ),
                      ],
                    ]),
                  ),
                ),
                if (delivered && _proofUrl != null) ...[
                  const SizedBox(height: 12),
                  _proofCard(_proofUrl!),
                ],
                const SizedBox(height: 12),
                _downloadCard(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _shareMap({
    required LatLng center,
    required String status,
    required bool courier,
    required double? driverLat,
    required double? driverLng,
    required double? pickupLat,
    required double? pickupLng,
    required double? destinationLat,
    required double? destinationLng,
  }) =>
      ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: SizedBox(
                  height: 330,
                  child: FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: center,
                      initialZoom: 14.5,
                      onPositionChanged: (camera, hasGesture) {
                        // Si la persona mueve el mapa, no se lo quitamos.
                        if (hasGesture) _userMovedMap = true;
                      },
                      onMapReady: _fitMap,
                    ),
                    children: [
                      const ExpressBaseTileLayer(),
                      MarkerLayer(
                        markers: [
                          if (driverLat != null && driverLng != null)
                            Marker(
                              point: LatLng(driverLat, driverLng),
                              width: 52,
                              height: 52,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0B57D0),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 3,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      blurRadius: 10,
                                      color: Color(0x33000000),
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  courier
                                      ? Icons.delivery_dining_rounded
                                      : Icons.directions_car_filled_rounded,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          if (status != 'in_progress' &&
                              pickupLat != null &&
                              pickupLng != null)
                            Marker(
                              point: LatLng(pickupLat, pickupLng),
                              width: 42,
                              height: 42,
                              child: const Icon(
                                Icons.trip_origin_rounded,
                                color: Color(0xFF16A34A),
                                size: 36,
                              ),
                            ),
                          if ((status == 'in_progress' || status == 'emergency') &&
                              destinationLat != null &&
                              destinationLng != null)
                            Marker(
                              point: LatLng(destinationLat, destinationLng),
                              width: 42,
                              height: 42,
                              child: const Icon(
                                Icons.location_on_rounded,
                                color: Color(0xFFD92D20),
                                size: 40,
                              ),
                            ),
                        ],
                      ),
                      const ExpressMapAttribution(),
                    ],
                  ),
                ),
              );

  /// Envío de empresa, visto por quien lo recibe (maqueta J13).
  Widget _shipmentView(Map<String, dynamic> data) {
    final status = data['status']?.toString() ?? '';
    final merchant = data['merchant_name']?.toString().trim() ?? '';
    final recipient = data['recipient_name']?.toString().trim() ?? '';
    // Página sin sesión: el país lo dice la moneda del envío.
    final noun = parcelNoun(currency: data['currency']);
    final nounCap = parcelNounCap(currency: data['currency']);
    final cancelled = status == 'cancelled';
    final delivered = status == 'completed';
    final active = data['active'] == true;
    final step = switch (status) {
      'driver_waiting' => 1,
      'in_progress' || 'emergency' => 2,
      'completed' => 3,
      _ => 0,
    };
    final title = cancelled
        ? 'Este $noun fue cancelado'
        : const [
            'El repartidor va a recoger tu paquete',
            'El repartidor está recogiendo tu paquete',
            'Tu paquete va en camino',
            'Tu paquete fue entregado',
          ][step];
    final driverLocation = _map(data['driver_location']);
    final pickup = _map(data['pickup']);
    final destination = _map(data['destination']);
    final vehicle = _map(data['vehicle']);
    final driver = data['driver_name']?.toString().trim() ?? '';
    final driverLat = _asDouble(driverLocation['latitude']);
    final driverLng = _asDouble(driverLocation['longitude']);
    final pickupLat = _asDouble(pickup['latitude']);
    final pickupLng = _asDouble(pickup['longitude']);
    final destinationLat = _asDouble(destination['latitude']);
    final destinationLng = _asDouble(destination['longitude']);
    final deliveredAt =
        DateTime.tryParse(data['delivered_at']?.toString() ?? '')?.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final sub = delivered
        ? (deliveredAt == null || recipient.isEmpty
            ? null
            : 'Recibió $recipient a las ${two(deliveredAt.hour)}:${two(deliveredAt.minute)}')
        : active
            ? _approachLabel(status, driverLocation,
                status == 'in_progress' ? destination : pickup,
                courier: true)
            : null;
    final vehicleText = [
      [vehicle['color'], vehicle['brand'], vehicle['model']]
          .map((v) => v?.toString().trim() ?? '')
          .where((v) => v.isNotEmpty)
          .join(' '),
      if ((vehicle['plate']?.toString().trim() ?? '').isNotEmpty)
        'Placa ${vehicle['plate']}',
    ].where((v) => v.isNotEmpty).join(' · ');
    final collect = _asDouble(data['collect_amount']);
    final center = driverLat != null && driverLng != null
        ? LatLng(driverLat, driverLng)
        : destinationLat != null && destinationLng != null
            ? LatLng(destinationLat, destinationLng)
            : null;
    const muted = TextStyle(color: Color(0xFF667085));

    return Scaffold(
      appBar: AppBar(
        title: Row(mainAxisSize: MainAxisSize.min, children: [
          const ExpressOfficialLogo(size: 32, radius: 9),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              merchant.isEmpty ? 'Tu $noun' : '$nounCap de $merchant',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ]),
        centerTitle: true,
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 22, fontWeight: FontWeight.w900)),
                    if (sub != null) ...[
                      const SizedBox(height: 4),
                      Text(sub,
                          style: const TextStyle(
                              color: Color(0xFF0B57D0),
                              fontWeight: FontWeight.w800)),
                    ],
                    if (!cancelled) ...[
                      const SizedBox(height: 14),
                      _courierBar(step, const [
                        'Va a recoger',
                        'En la recogida',
                        'En camino',
                        'Entregado',
                      ]),
                      if (driver.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text('Repartidor: $driver',
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        if (vehicleText.isNotEmpty)
                          Text(vehicleText, style: muted),
                      ],
                      if (active) ...[
                        const SizedBox(height: 8),
                        Row(children: [
                          const Icon(Icons.my_location_rounded,
                              size: 18, color: Color(0xFF0B57D0)),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              _locationFreshness(driverLocation['updated_at']),
                              style: muted.copyWith(fontSize: 13),
                            ),
                          ),
                        ]),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            if (collect != null && collect > 0 && !cancelled && !delivered) ...[
              const SizedBox(height: 8),
              _RouteCard(
                icon: Icons.payments_rounded,
                label: 'Al recibir pagas',
                value: expressMoney(collect, data['currency']),
              ),
            ],
            if (!cancelled && center != null && widget.debugState == null) ...[
              const SizedBox(height: 12),
              _shareMap(
                center: center,
                status: status,
                courier: true,
                driverLat: driverLat,
                driverLng: driverLng,
                pickupLat: pickupLat,
                pickupLng: pickupLng,
                destinationLat: destinationLat,
                destinationLng: destinationLng,
              ),
            ],
            if (delivered && _proofUrl != null) ...[
              const SizedBox(height: 12),
              _proofCard(_proofUrl!),
            ],
            const SizedBox(height: 12),
            _RouteCard(
              icon: Icons.storefront_rounded,
              label: 'Envía',
              value: merchant.isEmpty ? 'Empresa' : merchant,
            ),
            const SizedBox(height: 8),
            _RouteCard(
              icon: Icons.location_on_rounded,
              label: 'Entrega',
              value: destination['address']?.toString() ?? '',
            ),
            const SizedBox(height: 12),
            _downloadCard('Tus ${noun}s, más rápidos en Express'),
            const SizedBox(height: 18),
            const Text(
              'Este enlace es temporal: deja de mostrar la ubicación cuando el paquete se entrega.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: Color(0xFF667085), fontSize: 12, height: 1.45),
            ),
          ],
        ),
      ),
    );
  }

  static String _locationFreshness(Object? raw) {
    final updated = DateTime.tryParse(raw?.toString() ?? '')?.toUtc();
    if (updated == null) return 'Ubicación aún no disponible';

    final age = DateTime.now().toUtc().difference(updated);
    if (age.isNegative || age.inSeconds < 15) {
      return 'Ubicación actualizada hace unos segundos';
    }
    if (age.inMinutes < 1) {
      return 'Ubicación actualizada hace ' + age.inSeconds.toString() + ' s';
    }
    if (age.inHours < 1) {
      return 'Ubicación actualizada hace ' + age.inMinutes.toString() + ' min';
    }
    return 'Última ubicación disponible hace ' + age.inHours.toString() + ' h';
  }

  Widget _proofCard(String url) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Foto de la entrega',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  url,
                  height: 220,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  semanticLabel: 'Foto de la entrega',
                  errorBuilder: (_, _, _) => const Text(
                      'No se pudo cargar la foto.',
                      style: TextStyle(color: Color(0xFF667085))),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _ended(String reason) {
    final expired = reason == 'expired';
    // Envío pedido en la app ya entregado: quien lo recibe ve la foto.
    final delivered = !expired && _state?['has_proof'] == true;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: SingleChildScrollView(
              child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const ExpressOfficialLogo(size: 64, radius: 18),
                      const SizedBox(height: 18),
                      Icon(
                        expired
                            ? Icons.link_off_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 52,
                        color: const Color(0xFF667085),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        expired
                            ? 'Este enlace ya venció'
                            : delivered
                                ? 'El paquete fue entregado'
                                : 'Este viaje ya terminó',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Por seguridad, Express deja de compartir la ubicación cuando el viaje finaliza, se cancela o vence el enlace.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFF667085),
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (delivered && _proofUrl != null) _proofCard(_proofUrl!),
              ],
              ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _invalid() {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const ExpressOfficialLogo(size: 64, radius: 18),
                      const SizedBox(height: 18),
                      const Icon(
                        Icons.lock_outline_rounded,
                        size: 52,
                        color: Color(0xFF667085),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Enlace no disponible',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'El enlace no es válido o ya fue desactivado.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Color(0xFF667085)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _state == null) {
      return const Scaffold(
        body: ExpressSkeleton(ExpressSkeletonKind.map),
      );
    }

    if (_error != null && _state == null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_rounded, size: 52),
                  const SizedBox(height: 14),
                  const Text(
                    'No pudimos actualizar el viaje',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _refresh,
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final data = _state ?? const <String, dynamic>{};
    if (data['ok'] != true) return _invalid();
    if (data['shipment'] == true) return _shipmentView(data);
    final courier = data['kind'] == 'courier';
    if (data['active'] != true) {
      if (courier) return _courierEnded(data);
      return _ended(data['reason']?.toString() ?? 'ended');
    }

    final status = data['status']?.toString() ?? '';
    final driver = data['driver_name']?.toString().trim();
    final vehicle = _map(data['vehicle']);
    final driverLocation = _map(data['driver_location']);
    final pickup = _map(data['pickup']);
    final destination = _map(data['destination']);

    final merchant = data['merchant_name']?.toString().trim() ?? '';
    final approach = _approachLabel(status, driverLocation,
        courier && status == 'in_progress' ? destination : pickup,
        courier: courier);

    final driverLat = _asDouble(driverLocation['latitude']);
    final driverLng = _asDouble(driverLocation['longitude']);
    final pickupLat = _asDouble(pickup['latitude']);
    final pickupLng = _asDouble(pickup['longitude']);
    final destinationLat = _asDouble(destination['latitude']);
    final destinationLng = _asDouble(destination['longitude']);

    final mapCenter = driverLat != null && driverLng != null
        ? LatLng(driverLat, driverLng)
        : pickupLat != null && pickupLng != null
            ? LatLng(pickupLat, pickupLng)
            : destinationLat != null && destinationLng != null
                ? LatLng(destinationLat, destinationLng)
                : null;

    final vehicleParts = [
      vehicle['color']?.toString().trim(),
      vehicle['brand']?.toString().trim(),
      vehicle['model']?.toString().trim(),
    ].whereType<String>().where((value) => value.isNotEmpty).toList();
    final plate = vehicle['plate']?.toString().trim();

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ExpressOfficialLogo(size: 32, radius: 9),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                courier
                    ? (merchant.isEmpty ? 'Tu pedido' : 'Pedido de $merchant')
                    : 'Seguimiento compartido',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        centerTitle: true,
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _statusLabel(status, courier: courier),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (approach != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        approach,
                        style: const TextStyle(
                          color: Color(0xFF0B57D0),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                    if (courier) ...[
                      const SizedBox(height: 14),
                      _courierBar(_courierStep(status)),
                      const SizedBox(height: 6),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      driver?.isNotEmpty == true
                          ? (courier ? 'Repartidor: ' : 'Conductor: ') + driver!
                          : (courier ? 'Repartidor Express' : 'Conductor Express'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (vehicleParts.isNotEmpty || plate?.isNotEmpty == true) ...[
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (vehicleParts.isNotEmpty) vehicleParts.join(' '),
                          if (plate?.isNotEmpty == true) 'Patente ' + plate!,
                        ].join(' · '),
                        style: const TextStyle(color: Color(0xFF667085)),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.my_location_rounded,
                          size: 18,
                          color: Color(0xFF0B57D0),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            _locationFreshness(driverLocation['updated_at']),
                            style: const TextStyle(
                              color: Color(0xFF667085),
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (mapCenter != null && widget.debugState == null)
              _shareMap(
                center: mapCenter,
                status: status,
                courier: courier,
                driverLat: driverLat,
                driverLng: driverLng,
                pickupLat: pickupLat,
                pickupLng: pickupLng,
                destinationLat: destinationLat,
                destinationLng: destinationLng,
              ),
            const SizedBox(height: 12),
            _RouteCard(
              icon: courier
                  ? Icons.storefront_rounded
                  : Icons.trip_origin_rounded,
              label: courier ? 'Local' : 'Origen',
              value: courier && merchant.isNotEmpty
                  ? merchant
                  : pickup['address']?.toString() ?? 'Origen del viaje',
            ),
            // Un viaje sin destino no lleva esa fila.
            if (courier || destination['address'] != null) ...[
              const SizedBox(height: 8),
              _RouteCard(
                icon: Icons.location_on_rounded,
                label: courier ? 'Entrega' : 'Destino',
                value:
                    destination['address']?.toString() ?? 'Destino del viaje',
              ),
            ],
            if (courier) ...[
              const SizedBox(height: 12),
              _downloadCard(),
            ],
            const SizedBox(height: 18),
            Text(
              courier
                  ? 'Este enlace es temporal: deja de mostrar la ubicación cuando el pedido se entrega.'
                  : 'Este enlace es seguro y temporal. No muestra teléfonos, datos de pago ni información privada del pasajero. Se desactiva cuando el viaje termina, se cancela o vence.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF667085),
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RouteCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _RouteCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(icon, color: const Color(0xFF0B57D0)),
        title: Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: Color(0xFF667085),
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Text(
          value,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
