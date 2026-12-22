import 'design/express_skeleton.dart';
import 'coupon_payment_policy.dart';
import 'tracked_market_order.dart';
import 'driver_offer_wait_policy.dart';
import 'driver_refresh.dart';
import 'document_review_service.dart';
import 'whatsapp_verification_gate.dart';
import 'express_offline_banner.dart';
import 'extra_moto_trips.dart';
import 'friendly_app_error.dart';
import 'offline_status.dart';
import 'passenger_ads.dart';
import 'design/passenger_palette.dart';
import 'passenger_category_art.dart';
import 'passenger_free_trip_banner.dart';
import 'passenger_home_view.dart';
import 'passenger_nearby.dart';
import 'passenger_schedule_sheet.dart';
import 'trip_photo_viewer.dart';
import 'driver_tutorials_page.dart';
import 'driver_backup_policy.dart';
import 'driver_navigation.dart';
import 'driver_nav_target.dart';
import 'driver_navigation_core.dart' show NavRoute, routeAhead;
import 'driver_navigation_tour.dart';
import 'driver_floating_offers.dart';
import 'driver_floating_offer_focus.dart';
import 'driver_floating_offer_data.dart';
import 'driver_request_passenger.dart';
import 'dart:async';
import 'dart:typed_data';
import 'cancellation_fee_confirmation.dart';
import 'dart:math' as math;
import 'dart:ui' as dui;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb, ValueListenable;
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart' show Geolocator, Position;
import 'package:image_picker/image_picker.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_error_reporter.dart';
import 'merchant_courier_cash.dart';
import 'cancellation_debt_messages.dart';
import 'core/supabase_client.dart';
import 'core/runtime_channel.dart';
import 'avisos_page.dart';
import 'connected_center.dart';
import 'driver_focus_navigation.dart';
import 'driver_realtime_scope.dart';
import 'benefits_page.dart';
import 'benefits_service.dart';
import 'express_account_pages.dart';
import 'driver_blocker_actions.dart';
import 'driver_setup.dart' show DriverVehicleDocumentsPage;
import 'driver_subscription_page.dart' show DriverSubscriptionPage;
import 'core/driver_work_scope.dart';
import 'express_boarding_pin_dialog.dart';
import 'driver_payment_qr.dart';
import 'passenger_offer_backup_policy.dart';
import 'passenger_read_fallback.dart';
import 'passenger_verification_page.dart';
import 'express_journey_dialog.dart';
import 'location_picker.dart';
import 'social_links.dart';
import 'location_service.dart';
import 'vector_basemap.dart';
import 'map_provider.dart';
import 'push_notifications.dart';
import 'express_diagnostics_hub.dart';
import 'passenger_ride_currency.dart';
import 'route_confirmation_sheet_fraction.dart';
import 'driver_offer_amount_dialog.dart';
import 'pickup_wait_countdown.dart';
import 'map_visible_camera.dart';
import 'map_vehicle_marker.dart';
import 'device_compass.dart';
import 'map_vehicle_heading.dart';
import 'driver_heading_camera.dart';
import 'market_delivery_code_dialog.dart';
import 'passenger_trip_guard.dart';
import 'passenger_trip_actions.dart';
import 'ride_offer_error_messages.dart';
import 'express_publish_loader.dart';
import 'passenger_service_presentation.dart';
import 'service_tracking.dart';
import 'driver_registration_gate.dart';
import 'driver_portrait.dart';
import 'fixed_dispatch_search_card.dart';
import 'driver_online_sequence.dart';
import 'services/express_service.dart';
import 'passenger_search_fare_step.dart';

import 'driver_permissions_page.dart';
import 'call_overlay_sync.dart';
import 'call_presence.dart';
import 'search_radar_marker.dart';
import 'trip_contact_options.dart';
import 'queued_trip_ui.dart';
import 'trip_payment_qr.dart';
import 'rain_notice.dart';
import 'driver_accept_entry_policy.dart';
import 'widgets/express_active_card.dart';
import 'widgets/express_trip_card.dart';
import 'marketplace_settlement_cards.dart';

// Official Flutter panels reused by the public, backend-free presentation.
part 'express_moto_demo_widgets.dart';
part 'passenger_route_card.dart';
part 'passenger_trip_end.dart';
part 'passenger_flow_preview.dart';


const Color expressBlue = Color(0xFF0B57D0);
const Color expressDark = Color(0xFF101828);
const Color expressMuted = Color(0xFF667085);
const LatLng expressFallback = LatLng(-14.8333, -64.9000);
const bool expressPreviewDemandMode = bool.fromEnvironment(
  'EXPRESS_PREVIEW_MODE',
  defaultValue: false,
);

const List<Map<String, dynamic>> _fallbackRideServices = [
  {
    'service_key': 'motorcycle',
    'name': 'Moto',
    'description': 'Servicio en moto disponible en Trinidad',
    'vehicle_type': 'motorcycle',
    'enabled': true,
    'allow_bidding': true,
    'allow_fixed_price': true,
  },
];

/// Texto de la categoría de una solicitud en las tarjetas del conductor.
String _rideCategoryLabel(String? category) {
  if (category == 'motorcycle_comfort') return 'Moto Plus';
  if (category == 'motorcycle') return 'Moto Express';
  return category ?? 'Viaje';
}

IconData _rideServiceIcon(Map<String, dynamic> service) {
  final key = service['service_key']?.toString();
  if (key == 'parcel') return Icons.inventory_2_outlined;
  if (key == 'carga') return Icons.local_shipping_rounded;
  final vehicle = service['vehicle_type']?.toString();
  if (key == 'motorcycle_comfort') return Icons.beach_access_rounded;
  if (key == 'xl' || vehicle == 'xl') return Icons.airport_shuttle_rounded;
  if (vehicle == 'motorcycle' || key == 'motorcycle') {
    return Icons.two_wheeler_rounded;
  }
  if (key == 'comfort') return Icons.local_taxi_rounded;
  if (vehicle == 'any') return Icons.commute_rounded;
  return Icons.directions_car_filled_rounded;
}

int _rideServiceSeats(Map<String, dynamic> service) {
  final key = service['service_key']?.toString();
  final vehicle = service['vehicle_type']?.toString();
  if (key == 'xl' || vehicle == 'xl') return 6;
  if (vehicle == 'motorcycle' || key == 'motorcycle') return 1;
  return 4;
}

Future<List<LatLng>> _expressRoadRoute(LatLng from, LatLng to) async {
  try {
    final route = await ExpressMapProvider.drivingRoute(
      from: from,
      to: to,
    );
    // The map provider returns a straight segment as its offline fallback.
    // Do not present that temporary segment as a road route.
    return route.provider == 'direct' || route.points.length < 2
        ? const <LatLng>[]
        : route.points;
  } catch (_) {
    return const <LatLng>[];
  }
}

double? asDouble(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '');
}

String _zoneMoneyPrefix(String? raw) {
  final code = (raw ?? 'BOB').toUpperCase();
  if (code == 'BOB') return 'Bs';
  if (code == 'CLP') return r'$';
  return code;
}

String _rideMoney(Object? amount, Object? rawCurrency) {
  final code = (rawCurrency?.toString() ?? 'BOB').toUpperCase();
  final value = asDouble(amount);
  if (value == null) return _zoneMoneyPrefix(code) + ' -';

  if (code == 'CLP') {
    final digits = value.round().abs().toString();
    final reversed = digits.split('').reversed.toList();
    final grouped = <String>[];
    for (var i = 0; i < reversed.length; i++) {
      if (i > 0 && i % 3 == 0) grouped.add('.');
      grouped.add(reversed[i]);
    }
    final formatted = grouped.reversed.join();
    return _zoneMoneyPrefix(code) +
        ' ' +
        (value < 0 ? '-' : '') +
        formatted;
  }

  final decimals = value == value.roundToDouble() ? 0 : 2;
  return _zoneMoneyPrefix(code) + ' ' + value.toStringAsFixed(decimals);
}

double _expressMapMarkerScale(double zoom) {
  return ((zoom - 10.5) / 4.5).clamp(.44, 1.0).toDouble();
}


bool _isExpressPlaceholderAddress(Object? value) {
  return isExpressPlaceholderAddress(value);
}

String _expressDriverRouteLabel(
  Map<String, dynamic> route, {
  required String addressKey,
  required String latitudeKey,
  required String longitudeKey,
  required String fallback,
}) {
  final raw = route[addressKey]?.toString().trim();
  if (!_isExpressPlaceholderAddress(raw)) return raw!;
  return fallback;
}

Future<String?> _expressReverseGeocodeAddress(LatLng point) async {
  try {
    return await ExpressMapProvider.reverseGeocodeLocationLabelCached(
      point: point,
    )
        .timeout(const Duration(seconds: 6));
  } catch (_) {
    return null;
  }
}

enum _ExpressTransitionPhase { working, success, error }

class _ExpressTransitionView {
  final _ExpressTransitionPhase phase;
  final String title;
  final String? subtitle;

  const _ExpressTransitionView({
    required this.phase,
    required this.title,
    this.subtitle,
  });
}

/// Bloquea una acción crítica sin conexión: muestra un aviso discreto y no
/// envía nada. Nunca se confirma un viaje, pago o pedido sin respuesta válida
/// del servidor.
bool _expressOfflineBlocked(BuildContext context) {
  if (ExpressConnectivityMonitor.instance.isOnline) return false;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
    content: Text('Sin conexión. Esta acción se habilita al recuperar internet.'),
  ));
  return true;
}

/// Lectura ligera y de solo lectura: basta para comprobar que hay conexión.
Future<void> _expressConnectivityProbe(ExpressService service) async {
  await service.passengerActiveTripLiveState();
}

Future<T> runExpressStateTransition<T>(
  BuildContext context, {
  required String processingTitle,
  required String successTitle,
  String? processingSubtitle,
  String? successSubtitle,
  required String eventName,
  required Future<T> Function() action,
  FutureOr<void> Function(T result)? onSuccess,
}) async {
  final overlay = Overlay.of(context, rootOverlay: true);
  final state = ValueNotifier<_ExpressTransitionView>(
    _ExpressTransitionView(
      phase: _ExpressTransitionPhase.working,
      title: processingTitle,
      subtitle: processingSubtitle,
    ),
  );

  final entry = OverlayEntry(
    builder: (overlayContext) => ValueListenableBuilder<_ExpressTransitionView>(
      valueListenable: state,
      builder: (context, view, _) => _ExpressTransitionOverlay(view: view),
    ),
  );

  overlay.insert(entry);
  await Future<void>.delayed(const Duration(milliseconds: 16));

  try {
    final result = await action();
    if (onSuccess != null) {
      await onSuccess(result);
    }
    state.value = _ExpressTransitionView(
      phase: _ExpressTransitionPhase.success,
      title: successTitle,
      subtitle: successSubtitle,
    );
    unawaited(HapticFeedback.mediumImpact());
    unawaited(
      AppErrorReporter.event(
        eventName,
        source: 'ride_state_transition',
        screen: 'ride_flow',
        context: {'result': 'success'},
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 80));
    return result;
  } catch (error, stack) {
    // A debt rejection is already translated by the action's caller. Showing
    // the generic transition error as well produces two alerts for one block.
    if (!isCancellationDebtBlockError(error)) {
      state.value = const _ExpressTransitionView(
        phase: _ExpressTransitionPhase.error,
        title: 'No se pudo completar',
        subtitle: 'Revisa la conexión e inténtalo nuevamente.',
      );
      unawaited(HapticFeedback.heavyImpact());
      unawaited(
        AppErrorReporter.capture(
          error,
          stack,
          source: 'ride_state_transition',
          screen: 'ride_flow',
          eventName: eventName + '_FAILED',
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 850));
    }
    rethrow;
  } finally {
    if (entry.mounted) entry.remove();
    state.dispose();
  }
}

class _ExpressTransitionOverlay extends StatelessWidget {
  final _ExpressTransitionView view;

  const _ExpressTransitionOverlay({required this.view});

  @override
  Widget build(BuildContext context) {
    final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final surface = dark ? const Color(0xFF171717) : Colors.white;
    final text = dark ? Colors.white : expressDark;
    final muted = dark ? const Color(0xFFB0B6C2) : expressMuted;
    final success = view.phase == _ExpressTransitionPhase.success;
    final failed = view.phase == _ExpressTransitionPhase.error;

    // Indicador discreto arriba: no oscurece el mapa ni absorbe toques. El
    // botón que originó la acción ya se bloquea con sus propias banderas.
    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TweenAnimationBuilder<double>(
          tween: Tween(begin: .92, end: 1),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutBack,
          builder: (context, scale, child) => Transform.scale(
            scale: scale,
            child: Opacity(opacity: scale.clamp(0.0, 1.0), child: child),
          ),
          child: Container(
            width: 286,
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(26),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 28,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (child, animation) => ScaleTransition(
                    scale: animation,
                    child: FadeTransition(opacity: animation, child: child),
                  ),
                  child: success
                      ? Container(
                          key: const ValueKey('success'),
                          width: 64,
                          height: 64,
                          decoration: const BoxDecoration(
                            color: Color(0xFF12B76A),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 38,
                          ),
                        )
                      : failed
                          ? Container(
                              key: const ValueKey('error'),
                              width: 64,
                              height: 64,
                              decoration: const BoxDecoration(
                                color: Color(0xFFD92D20),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                color: Colors.white,
                                size: 36,
                              ),
                            )
                          : const SizedBox(
                              key: ValueKey('working'),
                              width: 58,
                              height: 58,
                              child: CircularProgressIndicator(
                                strokeWidth: 5,
                                strokeCap: StrokeCap.round,
                              ),
                            ),
                ),
                const SizedBox(height: 18),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: Text(
                    view.title,
                    key: ValueKey(view.title),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: text,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                if (view.subtitle != null && view.subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Text(
                    view.subtitle!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: muted,
                      fontSize: 14,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
            ),
          ),
        ),
      ),
    );
  }
}

void showExpressStateBanner(
  BuildContext context, {
  required String title,
  required String subtitle,
  required IconData icon,
  required String eventName,
}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (overlayContext) {
      final top = MediaQuery.paddingOf(overlayContext).top + 14;
      return Positioned(
        top: top,
        left: 18,
        right: 18,
        child: IgnorePointer(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutBack,
            builder: (context, value, child) => Transform.translate(
              offset: Offset(0, -26 * (1 - value)),
              child: Opacity(opacity: value, child: child),
            ),
            child: Material(
              color: Colors.transparent,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF101828),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 18,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: expressBlue.withValues(alpha: .24),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: const TextStyle(
                              color: Color(0xFFD0D5DD),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  overlay.insert(entry);
  unawaited(HapticFeedback.selectionClick());
  unawaited(
    AppErrorReporter.event(
      eventName,
      source: 'ride_state_banner',
      screen: 'ride_flow',
    ),
  );
  Timer(const Duration(milliseconds: 2400), () {
    if (entry.mounted) entry.remove();
  });
}

Future<void> callExpressNumber(
  BuildContext context,
  String? phone,
) async {
  final value = phone?.trim();
  if (value == null || value.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No hay teléfono disponible.')),
    );
    return;
  }

  final uri = Uri(scheme: 'tel', path: value);
  final opened = await launchUrl(uri);
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No se pudo abrir la llamada.')),
    );
  }
}

Future<void> shareExpressTrip(
  BuildContext context,
  ExpressService service,
  Map<String, dynamic> trip,
  Map<String, dynamic>? driver,
  Map<String, dynamic>? vehicle,
) async {
  final ride = trip['ride_requests'] is Map
      ? Map<String, dynamic>.from(trip['ride_requests'] as Map)
      : <String, dynamic>{};
  final driverName = driver?['full_name']?.toString().trim();
  final plate = vehicle?['plate']?.toString().trim();
  final modelParts = [
    vehicle?['brand']?.toString().trim(),
    vehicle?['model']?.toString().trim(),
  ].whereType<String>().where((value) => value.isNotEmpty).toList();

  String shareUrl;
  try {
    shareUrl = await service.createTripShareLink(trip['id'].toString());
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(friendlyActionError('No se pudo crear el enlace del viaje', error)),
      ),
    );
    return;
  }

  final text = [
    'Estoy viajando con Express.',
    if (driverName != null && driverName.isNotEmpty)
      'Conductor: $driverName.',
    if (modelParts.isNotEmpty) 'Vehículo: ${modelParts.join(' ')}.',
    if (plate != null && plate.isNotEmpty) 'Patente: $plate.',
    if (ride['pickup_address'] != null)
      'Origen: ${ride['pickup_address']}.',
    if (ride['destination_address'] != null)
      'Destino: ${ride['destination_address']}.',
    'Sigue el viaje en tiempo real: $shareUrl',
    'El enlace se desactiva cuando el viaje termina.',
  ].join(' ');

  final uri = Uri.https('wa.me', '/', {'text': text});
  try {
    final opened = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
    if (opened) return;
  } catch (_) {}

  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'No se pudo abrir WhatsApp. El enlace del viaje se copió.',
        ),
      ),
    );
  }
}

Future<void> raiseExpressTripEmergency(
  BuildContext context,
  ExpressService service,
  String tripId,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Activar alerta SOS'),
      content: const Text(
        'Se registrará una alerta de emergencia asociada a este viaje.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Volver'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(dialogContext, true),
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
          icon: const Icon(Icons.sos_rounded),
          label: const Text('Activar SOS'),
        ),
      ],
    ),
  );

  if (confirmed != true || !context.mounted) return;

  double? latitude;
  double? longitude;
  try {
    final position = await const ExpressLocationService().currentPosition();
    latitude = position.latitude;
    longitude = position.longitude;
  } catch (_) {
    // El SOS sigue funcionando incluso si no hay GPS disponible.
  }

  try {
    await service.createEmergency(
      tripId: tripId,
      latitude: latitude,
      longitude: longitude,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Alerta SOS registrada y enviada al sistema.'),
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(friendlyActionError('No se pudo registrar la alerta', e))),
    );
  }
}

Future<String?> askExpressCancellationReason(
  BuildContext context,
  String serviceLabel,
) async {
  const reasons = [
    'Cambié de planes',
    'El tiempo de espera es muy largo',
    'Elegí mal el origen o destino',
    'Problema con la tarifa',
    'Otro motivo',
  ];

  String? selected;
  final controller = TextEditingController();

  final result = await showModalBottomSheet<String?>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final dark = _riderHomeDark(sheetContext);
      final surface = dark ? const Color(0xFF171717) : Colors.white;
      final soft = dark ? const Color(0xFF222222) : const Color(0xFFF8FAFC);
      final text = dark ? Colors.white : expressDark;
      final muted = dark ? const Color(0xFF9CA3AF) : expressMuted;
      final border =
          dark ? const Color(0xFF363636) : const Color(0xFFD0D5DD);

      return StatefulBuilder(
        builder: (context, setLocalState) {
          final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
          return AnimatedPadding(
            duration: const Duration(milliseconds: 180),
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Container(
              decoration: BoxDecoration(
                color: surface,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(26)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: border,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Cancelar $serviceLabel',
                              style: TextStyle(
                                color: text,
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetContext),
                            icon: Icon(Icons.close_rounded, color: text),
                          ),
                        ],
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Puedes cancelar ahora. El motivo es opcional.',
                          style: TextStyle(
                            color: muted,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: MediaQuery.sizeOf(context).height * .42,
                        ),
                        child: SingleChildScrollView(
                          child: Column(
                            children: [
                              for (final reason in reasons)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  decoration: BoxDecoration(
                                    color: selected == reason
                                        ? expressBlue.withValues(alpha: .12)
                                        : soft,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: selected == reason
                                          ? expressBlue
                                          : border,
                                    ),
                                  ),
                                  child: RadioListTile<String>(
                                    dense: true,
                                    contentPadding:
                                        const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    value: reason,
                                    groupValue: selected,
                                    activeColor: expressBlue,
                                    title: Text(
                                      reason,
                                      style: TextStyle(
                                        color: text,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    onChanged: (value) {
                                      setLocalState(() => selected = value);
                                    },
                                  ),
                                ),
                              if (selected == 'Otro motivo') ...[
                                const SizedBox(height: 2),
                                TextField(
                                  controller: controller,
                                  maxLines: 3,
                                  style: TextStyle(color: text),
                                  decoration: InputDecoration(
                                    hintText: 'Escribe el motivo (opcional)',
                                    hintStyle: TextStyle(color: muted),
                                    filled: true,
                                    fillColor: soft,
                                    enabledBorder: OutlineInputBorder(
                                      borderSide: BorderSide(color: border),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderSide: const BorderSide(
                                        color: expressBlue,
                                        width: 1.5,
                                      ),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(sheetContext),
                              child: const Text('Seguir viaje'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () {
                                final custom = controller.text.trim();
                                final reason = selected == 'Otro motivo' &&
                                        custom.isNotEmpty
                                    ? custom
                                    : selected ?? 'Cancelado por el pasajero';
                                Navigator.pop(sheetContext, reason);
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFD92D20),
                                foregroundColor: Colors.white,
                              ),
                              icon: const Icon(Icons.close_rounded, size: 18),
                              label: const Text('Cancelar ahora'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );

  controller.dispose();
  return result;
}

Future<bool> showExpressRatingDialog(
  BuildContext context,
  ExpressService service,
  Map<String, dynamic> pending, {
  required String counterpartLabel,
}) async {
  final kind = pending['kind']?.toString() ?? 'trip';
  final toUserId = pending['to_user_id']?.toString();
  if (toUserId == null || toUserId.isEmpty) return false;
  final label = kind == 'delivery' ? 'repartidor' : counterpartLabel;

  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _ExpressRatingDialog(
      service: service,
      pending: pending,
      toUserId: toUserId,
      title: 'Califica al $label',
    ),
  );
  return saved == true;
}

/// Diálogo de calificación. Su controlador de comentario vive en el State y se
/// libera en dispose(), cuando la ruta ya cerró; liberarlo justo después de
/// `await showDialog` dejaba el TextField usando un controlador descartado.
class _ExpressRatingDialog extends StatefulWidget {
  const _ExpressRatingDialog({
    required this.service,
    required this.pending,
    required this.toUserId,
    required this.title,
  });

  final ExpressService service;
  final Map<String, dynamic> pending;
  final String toUserId;
  final String title;

  @override
  State<_ExpressRatingDialog> createState() => _ExpressRatingDialogState();
}

class _ExpressRatingDialogState extends State<_ExpressRatingDialog> {
  int _score = 5;
  final TextEditingController _comment = TextEditingController();

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_expressOfflineBlocked(context)) return;
    final kind = widget.pending['kind']?.toString() ?? 'trip';
    final comment = _comment.text.trim();
    try {
      await widget.service.submitRating(
        tripId: kind == 'trip' ? widget.pending['id']?.toString() : null,
        deliveryId:
            kind == 'delivery' ? widget.pending['id']?.toString() : null,
        toUserId: widget.toUserId,
        score: _score,
        comment: comment.isEmpty ? null : comment,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(friendlyActionError('No se pudo guardar la calificación', e)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'La calificación es privada: la otra persona no verá quién la envió y no recibirá un push.',
              textAlign: TextAlign.center,
              style: TextStyle(color: expressMuted),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(5, (index) {
                final value = index + 1;
                return IconButton(
                  tooltip: value.toString(),
                  onPressed: () => setState(() => _score = value),
                  icon: Icon(
                    value <= _score
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: const Color(0xFFF5A623),
                    size: 32,
                  ),
                );
              }),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _comment,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Comentario opcional',
                hintText: 'Cuéntanos cómo fue el servicio',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Después'),
        ),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.star_rounded),
          label: const Text('Enviar calificación'),
        ),
      ],
    );
  }
}

double _routeConfirmationSheetFraction(
  BuildContext context, {
  bool hasPendingRating = false,
}) {
  final media = MediaQuery.of(context);
  final usesGestureNavigation = media.systemGestureInsets.bottom > 0;
  // Classic Android 3-button navigation receives extra room; gesture
  // navigation and web stay visually tighter to the bottom edge.
  final classicNavigationInset = usesGestureNavigation
      ? 0.0
      : media.viewPadding.bottom.clamp(0.0, 56.0).toDouble();
  return routeConfirmationSheetFraction(
    height: media.size.height,
    classicNavigationInset: classicNavigationInset,
    hasPendingRating: hasPendingRating,
  );
}

double _passengerHomeSheetFraction(BuildContext context) {
  final media = MediaQuery.of(context);
  final height = media.size.height;
  if (height <= 0) return .38;

  final desiredHeight =
      315.0 + media.viewPadding.bottom.clamp(0.0, 32.0).toDouble();
  return (desiredHeight / height).clamp(.35, .41).toDouble();
}

double _rideChooserSheetFraction(BuildContext context) {
  final media = MediaQuery.of(context);
  final height = media.size.height;
  if (height <= 0) return .62;

  final usesGestureNavigation = media.systemGestureInsets.bottom > 0;
  final classicNavigationInset = usesGestureNavigation
      ? 0.0
      : media.viewPadding.bottom.clamp(0.0, 56.0).toDouble();

  // This sheet is intentionally static. The five service slots fit in one
  // compact row, so no vertical service list or extra drag room is needed.
  final desiredHeight = 482.0 + classicNavigationInset;
  return (desiredHeight / height).clamp(.56, .72).toDouble();
}

/// Alto del mapa que tapa la tarjeta, a partir de dónde empieza en pantalla.
/// Devuelve null si la medida no es coherente (aún sin dibujar).
double? expressPanelCoverage({
  required double mapHeight,
  required double panelTopInMap,
}) {
  if (mapHeight <= 0 || panelTopInMap.isNaN || panelTopInMap < 0) return null;
  final covered = mapHeight - panelTopInMap;
  if (covered <= 0 || covered > mapHeight) return null;
  return covered;
}

/// Márgenes para centrar la ruta en la parte del mapa que NO tapa la tarjeta.
/// El margen inferior es el alto real de la tarjeta; el superior deja libre la
/// barra de estado y la píldora de demanda. Si queda muy poco mapa visible
/// (pantallas bajas, navegador con barra), se recorta el margen superior para
/// que la ruta nunca quede debajo de la tarjeta.
EdgeInsets expressRouteFitPadding({
  required double screenHeight,
  required double topSafe,
  required double panelFraction,
  // Alto real de la tarjeta en píxeles lógicos (si se conoce, manda sobre la fracción).
  double? panelHeight,
}) {
  const side = 46.0;
  const minVisibleRoute = 150.0;
  var top = (topSafe + 92).clamp(92.0, 170.0).toDouble();
  // +40: los pines A/B miden unos 50 px y no deben quedar a medias bajo la tarjeta.
  final bottom = ((panelHeight ?? screenHeight * panelFraction) + 48)
      .clamp(0.0, screenHeight * .86)
      .toDouble();
  final visible = screenHeight - top - bottom;
  if (visible < minVisibleRoute) {
    top = (screenHeight - bottom - minVisibleRoute).clamp(56.0, top).toDouble();
  }
  return EdgeInsets.fromLTRB(side, top, side, bottom);
}

class PassengerMapHome extends StatefulWidget {
  final ExpressService service;
  final Map<String, dynamic>? initialState;
  final Map<String, dynamic>? initialZone;
  final double? initialPickupLatitude;
  final double? initialPickupLongitude;
  final String? initialPickupLabel;
  final double? initialDestinationLatitude;
  final double? initialDestinationLongitude;
  final String? initialDestinationLabel;
  final bool initialPickupIsManual;
  /// El origen/destino vienen de «Repetir viaje» o «Ruta de regreso».
  final bool initialFromTripReplay;
  final String initialServiceType;
  final bool openDestinationPickerOnStart;

  /// Cupón de «Cupones y beneficios» para el viaje que se empieza a pedir.
  final String? initialRideCoupon;

  /// Abre «Cupones y beneficios».
  final VoidCallback? onOpenBenefits;
  // Se llama una sola vez al abrir el selector de entrada rápida. Sin esto, el
  // indicador queda en true y el selector vuelve a abrirse cada vez que el
  // mapa se reconstruye (p. ej. al llegar la oferta del conductor).
  final VoidCallback? onDestinationPickerOpened;
  final VoidCallback onChanged;
  final VoidCallback onHardReset;
  final VoidCallback onSwitchMode;
  final VoidCallback onOpenMarket;
  final VoidCallback onHistory;
  final VoidCallback onScheduledTrips;
  final VoidCallback onPayments;
  final VoidCallback onProfile;
  final VoidCallback onSavedPlaces;
  final VoidCallback onSafety;
  final ValueChanged<bool>? onFlowStateChanged;
  final ValueChanged<bool>? onTripNavigationLockChanged;

  /// Campana de avisos del inicio.
  final Widget? bell;

  /// Servicios activos de la zona, en el orden del panel. «Servicios» solo
  /// aparece con más de uno.
  final List<String> homeServices;

  /// Restaurante y Súper: su portada la abre la estructura principal.
  final ValueChanged<String>? onOpenMarketService;

  const PassengerMapHome({
    super.key,
    required this.service,
    this.initialState,
    this.initialZone,
    this.initialPickupLatitude,
    this.initialPickupLongitude,
    this.initialPickupLabel,
    this.initialDestinationLatitude,
    this.initialDestinationLongitude,
    this.initialDestinationLabel,
    this.initialPickupIsManual = false,
    this.initialFromTripReplay = false,
    this.initialServiceType = 'ride',
    this.openDestinationPickerOnStart = false,
    this.initialRideCoupon,
    this.onOpenBenefits,
    this.onDestinationPickerOpened,
    required this.onChanged,
    required this.onHardReset,
    required this.onSwitchMode,
    required this.onOpenMarket,
    required this.onHistory,
    required this.onScheduledTrips,
    required this.onPayments,
    required this.onProfile,
    required this.onSavedPlaces,
    required this.onSafety,
    this.onFlowStateChanged,
    this.onTripNavigationLockChanged,
    this.bell,
    this.homeServices = const ['ride'],
    this.onOpenMarketService,
  });

  @override
  State<PassengerMapHome> createState() => _PassengerMapHomeState();
}

class _PassengerMapHomeState extends State<PassengerMapHome>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  // Sobreposición activa: muestra las opciones que dependen de ella (burbuja, ofertas emergentes, llamadas).
  bool overlayAllowed = false;
  String? overlayPromptTripId;
  final mapController = MapController();
  final sheetController = DraggableScrollableController();
  // Para medir dónde empieza la tarjeta en pantalla y centrar la ruta por encima.
  final GlobalKey _passengerPanelKey = GlobalKey();
  final locationService = const ExpressLocationService();
  StreamSubscription<Position>? passengerMapPositionSubscription;
  StreamSubscription<double>? passengerCompassSubscription;
  double? passengerCompassDegrees;
  DateTime? lastPassengerCameraMoveAt;

  LatLng? current;
  // Reajuste del mapa al achicar/agrandar tarjetas.
  String? _panelMode;
  double? _panelHeight;

  void _onPanelResized(String mode, double height) {
    final prev = _panelMode == mode ? _panelHeight : null;
    _panelMode = mode;
    _panelHeight = height;
    if (prev == null || (height - prev).abs() < 2) return;
    shiftMapForPanelChange(mapController, height - prev);
  }
  PickedLocation? pickup;
  // True while the origin is the automatic GPS point ("Mi ubicación actual").
  // That point must follow the fresh fix; a manually chosen origin never does.
  bool _pickupFromGps = false;
  // Calle y número del punto GPS (solo para mostrar; el origen sigue siendo
  // «Mi ubicación actual» con sus coordenadas).
  String? _pickupGpsAddress;
  String? _pickupGpsAddressKey;
  PickedLocation? destination;
  String serviceType = 'ride';
  bool parcelAvailable = false;
  // Posición inicial conocida al construir (aterrizaje), para no arrancar en
  // expressFallback y saltar después.
  LatLng? _bootCenter;
  // Moto viene elegida al entrar a Envíos.
  String? parcelKind = 'moto';
  final parcelSenderName = TextEditingController();
  final parcelSenderPhone = TextEditingController();
  final parcelRecipientName = TextEditingController();
  final parcelRecipientPhone = TextEditingController();
  final parcelDescription = TextEditingController();
  final ImagePicker parcelImagePicker = ImagePicker();
  final List<String> parcelPhotoPaths = [];
  bool parcelPhotosUploading = false;
  String category = 'motorcycle';
  String payment = 'cash';
  // Pago mixto: usar la billetera para una parte del viaje (el servidor fija el monto).
  bool useWalletMixed = false;
  // Billetera con precio fijo (interruptor wallet_fixed_price_enabled): el servidor fija la tarifa.
  bool walletFixedPrice = false;
  // Viaje programado con precio fijo (interruptor scheduled_fixed_price_enabled): el servidor fija la tarifa.
  bool scheduledFixedPrice = false;
  final TextEditingController benefitCoupon = TextEditingController();
  // Descuento validado por el servidor para la tarifa que se muestra (benefitCouponFare).
  double benefitCouponDiscount = 0;
  // Validaciones del cupón en curso: mientras responde el servidor se sigue
  // mostrando el cupón (sin barra −/+) para que la tarjeta no parpadee.
  int _couponValidations = 0;
  num? benefitCouponFare;
  bool paymentInitializedFromProfile = false;
  // Si la persona eligió un método en la pantalla del viaje, no se sobrescribe
  // con el preferido al refrescar el catálogo.
  bool paymentChosenByUser = false;
  num fare = 5;
  Map<String, dynamic> fareQuote = const <String, dynamic>{};
  // Servicios con precio fijo y ofertas a la vez: el pasajero elige.
  Map<String, dynamic> fixedQuote = const <String, dynamic>{};
  String priceChoice = 'offer';
  // Increasing epoch discards older fare responses after changing service,
  // confirming a new route or navigating back. A stale CLP/BOB quote can
  // never overwrite the current selection.
  int fareQuoteEpoch = 0;
  // Tarifa aproximada de los demás servicios, para la tarjeta en lista.
  Map<String, double> serviceFares = const <String, double>{};
  List<Map<String, dynamic>> rideServices = _fallbackRideServices;
  Map<String, dynamic> runtimeSettings = const <String, dynamic>{};
  Map<String, dynamic>? activeZone;
  // A landing snapshot can belong to a previous country. Only a GPS/pickup
  // coordinate resolution may make the zone authoritative for this Home.
  bool zoneResolvedByCoordinates = false;
  int rideCatalogRequestEpoch = 0;
  bool zoneOutsideCoverage = false;
  DateTime? scheduledFor;
  bool locating = false;
  bool creating = false;
  bool routing = false;
  double passengerMapZoom = 14.6;
  // Viaje en espera: conductor reservado que todavía termina otro viaje.
  Map<String, dynamic>? queuedDriver;
  // Búsqueda de conductor: el que decide ahora, los que ya pasaron y la
  // animación de cámara que abre el mapa según la distancia.
  Map<String, dynamic>? searchDriver;
  String? _searchRideId;
  final List<LatLng> searchPassed = <LatLng>[];
  Timer? _searchCameraTimer;

  LatLng? _searchPoint(Map<String, dynamic>? driver) {
    final lat = asDouble(driver?['latitude']);
    final lng = asDouble(driver?['longitude']);
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  void _onSearchDriverChanged(
    Map<String, dynamic> ride,
    Map<String, dynamic>? current,
  ) {
    if (!mounted) return;
    final rideId = ride['id']?.toString();
    if (rideId != _searchRideId) {
      _searchRideId = rideId;
      searchPassed.clear();
      searchDriver = null;
    }
    final before = searchDriver;
    final beforeId = before?['driver_id']?.toString();
    final nextId = current?['driver_id']?.toString();
    final changedDriver = beforeId != nextId;
    final beforePoint = _searchPoint(before);
    final nextPoint = _searchPoint(current);
    final moved = beforePoint != nextPoint;
    if (!changedDriver && !moved) return;
    if (before != null && changedDriver && beforePoint != null) {
      searchPassed.add(beforePoint);
    }
    setState(() => searchDriver = current);
    final pickupLat = asDouble(ride['pickup_latitude']);
    final pickupLng = asDouble(ride['pickup_longitude']);
    if (nextPoint != null && pickupLat != null && pickupLng != null) {
      _fitSearchCamera(LatLng(pickupLat, pickupLng), nextPoint);
    }
  }

  /// Abre o cierra el mapa para que entren la recogida y el conductor que
  /// decide ahora, con un movimiento suave.
  void _fitSearchCamera(LatLng pickupPoint, LatLng driverPoint) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final size = MediaQuery.sizeOf(context);
        final target = CameraFit.bounds(
          bounds: LatLngBounds.fromPoints([pickupPoint, driverPoint]),
          padding: EdgeInsets.fromLTRB(
            64,
            MediaQuery.paddingOf(context).top + 150,
            64,
            size.height * .42,
          ),
          maxZoom: 16.2,
        ).fit(mapController.camera);
        _animateSearchCamera(target.center, target.zoom);
      } catch (_) {}
    });
  }

  void _animateSearchCamera(LatLng center, double zoom) {
    _searchCameraTimer?.cancel();
    final from = mapController.camera;
    final startedAt = DateTime.now();
    const total = Duration(milliseconds: 700);
    _searchCameraTimer = Timer.periodic(const Duration(milliseconds: 16), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final raw =
          DateTime.now().difference(startedAt).inMilliseconds / total.inMilliseconds;
      final k = raw.clamp(0.0, 1.0);
      final e = 1 - math.pow(1 - k, 3).toDouble();
      try {
        mapController.move(
          LatLng(
            from.center.latitude + (center.latitude - from.center.latitude) * e,
            from.center.longitude + (center.longitude - from.center.longitude) * e,
          ),
          from.zoom + (zoom - from.zoom) * e,
        );
      } catch (_) {}
      if (k >= 1) t.cancel();
    });
  }

  void _onQueuedDriverChanged(Map<String, dynamic>? next) {
    if (!mounted) return;
    final before = queuedDriver;
    final same = (before == null && next == null) ||
        (before != null &&
            next != null &&
            before['latitude'] == next['latitude'] &&
            before['longitude'] == next['longitude']);
    if (same) return;
    setState(() => queuedDriver = next);
  }
  bool? lastReportedPassengerFlowActive;
  bool? lastReportedTripNavigationLock;
  bool passengerFlowMinimized = false;
  // Con «Varios mototaxis a la vez» encendido para esta cuenta, el pasajero puede
  // salir del viaje en curso (sin candado) para pedir otro mototaxi.
  bool extraTripsAllowLeave = false;
  DateTime? _extraTripsFlagCheckedAt;

  Future<void> _loadExtraTripsFlag() async {
    final last = _extraTripsFlagCheckedAt;
    if (last != null && DateTime.now().difference(last).inSeconds < 15) return;
    _extraTripsFlagCheckedAt = DateTime.now();
    try {
      final status = await widget.service.extraTripStatus();
      final on = status['enabled'] == true;
      if (mounted && on != extraTripsAllowLeave) {
        setState(() => extraTripsAllowLeave = on);
      }
    } catch (_) {
      // Sin respuesta se conserva el comportamiento de siempre (con candado).
    }
  }
  bool quoting = false;
  bool fareManuallyEdited = false;
  bool routeConfirmed = false;
  bool autoAcceptNearest = false;
  bool autoAccepting = false;
  String? cancellingRideId;
  String? cancellingTripId;
  String? cancellingDeliveryId;
  final Set<String> locallyCancelledRideIds = <String>{};
  // Calificaciones que el pasajero acaba de guardar. Ocultan el pendiente en
  // pantalla aunque una carga en vuelo todavía traiga la versión anterior.
  final Set<String> locallyRatedPendingIds = <String>{};
  final Set<String> locallyCancelledTripIds = <String>{};
  final Set<String> locallyCancelledDeliveryIds = <String>{};
  double? routeDistanceKm;
  int? routeDurationMinutes;
  String? passengerMapTripStageKey;
  LatLng? passengerLastMapFollowPoint;
  DateTime? passengerLastMapFollowAt;
  // Si la persona mueve el mapa durante el viaje, el auto-centrado espera un rato.
  DateTime? passengerMapUserMovedAt;
  static const Duration _mapUserPause = Duration(seconds: 30);
  String? passengerActiveRoadRouteKey;
  List<LatLng> passengerActiveRoadRoute = const [];
  bool passengerActiveRoadRouteLoading = false;
  List<LatLng> roadRoute = const [];

  // Los marcadores cercanos no deben parpadear si una consulta puntual tarda,
  // falla o devuelve vacío mientras el backend se actualiza. Conservamos la
  // última lista válida durante una ventana corta y siempre filtrada por el
  // tipo de vehículo solicitado.
  static const Duration _nearbyDriversStaleGrace =
      Duration(seconds: 25);
  DateTime? nearbyDriversLastNonEmptyAt;
  String? nearbyDriversLastRequestedType;

  _PassengerStateData? cachedData;
  late Future<_PassengerStateData> homeFuture;
  int loadRevision = 0;
  int panelRevision = 0;
  int passengerOfferStateRevision = 0;
  Timer? timer;
  bool passengerOfferActionBusy = false;
  bool homeRefreshInFlight = false;
  bool homeRefreshQueued = false;
  Future<void>? passengerPendingRatingRefreshFuture;
  StreamSubscription<List<Map<String, dynamic>>>?
      passengerOfferRealtimeSubscription;
  StreamSubscription<String>? passengerForegroundPushSubscription;
  RealtimeChannel? zoneServiceCatalogChannel;
  RealtimeChannel? passengerDriverLocationChannel;
  String? passengerDriverLocationTripId;
  String? passengerDriverLocationDriverId;
  int passengerDriverLocationRevision = 0;
  String? passengerOfferRealtimeRideId;
  Timer? passengerOfferRealtimeDebounce;
  Timer? zoneServiceCatalogDebounce;
  Timer? passengerOfferBootstrapTimer;
  DateTime? passengerOfferRealtimeAt;
  Timer? passengerCriticalStateTimer;
  Timer? passengerLiveOfferTimer;
  // Vigila el vencimiento de la búsqueda sin depender de un refresco: al vencer
  // se ofrecen las tres opciones antes de que el servidor retire la solicitud.
  Timer? searchRenewalWatch;
  bool passengerOfferBootstrapInFlight = false;
  bool passengerCriticalStateInFlight = false;
  bool passengerLiveOfferInFlight = false;
  bool passengerLiveOfferStateReady = false;
  Map<String, dynamic>? passengerLiveOfferRide;
  List<Map<String, dynamic>> passengerLiveOffers =
      <Map<String, dynamic>>[];
  bool passengerOfferPresentationActive = false;
  int passengerOfferPresentationEpoch = 0;
  final Set<String> locallyExpiredPassengerOfferKeys = <String>{};
  List<Map<String, dynamic>> passengerOfferOverlayOffers =
      <Map<String, dynamic>>[];
  Map<String, dynamic>? passengerOfferOverlayRide;
  String? passengerOfferOverlayRideId;
  final Set<String> renewalPromptedRideIds = <String>{};
  bool renewalDecisionOpen = false;
  String? renewalDecisionRideId;
  String? lastAnimatedPassengerTripId;
  String? lastAnimatedPassengerTripStatus;
  String? lastAnimatedPassengerCompletedTripId;

  @override
  void initState() {
    ExpressMapProvider.vectorMapEnabled.addListener(_onMapStyleChanged);
    ExpressMapProvider.vectorMapFailed.addListener(_onMapStyleChanged);
    ExpressConnectivityMonitor.instance.probe =
        () => _expressConnectivityProbe(widget.service);
    ExpressConnectivityMonitor.instance.addListener(_onConnectivityChanged);
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ExpressCallPresence.start(widget.service);
      unawaited(syncDriverPushOverlayState(widget.service));
      unawaited(syncOverlayCallPreference(widget.service).then((granted) {
        if (mounted) setState(() => overlayAllowed = granted);
      }));
      // La sugerencia de sobreposición aparece al empezar un viaje, no al abrir la app.
      // Botón de la notificación de seguimiento tocado con la app cerrada (arranque en frío).
      unawaited(_consumeTripNotificationAction());
    });
    serviceType = widget.initialServiceType == 'delivery' ? 'delivery' : 'ride';
    final initialLat = widget.initialPickupLatitude;
    final initialLng = widget.initialPickupLongitude;
    if (initialLat != null && initialLng != null &&
        initialLat.isFinite && initialLng.isFinite) {
      _bootCenter = LatLng(initialLat, initialLng);
    }
    if (widget.initialPickupIsManual && initialLat != null &&
        initialLng != null && initialLat.isFinite && initialLng.isFinite) {
      pickup = PickedLocation(
        label: widget.initialPickupLabel?.trim().isNotEmpty == true
            ? widget.initialPickupLabel!.trim()
            : 'Ubicación seleccionada',
        latitude: initialLat,
        longitude: initialLng,
      );
      _pickupFromGps = false;
    }
    final destinationLat = widget.initialDestinationLatitude;
    final destinationLng = widget.initialDestinationLongitude;
    if (destinationLat != null && destinationLng != null &&
        destinationLat.isFinite && destinationLng.isFinite &&
        !widget.initialFromTripReplay) {
      // «Ir a este lugar»: espera un momento al GPS y abre la ruta igual que
      // al tocar Casa o Trabajo en el inicio.
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(() async {
            for (var i = 0; i < 20 && mounted && pickup == null; i++) {
              await Future<void>.delayed(const Duration(milliseconds: 300));
            }
            if (!mounted || destination != null || routeConfirmed) return;
            _applySavedPlace({
              'address': widget.initialDestinationLabel,
              'latitude': destinationLat,
              'longitude': destinationLng,
            });
          }()));
    } else if (destinationLat != null && destinationLng != null &&
        destinationLat.isFinite && destinationLng.isFinite) {
      destination = PickedLocation(
        label: widget.initialDestinationLabel?.trim().isNotEmpty == true
            ? widget.initialDestinationLabel!.trim()
            : 'Destino del viaje anterior',
        latitude: destinationLat,
        longitude: destinationLng,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && pickup != null && destination != null) _openRoute();
      });
    }
    if (widget.initialZone != null && widget.initialZone!.isNotEmpty) {
      activeZone = Map<String, dynamic>.from(widget.initialZone!);
    }
    WidgetsBinding.instance.addObserver(this);

    searchRenewalWatch = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final data = cachedData;
      if (data != null) _maybePromptOverlayOnTripStart(data);
      if (data != null) _maybePromptSearchRenewal(data);
    });

    passengerForegroundPushSubscription =
        expressForegroundPushEvents().listen(_handleForegroundPushEvent);
    _subscribeZoneServiceCatalog();
    unawaited(_loadRideServices());

    final initial = widget.initialState;
    if (initial != null) {
      cachedData = _passengerDataFromRawState(initial);
      passengerOfferPresentationActive = cachedData!.offers.isNotEmpty;
      if (passengerOfferPresentationActive) {
        passengerOfferPresentationEpoch++;
      }
      homeFuture = Future.value(cachedData!);
      _syncPassengerOfferRealtime(cachedData!);
      _syncPassengerDriverLocationRealtime(cachedData!);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refreshHome();
      });
    } else {
      homeFuture = _load(++loadRevision);
    }
    unawaited(_loadExtraTripsFlag());

    _locate();
    _startPassengerMapFollow();
    unawaited(_loadRecentPlace());
    if (pickup != null && !_pickupFromGps) {
      final selectedPickup = pickup!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _pickupFromGps) return;
        _centerPassengerMap(
          LatLng(selectedPickup.latitude, selectedPickup.longitude),
          passengerMapZoom,
        );
      });
    }
    // Quick actions open the *same* native destination selector used by the
    // regular Taxi/Envíos form; no duplicate flow or request is created.
    _pendingCoupon = widget.initialRideCoupon;
    if (widget.openDestinationPickerOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && cachedData?.activeTrip == null &&
            cachedData?.openRide == null) {
          unawaited(_pickDestination());
          widget.onDestinationPickerOpened?.call();
        }
      });
    }

    // Refresco general de respaldo únicamente cuando el usuario está inactivo.
    // Durante una búsqueda/viaje usamos sincronización localizada para no
    // reconstruir el Home mientras escribe, arrastra el mapa o usa un panel.
    timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      final data = cachedData;
      if (data?.openRide == null &&
          data?.activeTrip == null &&
          data?.activeDelivery == null) {
        _refreshHome();
      }
    });

    // Refresco crítico durante una solicitud abierta. Es intencionalmente
    // independiente del refresco general: si Realtime o la push no llegan,
    // passenger_home_state vuelve a validar oferta/viaje y actualiza la UI.
    // Respaldo fuerte de presentación: mantiene la pantalla sincronizada
    // incluso cuando el evento Realtime o la push no despiertan la UI.
    passengerCriticalStateTimer =
        Timer.periodic(const Duration(seconds: 3), (_) {
      unawaited(_refreshPassengerCriticalState());
    });
    unawaited(_refreshPassengerCriticalState());

    // Fuente independiente de ofertas: no depende del estado del Home.
    passengerLiveOfferTimer =
        Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(_refreshPassengerLiveOfferState());
    });
    unawaited(_refreshPassengerLiveOfferState());
  }

  @override
  void didUpdateWidget(covariant PassengerMapHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Viajes <-> Envíos ya no recrea el mapa: se cambia el modo aquí.
    // Con una solicitud abierta, un viaje/envío en curso, ofertas o ruta
    // confirmada se conserva el modo de esa solicitud: solo se cambia en
    // estado inicial.
    final hasRequest = routeConfirmed ||
        creating ||
        destination != null ||
        cachedData?.openRide != null ||
        cachedData?.activeTrip != null ||
        cachedData?.activeDelivery != null;
    if (!hasRequest &&
        oldWidget.initialServiceType != widget.initialServiceType) {
      _setServiceType(
        widget.initialServiceType == 'delivery' ? 'delivery' : 'ride',
        force: true,
      );
    }
    final nextZone = widget.initialZone;
    if (nextZone == null || nextZone.isEmpty) return;

    final nextId = nextZone['id']?.toString();
    final currentId = activeZone?['id']?.toString();
    if (nextId != null && nextId == currentId) return;
    // Never replace a GPS-resolved Iquique zone with an older Bolivia
    // landing update that happened to arrive after the map opened.
    if (zoneResolvedByCoordinates) return;

    activeZone = Map<String, dynamic>.from(nextZone);
  }

  /// El fondo del mapa depende del interruptor vectorial y de su caída al
  /// raster: se redibuja si cambian (sin recrear el mapa).
  void _onMapStyleChanged() {
    if (mounted) setState(() {});
  }

  /// Cambia entre viaje y envío sin recrear el mapa. Sin página nueva ni
  /// recálculo de recogida o ruta: Taxi y Envíos usan el mismo motor.
  void _setServiceType(String value, {bool force = false}) {
    if (!force && value == 'delivery' && !parcelAvailable) return;
    final changed = serviceType != value;
    setState(() {
      serviceType = value;
      // Envíos y viajes tienen tarifas distintas: se vuelve a cotizar.
      if (changed && routeConfirmed) {
        fareManuallyEdited = false;
        fareQuote = const <String, dynamic>{};
        quoting = true;
        ++fareQuoteEpoch;
      }
    });
    if (changed && routeConfirmed) {
      unawaited(_refreshFareQuote());
    }
  }

  void _subscribeZoneServiceCatalog() {
    zoneServiceCatalogChannel?.unsubscribe();
    zoneServiceCatalogChannel = supabase
        .channel('passenger-zone-services-${widget.service.userId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'zone_service_catalog_base',
          callback: (_) => _scheduleZoneServiceCatalogRefresh(),
        )
        .subscribe();
  }

  void _syncPassengerDriverLocationRealtime(_PassengerStateData data) {
    final trip = data.activeTrip;
    final tripId = trip == null ? null : trip['id']?.toString();
    final driverId = trip == null ? null : trip['driver_id']?.toString();
    final normalizedTripId = tripId?.trim();
    final normalizedDriverId = driverId?.trim();
    if (normalizedTripId == passengerDriverLocationTripId &&
        normalizedDriverId == passengerDriverLocationDriverId) return;

    final previous = passengerDriverLocationChannel;
    passengerDriverLocationChannel = null;
    passengerDriverLocationTripId = normalizedTripId;
    passengerDriverLocationDriverId = normalizedDriverId;
    if (previous != null) unawaited(supabase.removeChannel(previous));

    if (normalizedTripId == null || normalizedTripId.isEmpty ||
        normalizedDriverId == null || normalizedDriverId.isEmpty) return;
    final subscribedTripId = normalizedTripId;
    final subscribedDriverId = normalizedDriverId;
    passengerDriverLocationChannel = supabase
        .channel(
          'trip-location:$subscribedTripId',
          opts: const RealtimeChannelConfig(private: true),
        )
        .onBroadcast(
          event: 'driver_location',
          callback: (message) {
            if (!mounted ||
                passengerDriverLocationTripId != subscribedTripId ||
                passengerDriverLocationDriverId != subscribedDriverId) {
              return;
            }

            // Supabase Dart's onBroadcast callback already receives the
            // broadcast payload itself (not a Phoenix event envelope).
            final location = Map<String, dynamic>.from(message);
            if (location['trip_id']?.toString() != subscribedTripId ||
                location['driver_id']?.toString() != subscribedDriverId) {
              return;
            }

            final current = cachedData;
            if (current == null ||
                current.activeTrip?['id']?.toString() != subscribedTripId ||
                current.activeTrip?['driver_id']?.toString() !=
                    subscribedDriverId) {
              return;
            }

            final receivedAt = DateTime.tryParse(
              location['location_updated_at']?.toString() ?? '',
            )?.toUtc();
            final cachedAt = DateTime.tryParse(
              current.driverProfile?['location_updated_at']?.toString() ?? '',
            )?.toUtc();
            if (receivedAt != null && cachedAt != null &&
                cachedAt.isAfter(receivedAt)) return;

            passengerDriverLocationRevision++;

            // Apply only the live location fields. Profile details remain
            // sourced from the participant-scoped driver_profile_for_viewer RPC.
            final profile = <String, dynamic>{
              ...?current.driverProfile,
              if (location.containsKey('latitude'))
                'latitude': location['latitude'],
              if (location.containsKey('longitude'))
                'longitude': location['longitude'],
              if (location.containsKey('heading_degrees'))
                'heading_degrees': location['heading_degrees'],
              if (location.containsKey('location_updated_at'))
                'location_updated_at': location['location_updated_at'],
            };
            final next = _PassengerStateData(
              service: current.service,
              openRide: current.openRide,
              activeTrip: current.activeTrip,
              activeDelivery: current.activeDelivery,
              offers: current.offers,
              saved: current.saved,
              counterpart: current.counterpart,
              driverProfile: profile,
              driverVehicle: current.driverVehicle,
              pendingRating: current.pendingRating,
              viewedCount: current.viewedCount,
              viewers: current.viewers,
              nearbyDrivers: current.nearbyDrivers,
            );
            cachedData = next;
            homeFuture = Future.value(next);
            setState(() {});
          },
        )
        .subscribe();
  }

  void _scheduleZoneServiceCatalogRefresh() {
    if (!mounted) return;
    zoneServiceCatalogDebounce?.cancel();
    zoneServiceCatalogDebounce =
        Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      final point = pickup == null
          ? current
          : LatLng(pickup!.latitude, pickup!.longitude);
      if (point == null) {
        unawaited(_loadRideServices());
      } else {
        unawaited(
          _loadRideServices(
            latitude: point.latitude,
            longitude: point.longitude,
          ),
        );
      }
    });
  }

  Future<void> _loadRideServices({
    double? latitude,
    double? longitude,
  }) async {
    final hasCoordinates = latitude != null && longitude != null;
    // A delayed global catalog response must not undo zone-specific fares,
    // payments or service selection resolved from the pickup coordinates.
    if (!hasCoordinates && zoneResolvedByCoordinates) return;
    final requestEpoch = ++rideCatalogRequestEpoch;
    try {
      final config = await widget.service.runtimeConfig();
      final settings = config['settings'] is Map
          ? Map<String, dynamic>.from(config['settings'] as Map)
          : <String, dynamic>{};

      List<Map<String, dynamic>> rows;
      List<Map<String, dynamic>> ridePaymentMethods =
          <Map<String, dynamic>>[];
      // Servicios de la zona marcados «Muy pronto» desde el panel: se ven
      // tachados y no se pueden pedir.
      var soonRows = <Map<String, dynamic>>[];
      Map<String, dynamic>? zone;
      var outsideCoverage = false;

      if (latitude != null && longitude != null) {
        final context = await widget.service.zoneContext(
          latitude: latitude,
          longitude: longitude,
          audience: 'passenger',
        );
        outsideCoverage = context['inside_coverage'] != true;
        final rawZone = context['zone'];
        zone = rawZone is Map
            ? Map<String, dynamic>.from(rawZone)
            : null;
        final rawSoon = context['coming_soon'];
        if (rawSoon is List) {
          soonRows = [
            for (final row in rawSoon.whereType<Map>())
              <String, dynamic>{
                ...Map<String, dynamic>.from(row),
                'coming_soon': true,
                'enabled': false,
                'passenger_visible': true,
              },
          ];
        }
        final rawServices = context['services'];
        rows = rawServices is List
            ? rawServices
                .whereType<Map>()
                .map((row) => Map<String, dynamic>.from(row))
                .toList()
            : <Map<String, dynamic>>[];
        final rawPaymentMethods = context['payment_methods'];
        ridePaymentMethods = rawPaymentMethods is List
            ? rawPaymentMethods
                .whereType<Map>()
                .map((row) => Map<String, dynamic>.from(row))
                .toList()
            : <Map<String, dynamic>>[];
      } else {
        rows = await widget.service.serviceCatalog(audience: 'passenger');
      }

      final canSendParcel = hasCoordinates &&
          rows.any((row) =>
            row['service_key']?.toString() == 'parcel' &&
            row['enabled'] == true && row['passenger_visible'] == true);
      final visibleServices = rows
          .where((row) =>
              row['passenger_visible'] != false &&
              row['service_key']?.toString() != 'delivery' &&
              row['service_key']?.toString() != 'parcel')
          .toList();
      if (!mounted || requestEpoch != rideCatalogRequestEpoch) return;

      // Antes de resolver el GPS conservamos el respaldo local. Una vez que
      // existe una coordenada real, nunca inventamos servicios fuera de zona.
      final usableServices = latitude == null || longitude == null
          ? (visibleServices.isEmpty ? _fallbackRideServices : visibleServices)
          : visibleServices;
      final currentAvailable = usableServices.any(
        (row) =>
            row['service_key']?.toString() == category &&
            row['enabled'] != false,
      );
      final firstAvailable = usableServices.where(
        (row) => row['enabled'] != false,
      );

      final effectiveSettings = Map<String, dynamic>.from(settings);
      if (zone != null && ridePaymentMethods.isNotEmpty) {
        // La lista del backend es autoritativa por zona y por entorno.
        // No inferimos Mercado Pago/VeriPagos por país: solo mostramos
        // métodos que administración marcó enabled + use_rides.
        effectiveSettings
          ..['allow_cash'] = false
          ..['allow_driver_qr'] = false
          ..['allow_card'] = false
          ..['allow_wallet'] = false
          ..['allow_pagorut'] = false
          ..['allow_mercadopago'] = false
          ..['allow_santander'] = false
          ..['allow_mach'] = false
          ..['allow_tenpo'] = false;

        for (final method in ridePaymentMethods) {
          switch (method['provider_key']?.toString()) {
            case 'cash':
              effectiveSettings['allow_cash'] = true;
              break;
            case 'driver_qr':
              effectiveSettings['allow_driver_qr'] = true;
              break;
            case 'card':
              effectiveSettings['allow_card'] = true;
              break;
            case 'wallet':
              effectiveSettings['allow_wallet'] = true;
              break;
            case 'pagorut':
            case 'veripagos_qr':
              effectiveSettings['allow_pagorut'] = true;
              break;
            case 'mercado_pago':
              effectiveSettings['allow_mercadopago'] = true;
              break;
            case 'santander':
              effectiveSettings['allow_santander'] = true;
              break;
            case 'mach':
              effectiveSettings['allow_mach'] = true;
              break;
            case 'tenpo':
              effectiveSettings['allow_tenpo'] = true;
              break;
          }
        }
      }

      final allowedPayments = <String>[
        if (effectiveSettings['allow_cash'] != false) 'cash',
        if (effectiveSettings['allow_driver_qr'] == true) 'driver_qr',
        if (effectiveSettings['allow_card'] == true) 'card',
        if (effectiveSettings['allow_wallet'] == true) 'wallet',
        if (effectiveSettings['allow_pagorut'] == true) 'pagorut',
        if (effectiveSettings['allow_mercadopago'] == true) 'mercado_pago',
        if (effectiveSettings['allow_santander'] == true) 'santander',
        if (effectiveSettings['allow_mach'] == true) 'mach',
        if (effectiveSettings['allow_tenpo'] == true) 'tenpo',
      ];

      String? preferredPayment;
      // El preferido se aplica en cada refresco mientras la persona no haya elegido
      // un método en esta pantalla. Antes solo se leía una vez por sesión.
      if (!paymentChosenByUser && allowedPayments.isNotEmpty) {
        try {
          final user = await widget.service.myUser(forceRefresh: true);
          preferredPayment =
              user?['preferred_payment_method']?.toString();
        } catch (_) {
          preferredPayment = null;
        }
      }

      var categoryChanged = false;
      setState(() {
        rideServices = [...usableServices, ...soonRows];
        _nearby.setKinds(nearbyVehiclesFor(rideServices));
        parcelAvailable = canSendParcel;
        if (hasCoordinates && !canSendParcel && serviceType == 'delivery') {
          serviceType = 'ride';
        }
        runtimeSettings = effectiveSettings;
        // A catalog refresh without coordinates must never erase the last
        // authoritative zone; otherwise Chile briefly falls back to BOB/Bs.
        if (zone != null) {
          activeZone = zone;
          zoneResolvedByCoordinates = true;
        }
        zoneOutsideCoverage = latitude != null && longitude != null
            ? outsideCoverage
            : zoneOutsideCoverage;
        if (!currentAvailable && usableServices.isNotEmpty) {
          final next = firstAvailable.isNotEmpty
              ? firstAvailable.first
              : usableServices.first;
          final nextCategory =
              next['service_key']?.toString() ?? 'motorcycle';
          categoryChanged = nextCategory != category;
          category = nextCategory;
          fareManuallyEdited = false;
        }
        if (!paymentChosenByUser &&
            allowedPayments.isNotEmpty) {
          payment = preferredPayment != null &&
                  allowedPayments.contains(preferredPayment)
              ? preferredPayment
              : (allowedPayments.contains(payment)
                  ? payment
                  : allowedPayments.first);
          paymentInitializedFromProfile = true;
        } else if (allowedPayments.isNotEmpty &&
            !allowedPayments.contains(payment)) {
          payment = allowedPayments.first;
        }
        if (settings['scheduled_rides_enabled'] == false) {
          scheduledFor = null;
        }
        // Minutos antes de la hora en que el viaje programado sale a los conductores.
        final lead = (settings['scheduled_publish_before_minutes'] as num?)?.toInt();
        if (lead != null) {
          expressScheduledPublishLeadMinutes = lead.clamp(5, 1440);
        }
      });

      if (categoryChanged && routeConfirmed && destination != null) {
        unawaited(_refreshFareQuote());
      }
    } catch (_) {
      // Si falla una actualización de red mantenemos el último catálogo válido.
    }
  }

  Future<void> _refreshPassengerLiveOfferState() async {
    if (!mounted || passengerLiveOfferInFlight) return;

    // Realtime + push son la vía principal. El sondeo de respaldo solo tiene
    // sentido mientras existe una solicitud abierta; antes se consultaba aun
    // estando el pasajero inactivo y generaba miles de requests innecesarios.
    final currentData = cachedData;
    if (currentData == null) return;
    if (currentData.openRide == null ||
        currentData.activeTrip != null ||
        currentData.activeDelivery != null) {
      final hadLiveOfferState =
          passengerLiveOfferRide != null || passengerLiveOffers.isNotEmpty;
      passengerLiveOfferRide = null;
      passengerLiveOffers = <Map<String, dynamic>>[];
      passengerLiveOfferStateReady = true;
      if (hadLiveOfferState && mounted) {
        setState(() {
          passengerOfferPresentationActive = false;
          passengerOfferPresentationEpoch++;
          panelRevision++;
        });
      }
      return;
    }

    passengerLiveOfferInFlight = true;

    try {
      final raw = await widget.service
          .passengerLiveOfferState()
          .timeout(const Duration(seconds: 3));
      if (!mounted) return;

      Map<String, dynamic>? mapOrNull(Object? value) {
        if (value is Map) return Map<String, dynamic>.from(value);
        return null;
      }

      final ride = mapOrNull(raw['ride']);
      final now = DateTime.now().toUtc();
      final offers = (raw['offers'] is List
              ? (raw['offers'] as List)
                  .whereType<Map>()
                  .map((row) => Map<String, dynamic>.from(row))
                  .toList()
              : <Map<String, dynamic>>[])
          .where((offer) {
        if (offer['status']?.toString() != 'pending') return false;
        if (locallyExpiredPassengerOfferKeys.contains(
          _passengerOfferPresentationKey(offer),
        )) {
          return false;
        }
        final expiresAt =
            DateTime.tryParse(offer['expires_at']?.toString() ?? '')?.toUtc();
        return expiresAt == null || expiresAt.isAfter(now);
      }).toList();

      final oldRideId = passengerLiveOfferRide?['id']?.toString();
      final newRideId = ride?['id']?.toString();
      final changed = !passengerLiveOfferStateReady ||
          oldRideId != newRideId ||
          !_samePassengerOfferList(passengerLiveOffers, offers);

      passengerLiveOfferStateReady = true;
      if (!changed) return;

      final hadOffers = passengerLiveOffers.isNotEmpty;
      passengerLiveOfferRide =
          ride == null ? null : Map<String, dynamic>.from(ride);
      passengerLiveOffers = offers
          .map((offer) => Map<String, dynamic>.from(offer))
          .toList();

      for (final offer in passengerLiveOffers) {
        locallyExpiredPassengerOfferKeys.remove(
          _passengerOfferPresentationKey(offer),
        );
      }

      ExpressDiagnosticsHub.note(
        passengerLiveOffers.isEmpty
            ? 'LIVE_OFFER_STATE_EMPTY'
            : 'LIVE_OFFER_STATE_RECEIVED',
      );

      if (passengerLiveOffers.isNotEmpty) {
        unawaited(
          AppErrorReporter.event(
            'PASSENGER_LIVE_OFFERS_RECEIVED',
            source: 'passenger_live_offer_state',
            screen: 'passenger_home',
            context: {
              'offer_count': passengerLiveOffers.length,
              'ride_status': passengerLiveOfferRide?['status']?.toString(),
              'ride_id': passengerLiveOfferRide?['id']?.toString(),
            },
          ),
        );
      }

      if (mounted) {
        setState(() {
          if (hadOffers != passengerLiveOffers.isNotEmpty) {
            panelRevision++;
            passengerOfferPresentationEpoch++;
          }
        });
      }
    } catch (error, stack) {
      unawaited(
        AppErrorReporter.capture(
          error,
          stack,
          source: 'passenger_live_offer_state',
          screen: 'passenger_home',
          eventName: 'PASSENGER_LIVE_OFFER_REFRESH_FAILED',
          context: {
            'cached_open_ride': cachedData?.openRide?['id']?.toString(),
            'cached_offer_count': cachedData?.offers.length ?? 0,
          },
        ),
      );
      // Un error temporal no borra la última oferta válida ya visible.
    } finally {
      passengerLiveOfferInFlight = false;
    }
  }

  void _observePassengerTripTransition(_PassengerStateData? data) {
    final trip = data?.activeTrip;
    final tripId = trip?['id']?.toString();
    final status = trip?['status']?.toString();
    if (tripId == null || status == null) return;

    if (lastAnimatedPassengerTripId == tripId &&
        lastAnimatedPassengerTripStatus == status) {
      return;
    }

    final previousStatus = lastAnimatedPassengerTripStatus;
    lastAnimatedPassengerTripId = tripId;
    lastAnimatedPassengerTripStatus = status;

    // La primera carga ya representa el estado actual. Animamos especialmente
    // los cambios remotos que llegan después de estar montada la pantalla.
    if (previousStatus == null && status != 'driver_assigned') return;

    String? title;
    String? subtitle;
    String event = 'PASSENGER_TRIP_STATE_' + status.toUpperCase();

    switch (status) {
      case 'driver_assigned':
        title = 'Conductor confirmado';
        subtitle = 'Tu viaje ya tiene conductor asignado.';
        break;
      case 'driver_arriving':
        title = 'Tu conductor va en camino';
        subtitle = 'Puedes seguir su llegada directamente en el mapa.';
        break;
      case 'driver_waiting':
        title = 'Tu conductor llegó';
        subtitle = 'Ya se encuentra en el punto de recogida.';
        break;
      case 'in_progress':
        title = 'Viaje iniciado';
        subtitle = 'Tu viaje está en curso. Buen viaje.';
        break;
      case 'emergency':
        title = 'Alerta de emergencia activa';
        subtitle = 'El viaje está pausado mientras se revisa la alerta. Llamar y compartir siguen disponibles.';
        break;
    }

    if (trip != null && _expressIsParcelTrip(trip)) {
      switch (status) {
        case 'driver_assigned':
          title = 'Repartidor confirmado';
          subtitle = 'Tu paquete tiene un conductor asignado.';
          break;
        case 'driver_arriving':
          title = 'Repartidor en camino a recoger';
          subtitle = 'Sigue su llegada para entregar el paquete.';
          break;
        case 'driver_waiting':
          title = 'El repartidor llegó a recoger';
          subtitle = 'Entrega tu paquete al repartidor asignado.';
          break;
        case 'in_progress':
          title = 'Paquete recogido';
          subtitle = 'El paquete va en camino al destinatario.';
          break;
        case 'emergency':
          title = 'Alerta en tu envío';
          subtitle = 'Se registró una alerta relacionada con el paquete.';
          break;
      }
    }
    if (title == null || subtitle == null) return;
    unawaited(HapticFeedback.selectionClick());
    unawaited(
      AppErrorReporter.event(
        event,
        source: 'ride_state_change',
        screen: 'passenger_home',
        context: {'status': status},
      ),
    );
  }

  _PassengerStateData _passengerDataFromRawState(
    Map<String, dynamic> state,
  ) {
    Map<String, dynamic>? mapOrNull(Object? value) {
      if (value is Map) return Map<String, dynamic>.from(value);
      return null;
    }

    List<Map<String, dynamic>> listOfMaps(Object? value) {
      if (value is! List) return <Map<String, dynamic>>[];
      return value
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    }

    final now = DateTime.now().toUtc();
    final activeOffers = listOfMaps(state['offers']).where((offer) {
      if (offer['status']?.toString() != 'pending') return false;
      if (locallyExpiredPassengerOfferKeys.contains(
        _passengerOfferPresentationKey(offer),
      )) {
        return false;
      }
      final expiresAt =
          DateTime.tryParse(offer['expires_at']?.toString() ?? '')?.toUtc();
      return expiresAt == null || expiresAt.isAfter(now);
    }).toList();

    return _PassengerStateData(
      service: widget.service,
      openRide: mapOrNull(state['open_ride']),
      activeTrip: mapOrNull(state['active_trip']),
      activeDelivery: passengerActiveDeliveryOrNull(state['active_delivery']),
      offers: activeOffers,
      saved: listOfMaps(state['saved']),
      counterpart: mapOrNull(state['counterpart']),
      driverProfile: mapOrNull(state['driver_profile']),
    );
  }

  String _passengerOfferPresentationKey(Map<String, dynamic> offer) {
    return (offer['id']?.toString() ?? '') + ':' + (offer['created_at']?.toString() ?? '') + ':' + (offer['proposed_fare']?.toString() ?? '');
  }

  bool _samePassengerOfferList(
    List<Map<String, dynamic>> first,
    List<Map<String, dynamic>> second,
  ) {
    if (first.length != second.length) return false;
    for (var index = 0; index < first.length; index++) {
      if (_passengerOfferPresentationKey(first[index]) !=
              _passengerOfferPresentationKey(second[index]) ||
          first[index]['status']?.toString() !=
              second[index]['status']?.toString() ||
          authorizedOfferPortraitPath(first[index]) !=
              authorizedOfferPortraitPath(second[index])) {
        return false;
      }
    }
    return true;
  }

  void _settlePassengerSearchSheetImmediately() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !sheetController.isAttached) return;
      try { sheetController.jumpTo(.36); } catch (_) {}
    });
  }

  Future<void> _refreshPassengerCriticalState() async {
    if (!mounted || passengerCriticalStateInFlight) return;

    final before = cachedData;
    if (before == null) return;

    final beforeActiveTripId = before.activeTrip?['id']?.toString();
    final beforeActiveTripStatus = before.activeTrip?['status']?.toString();
    String? beforeRideId;
    if (beforeActiveTripId == null) {
      beforeRideId = before.openRide == null
          ? null
          : before.openRide!['id']?.toString();
    }
    if ((beforeRideId == null || beforeRideId.isEmpty) &&
        (beforeActiveTripId == null || beforeActiveTripId.isEmpty)) {
      return;
    }

    Map<String, dynamic>? mapOrNull(Object? value) {
      if (value is Map) return Map<String, dynamic>.from(value);
      return null;
    }

    passengerCriticalStateInFlight = true;
    try {
      if (beforeActiveTripId != null && beforeActiveTripId.isNotEmpty) {
        final locationRevisionAtRequest = passengerDriverLocationRevision;
        final liveTrip = await widget.service
            .passengerActiveTripLiveState()
            .timeout(const Duration(seconds: 3));

        if (!mounted) return;
        if (liveTrip == null) {
          // El servidor ya no lo cuenta como activo: no puede reaparecer.
          passengerFinishedTrips.markFinished(beforeActiveTripId);
          _refreshHome();
          return;
        }

        final nextTripId = liveTrip['id']?.toString();
        if (nextTripId != beforeActiveTripId) return;

        final nextTripStatus = liveTrip['status']?.toString();
        final latestState = cachedData;
        final latestDriverProfile =
            latestState?.activeTrip?['id']?.toString() == beforeActiveTripId
                ? latestState?.driverProfile
                : before.driverProfile;
        final nextDriverProfile = _retainNewerPassengerDriverLocation(
          mapOrNull(liveTrip['driver_profile']) ??
              before.driverProfile ??
              <String, dynamic>{},
          latestDriverProfile,
          preserveCachedLocation:
              passengerDriverLocationRevision != locationRevisionAtRequest,
        );

        final beforeLat = asDouble(before.driverProfile?['latitude']);
        final beforeLng = asDouble(before.driverProfile?['longitude']);
        final nextLat = asDouble(nextDriverProfile['latitude']);
        final nextLng = asDouble(nextDriverProfile['longitude']);
        final waitingChanged =
            before.activeTrip?['driver_waiting_since']?.toString() !=
                liveTrip['driver_waiting_since']?.toString() ||
            before.activeTrip?['passenger_on_way_at']?.toString() !=
                liveTrip['passenger_on_way_at']?.toString();

        // El cobro con QR marca payment_requested_at con el viaje todavía en
        // curso y la ubicación quieta: sin este campo la tarjeta tarda en enterarse.
        final paymentRequestChanged =
            before.activeTrip?['payment_requested_at']?.toString() !=
                liveTrip['payment_requested_at']?.toString();

        final changed = beforeActiveTripStatus != nextTripStatus ||
            beforeLat != nextLat ||
            beforeLng != nextLng ||
            waitingChanged ||
            paymentRequestChanged;
        if (!changed) return;

        final next = _PassengerStateData(
          service: widget.service,
          openRide: null,
          activeTrip: passengerFinishedTrips.visibleActiveTrip(liveTrip),
          activeDelivery: before.activeDelivery,
          offers: const [],
          saved: before.saved,
          counterpart: before.counterpart,
          driverProfile: nextDriverProfile,
          driverVehicle: before.driverVehicle,
          pendingRating: before.pendingRating,
          viewedCount: 0,
          viewers: const [],
          nearbyDrivers: const [],
        );

        cachedData = next;
        _syncPassengerDriverLocationRealtime(next);
        if (mounted) {
          setState(() {
            if (beforeActiveTripStatus != nextTripStatus) panelRevision++;
            homeFuture = Future.value(next);
          });
        }
        return;
      }

      final state = await widget.service
          .passengerHomeState()
          .timeout(const Duration(seconds: 3));

      if (!mounted) return;

      List<Map<String, dynamic>> listOfMaps(Object? value) {
        if (value is! List) return <Map<String, dynamic>>[];
        return value
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
      }

      final openRide = mapOrNull(state['open_ride']);
      final activeTrip = mapOrNull(state['active_trip']);
      final activeDelivery = passengerActiveDeliveryOrNull(state['active_delivery']);
      final now = DateTime.now().toUtc();

      final activeOffers = listOfMaps(state['offers']).where((offer) {
        if (offer['status']?.toString() != 'pending') return false;
        if (locallyExpiredPassengerOfferKeys.contains(
          _passengerOfferPresentationKey(offer),
        )) {
          return false;
        }
        final expiresAt =
            DateTime.tryParse(offer['expires_at']?.toString() ?? '')?.toUtc();
        return expiresAt == null || expiresAt.isAfter(now);
      }).toList();

      if (activeTrip != null) {
        stopExpressAlertSound();
        passengerOfferOverlayOffers = <Map<String, dynamic>>[];
        passengerOfferOverlayRideId = null;

        final next = _PassengerStateData(
          service: widget.service,
          openRide: null,
          activeTrip: activeTrip,
          activeDelivery: activeDelivery,
          offers: const [],
          saved: before.saved,
          counterpart: mapOrNull(state['counterpart']) ?? before.counterpart,
          driverProfile:
              mapOrNull(state['driver_profile']) ?? before.driverProfile,
          driverVehicle: before.driverVehicle,
          pendingRating: before.pendingRating,
          viewedCount: 0,
          viewers: const [],
          nearbyDrivers: const [],
        );

        cachedData = next;
        if (mounted) {
          setState(() {
            panelRevision++;
            homeFuture = Future.value(next);
          });
        }
        return;
      }

      final openRideId = openRide?['id']?.toString();
      if (openRideId == null || openRideId.isEmpty) {
        passengerOfferOverlayOffers = <Map<String, dynamic>>[];
        passengerOfferOverlayRideId = null;
        if (mounted) _refreshHome();
        return;
      }

      if (openRideId != beforeRideId) return;

      if (activeOffers.isNotEmpty) {
        passengerOfferOverlayRideId = openRideId;
        passengerOfferOverlayRide = openRide == null
            ? (before.openRide == null
                ? null
                : Map<String, dynamic>.from(before.openRide!))
            : Map<String, dynamic>.from(openRide);
        passengerOfferOverlayOffers = activeOffers
            .map((offer) => Map<String, dynamic>.from(offer))
            .toList();
      }

      final next = _PassengerStateData(
        service: widget.service,
        openRide: openRide,
        activeTrip: null,
        activeDelivery: activeDelivery,
        offers: activeOffers.isNotEmpty ? activeOffers : before.offers,
        saved: before.saved,
        counterpart: mapOrNull(state['counterpart']) ?? before.counterpart,
        driverProfile:
            mapOrNull(state['driver_profile']) ?? before.driverProfile,
        driverVehicle: before.driverVehicle,
        pendingRating: before.pendingRating,
        viewedCount: before.viewedCount,
        viewers: before.viewers,
        nearbyDrivers: before.nearbyDrivers,
      );

      cachedData = next;
      _syncPassengerOfferRealtime(next);

      if (activeOffers.isNotEmpty && mounted) {
        setState(() {
          panelRevision++;
          homeFuture = Future.value(next);
        });
        _ensurePassengerOfferVisible();
      }
    } catch (_) {
      // Realtime, push y el refresco general siguen como respaldo.
    } finally {
      passengerCriticalStateInFlight = false;
    }
  }

  void _ensurePassengerOfferVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final current = cachedData;
      String? rideId;
      if (current != null && current.activeTrip == null) {
        rideId = current.openRide?['id']?.toString();
      }
      if (rideId == null ||
          rideId.isEmpty ||
          current == null ||
          !current.offers.isNotEmpty) {
        return;
      }

      // Si el estado ya contiene ofertas pero la capa visual continúa en cero,
      // solo se vuelve a dibujar la pantalla. Antes se recreaba todo el home
      // del pasajero: el mapa se vaciaba y las calles tardaban en volver.
      if (ExpressDiagnosticsHub.passengerUi.value.uiOfferCount == 0) {
        ExpressDiagnosticsHub.note('OFFER_UI_SOFT_REFRESH');
        setState(() {
          panelRevision++;
          homeFuture = Future.value(current);
        });
      }
    });
  }

  Future<void> _handleForegroundPushEvent(String type) async {
    if (!mounted) return;

    final isRideOfferPush = type == 'ride_offer' ||
        type == 'new_offer' ||
        type == 'ride_offer_received';
    if (isRideOfferPush) {
      // La alerta audible pertenece a la oferta realmente incorporada en
      // _OffersCard. La push solo acelera la sincronización; hacer sonar aquí
      // también duplicaba el aviso para una misma oferta.
      ExpressDiagnosticsHub.note('FOREGROUND_PUSH_RIDE_OFFER');
      unawaited(_refreshPassengerLiveOfferState());
    }

    if (type == 'ride_assigned' ||
        type == 'trip_status' ||
        type == 'trip_cancelled') {
      // La push acelera el cambio de etapa en vez de esperar al siguiente
      // polling crítico (~1.4 s). Sigue existiendo polling como respaldo.
      unawaited(_refreshPassengerCriticalState());
    }

    final currentData = cachedData;
    final rideId = currentData?.activeTrip == null
        ? (currentData?.openRide?['id']?.toString())
        : null;

    // La push es un acelerador, nunca la única fuente. Si llega mientras la
    // aplicación está abierta hacemos la lectura directa de ofertas de forma
    // inmediata; el polling + Realtime siguen cubriendo el caso sin push.
    if (rideId != null && rideId.isNotEmpty) {
      try {
        final rows = await widget.service.offersForRide(rideId);
        if (mounted &&
            cachedData?.activeTrip == null &&
            cachedData?.openRide?['id']?.toString() == rideId) {
          _applyRealtimePassengerOffers(
            rideId,
            rows,
            authoritative: true,
          );

          // Android muestra la notificación visible. Dentro de Express solo
          // sincronizamos la tarjeta para evitar el mismo aviso dos veces.
        }
      } catch (_) {}
    }

    // Para ofertas, la consulta directa anterior ya actualiza la pantalla.
    // El refresco general queda para otros tipos de cambio y nunca compite con
    // el primer frame de la lista de ofertas.
    if (type != 'ride_offer' &&
        type != 'ride_offer_sent' &&
        type != 'new_offer' &&
        mounted) {
      _refreshHome();
    }
  }

  void _startPassengerOfferBootstrapPoll(String rideId) {
    passengerOfferBootstrapTimer?.cancel();
    passengerOfferBootstrapTimer = null;

    Future<void> checkNow() async {
      if (!mounted ||
          passengerOfferRealtimeRideId != rideId ||
          passengerOfferBootstrapInFlight) {
        return;
      }

      final currentData = cachedData;
      if (currentData == null ||
          currentData.activeTrip != null ||
          currentData.openRide?['id']?.toString() != rideId) {
        passengerOfferBootstrapTimer?.cancel();
        passengerOfferBootstrapTimer = null;
        return;
      }

      passengerOfferBootstrapInFlight = true;
      try {
        final offerStateRevisionAtRequest = passengerOfferStateRevision;

        // Fuente ligera y directa: no depende del RPC grande del home, de la
        // push ni de que Realtime alcance a entregar el primer INSERT.
        final rows = await widget.service.offersForRide(rideId);

        if (!mounted || passengerOfferRealtimeRideId != rideId) return;

        // Una consulta iniciada antes de que una oferta más nueva se aplicara
        // no puede volver luego con [] y borrar ese estado nuevo.
        if (rows.isEmpty &&
            offerStateRevisionAtRequest != passengerOfferStateRevision) {
          return;
        }

        ExpressDiagnosticsHub.note(
          rows.isEmpty ? 'POLL_EMPTY' : 'OFFER_POLL_RECEIVED',
        );
        _applyRealtimePassengerOffers(
          rideId,
          rows,
          authoritative: true,
        );

        // offersForRide ya devuelve conductor/perfil enriquecido. No lanzamos
        // passenger_home_state aquí: hacerlo inmediatamente podía competir con
        // este cambio visual y volver a pintar "Buscando conductor".
      } catch (_) {
        // Realtime y el refresco general siguen activos como respaldos.
      } finally {
        passengerOfferBootstrapInFlight = false;
      }
    }

    unawaited(checkNow());
    passengerOfferBootstrapTimer =
        Timer.periodic(passengerOfferBackupInterval, (pollTimer) {
      if (!mounted || passengerOfferRealtimeRideId != rideId) {
        pollTimer.cancel();
        if (identical(passengerOfferBootstrapTimer, pollTimer)) {
          passengerOfferBootstrapTimer = null;
        }
        return;
      }
      // Con tiempo real activo, el respaldo no consulta.
      if (!passengerOfferBackupDue(
        lastRealtimeAt: passengerOfferRealtimeAt,
        now: DateTime.now(),
      )) {
        return;
      }
      unawaited(checkNow());
    });
  }

  void _syncPassengerOfferRealtime(_PassengerStateData data) {
    String? rideId;
    if (data.activeTrip == null) {
      rideId = data.openRide?['id']?.toString();
    }

    if (rideId != passengerOfferOverlayRideId) {
      passengerOfferOverlayRideId = rideId;
      passengerOfferOverlayRide = null;
      passengerOfferOverlayOffers = <Map<String, dynamic>>[];
      passengerOfferPresentationActive = false;
      passengerOfferPresentationEpoch++;
    }

    if (rideId == passengerOfferRealtimeRideId) return;

    // Las exclusiones locales pertenecen únicamente a la solicitud actual.
    // Al cambiar de viaje se limpian para no bloquear futuras reofertas.
    locallyExpiredPassengerOfferKeys.clear();

    passengerOfferRealtimeDebounce?.cancel();
    passengerOfferRealtimeDebounce = null;
    unawaited(passengerOfferRealtimeSubscription?.cancel());
    passengerOfferRealtimeSubscription = null;
    passengerOfferRealtimeRideId = rideId;
    passengerOfferRealtimeAt = null;

    if (rideId == null || rideId.isEmpty) return;
    final subscribedRideId = rideId;

    passengerOfferRealtimeSubscription =
        widget.service.watchRideOffers(subscribedRideId).listen(
      (rows) {
        if (!mounted ||
            passengerOfferRealtimeRideId != subscribedRideId) {
          return;
        }

        // Pintar la oferta con los datos de Realtime inmediatamente.
        passengerOfferRealtimeAt = DateTime.now();
        ExpressDiagnosticsHub.note(
          rows.isEmpty ? 'REALTIME_EMPTY' : 'OFFER_REALTIME_RECEIVED',
        );
        _applyRealtimePassengerOffers(
          subscribedRideId,
          rows,
          authoritative: false,
        );

        // El sondeo directo enriquece nombre/avatar en menos de un segundo.
        // No refrescamos todo el home aquí para no desmontar la presentación.
      },
      onError: (_) {
        // El sondeo periódico de 2 s queda como respaldo si Realtime se corta.
      },
    );

    // Respaldo inmediato para la primera oferta. Si el INSERT ocurre justo
    // mientras se establece el canal Realtime, esta lectura directa evita que
    // el pasajero tenga que esperar otro evento o tocar una notificación push.
    // Durante los primeros segundos de una solicitud hacemos una lectura
    // ligera cada segundo. Esto cubre la ventana en la que el canal Realtime
    // todavía se está estableciendo y garantiza que la primera oferta nunca
    // dependa de que el pasajero toque la notificación push.
    _startPassengerOfferBootstrapPoll(subscribedRideId);
  }

  void _applyRealtimePassengerOffers(
    String rideId,
    List<Map<String, dynamic>> rows, {
    required bool authoritative,
  }) {
    final currentData = cachedData;
    if (!mounted ||
        currentData == null ||
        currentData.activeTrip != null ||
        currentData.openRide?['id']?.toString() != rideId) {
      return;
    }

    final now = DateTime.now().toUtc();
    final previousById = <String, Map<String, dynamic>>{
      for (final offer in currentData.offers)
        if (offer['id']?.toString().isNotEmpty == true)
          offer['id'].toString(): offer,
    };

    final activeOffers = rows
        .where((offer) {
          if (offer['status']?.toString() != 'pending') return false;
          if (locallyExpiredPassengerOfferKeys.contains(
            _passengerOfferPresentationKey(offer),
          )) {
            return false;
          }
          final expiresAt =
              DateTime.tryParse(offer['expires_at']?.toString() ?? '')?.toUtc();
          return expiresAt == null || expiresAt.isAfter(now);
        })
        .map((offer) {
          final id = offer['id']?.toString();
          final previous = id == null ? null : previousById[id];
          return <String, dynamic>{
            if (previous != null) ...previous,
            ...offer,
          };
        })
        .toList()
      ..sort((a, b) {
        final aTime =
            DateTime.tryParse(a['created_at']?.toString() ?? '') ??
                DateTime.fromMillisecondsSinceEpoch(0);
        final bTime =
            DateTime.tryParse(b['created_at']?.toString() ?? '') ??
                DateTime.fromMillisecondsSinceEpoch(0);
        return aTime.compareTo(bTime);
      });

    // Realtime puede emitir [] durante la inicialización del stream.
    // Solo el feed directo autoritativo confirma una eliminación real.
    if (activeOffers.isEmpty && !authoritative) return;

    if (_samePassengerOfferList(currentData.offers, activeOffers)) return;

    final hadOffers = currentData.offers.isNotEmpty;

    // Barrera de carrera: una carga iniciada antes de este cambio ya no puede
    // terminar después y sobrescribir la oferta recién aplicada.
    loadRevision++;
    passengerOfferStateRevision++;

    if (hadOffers != activeOffers.isNotEmpty) {
      panelRevision++;
      passengerOfferPresentationEpoch++;
    }

    passengerOfferPresentationActive = activeOffers.isNotEmpty;
    passengerOfferOverlayRideId = rideId;
    passengerOfferOverlayRide = activeOffers.isNotEmpty && currentData.openRide != null
        ? Map<String, dynamic>.from(currentData.openRide!)
        : null;
    passengerOfferOverlayOffers = activeOffers
        .map((offer) => Map<String, dynamic>.from(offer))
        .toList();

    cachedData = _PassengerStateData(
      service: currentData.service,
      openRide: currentData.openRide,
      activeTrip: currentData.activeTrip,
      activeDelivery: currentData.activeDelivery,
      offers: activeOffers,
      saved: currentData.saved,
      counterpart: currentData.counterpart,
      driverProfile: currentData.driverProfile,
      driverVehicle: currentData.driverVehicle,
      pendingRating: currentData.pendingRating,
      viewedCount: currentData.viewedCount,
      viewers: currentData.viewers,
      nearbyDrivers: currentData.nearbyDrivers,
    );

    ExpressDiagnosticsHub.note(
      activeOffers.isEmpty ? 'OFFER_STATE_CLEARED' : 'OFFER_APPLIED_TO_STATE',
    );

    setState(() {
      homeFuture = Future.value(cachedData!);
    });

    if (activeOffers.isNotEmpty) {
      _ensurePassengerOfferVisible();
    }

    if (hadOffers && activeOffers.isEmpty) {
      _settlePassengerSearchSheetImmediately();
    }

    if (autoAcceptNearest && activeOffers.isNotEmpty) {
      _tryAutoAcceptOffers(activeOffers, currentData.openRide);
    }
  }

  /// Cambiar de un viaje a otro (Varios mototaxis): primero se carga el viaje
  /// elegido y solo entonces se muestra la pantalla principal, para que no
  /// quede pintado el viaje anterior mientras llegan los datos nuevos.
  Future<void> _openFocusedTrip() async {
    loadRevision++; // descarta cargas en vuelo del viaje anterior
    homeRefreshInFlight = false;
    homeRefreshQueued = false;
    _refreshHome();
    try {
      await homeFuture.timeout(const Duration(seconds: 4));
    } catch (_) {
      // Si tarda o falla, se abre igual con lo que haya.
    }
    if (!mounted) return;
    _restorePassengerFlow();
  }

  void _refreshHome() {
    unawaited(_loadExtraTripsFlag());
    if (homeRefreshInFlight) {
      homeRefreshQueued = true;
      return;
    }
    final revision = ++loadRevision;
    homeRefreshInFlight = true;
    final nextFuture = _load(revision);
    setState(() {
      homeFuture = nextFuture;
    });

    // FutureBuilder is the consumer of nextFuture. A separate whenComplete()
    // creates a second Future that can surface the same network error as an
    // unhandled async exception. Consume that secondary path explicitly.
    unawaited(() async {
      try {
        await nextFuture;
        ExpressConnectivityMonitor.instance.recordSuccess('passenger_home');
      } catch (error) {
        ExpressConnectivityMonitor.instance.recordFailure(error);
        // The FutureBuilder keeps the visible error/result semantics.
      } finally {
        if (!mounted) return;
        homeRefreshInFlight = false;
        if (homeRefreshQueued) {
          homeRefreshQueued = false;
          _refreshHome();
        }
      }
    }());
  }

  void _refreshPassengerPendingRating(int revision) {
    if (passengerPendingRatingRefreshFuture != null) return;

    late final Future<void> refreshFuture;
    refreshFuture = () async {
      try {
        final pending = await widget.service.pendingRatingService();
        if (!mounted || revision != loadRevision) return;

        final currentData = cachedData;
        if (currentData == null) return;

        final currentId = currentData.pendingRating?['id']?.toString();
        final nextId = pending?['id']?.toString();
        final currentKind = currentData.pendingRating?['kind']?.toString();
        final nextKind = pending?['kind']?.toString();
        if (currentId == nextId && currentKind == nextKind) return;

        final updated = _PassengerStateData(
          service: currentData.service,
          openRide: currentData.openRide,
          activeTrip: currentData.activeTrip,
          activeDelivery: currentData.activeDelivery,
          offers: currentData.offers,
          saved: currentData.saved,
          counterpart: currentData.counterpart,
          driverProfile: currentData.driverProfile,
          driverVehicle: currentData.driverVehicle,
          pendingRating: pending,
          viewedCount: currentData.viewedCount,
          viewers: currentData.viewers,
          nearbyDrivers: currentData.nearbyDrivers,
        );
        cachedData = updated;
        homeFuture = Future.value(updated);
        setState(() {});
      } finally {
        if (identical(passengerPendingRatingRefreshFuture, refreshFuture)) {
          passengerPendingRatingRefreshFuture = null;
        }
      }
    }();

    passengerPendingRatingRefreshFuture = refreshFuture;
    unawaited(refreshFuture);
  }

  _PassengerStateData? _visiblePassengerData(_PassengerStateData? source) {
    if (source == null) return null;

    var openRide = source.openRide;
    var activeTrip = source.activeTrip;
    var activeDelivery = source.activeDelivery;

    final openRideId = openRide?['id']?.toString();
    if (openRideId != null && locallyCancelledRideIds.contains(openRideId)) {
      openRide = null;
    }

    if (activeTrip != null) {
      final tripId = activeTrip['id']?.toString();
      final rideRequestId = activeTrip['ride_request_id']?.toString() ??
          (activeTrip['ride_requests'] is Map
              ? (activeTrip['ride_requests'] as Map)['id']?.toString()
              : null);
      if ((tripId != null && locallyCancelledTripIds.contains(tripId)) ||
          (rideRequestId != null &&
              locallyCancelledRideIds.contains(rideRequestId))) {
        activeTrip = null;
      }
    }

    final deliveryId = activeDelivery?['id']?.toString();
    if (deliveryId != null &&
        locallyCancelledDeliveryIds.contains(deliveryId)) {
      activeDelivery = null;
    }

    var pendingRating = source.pendingRating;
    final pendingId = pendingRating?['id']?.toString();
    if (pendingId != null && locallyRatedPendingIds.contains(pendingId)) {
      pendingRating = null;
    }

    if (identical(openRide, source.openRide) &&
        identical(activeTrip, source.activeTrip) &&
        identical(activeDelivery, source.activeDelivery) &&
        identical(pendingRating, source.pendingRating)) {
      return source;
    }

    return _PassengerStateData(
      service: source.service,
      openRide: openRide,
      activeTrip: activeTrip,
      activeDelivery: activeDelivery,
      offers: openRide == null ? const [] : source.offers,
      saved: source.saved,
      counterpart:
          activeTrip == null && activeDelivery == null ? null : source.counterpart,
      driverProfile:
          activeTrip == null && activeDelivery == null ? null : source.driverProfile,
      driverVehicle:
          activeTrip == null ? null : source.driverVehicle,
      pendingRating: pendingRating,
      viewedCount: openRide == null ? 0 : source.viewedCount,
      viewers: openRide == null ? const [] : source.viewers,
      nearbyDrivers: source.nearbyDrivers,
    );
  }

  /// Centra [point] en el área del mapa que se ve por encima del panel inferior,
  /// bajo la barra de estado y la cabecera (no en el centro de la pantalla completa).
  void _centerPassengerMap(LatLng point, double zoom) {
    if (!mounted) return;
    final size = MediaQuery.sizeOf(context);
    final occluded = sheetController.isAttached
        ? sheetController.size * size.height
        : _rideChooserSheetFraction(context) * size.height;
    final offset = visibleAreaCenterOffset(
      viewportHeight: size.height,
      topInset: MediaQuery.paddingOf(context).top + 72,
      bottomOccludedHeight: occluded,
    );
    try {
      mapController.move(point, zoom, offset: offset);
    } catch (_) {}
  }

  Map<String, dynamic> _retainNewerPassengerDriverLocation(
    Map<String, dynamic> incoming,
    Map<String, dynamic>? cached, {
    bool preserveCachedLocation = false,
  }) {
    if (cached == null) return incoming;
    final incomingAt = DateTime.tryParse(
      incoming['location_updated_at']?.toString() ?? '',
    )?.toUtc();
    final cachedAt = DateTime.tryParse(
      cached['location_updated_at']?.toString() ?? '',
    )?.toUtc();
    if (!preserveCachedLocation &&
        (incomingAt == null ||
            cachedAt == null ||
            !cachedAt.isAfter(incomingAt))) {
      return incoming;
    }

    return <String, dynamic>{
      ...incoming,
      for (final key in const [
        'latitude',
        'longitude',
        'heading_degrees',
        'location_updated_at',
      ])
        if (cached.containsKey(key)) key: cached[key],
    };
  }

  void _followPassengerActiveTrip(
    String stageKey,
    LatLng driverPoint,
    LatLng target,
  ) {
    final stageChanged = passengerMapTripStageKey != stageKey;
    final now = DateTime.now();
    final lastPoint = passengerLastMapFollowPoint;
    final elapsed = passengerLastMapFollowAt == null
        ? const Duration(days: 1)
        : now.difference(passengerLastMapFollowAt!);
    final movedKm = lastPoint == null
        ? double.infinity
        : (_pickupDistanceKm(
              lastPoint,
              driverPoint.latitude,
              driverPoint.longitude,
            ) ??
            double.infinity);

    // Keep the moving marker in view without continually interrupting map
    // tiles. Si la persona mueve el mapa, se respeta unos segundos.
    final userMovedAt = passengerMapUserMovedAt;
    if (!stageChanged &&
        userMovedAt != null &&
        now.difference(userMovedAt) < _mapUserPause) {
      return;
    }
    if (!stageChanged &&
        (movedKm < .025 || elapsed < const Duration(seconds: 5))) {
      return;
    }

    passengerMapTripStageKey = stageKey;
    passengerLastMapFollowPoint = driverPoint;
    passengerLastMapFollowAt = now;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        mapController.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints([driverPoint, target]),
            padding: const EdgeInsets.fromLTRB(46, 170, 46, 330),
            // Con conductor y pasajero juntos el mapa no se acerca de más:
            // se ve el entorno en vez de un fondo gris sin calles.
            maxZoom: 16.5,
          ),
        );
      } catch (_) {}
    });
  }

  // Botón de centrar durante el viaje: vuelve a encuadrar conductor y destino.
  void _recenterPassengerTrip() {
    setState(() {
      passengerMapUserMovedAt = null;
      passengerMapTripStageKey = null;
      passengerLastMapFollowAt = null;
    });
  }

  void _movePassengerSheet(double size) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !sheetController.isAttached) return;
      sheetController.animateTo(
        size,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _refreshPassengerActiveRoadRoute(
    String tripId,
    String status,
    LatLng driverPoint,
    LatLng target,
  ) {
    final key = tripId + ':' + status + ':' +
        (driverPoint.latitude * 1000).round().toString() + ':' +
        (driverPoint.longitude * 1000).round().toString();
    if (passengerActiveRoadRouteKey == key || passengerActiveRoadRouteLoading) {
      return;
    }
    passengerActiveRoadRouteLoading = true;
    unawaited(() async {
      final points = await _expressRoadRoute(driverPoint, target);
      if (!mounted) return;
      passengerActiveRoadRouteKey = key;
      passengerActiveRoadRouteLoading = false;
      setState(() => passengerActiveRoadRoute = points);
    }());
  }

  void _focusSearchCamera(Map<String, dynamic> ride) {
    final lat = asDouble(ride['pickup_latitude']);
    final lng = asDouble(ride['pickup_longitude']);
    if (lat == null || lng == null) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // During driver search the pickup + radar + nearby vehicles are the
      // important context. Keep them above the compact bottom sheet.
      _centerPassengerMap(LatLng(lat, lng), 14.6);
    });
  }

  /// Márgenes de la cámara. Con la tarjeta asentada se usa su alto real y el
  /// alto real del área del mapa (ambos del controlador de la tarjeta).
  // Margen inferior extra que se suma cuando, ya asentada la tarjeta, la ruta
  // todavía queda pegada a ella (se mide en pantalla y se corrige una vez).
  double _routeFitExtraBottom = 0;

  /// Dónde empieza la tarjeta dentro del mapa (null si aún no se puede medir).
  double? _panelTopInMap() {
    final panelBox =
        _passengerPanelKey.currentContext?.findRenderObject() as RenderBox?;
    final mapBox = context.findRenderObject() as RenderBox?;
    if (panelBox == null ||
        mapBox == null ||
        !panelBox.attached ||
        !panelBox.hasSize ||
        !mapBox.hasSize) {
      return null;
    }
    final top = panelBox.localToGlobal(Offset.zero).dy -
        mapBox.localToGlobal(Offset.zero).dy;
    if (top.isNaN || top <= 0 || top >= mapBox.size.height) return null;
    return top;
  }

  /// Comprueba en pantalla que ningún punto de la ruta queda bajo (o pegado a)
  /// la tarjeta; si ocurre, vuelve a encuadrar con más margen inferior.
  void _ensureRouteAbovePanel(List<LatLng> points) {
    if (!mounted || _routeFitExtraBottom > 0) return;
    final panelTop = _panelTopInMap();
    if (panelTop == null || points.isEmpty) return;
    try {
      final camera = mapController.camera;
      var maxY = double.negativeInfinity;
      for (final point in points) {
        final y = camera.latLngToScreenOffset(point).dy;
        if (y > maxY) maxY = y;
      }
      // 64 px: medio pin (~25) más aire visible sobre la tarjeta.
      final excess = maxY - (panelTop - 64);
      if (excess > 4) {
        _routeFitExtraBottom = excess;
        _fitRouteCamera(refine: false);
      }
    } catch (_) {}
  }

  EdgeInsets _routeFitPaddingNow(double panelFraction, {required bool settled}) {
    var screenHeight = MediaQuery.sizeOf(context).height;
    double? panelHeight;
    if (settled) {
      // Medida directa: dónde empieza la tarjeta dentro del área del mapa.
      final panelBox =
          _passengerPanelKey.currentContext?.findRenderObject() as RenderBox?;
      final mapBox = context.findRenderObject() as RenderBox?;
      if (panelBox != null &&
          mapBox != null &&
          panelBox.attached &&
          panelBox.hasSize &&
          mapBox.hasSize) {
        final mapTop = mapBox.localToGlobal(Offset.zero).dy;
        final panelTop = panelBox.localToGlobal(Offset.zero).dy;
        final covered = expressPanelCoverage(
          mapHeight: mapBox.size.height,
          panelTopInMap: panelTop - mapTop,
        );
        if (covered != null) {
          screenHeight = mapBox.size.height;
          panelHeight = covered;
        }
      }
      if (panelHeight == null && sheetController.isAttached) {
        final size = sheetController.size;
        final pixels = sheetController.pixels;
        if (size > 0 && pixels > 0) {
          screenHeight = pixels / size;
          panelHeight = pixels;
        }
      }
    }
    final base = expressRouteFitPadding(
      screenHeight: screenHeight,
      topSafe: MediaQuery.paddingOf(context).top,
      panelFraction: panelFraction,
      panelHeight: panelHeight,
    );
    if (_routeFitExtraBottom <= 0) return base;
    // Con el margen extra, el superior cede para no dejar la ruta sin mapa.
    final bottom = base.bottom + _routeFitExtraBottom;
    final visible = screenHeight - base.top - bottom;
    final top = visible < 150
        ? (screenHeight - bottom - 150).clamp(56.0, base.top).toDouble()
        : base.top;
    return EdgeInsets.fromLTRB(base.left, top, base.right, bottom);
  }

  void _fitRouteCamera({double panelFraction = .50, bool refine = true}) {
    final from = pickup;
    final to = destination;
    if (from == null || to == null) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final points = roadRoute.length >= 2
          ? roadRoute
          : <LatLng>[
              LatLng(from.latitude, from.longitude),
              LatLng(to.latitude, to.longitude),
            ];

      var minLat = points.first.latitude;
      var maxLat = points.first.latitude;
      var minLng = points.first.longitude;
      var maxLng = points.first.longitude;
      for (final point in points.skip(1)) {
        if (point.latitude < minLat) minLat = point.latitude;
        if (point.latitude > maxLat) maxLat = point.latitude;
        if (point.longitude < minLng) minLng = point.longitude;
        if (point.longitude > maxLng) maxLng = point.longitude;
      }

      mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds(
            LatLng(minLat, minLng),
            LatLng(maxLat, maxLng),
          ),
          // El margen inferior sale del alto real de la tarjeta; el superior
          // deja libre la píldora de demanda sin comerse el mapa visible.
          padding: _routeFitPaddingNow(panelFraction, settled: !refine),
        ),
      );
      // La tarjeta se anima hasta su alto final: una vez asentada se vuelve a
      // centrar con su alto REAL (no el estimado), para que la ruta nunca
      // quede debajo de ella.
      if (refine) {
        _routeFitExtraBottom = 0;
        Future<void>.delayed(const Duration(milliseconds: 420), () {
          if (!mounted) return;
          if (pickup == null || destination == null) return;
          _fitRouteCamera(panelFraction: panelFraction, refine: false);
        });
      } else {
        // Medición final: la ruta debe verse completa por encima de la tarjeta.
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _ensureRouteAbovePanel(points));
      }
    });
  }

  void _reportPassengerFlowState(bool active) {
    if (lastReportedPassengerFlowActive == active) return;
    lastReportedPassengerFlowActive = active;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onFlowStateChanged?.call(active);
    });
  }

  bool _passengerTripNavigationLocked(Map<String, dynamic>? trip) {
    if (trip == null) return false;
    if (extraTripsAllowLeave) return false;
    return const <String>{
      'driver_assigned',
      'driver_arriving',
      'driver_waiting',
      'in_progress',
      'emergency',
    }.contains(trip['status']?.toString());
  }

  void _reportPassengerTripNavigationLock(bool locked) {
    if (lastReportedTripNavigationLock == locked) return;
    lastReportedTripNavigationLock = locked;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onTripNavigationLockChanged?.call(locked);
    });
  }

  void _backFromPassengerSetup() {
    // El inicio muestra solo tu ubicación en tiempo real: al volver atrás se
    // descarta cualquier origen elegido a mano o precargado (Repetir viaje).
    final point = current;
    setState(() {
      passengerFlowMinimized = _composingExtraTrip;
      destination = null;
      routeConfirmed = false;
      scheduledFor = null;
      serviceType = _homeRideType;
      routeDistanceKm = null;
      routeDurationMinutes = null;
      roadRoute = const [];
      fareManuallyEdited = false;
      fareQuote = const <String, dynamic>{};
      ++fareQuoteEpoch;
      quoting = false;
      _offerChosenByUser = false;
      _pickupFromGps = point != null;
      pickup = point == null
          ? null
          : PickedLocation(
              label: 'Mi ubicación actual',
              latitude: point.latitude,
              longitude: point.longitude,
            );
    });
    _movePassengerSheet(.42);
    if (point != null) {
      passengerMapZoom = 14.6;
      _centerPassengerMap(point, passengerMapZoom);
    }

    // Si el origen era GPS, actualizamos el punto para el siguiente viaje.
    // Un origen manual ya salió arriba y se conserva al volver al mapa.
    unawaited(_locate(resetPickupToGps: true));
  }

  void _backFromPassengerFlow() {
    if (_passengerTripNavigationLocked(cachedData?.activeTrip)) {
      _reportPassengerTripNavigationLock(true);
      return;
    }
    final hasBackendFlow = creating ||
        cachedData?.openRide != null ||
        cachedData?.activeTrip != null ||
        cachedData?.activeDelivery != null ||
        passengerLiveOfferRide != null ||
        passengerOfferOverlayRide != null;
    if (!hasBackendFlow) {
      _backFromPassengerSetup();
      return;
    }
    setState(() => passengerFlowMinimized = true);
    _reportPassengerFlowState(false);
    if (_composingExtraTrip) {
      // Vuelve el encuadre del mapa a la ubicación del pasajero.
      passengerMapZoom = 14.6;
      unawaited(_locate(resetPickupToGps: true));
    }
  }

  /// «Varios mototaxis»: con un viaje en curso, pedir otro desde el inicio no
  /// debe devolver la pantalla al viaje anterior.
  bool get _composingExtraTrip =>
      extraTripsAllowLeave &&
      (cachedData?.activeTrip != null || cachedData?.openRide != null);

  void _restorePassengerFlow() {
    setState(() => passengerFlowMinimized = false);
  }

  // Sigue el GPS local sin consultar el backend ni sobrescribir un origen manual.
  void _startPassengerMapFollow() {
    passengerCompassSubscription?.cancel();
    passengerCompassSubscription = deviceCompassHeading().listen((degrees) {
      if (!mounted) return;
      setState(() => passengerCompassDegrees = degrees);
    }, onError: (_) {});
    passengerMapPositionSubscription?.cancel();
    passengerMapPositionSubscription = locationService
        .positionStream(highFrequency: false)
        .listen((position) {
      if (!mounted || locating || !position.latitude.isFinite ||
          !position.longitude.isFinite) return;
      final point = LatLng(position.latitude, position.longitude);
      final now = DateTime.now();
      final elapsed = lastPassengerCameraMoveAt == null
          ? const Duration(minutes: 1)
          : now.difference(lastPassengerCameraMoveAt!);
      final old = current;
      final meters = old == null ? double.infinity :
          locationService.distanceMeters(
            fromLatitude: old.latitude,
            fromLongitude: old.longitude,
            toLatitude: point.latitude,
            toLongitude: point.longitude,
          );
      current = point;
      _nearby.updatePosition(point);
      // «Cerca de ti» y el origen automático siguen a la persona.
      if (_pickupFromGps && destination == null && !routeConfirmed) {
        pickup = PickedLocation(
          label: 'Mi ubicación actual',
          latitude: point.latitude,
          longitude: point.longitude,
        );
      }
      final hasRoute = cachedData?.activeTrip != null ||
          cachedData?.activeDelivery != null ||
          cachedData?.openRide != null || destination != null;
      if (!hasRoute && _pickupFromGps &&
          elapsed >= const Duration(seconds: 2) &&
          (meters >= 12 || elapsed >= const Duration(seconds: 12))) {
        lastPassengerCameraMoveAt = now;
        _centerPassengerMap(point, passengerMapZoom);
      }
    }, onError: (_) {});
  }

  Future<void> _locate({bool resetPickupToGps = false}) async {
    if (locating) return;
    setState(() => locating = true);

    LatLng? cachedPoint;
    try {
      // Paint the map immediately from the last local fix. This never calls
      // the backend and avoids a blank/blocked first frame while GPS warms up.
      if (!resetPickupToGps) {
        final cached = await locationService.cachedPosition(
          maxAge: ExpressLocationService.persistentFallbackMaxAge,
        );
        if (cached != null && mounted) {
          cachedPoint = LatLng(cached.latitude, cached.longitude);
          final shouldResetPickup = pickup == null || _pickupFromGps;
          _nearby.updatePosition(cachedPoint);
          setState(() {
            current = cachedPoint;
            if (shouldResetPickup) {
              _pickupFromGps = true;
              pickup = PickedLocation(
                label: 'Mi ubicación actual',
                latitude: cached.latitude,
                longitude: cached.longitude,
              );
            }
          });
          if (shouldResetPickup) {
            passengerMapZoom = 14.6;
            final cam = mapController.camera;
            final alreadyThere = (cam.center.latitude - cachedPoint.latitude)
                        .abs() <
                    0.0001 &&
                (cam.center.longitude - cachedPoint.longitude).abs() < 0.0001 &&
                (cam.zoom - passengerMapZoom).abs() < 0.01;
            if (!alreadyThere) mapController.move(cachedPoint, passengerMapZoom);
          }

          // Even with an initialZone, resolve the currency/services once from
          // this cached pickup coordinate. The initial landing can be an old
          // Bolivia snapshot while the passenger is already in Iquique.
          // Run in the background: show the map immediately, without waiting
          // for a network round-trip before requesting fresh GPS.
          final servicePoint = pickup;
          unawaited(_loadRideServices(
            latitude: servicePoint?.latitude ?? cached.latitude,
            longitude: servicePoint?.longitude ?? cached.longitude,
          ));
        }
      }

      // A visible map deserves a precise fresh fix. It runs after the cached
      // point is already on screen, so precision no longer blocks the UI.
      final position = await locationService.currentPosition(
        allowCachedFallback: false,
      );
      final point = LatLng(position.latitude, position.longitude);
      if (!mounted) return;

      final movedMeters = cachedPoint == null
          ? double.infinity
          : locationService.distanceMeters(
              fromLatitude: cachedPoint.latitude,
              fromLongitude: cachedPoint.longitude,
              toLatitude: position.latitude,
              toLongitude: position.longitude,
            );
      // The startup cache can be from another place. While the origin is still
      // the automatic GPS point, the fresh fix replaces it.
      final previousPickup = pickup;
      final shouldResetPickup =
          resetPickupToGps || pickup == null || _pickupFromGps;
      _nearby.updatePosition(point);
      setState(() {
        current = point;
        if (shouldResetPickup) {
          _pickupFromGps = true;
          pickup = PickedLocation(
            label: 'Mi ubicación actual',
            latitude: position.latitude,
            longitude: position.longitude,
          );
        }
      });

      if (shouldResetPickup) {
        passengerMapZoom = 14.6;
        _centerPassengerMap(point, passengerMapZoom);
      }

      // Do not re-query zone/services for tiny GPS corrections.
      if (resetPickupToGps ||
          activeZone == null ||
          cachedPoint == null ||
          movedMeters >= 200) {
        final servicePoint = pickup;
        await _loadRideServices(
          latitude: servicePoint?.latitude ?? position.latitude,
          longitude: servicePoint?.longitude ?? position.longitude,
        );
      }

      // Si el usuario pulsa el botón de centrar después de haber elegido un
      // origen manual, el GPS vuelve a ser el origen del viaje y la ruta se
      // recalcula con ese punto real.
      final pickupMoved = shouldResetPickup &&
          (previousPickup == null ||
              previousPickup.latitude != position.latitude ||
              previousPickup.longitude != position.longitude);
      if ((resetPickupToGps || pickupMoved) && destination != null) {
        routeConfirmed ? await _fitRoute() : await _openRoute();
      }

      // La primera carga ocurre antes de resolver el GPS. Refrescamos en
      // cuanto ya conocemos la posición para poblar los vehículos cercanos.
      _refreshHome();
    } catch (_) {
      // El mapa conserva la última ubicación local aunque el GPS fresco falle.
      if (mounted && current == null) {
        _nearby.updatePosition(null, denied: true);
      }
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  /// País en el que opera el pasajero, para que el buscador de direcciones no
  /// muestre lugares de otros países. Si no se puede leer, no filtra.
  Future<String?> _passengerCountryCode() async {
    try {
      final context = await widget.service.currentOperatingContext();
      final code = context['country_code']?.toString().trim().toUpperCase() ?? '';
      return code.isEmpty ? null : code;
    } catch (_) {
      return null;
    }
  }

  /// Zona de servicio donde está el pasajero. El buscador solo muestra lugares
  /// dentro de su radio. Si no se puede leer, no filtra por zona.
  Future<({LatLng center, double radiusKm})?> _passengerSearchZone() async {
    try {
      final anchor = current ??
          (pickup == null ? null : LatLng(pickup!.latitude, pickup!.longitude));
      if (anchor == null) return null;
      final context = await widget.service.zoneContext(
        latitude: anchor.latitude,
        longitude: anchor.longitude,
        persistZone: false,
      );
      final zone = context['zone'];
      if (zone is! Map) return null;
      final lat = double.tryParse(zone['center_latitude']?.toString() ?? '');
      final lng = double.tryParse(zone['center_longitude']?.toString() ?? '');
      final radius = double.tryParse(zone['radius_km']?.toString() ?? '');
      if (lat == null || lng == null || radius == null || radius <= 0) {
        return null;
      }
      return (center: LatLng(lat, lng), radiusKm: radius);
    } catch (_) {
      return null;
    }
  }

  /// Resuelve la calle del punto GPS para mostrarla en «Confirma tu ruta».
  void _ensurePickupGpsAddress() {
    final p = pickup;
    if (!_pickupFromGps || p == null) return;
    final key = '${p.latitude.toStringAsFixed(4)},${p.longitude.toStringAsFixed(4)}';
    if (_pickupGpsAddressKey == key) return;
    _pickupGpsAddressKey = key;
    _pickupGpsAddress = null;
    unawaited(() async {
      final address = await _expressReverseGeocodeAddress(
        LatLng(p.latitude, p.longitude),
      );
      if (!mounted || _pickupGpsAddressKey != key) return;
      final clean = address?.trim();
      if (clean == null || clean.isEmpty) return;
      setState(() => _pickupGpsAddress = clean);
    }());
  }

  Future<void> _pickPickup() async {
    if (locating) return;
    final countryCode = await _passengerCountryCode();
    final searchZone = await _passengerSearchZone();
    if (!mounted) return;
    final result = await Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          countryCode: countryCode,
          zoneCenter: searchZone?.center,
          zoneRadiusKm: searchZone?.radiusKm,
          title: 'Seleccionar origen',
          initialLabel: pickup?.label,
          initialLatitude: pickup?.latitude,
          initialLongitude: pickup?.longitude,
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _pickupFromGps = false;
      pickup = result;
      routeConfirmed = false;
    });
    await _loadRideServices(
      latitude: result.latitude,
      longitude: result.longitude,
    );
  }

  /// Elegir a dónde ir. Con [openPlan] se abre directo la hoja para escribir
  /// (caja de ruta de «Tu ruta»).
  Future<void> _pickDestination({LocationPlanField? openPlan}) async {
    // Mientras se carga la primera ubicación no se abre el selector: evita una
    // pantalla vacía porque el origen todavía no existe.
    if (locating && pickup == null) return;
    final countryCode = await _passengerCountryCode();
    final searchZone = await _passengerSearchZone();
    if (!mounted) return;
    final previousPickup = pickup;
    final previousDestination = destination;
    final wasConfirmed = routeConfirmed;
    var originChanged = false;
    final result = await Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          countryCode: countryCode,
          zoneCenter: searchZone?.center,
          zoneRadiusKm: searchZone?.radiusKm,
          title: serviceType == 'delivery'
              ? 'Dirección de entrega'
              : '¿A dónde vas?',
          parcel: serviceType == 'delivery',
          planOrigin: pickup,
          planOriginLabel: _pickupFromGps ? _pickupGpsAddress : null,
          openPlan: openPlan,
          onPlanOrigin: (origin) {
            originChanged = true;
            _pickupFromGps = false;
            pickup = origin;
          },
          nearby: serviceType == 'delivery' ? null : _nearby,
          initialLabel: destination?.label,
          initialLatitude: destination?.latitude,
          initialLongitude: destination?.longitude,
          forbiddenLatitude: pickup?.latitude,
          forbiddenLongitude: pickup?.longitude,
          forbiddenMessage:
              'No puedes usar la misma ubicación como origen y destino. Selecciona otra ubicación.',
        ),
      ),
    );
    if (!mounted) return;
    if (result == null && !(originChanged && destination != null)) {
      // Se cerró sin elegir: el inicio vuelve a ser el de un viaje.
      _pendingCoupon = null;
      if (destination == null && serviceType != _homeRideType) {
        _setServiceType(_homeRideType, force: true);
      }
      return;
    }
    setState(() {
      passengerFlowMinimized = _composingExtraTrip;
      if (result != null) destination = result;
      routeConfirmed = false;
    });
    if (originChanged) {
      await _loadRideServices(
        latitude: pickup!.latitude,
        longitude: pickup!.longitude,
      );
      if (!mounted) return;
    }
    await _openRoute(
      fallbackPickup: wasConfirmed ? previousPickup : null,
      fallbackDestination: wasConfirmed ? previousDestination : null,
    );
  }

  /// Servicio con el que abre el buscador del inicio.
  String get _homeRideType =>
      widget.homeServices.contains('ride') ||
              !widget.homeServices.contains('delivery')
          ? 'ride'
          : 'delivery';

  bool _openingRoute = false;

  /// Caja de ruta: abre la hoja para escribir con el origen seleccionado.
  String _routeOriginLabel() {
    final origin = pickup;
    if (origin == null) return 'Elige el origen';
    final address = _pickupFromGps ? _pickupGpsAddress?.trim() : null;
    return address == null || address.isEmpty ? origin.label : address;
  }

  void _editRoute() =>
      unawaited(_pickDestination(openPlan: LocationPlanField.origin));

  /// Del destino se pasa directo a «Tu ruta y pedir», con las mismas
  /// comprobaciones de cobertura y seguridad de siempre. Si no se puede seguir,
  /// vuelve a la ruta anterior (si había) o al inicio.
  Future<void> _openRoute({
    PickedLocation? fallbackPickup,
    PickedLocation? fallbackDestination,
  }) async {
    if (_openingRoute) return;
    setState(() => _openingRoute = true);
    try {
      if (pickup == null) {
        await _pickPickup();
        if (!mounted) return;
      }
      if (pickup != null && destination != null) {
        await _fitRoute();
        if (!mounted) return;
        await _confirmRoute();
      }
      if (!mounted || routeConfirmed || destination == null) return;
      if (fallbackPickup != null && fallbackDestination != null) {
        setState(() {
          pickup = fallbackPickup;
          destination = fallbackDestination;
          routeConfirmed = true;
          quoting = true;
        });
        await _fitRoute();
      } else {
        _backFromPassengerSetup();
      }
    } finally {
      _openingRoute = false;
      if (mounted) setState(() {});
    }
  }

  // ---- Inicio ----

  late final NearbyDriversController _nearby = NearbyDriversController(
    fetch: (at) => widget.service.nearbyOnlineDriverMarkers(
      latitude: at.latitude,
      longitude: at.longitude,
      radiusKm: asDouble(runtimeSettings['max_driver_request_radius_km']) ?? 10,
    ),
  );
  Map<String, dynamic>? _recentRide;

  /// Último destino distinto de Casa y Trabajo.
  Future<void> _loadRecentPlace() async {
    try {
      final rides = await widget.service.myRideRequests(limit: 10);
      if (!mounted) return;
      final saved = cachedData?.saved ?? const <Map<String, dynamic>>[];
      final known = {
        for (final name in const ['casa', 'trabajo'])
          passengerSavedPlace(saved, name)?['address']?.toString(),
      };
      for (final ride in rides) {
        final address = ride['destination_address']?.toString().trim() ?? '';
        if (ride['service_mode'] == 'parcel' ||
            isExpressPlaceholderAddress(address) ||
            known.contains(address) ||
            asDouble(ride['destination_latitude']) == null ||
            asDouble(ride['destination_longitude']) == null) {
          continue;
        }
        setState(() => _recentRide = ride);
        return;
      }
    } catch (_) {
      // Sin historial no hay fila de reciente.
    }
  }

  void _openService(String key) {
    if (key != 'ride' && key != 'delivery') {
      widget.onOpenMarketService?.call(key);
      return;
    }
    if (serviceType != key) _setServiceType(key);
    if (serviceType != key) return;
    unawaited(_pickDestination());
  }

  Future<void> _chooseHomeSchedule() async {
    if (runtimeSettings['scheduled_rides_enabled'] == false) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content:
            Text('Los viajes programados están desactivados temporalmente.'),
      ));
      return;
    }
    final choice =
        await showPassengerScheduleSheet(context, selected: scheduledFor);
    if (choice == null || !mounted) return;
    setState(() => scheduledFor = choice.when);
    unawaited(_refreshScheduledFixedPrice());
    if (choice.when != null) _openService(_homeRideType);
  }

  List<PassengerHomePlace> _homePlaces(List<Map<String, dynamic>> saved) {
    PassengerHomePlace fixed(String key, String name, IconData icon) {
      final row = passengerSavedPlace(saved, key);
      return PassengerHomePlace(
        icon: icon,
        name: name,
        address: row?['address']?.toString() ?? 'Agregar',
        onTap:
            row == null ? widget.onSavedPlaces : () => _applySavedPlace(row),
      );
    }

    final recent = _recentRide;
    final parts = (recent?['destination_address']?.toString() ?? '').split(',');
    return [
      fixed('casa', 'Casa', Icons.home_outlined),
      fixed('trabajo', 'Trabajo', Icons.work_outline_rounded),
      if (recent != null)
        PassengerHomePlace(
          icon: Icons.history_rounded,
          name: parts.first.trim(),
          address: parts.length > 1
              ? parts.skip(1).join(',').trim()
              : 'Destino reciente',
          onTap: () => _applySavedPlace({
            'address': recent['destination_address'],
            'latitude': recent['destination_latitude'],
            'longitude': recent['destination_longitude'],
          }),
        ),
    ];
  }

  Widget _buildHome(_PassengerStateData? data, Widget? activeCard) {
    final zoneId = activeZone?['id']?.toString();
    final motos = rideServices.any((s) =>
        s['coming_soon'] != true && s['vehicle_type'] == 'motorcycle');
    final autos = rideServices.any((s) =>
        s['coming_soon'] != true && s['vehicle_type'] != 'motorcycle');
    final pending = data?.pendingRating;
    Widget gap(Widget child) =>
        Padding(padding: const EdgeInsets.only(top: 12), child: child);
    return PassengerHomeView(
      bell: widget.bell,
      whenLabel: passengerScheduleShortLabel(scheduledFor),
      onWhen: () => unawaited(_chooseHomeSchedule()),
      onSearch: () => _openService(_homeRideType),
      places: _homePlaces(data?.saved ?? const []),
      services: widget.homeServices,
      onService: _openService,
      artBuilder: (key) => PassengerCategoryArt(
        serviceKey: key,
        rideVehicles: [if (motos || !autos) 'moto', if (autos) 'car'],
      ),
      nearby: NearbyCard(
        controller: _nearby,
        fallbackCenter: _bootCenter ?? expressFallback,
        onOpen: () => _openService(_homeRideType),
        onAskLocation: () => unawaited(_locate(resetPickupToGps: true)),
      ),
      notices: [
        if (activeCard != null) gap(activeCard),
        if (pending != null && activeCard == null) ...[
          gap(_PendingRatingCard(
            pending: pending,
            onTap: () => _ratePending(pending),
            counterpartLabel: 'conductor',
          )),
          PassengerAdSlot(
            service: widget.service,
            zoneId: zoneId,
            placement: 'taxi_complete',
          ),
        ],
        RainNoticeBanner(
          position: current,
          margin: const EdgeInsets.only(top: 12),
        ),
        PassengerAdSlot(
          service: widget.service,
          zoneId: zoneId,
          placement: 'taxi_home_top',
          compact: true,
        ),
      ],
      footer: [
        if (widget.homeServices.contains('ride'))
          _LoyaltyHomeBar(
            onOpenBenefits: widget.onOpenBenefits,
            onFreeTrip: (code) {
              _pendingCoupon = code;
              _openService('ride');
            },
          ),
        PassengerAdSlot(
          service: widget.service,
          zoneId: zoneId,
          placement: 'map_home',
        ),
      ],
    );
  }

  Future<void> _fitRoute() async {
    final a = pickup;
    final b = destination;
    if (a == null || b == null) {
      if (mounted) {
        setState(() {
          roadRoute = const [];
          routeDistanceKm = null;
          routeDurationMinutes = null;
        });
      }
      return;
    }

    final from = LatLng(a.latitude, a.longitude);
    final to = LatLng(b.latitude, b.longitude);

    _fitRouteCamera(
      panelFraction: _routeConfirmationSheetFraction(context),
    );

    final directMeters = const Distance().as(
      LengthUnit.Meter,
      from,
      to,
    );
    final fallbackKm = directMeters / 1000;
    final fallbackMinutes =
        (fallbackKm / 30 * 60).clamp(1, 240).round();

    setState(() {
      routing = true;
      fareManuallyEdited = false;
      routeDistanceKm = fallbackKm;
      routeDurationMinutes = fallbackMinutes;
      roadRoute = const <LatLng>[];
    });

    try {
      final route = await ExpressMapProvider.drivingRoute(
        from: from,
        to: to,
      );

      if (mounted) {
        setState(() {
          roadRoute = route.provider == 'direct' || route.points.length < 2
              ? const <LatLng>[]
              : route.points;
          if (route.distanceMeters != null) {
            routeDistanceKm = route.distanceMeters! / 1000;
          }
          if (route.durationSeconds != null) {
            routeDurationMinutes =
                (route.durationSeconds! / 60).clamp(1, 1440).round();
          }
        });
      }

      _fitRouteCamera(
        panelFraction: routeConfirmed
            ? _rideChooserSheetFraction(context)
            : _routeConfirmationSheetFraction(context),
      );
    } catch (_) {
      // Keep the fare estimate but do not draw a misleading straight route.
    } finally {
      if (mounted) {
        setState(() => routing = false);
        if (routeConfirmed) {
          await _refreshFareQuote();
        }
      }
    }
  }

  bool _confirmRouteInFlight = false;

  Future<void> _confirmRoute() async {
    // Un doble toque en "Confirmar" no debe iniciar dos flujos: `routing` solo
    // se activa dentro de _fitRoute, después de las consultas de cobertura.
    if (_confirmRouteInFlight) return;
    _confirmRouteInFlight = true;
    try {
      await _confirmRouteBody();
    } finally {
      _confirmRouteInFlight = false;
    }
  }

  Future<void> _confirmRouteBody() async {
    final from = pickup;
    final to = destination;
    if (from == null || to == null || routing) return;

    try {
      final policies = await Future.wait([
        widget.service.geoPolicy(
          latitude: from.latitude,
          longitude: from.longitude,
          audience: 'passenger',
        ),
        widget.service.geoPolicy(
          latitude: to.latitude,
          longitude: to.longitude,
          audience: 'passenger',
        ),
      ]).timeout(const Duration(seconds: 4));

      if (!mounted) return;

      final pickupPolicy = policies[0];
      final destinationPolicy = policies[1];
      final pickupOutside = pickupPolicy['coverage_enforced'] == true &&
          pickupPolicy['inside_coverage'] == false;
      final destinationOutside =
          destinationPolicy['coverage_enforced'] == true &&
              destinationPolicy['inside_coverage'] == false;

      if (pickupOutside || destinationOutside) {
        final point = pickupOutside ? 'origen' : 'destino';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'El $point está fuera de la zona de cobertura configurada por Express.',
            ),
          ),
        );
        return;
      }

      List<Map<String, dynamic>> zones(Object? raw) {
        if (raw is! List) return const <Map<String, dynamic>>[];
        return raw
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
      }

      final warnings = <Map<String, dynamic>>[
        ...zones(pickupPolicy['security_zones']).map(
          (row) => <String, dynamic>{...row, 'route_point': 'Origen'},
        ),
        ...zones(destinationPolicy['security_zones']).map(
          (row) => <String, dynamic>{...row, 'route_point': 'Destino'},
        ),
      ];

      if (warnings.isNotEmpty) {
        final continueTrip = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                icon: const Icon(
                  Icons.health_and_safety_outlined,
                  color: Color(0xFFF79009),
                  size: 34,
                ),
                title: const Text('Aviso de seguridad'),
                content: SizedBox(
                  width: 460,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Uno de los puntos del recorrido requiere especial precaución.',
                      ),
                      const SizedBox(height: 12),
                      for (final warning in warnings)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 7),
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF7E8),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFFF7D9A5),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (warning['route_point'] ?? '').toString() +
                                    ' · ' +
                                    (warning['name'] ?? 'Zona de precaución')
                                        .toString(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              if (warning['message']?.toString().trim().isNotEmpty ==
                                  true) ...[
                                const SizedBox(height: 3),
                                Text(
                                  warning['message'].toString(),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('Cambiar ruta'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('Continuar'),
                  ),
                ],
              ),
            ) ??
            false;
        if (!continueTrip || !mounted) return;
      }
    } catch (_) {
      // Si la política geográfica no responde, no bloqueamos al usuario.
      // El mapa/radio existentes permanecen como respaldo.
    }

    setState(() {
      routeConfirmed = true;
      // First-frame fare=5 is not a valid Chile quote. Keep the chooser
      // pending until the backend returns the fare for these coordinates.
      quoting = true;
      fareQuote = const <String, dynamic>{};
      fareManuallyEdited = false;
    });
    final chooserFraction = _rideChooserSheetFraction(context);
    _movePassengerSheet(chooserFraction);
    _fitRouteCamera(panelFraction: chooserFraction);
    await _refreshFareQuote();
  }

  /// Usa un lugar guardado o reciente como destino y pasa directo al precio.
  void _applySavedPlace(Map<String, dynamic> row) {
    final lat = asDouble(row['latitude']);
    final lng = asDouble(row['longitude']);
    if (lat == null || lng == null || _openingRoute) return;
    if (serviceType != _homeRideType) {
      _setServiceType(_homeRideType, force: true);
    }
    setState(() {
      passengerFlowMinimized = _composingExtraTrip;
      destination = PickedLocation(
        label: row['address']?.toString() ??
            row['label']?.toString() ??
            'Destino',
        latitude: lat,
        longitude: lng,
      );
      routeConfirmed = false;
    });
    unawaited(_openRoute());
  }

  bool get _bothPrices =>
      fareQuote['price_mode']?.toString() == 'both' && fixedQuote.isNotEmpty;

  /// Los cupones son solo para precio fijo (orden del propietario, 2026-12-22):
  /// si el servicio solo tiene precio ofertado no hay cupones.
  bool get _couponAllowed =>
      _bothPrices || fareQuote['price_mode']?.toString() == 'fixed';

  bool get _fixedChosen =>
      fareQuote['price_mode']?.toString() == 'fixed' ||
      (_bothPrices && priceChoice == 'fixed') ||
      (payment == 'wallet' && walletFixedPrice && serviceType != 'delivery') ||
      (scheduledFor != null && scheduledFixedPrice && serviceType != 'delivery');

  /// Un viaje programado va con precio fijo si la zona lo tiene encendido: así el conductor lo acepta
  /// y queda asignado sin que el pasajero tenga que elegir una oferta. La tarifa vuelve a la base.
  Future<void> _refreshScheduledFixedPrice() async {
    if (scheduledFor == null || serviceType == 'delivery') {
      if (scheduledFixedPrice && mounted) setState(() => scheduledFixedPrice = false);
      return;
    }
    var fixed = false;
    try {
      fixed = await widget.service
          .scheduledFixedPriceEnabled(zoneId: activeZone?['id']?.toString())
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
    if (!mounted || scheduledFor == null) return;
    setState(() {
      scheduledFixedPrice = fixed;
      if (fixed) {
        fareManuallyEdited = false;
        final base = _bothPrices ? _fixedAmount() : _offerAmount();
        if (base != null && base > 0) fare = base;
      }
    });
  }

  /// Con billetera el viaje es de precio fijo si la zona lo tiene encendido: se consulta al servidor
  /// y la tarifa vuelve a la base (sin −/+).
  Future<void> _refreshWalletFixedPrice() async {
    final service = widget.service;
    if (payment != 'wallet' || serviceType == 'delivery') {
      if (walletFixedPrice && mounted) setState(() => walletFixedPrice = false);
      return;
    }
    var fixed = false;
    try {
      final status = await service
          .passengerWalletBalance(fare, zoneId: activeZone?['id']?.toString())
          .timeout(const Duration(seconds: 4));
      fixed = status['fixed_price'] == true;
    } catch (_) {}
    if (!mounted || payment != 'wallet') return;
    setState(() {
      walletFixedPrice = fixed;
      if (fixed) {
        fareManuallyEdited = false;
        final base = _bothPrices ? _fixedAmount() : _offerAmount();
        if (base != null && base > 0) fare = base;
      }
    });
  }

  double? _fixedAmount() =>
      asDouble(fixedQuote['minimum_allowed_fare']) ??
      asDouble(fixedQuote['recommended_fare']) ??
      asDouble(fixedQuote['amount']);

  double? _offerAmount() =>
      asDouble(fareQuote['minimum_allowed_fare']) ??
      asDouble(fareQuote['recommended_fare']) ??
      asDouble(fareQuote['amount']);

  /// Tarifa sobre la que descuenta un cupón: siempre la del precio fijo.
  double? _couponBaseFare() => _bothPrices
      ? _fixedAmount()
      : asDouble(fareQuote['minimum_allowed_fare']);

  /// El pasajero tocó «Tú eliges tu precio»: el cupón automático no lo saca de ahí.
  bool _offerChosenByUser = false;

  /// Con los dos precios a la vista el cupón vale solo para el precio fijo.
  bool get _couponOnHold =>
      _bothPrices && priceChoice == 'offer' && !_fixedChosen;

  void _choosePriceMode(String mode) {
    if (mode == priceChoice) return;
    setState(() {
      _offerChosenByUser = mode == 'offer';
      priceChoice = mode;
      fareManuallyEdited = false;
      final next = mode == 'fixed' ? _fixedAmount() : _offerAmount();
      if (next != null && next > 0) fare = next;
    });
    if (mode == 'fixed' && serviceType != 'delivery') {
      final code = benefitCoupon.text.trim();
      if (code.isEmpty) {
        unawaited(_tryAutoFirstTripCoupon());
      } else if (benefitCouponFare != fare) {
        unawaited(_validateBenefitCoupon(code, announce: false));
      }
    }
  }

  Future<void> _loadOtherServiceFares(
    int epoch,
    double distance,
    int duration,
    PickedLocation? origin,
  ) async {
    final keys = <String>[
      for (final service in rideServices)
        if (service['service_key'] != null &&
            service['service_key'].toString() != category &&
            service['service_key'].toString() != 'parcel' &&
            service['service_key'].toString() != 'delivery' &&
            service['enabled'] != false &&
            service['passenger_visible'] != false)
          service['service_key'].toString(),
    ];
    final found = <String, double>{};
    await Future.wait(keys.map((key) async {
      try {
        final quote = origin == null
            ? await widget.service.quoteFare(
                serviceKey: key,
                distanceKm: distance,
                durationMinutes: duration,
                previewDemand: expressPreviewDemandMode,
              )
            : await widget.service.quoteServiceFareForLocation(
                serviceKey: key,
                distanceKm: distance,
                durationMinutes: duration,
                latitude: origin.latitude,
                longitude: origin.longitude,
                destinationLatitude: destination?.latitude,
                destinationLongitude: destination?.longitude,
                scheduledFor: scheduledFor,
              );
        if (!passengerRideFareIsReady(quote)) return;
        final amount = asDouble(quote['recommended_fare']) ??
            asDouble(quote['minimum_allowed_fare']) ??
            asDouble(quote['amount']);
        if (amount != null && amount > 0) found[key] = amount;
      } catch (_) {}
    }));
    if (!mounted || epoch != fareQuoteEpoch) return;
    setState(() => serviceFares = found);
  }

  Future<void> _refreshFareQuote() async {
    final distance = routeDistanceKm;
    final duration = routeDurationMinutes;
    final origin = pickup;
    final serviceKey = category;
    if (destination == null || distance == null || duration == null) return;

    final oldCurrency = fareQuote['currency']?.toString().toUpperCase();
    final requestEpoch = ++fareQuoteEpoch;
    setState(() {
      quoting = true;
      // Do not display old fare/currency during a new server calculation.
      fareQuote = const <String, dynamic>{};
      serviceFares = const <String, double>{};
    });
    try {
      // Envíos: usan su propia tarifa («parcel») y no la del vehículo, para no
      // mezclar precios con los viajes. Si la zona no tiene tarifa de envíos,
      // se usa la del vehículo como hasta ahora.
      Future<Map<String, dynamic>> quoteWith(String key) => origin == null
          ? widget.service.quoteFare(
              serviceKey: key,
              distanceKm: distance,
              durationMinutes: duration,
              previewDemand: expressPreviewDemandMode,
            )
          : widget.service.quoteServiceFareForLocation(
              serviceKey: key,
              distanceKm: distance,
              durationMinutes: duration,
              latitude: origin.latitude,
              longitude: origin.longitude,
              destinationLatitude: destination?.latitude,
              destinationLongitude: destination?.longitude,
              scheduledFor: scheduledFor,
            );
      var quoteKey = serviceKey;
      Map<String, dynamic> quote;
      if (serviceType == 'delivery') {
        // Cada vehículo de envío (moto, auto, carga) tiene su propia tarifa;
        // el servidor usa la general de Envíos si ese vehículo no tiene una.
        final parcelKey = (parcelKind == null || parcelKind!.isEmpty)
            ? 'parcel'
            : 'parcel_$parcelKind';
        try {
          quote = await quoteWith(parcelKey);
          if (!passengerRideFareIsReady(quote)) {
            quote = await quoteWith(serviceKey);
          } else {
            quoteKey = parcelKey;
          }
        } catch (_) {
          quote = await quoteWith(serviceKey);
        }
      } else {
        quote = await quoteWith(serviceKey);
      }

      var altQuote = const <String, dynamic>{};
      if (origin != null && quote['price_mode']?.toString() == 'both') {
        try {
          altQuote = await widget.service.quoteServiceFareForLocation(
            serviceKey: quoteKey,
            distanceKm: distance,
            durationMinutes: duration,
            latitude: origin.latitude,
            longitude: origin.longitude,
            destinationLatitude: destination?.latitude,
            destinationLongitude: destination?.longitude,
            scheduledFor: scheduledFor,
            priceMode: 'fixed',
          );
        } catch (_) {
          altQuote = const <String, dynamic>{};
        }
        if (!passengerRideFareIsReady(altQuote)) {
          altQuote = const <String, dynamic>{};
        }
      }

      if (!mounted || requestEpoch != fareQuoteEpoch ||
          !routeConfirmed || category != serviceKey) return;
      final recommended = asDouble(quote['minimum_allowed_fare']) ??
          asDouble(quote['recommended_fare']) ??
          asDouble(quote['amount']);
      if (!passengerRideFareIsReady(quote) ||
          recommended == null || recommended <= 0) {
        return; // Show retry, never expose the default 5 as a valid quote.
      }

      setState(() {
        fareQuote = Map<String, dynamic>.from(quote);
        fixedQuote = Map<String, dynamic>.from(altQuote);
        if (altQuote.isEmpty) priceChoice = 'offer';
        // An offer edited in BOB must not be carried into a CLP trip.
        if (oldCurrency != null &&
            oldCurrency != quote['currency']?.toString().toUpperCase()) {
          fareManuallyEdited = false;
        }
        if (!fareManuallyEdited || fare.toDouble() < recommended) {
          fare = recommended;
        }
        if (altQuote.isNotEmpty && _fixedChosen) {
          fare = _fixedAmount() ?? fare;
        }
      });
      if (serviceType != 'delivery') {
        unawaited(_loadOtherServiceFares(requestEpoch, distance, duration, origin));
      }
      // Si hay cupón aplicado, la tarifa vuelve a ser la mínima y el cupón se revalida.
      unawaited(_loadAvailableCoupons());
      final couponCode = benefitCoupon.text.trim();
      final pendingCoupon = serviceType == 'delivery' ? null : _pendingCoupon;
      if (pendingCoupon != null) {
        unawaited(_usePendingCoupon(pendingCoupon));
      } else if (!_couponAllowed && couponCode.isNotEmpty) {
        setState(_clearBenefitCoupon);
      } else if (couponCode.isNotEmpty && serviceType != 'delivery') {
        unawaited(_validateBenefitCoupon(couponCode, announce: false));
      } else if (couponCode.isEmpty && serviceType != 'delivery') {
        // Sin cupón puesto: si hay uno de primer viaje disponible, se aplica solo.
        unawaited(_tryAutoFirstTripCoupon());
      }
    } catch (_) {
      // If network/quote fails, the chooser displays retry and Confirm stays
      // disabled. We never silently publish the default fallback fare.
    } finally {
      if (mounted && requestEpoch == fareQuoteEpoch) {
        setState(() => quoting = false);
        // Al llegar la tarifa cambia el contenido de la tarjeta: se vuelve a
        // centrar la ruta con el alto real ya asentado.
        if (routeConfirmed && pickup != null && destination != null) {
          _fitRouteCamera(panelFraction: _rideChooserSheetFraction(context));
        }
      }
    }
  }

  void _observePassengerCompletion(_PassengerStateData? data) {
    // Una calificación histórica no puede parecer un viaje recién terminado.
    // Si ya hay una nueva búsqueda o un viaje activo, no mostramos este banner.
    if (data?.openRide != null || data?.activeTrip != null) return;

    final pending = data?.pendingRating;
    if (pending == null || pending['kind']?.toString() != 'trip') return;
    final tripId = pending['id']?.toString();
    if (tripId == null || tripId == lastAnimatedPassengerCompletedTripId) return;

    // Solo mostramos la transición final si veníamos siguiendo exactamente
    // este viaje y su último estado visible era "in_progress".
    final trackedId = lastAnimatedPassengerTripId;
    if (trackedId != tripId || lastAnimatedPassengerTripStatus != 'in_progress') {
      return;
    }

    // Se reclama justo antes de mostrar: una comprobación previa que no aplica
    // no debe consumir la única calificación automática del viaje.
    if (!passengerRatingPromptGate.claim(tripId)) return;
    lastAnimatedPassengerCompletedTripId = tripId;
    unawaited(
      AppErrorReporter.event(
        'PASSENGER_TRIP_COMPLETED',
        source: 'ride_state_change',
        screen: 'passenger_home',
      ),
    );

    // El pasajero debe poder calificar inmediatamente al conductor cuando
    // desaparece el viaje activo. Se agenda fuera del build para no abrir un
    // diálogo durante la construcción del widget.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final currentPending = cachedData?.pendingRating;
      if (currentPending?['id']?.toString() != tripId) return;
      unawaited(_showArrived(currentPending!));
    });
  }

  final Set<String> _umbrellaAskedTrips = <String>{};

  /// Tras un viaje de Moto Plus pregunta al pasajero si el conductor tenía
  /// sombrilla. «No tenía» se reporta al servidor, que avisa al conductor.
  Future<void> _askUmbrellaIfPending() async {
    try {
      final raw = await supabase.rpc('passenger_pending_umbrella_trip_v1');
      if (raw is! Map || raw['trip_id'] == null) return;
      final tripId = raw['trip_id'].toString();
      if (!_umbrellaAskedTrips.add(tripId) || !mounted) return;
      final had = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('¿El conductor tenía sombrilla?'),
          content: const Text(
            'El conductor se ofreció con sombrilla. Tu respuesta ayuda a que el servicio sea '
            'confiable. Si dices que no tenía, revisamos al conductor.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('No tenía'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Sí, tenía'),
            ),
          ],
        ),
      );
      if (had == null) return;
      await supabase.rpc('passenger_report_umbrella_v1',
          params: {'p_trip_id': tripId, 'p_had_umbrella': had});
    } catch (_) {
      // La pregunta es opcional: un fallo no debe interrumpir la calificación.
    }
  }

  /// Id del viaje recién terminado que espera la respuesta de la sombrilla.
  Future<String?> _pendingUmbrellaTrip() async {
    try {
      final raw = await supabase
          .rpc('passenger_pending_umbrella_trip_v1')
          .timeout(const Duration(seconds: 4));
      return raw is Map ? raw['trip_id']?.toString() : null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _finishedTrip(String tripId) async {
    try {
      final row = await supabase
          .from('trips')
          .select('id,final_fare,passenger_due_amount,promotion_credit_amount,'
              'wallet_paid_amount,ride_requests!trips_ride_request_id_fkey('
              'destination_address,currency,service_mode)')
          .eq('id', tripId)
          .maybeSingle()
          .timeout(const Duration(seconds: 6));
      return row == null ? null : Map<String, dynamic>.from(row);
    } catch (_) {
      return null;
    }
  }

  /// Pantalla «Llegaste a …» al terminar el viaje.
  Future<void> _showArrived(Map<String, dynamic> pending) async {
    final tripId = pending['id']?.toString() ?? '';
    final toUserId = pending['to_user_id']?.toString() ?? '';
    if (tripId.isEmpty || toUserId.isEmpty) return;
    final results = await Future.wait<Object?>(
        [_finishedTrip(tripId), _pendingUmbrellaTrip()]);
    if (!mounted) return;
    final askUmbrella = results[1] == tripId;
    if (askUmbrella) _umbrellaAskedTrips.add(tripId);
    final saved = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PassengerArrivedPage(
          summary: PassengerArrivalSummary.of(
            pending,
            results[0] as Map<String, dynamic>?,
          ),
          askUmbrella: askUmbrella,
          onRate: (score) => widget.service.submitRating(
            tripId: tripId,
            deliveryId: null,
            toUserId: toUserId,
            score: score,
            comment: null,
          ),
          onUmbrella: (had) => supabase.rpc(
            'passenger_report_umbrella_v1',
            params: {'p_trip_id': tripId, 'p_had_umbrella': had},
          ),
        ),
      ),
    );
    if (saved == true) _markRated(pending);
  }

  Future<void> _ratePending(Map<String, dynamic> pending) async {
    final saved = await showExpressRatingDialog(
      context,
      widget.service,
      pending,
      counterpartLabel: 'conductor',
    );
    if (mounted) unawaited(_askUmbrellaIfPending());
    if (saved) _markRated(pending);
  }

  void _markRated(Map<String, dynamic> pending) {
    if (mounted) {
      final ratedId = pending['id']?.toString();
      if (ratedId != null && ratedId.isNotEmpty) {
        locallyRatedPendingIds.add(ratedId);
      }
      final current = cachedData;
      if (current != null) {
        final cleared = _PassengerStateData(
          service: current.service,
          openRide: current.openRide,
          activeTrip: current.activeTrip,
          activeDelivery: current.activeDelivery,
          offers: current.offers,
          saved: current.saved,
          counterpart: current.counterpart,
          driverProfile: current.driverProfile,
          driverVehicle: current.driverVehicle,
          pendingRating: null,
          viewedCount: current.viewedCount,
          viewers: current.viewers,
          nearbyDrivers: current.nearbyDrivers,
        );
        cachedData = cleared;
        homeFuture = Future.value(cleared);
        setState(() {});
      }
      _refreshHome();
      widget.onChanged();
    }
  }

  List<Map<String, dynamic>> _compatibleCachedNearbyDrivers(
    String? requestedVehicleType,
  ) {
    final previous =
        cachedData?.nearbyDrivers ?? const <Map<String, dynamic>>[];
    final lastNonEmptyAt = nearbyDriversLastNonEmptyAt;
    if (previous.isEmpty || lastNonEmptyAt == null) {
      return <Map<String, dynamic>>[];
    }
    if (DateTime.now().difference(lastNonEmptyAt) >
        _nearbyDriversStaleGrace) {
      return <Map<String, dynamic>>[];
    }

    final requested = requestedVehicleType?.trim().toLowerCase();
    if (requested == null || requested.isEmpty || requested == 'any') {
      return previous
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    }

    return previous
        .where(
          (row) =>
              row['vehicle_type']?.toString().trim().toLowerCase() ==
              requested,
        )
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<_PassengerStateData> _load(int revision) async {
    final state = await widget.service.passengerHomeState();

    Map<String, dynamic>? mapOrNull(Object? value) {
      if (value is Map) return Map<String, dynamic>.from(value);
      return null;
    }

    List<Map<String, dynamic>> listOfMaps(Object? value) {
      if (value is! List) return <Map<String, dynamic>>[];
      return value
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    }

    // Rating is secondary UI. Do not block trips/offers while its extra
    // configuration/RPC/existence checks are running.
    final pendingRating = cachedData?.pendingRating;
    final rawOpenRide = mapOrNull(state['open_ride']);
    final rawActiveTrip = mapOrNull(state['active_trip']);
    final rawActiveDelivery = passengerActiveDeliveryOrNull(state['active_delivery']);

    var openRide = rawOpenRide;
    var activeTrip = passengerFinishedTrips.visibleActiveTrip(rawActiveTrip);
    var activeDelivery = rawActiveDelivery;

    final openRideId = openRide?['id']?.toString();
    if ((openRideId != null && locallyCancelledRideIds.contains(openRideId)) ||
        openRideId == cancellingRideId) {
      openRide = null;
    }

    final activeTripId = activeTrip?['id']?.toString();
    final activeTripRideId = activeTrip?['ride_request_id']?.toString() ??
        (activeTrip?['ride_requests'] is Map
            ? (activeTrip!['ride_requests'] as Map)['id']?.toString()
            : null);
    if ((activeTripId != null &&
            locallyCancelledTripIds.contains(activeTripId)) ||
        (activeTripRideId != null &&
            locallyCancelledRideIds.contains(activeTripRideId)) ||
        activeTripId == cancellingTripId) {
      activeTrip = null;
    }

    final activeDeliveryId = activeDelivery?['id']?.toString();
    if ((activeDeliveryId != null &&
            locallyCancelledDeliveryIds.contains(activeDeliveryId)) ||
        activeDeliveryId == cancellingDeliveryId) {
      activeDelivery = null;
    }

    final rideCancellationConfirmed = cancellingRideId != null &&
        rawOpenRide?['id']?.toString() != cancellingRideId;
    final tripCancellationConfirmed = cancellingTripId != null &&
        rawActiveTrip?['id']?.toString() != cancellingTripId;
    final deliveryCancellationConfirmed = cancellingDeliveryId != null &&
        rawActiveDelivery?['id']?.toString() != cancellingDeliveryId;

    final now = DateTime.now().toUtc();
    var activeOffers = listOfMaps(state['offers']).where((offer) {
      if (offer['status']?.toString() != 'pending') return false;
      if (locallyExpiredPassengerOfferKeys.contains(
        _passengerOfferPresentationKey(offer),
      )) {
        return false;
      }
      final expiresAt =
          DateTime.tryParse(offer['expires_at']?.toString() ?? '')?.toUtc();
      return expiresAt == null || expiresAt.isAfter(now);
    }).toList();

    // Un RPC más lento no debe borrar una oferta que ya llegó por la tabla
    // directa/Reatime. Conservamos solo ofertas aún vigentes y del mismo viaje.
    final previousData = cachedData;
    if (activeOffers.isEmpty &&
        openRide != null &&
        activeTrip == null &&
        previousData?.openRide?['id']?.toString() ==
            openRide['id']?.toString()) {
      activeOffers = previousData!.offers.where((offer) {
        if (offer['status']?.toString() != 'pending') return false;
        if (locallyExpiredPassengerOfferKeys.contains(
          _passengerOfferPresentationKey(offer),
        )) {
          return false;
        }
        final expiresAt =
            DateTime.tryParse(offer['expires_at']?.toString() ?? '')?.toUtc();
        return expiresAt == null || expiresAt.isAfter(now);
      }).toList();
    }

    // Las ofertas son información crítica para la interacción. Se pintan
    // inmediatamente después de passenger_home_state, sin esperar consultas
    // secundarias (vehículos cercanos, vistas, etc.).
    if (revision == loadRevision &&
        openRide != null &&
        activeTrip == null &&
        activeOffers.isNotEmpty) {
      final previous = cachedData;
      final quickState = _PassengerStateData(
        service: widget.service,
        openRide: openRide,
        activeTrip: activeTrip,
        activeDelivery: activeDelivery,
        offers: activeOffers,
        saved: listOfMaps(state['saved']),
        counterpart: mapOrNull(state['counterpart']),
        driverProfile: mapOrNull(state['driver_profile']),
        pendingRating: pendingRating,
        viewedCount: previous?.viewedCount ?? 0,
        viewers: previous?.viewers ?? const [],
        nearbyDrivers: previous?.nearbyDrivers ?? const [],
      );
      if (!_samePassengerOfferList(
        cachedData?.offers ?? const <Map<String, dynamic>>[],
        activeOffers,
      )) {
        passengerOfferStateRevision++;
      }
      cachedData = quickState;
      passengerOfferPresentationActive = activeOffers.isNotEmpty;
      _syncPassengerOfferRealtime(quickState);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || revision != loadRevision) return;
        setState(() {});
      });
    }

    var driverProfile = mapOrNull(state['driver_profile']);
    Map<String, dynamic>? driverVehicle;
    if (activeTrip != null) {
      final driverId = activeTrip['driver_id']?.toString();
      if (driverId != null && driverId.isNotEmpty) {
        // Perfil y vehículo son lecturas independientes, en paralelo. Si el
        // vehículo falla, conserva el anterior solo si era del mismo conductor.
        final previous = cachedData;
        final sameDriver =
            previous?.activeTrip?['driver_id']?.toString() == driverId;
        final results = await Future.wait<Object?>([
          widget.service.driverProfileById(driverId).then<Object?>(
                (value) => value,
                onError: (Object _) => passengerReadFailed,
              ),
          widget.service.driverVehicleById(driverId).then<Object?>(
                (value) => value,
                onError: (Object _) => passengerReadFailed,
              ),
        ]);
        if (!identical(results[0], passengerReadFailed)) {
          driverProfile =
              (results[0] as Map<String, dynamic>?) ?? driverProfile;
        }
        driverVehicle = resolvePassengerRead<Map<String, dynamic>?>(
          results[1],
          previous: sameDriver ? previous?.driverVehicle : null,
          fallback: null,
        );
      }
    }

    var viewedCount = 0;
    var viewers = <Map<String, dynamic>>[];
    var nearbyDrivers = <Map<String, dynamic>>[];

    if (openRide != null) {
      final rideId = openRide['id']?.toString();
      if (rideId != null && rideId.isNotEmpty) {
        // Lecturas independientes en paralelo. Si una falla, conserva su valor
        // previo de la misma solicitud; sin previo, usa el valor por defecto.
        final previous = cachedData;
        final sameRide = previous?.openRide?['id']?.toString() == rideId;
        final results = await Future.wait<Object?>([
          widget.service.rideRequestViewCount(rideId).then<Object?>(
                (value) => value,
                onError: (Object _) => passengerReadFailed,
              ),
          widget.service.rideRequestViewers(rideId).then<Object?>(
                (value) => value,
                onError: (Object _) => passengerReadFailed,
              ),
        ]);
        viewedCount = resolvePassengerRead<int>(
          results[0],
          previous: sameRide ? previous?.viewedCount : null,
          fallback: 0,
        );
        viewers = resolvePassengerRead<List<Map<String, dynamic>>>(
          results[1],
          previous: sameRide ? previous?.viewers : null,
          fallback: <Map<String, dynamic>>[],
        );
      }
    }

    // Mostrar vehículos disponibles también en el mapa principal, antes de
    // crear una solicitud. Se usa el origen seleccionado y, como respaldo,
    // la ubicación GPS actual del pasajero.
    final markerLat = asDouble(openRide?['pickup_latitude']) ??
        pickup?.latitude ??
        current?.latitude;
    final markerLng = asDouble(openRide?['pickup_longitude']) ??
        pickup?.longitude ??
        current?.longitude;
    String? requestedVehicleType;
    if (markerLat != null && markerLng != null) {
      try {
        final effectiveCategory =
            openRide?['category']?.toString() ?? category;
        Map<String, dynamic>? configuredService;
        for (final service in rideServices) {
          if (service['service_key']?.toString() == effectiveCategory) {
            configuredService = service;
            break;
          }
        }
        final configuredVehicle =
            configuredService?['vehicle_type']?.toString();
        requestedVehicleType = (openRide == null && !routeConfirmed) ||
                widget.service.runtimeChannel == 'preview'
            ? null
            : configuredVehicle == 'any'
                ? null
                : configuredVehicle ??
                    (effectiveCategory == 'motocar'
                        ? 'motocar'
                        : effectiveCategory == 'motorcycle'
                        ? 'motorcycle'
                        : effectiveCategory == 'xl'
                            ? 'xl'
                            : 'car');

        final compatibleCached =
            _compatibleCachedNearbyDrivers(requestedVehicleType);
        final sameRequestedType =
            nearbyDriversLastRequestedType == requestedVehicleType;

        final fetchedDrivers =
            await widget.service.nearbyOnlineDriverMarkers(
          latitude: markerLat,
          longitude: markerLng,
          radiusKm: asDouble(runtimeSettings['max_driver_request_radius_km']) ??
              10,
          vehicleType: requestedVehicleType,
        );

        if (fetchedDrivers.isNotEmpty) {
          nearbyDrivers = fetchedDrivers;
          nearbyDriversLastNonEmptyAt = DateTime.now();
          nearbyDriversLastRequestedType = requestedVehicleType;
        } else if (sameRequestedType && compatibleCached.isNotEmpty) {
          // Una respuesta vacía aislada no borra de golpe todos los vehículos.
          // Si sigue vacía durante la ventana de gracia, el siguiente refresh
          // sí terminará limpiando la lista.
          nearbyDrivers = compatibleCached;
        } else {
          nearbyDrivers = fetchedDrivers;
          nearbyDriversLastRequestedType = requestedVehicleType;
        }

        // En Preview, si la categoría configurada aún no tiene un conductor
        // del tipo exacto, mostramos conductores online cercanos como fallback
        // para poder validar el flujo completo. Producción sigue filtrando por
        // el tipo de vehículo configurado para el servicio.
        if (nearbyDrivers.isEmpty &&
            widget.service.runtimeChannel == 'preview' &&
            requestedVehicleType != null) {
          final fallbackDrivers =
              await widget.service.nearbyOnlineDriverMarkers(
            latitude: markerLat,
            longitude: markerLng,
            radiusKm:
                asDouble(runtimeSettings['max_driver_request_radius_km']) ?? 10,
            vehicleType: null,
          );
          if (fallbackDrivers.isNotEmpty) {
            nearbyDrivers = fallbackDrivers;
            nearbyDriversLastNonEmptyAt = DateTime.now();
            nearbyDriversLastRequestedType = null;
          }
        }
      } catch (_) {
        // Si la consulta falla conservamos temporalmente la última lista válida
        // compatible con el servicio actual. Así evitamos el efecto
        // aparecer/desaparecer por problemas de red o una respuesta intermedia.
        nearbyDrivers =
            _compatibleCachedNearbyDrivers(requestedVehicleType);
      }
    }

    final next = _PassengerStateData(
      service: widget.service,
      openRide: openRide,
      activeTrip: activeTrip,
      activeDelivery: activeDelivery,
      offers: activeOffers,
      saved: listOfMaps(state['saved']),
      counterpart: mapOrNull(state['counterpart']),
      driverProfile: driverProfile,
      driverVehicle: driverVehicle,
      pendingRating: pendingRating,
      viewedCount: viewedCount,
      viewers: viewers,
      nearbyDrivers: nearbyDrivers,
    );

    if (revision != loadRevision) return next;

    if (!_samePassengerOfferList(
      cachedData?.offers ?? const <Map<String, dynamic>>[],
      activeOffers,
    )) {
      passengerOfferStateRevision++;
    }
    cachedData = next;
    passengerOfferPresentationActive = activeOffers.isNotEmpty;
    _syncPassengerOfferRealtime(next);
    _syncPassengerDriverLocationRealtime(next);
    _refreshPassengerPendingRating(revision);

    if (rideCancellationConfirmed) cancellingRideId = null;
    if (tripCancellationConfirmed) cancellingTripId = null;
    if (deliveryCancellationConfirmed) cancellingDeliveryId = null;

    _tryAutoAcceptOffers(
      activeOffers,
      openRide,
    );

    _maybePromptSearchRenewal(next);

    // Si quedó pendiente la pregunta de la sombrilla de un viaje Moto Plus
    // (por ejemplo, se cerró la app antes de responder), se vuelve a hacer
    // cuando el pasajero está libre.
    if (openRide == null &&
        activeTrip == null &&
        activeDelivery == null &&
        pendingRating == null) {
      unawaited(_askUmbrellaIfPending());
    }

    return next;
  }

  Future<void> _expirePassengerOffer(Map<String, dynamic> offer) async {
    final id = offer['id']?.toString();
    if (id == null || id.isEmpty) return;

    final expiredKey = _passengerOfferPresentationKey(offer);
    locallyExpiredPassengerOfferKeys.add(expiredKey);
    passengerOfferOverlayOffers = passengerOfferOverlayOffers
        .where(
          (row) => _passengerOfferPresentationKey(row) != expiredKey,
        )
        .toList();

    final currentData = cachedData;
    if (currentData != null) {
      final remainingOffers = currentData.offers
          .where((row) => _passengerOfferPresentationKey(row) != expiredKey)
          .toList();

      if (remainingOffers.length != currentData.offers.length) {
        loadRevision++;
        passengerOfferStateRevision++;
        cachedData = _PassengerStateData(
          service: currentData.service,
          openRide: currentData.openRide,
          activeTrip: currentData.activeTrip,
          activeDelivery: currentData.activeDelivery,
          offers: remainingOffers,
          saved: currentData.saved,
          counterpart: currentData.counterpart,
          driverProfile: currentData.driverProfile,
          driverVehicle: currentData.driverVehicle,
          pendingRating: currentData.pendingRating,
          viewedCount: currentData.viewedCount,
          viewers: currentData.viewers,
          nearbyDrivers: currentData.nearbyDrivers,
        );

        if (mounted) {
          setState(() {
            if (remainingOffers.isEmpty) {
              passengerOfferOverlayRide = null;
              passengerOfferPresentationActive = false;
              passengerOfferPresentationEpoch++;
              panelRevision++;
            }
            homeFuture = Future.value(cachedData!);
          });
          if (remainingOffers.isEmpty) {
            // Evita que un refresco pendiente vuelva a montar por un instante
            // la capa de ofertas antes de confirmar el cambio en el backend.
            passengerOfferRealtimeDebounce?.cancel();
            passengerOfferRealtimeDebounce = null;
            _settlePassengerSearchSheetImmediately();
          }
        }
      }
    }

    try {
      await widget.service.declineRideOffer(id);
    } catch (_) {}

    if (mounted) _refreshHome();
  }

  // Pasajero: la sugerencia aparece una sola vez por viaje, cuando el conductor
  // acepta. Reabrir la app no la repite.
  void _maybePromptOverlayOnTripStart(_PassengerStateData data) {
    final tripId = data.activeTrip?['id']?.toString();
    if (tripId == null || tripId.isEmpty || tripId == overlayPromptTripId) return;
    overlayPromptTripId = tripId;
    unawaited(_promptOverlayForTrip(tripId));
  }

  Future<void> _promptOverlayForTrip(String tripId) async {
    final isNew = await claimTripOverlayPrompt(tripId);
    if (!isNew || !mounted) return;
    await promptOverlayIfNeeded(context, widget.service);
  }

  void _maybePromptSearchRenewal(_PassengerStateData data) {
    final ride = data.openRide;
    if (ride == null ||
        data.activeTrip != null ||
        _isScheduledLater(ride) ||
        renewalDecisionOpen) {
      return;
    }

    final id = ride['id']?.toString();
    final expiresAt =
        DateTime.tryParse(ride['expires_at']?.toString() ?? '')?.toUtc();
    if (id == null ||
        id.isEmpty ||
        expiresAt == null ||
        expiresAt.isAfter(DateTime.now().toUtc())) {
      return;
    }

    // La clave incluye el vencimiento: cada ventana se pregunta una sola vez,
    // pero tras renovar (nuevo expires_at) puede volver a preguntarse. Datos
    // todavía viejos tras renovar no reabren el aviso ni cancelan la búsqueda.
    if (ride['dispatch_style'] == 'sequential') return;
    final promptKey = '$id|${expiresAt.toIso8601String()}';
    if (renewalPromptedRideIds.contains(promptKey)) {
      return;
    }

    renewalPromptedRideIds.add(promptKey);
    renewalDecisionOpen = true;
    renewalDecisionRideId = id;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_showSearchRenewalDecision(ride));
    });
  }

  Future<void> _showSearchRenewalDecision(
    Map<String, dynamic> ride,
  ) async {
    final id = ride['id']?.toString();
    if (id == null || id.isEmpty || !mounted) return;

    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SearchRoundDecisionDialog(
        currentFare: asDouble(ride['proposed_fare']) ?? fare.toDouble(),
        currency: ride['currency']?.toString() ?? activeZone?['currency_code']?.toString() ?? 'BOB',
        isParcel: ride['service_mode'] == 'parcel',
      ),
    );

    if (!mounted) return;
    renewalDecisionOpen = false;
    renewalDecisionRideId = null;

    if (result == 'continue') {
      try {
        await _searchAgainFor(
          ride,
          fare: asDouble(ride['proposed_fare']) ?? fare.toDouble(),
        );
        if (mounted) _refreshHome();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyActionError('No se pudo continuar la búsqueda', e))),
        );
        return _reopenSearchRenewalDecision(ride);
      }
      return;
    }

    if (result == 'raise') {
      final newFare = await _askSearchFare(
        asDouble(ride['proposed_fare']) ?? fare.toDouble(),
        ride['currency']?.toString() ??
            activeZone?['currency_code']?.toString() ??
            'BOB',
        id,
      );
      if (!mounted) return;
      // "Volver" y los errores regresan a la decisión: nunca cancelan la búsqueda.
      if (newFare == null) {
        return _reopenSearchRenewalDecision(ride);
      }
      try {
        await _searchAgainFor(ride, fare: newFare);
        setState(() {
          fare = newFare;
          fareManuallyEdited = true;
        });
        _refreshHome();
        return;
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyActionError('No se pudo actualizar la oferta', e))),
        );
        return _reopenSearchRenewalDecision(ride);
      }
    }

    await _cancelExpiredRideSilently(id);
  }

  /// Vuelve a buscar con la misma ruta, pago y servicio. El conductor solo ve
  /// solicitudes creadas hace menos de 3 min y renovar una fila vencida no la
  /// hace reaparecer; una solicitud nueva sí aparece y notifica. Los envíos
  /// conservan la renovación.
  Future<void> _searchAgainFor(
    Map<String, dynamic> ride, {
    required num fare,
  }) async {
    if (!await ensurePassengerVerified(context)) return;
    if (ride['service_mode'] == 'parcel') {
      await widget.service.renewRideRequest(
        ride['id']?.toString() ?? '',
        proposedFare: fare,
      );
      return;
    }
    await widget.service.createRideRequest(
      category: ride['category']?.toString() ?? 'economy',
      pickupAddress: ride['pickup_address']?.toString() ?? '',
      destinationAddress: ride['destination_address']?.toString() ?? '',
      proposedFare: fare,
      pricingMode: ride['pricing_mode']?.toString() == 'fixed' ? 'fixed' : null,
      paymentMethod: ride['payment_method']?.toString() ?? 'cash',
      benefitCouponCode: ride['benefit_coupon_code']?.toString(),
      pickupLatitude: asDouble(ride['pickup_latitude']),
      pickupLongitude: asDouble(ride['pickup_longitude']),
      destinationLatitude: asDouble(ride['destination_latitude']),
      destinationLongitude: asDouble(ride['destination_longitude']),
      routeDistanceKm: asDouble(ride['route_distance_km']),
      routeDurationMinutes: (ride['route_duration_minutes'] as num?)?.toInt(),
    );
  }

  Future<void> _reopenSearchRenewalDecision(Map<String, dynamic> ride) {
    final id = ride['id']?.toString();
    if (id == null || id.isEmpty || !mounted) return Future.value();
    renewalDecisionOpen = true;
    renewalDecisionRideId = id;
    return _showSearchRenewalDecision(ride);
  }

  // El controlador vive en _SearchFareDialogState: liberarlo aquí, tras el
  // await, lo destruía mientras la ruta del diálogo aún se animaba al cerrar.
  // La regla (moneda y paso) viene del servidor cuando está disponible; si no,
  // el panel usa el respaldo local por moneda.
  Future<num?> _askSearchFare(
    num currentFare,
    String currency,
    String rideId,
  ) async {
    final rule = await widget.service.passengerSearchFareRule(rideId);
    if (!mounted) return null;
    final ruleCurrency = rule?['currency']?.toString() ?? currency;
    final ruleStep =
        asDouble(rule?['step']) ?? expressSearchFareStep(ruleCurrency);
    return showDialog<num>(
      context: context,
      builder: (_) => _SearchFareDialog(
        initialFare: currentFare,
        currency: ruleCurrency,
        step: ruleStep,
      ),
    );
  }

  Future<void> _cancelExpiredRideSilently(String rideId) async {
    locallyCancelledRideIds.add(rideId);
    try {
      await widget.service.cancelRideRequest(
        rideId,
        reason: 'Tiempo de búsqueda vencido',
      );
    } catch (_) {}
    if (!mounted) return;
    widget.onHardReset();
  }

  void _setAutoAcceptNearest(bool value) {
    setState(() => autoAcceptNearest = value);
    final data = cachedData;

    if (value && data != null) {
      _tryAutoAcceptOffers(data.offers, data.openRide);
    }
  }

  void _tryAutoAcceptOffers(
    List<Map<String, dynamic>> offers,
    Map<String, dynamic>? openRide,
  ) {
    if (!autoAcceptNearest ||
        autoAccepting ||
        openRide == null ||
        offers.isEmpty) {
      return;
    }

    final now = DateTime.now().toUtc();
    final valid = offers.where((offer) {
      if (offer['status']?.toString() != 'pending') return false;
      final expiresAt =
          DateTime.tryParse(offer['expires_at']?.toString() ?? '')?.toUtc();
      return expiresAt == null || expiresAt.isAfter(now);
    }).toList();

    if (valid.isEmpty) return;

    final requestedFare = asDouble(openRide['proposed_fare']);
    valid.sort((a, b) {
      final aFare = asDouble(a['proposed_fare']) ?? 999999;
      final bFare = asDouble(b['proposed_fare']) ?? 999999;

      if (requestedFare != null) {
        final aMatches = aFare <= requestedFare + .001;
        final bMatches = bFare <= requestedFare + .001;
        if (aMatches != bMatches) return aMatches ? -1 : 1;
      }

      final aEta = (a['eta_minutes'] as num?)?.toInt() ?? 999;
      final bEta = (b['eta_minutes'] as num?)?.toInt() ?? 999;
      final etaCompare = aEta.compareTo(bEta);
      if (etaCompare != 0) return etaCompare;
      return aFare.compareTo(bFare);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || autoAccepting || !autoAcceptNearest) return;
      setState(() => autoAccepting = true);
      try {
        await _selectOffer(valid.first);
      } finally {
        if (mounted) setState(() => autoAccepting = false);
      }
    });
  }

  Future<void> _addParcelPhotos() async {
    if (parcelPhotosUploading || parcelPhotoPaths.length >= 4) return;
    // The package photo is captured by the rear camera, not the gallery.
    try {
      final photo = await parcelImagePicker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        imageQuality: 80,
        maxWidth: 1920,
      );
      if (photo == null || !mounted) return;
      setState(() => parcelPhotosUploading = true);

      final bytes = await photo.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        throw StateError('Cada foto debe ser menor a 5 MB');
      }
      final name = photo.name.toLowerCase();
      final extension = name.endsWith('.png') ? 'png' :
          name.endsWith('.webp') ? 'webp' : 'jpg';
      final mime = extension == 'png' ? 'image/png' :
          extension == 'webp' ? 'image/webp' : 'image/jpeg';
      final path = widget.service.userId + '/parcel/' +
          DateTime.now().microsecondsSinceEpoch.toString() +
          '-' + parcelPhotoPaths.length.toString() + '.' + extension;
      await supabase.storage.from('parcel-evidence').uploadBinary(
        path, bytes, fileOptions: FileOptions(
          upsert: false, contentType: mime));
      if (!mounted) return;
      setState(() => parcelPhotoPaths.add(path));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyActionError('No se pudo tomar o guardar la foto', error))),
        );
      }
    } finally {
      if (mounted) setState(() => parcelPhotosUploading = false);
    }
  }

  bool _createServiceInFlight = false;

  // Cupón de primer viaje automático: no se reintenta si el pasajero lo quitó a propósito.
  bool _autoCouponDismissed = false;
  bool benefitCouponAuto = false;
  bool _autoCouponChecking = false;

  Future<void> _tryAutoFirstTripCoupon() async {
    if (_autoCouponDismissed || _autoCouponChecking) return;
    final origin = pickup;
    if (origin == null || serviceType == 'delivery') return;
    if (!_couponAllowed) return; // cupones: solo con precio fijo
    if (benefitCoupon.text.trim().isNotEmpty) return;
    if (_couponOnHold && _offerChosenByUser) return;
    _autoCouponChecking = true;
    try {
      // Con cupón la tarifa es la mínima del servidor: se consulta con esa tarifa.
      final quoteMinimum = _couponBaseFare();
      final checkFare =
          (quoteMinimum != null && quoteMinimum > 0) ? quoteMinimum : fare;
      final check = await BenefitsService().autoFirstTripCoupon(
        latitude: origin.latitude,
        longitude: origin.longitude,
        category: category,
        fare: checkFare,
        paymentMethod: payment,
      );
      if (!mounted || check['valid'] != true) return;
      if (_autoCouponDismissed || benefitCoupon.text.trim().isNotEmpty) return;
      final code = check['code']?.toString() ?? '';
      if (code.isEmpty) return;
      await _validateBenefitCoupon(code, announce: false);
      if (!mounted || benefitCoupon.text.trim().isEmpty) return;
      benefitCouponAuto = true;
      final currency = passengerRideCurrency(
        fareQuote: fareQuote,
        activeZone: activeZone,
        routeConfirmed: routeConfirmed,
      );
      final discount = benefitCouponDiscount;
      if (discount <= 0) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('🎁 Cupón de primer viaje aplicado: descuento de ' +
            _rideMoney(discount, currency) +
            '. Pagarás ' +
            _rideMoney(fare - discount, currency) +
            '. Puedes quitarlo en el botón de cupón.'),
        duration: const Duration(seconds: 6),
      ));
    } catch (_) {
      // Es una ayuda: si falla, el pasajero puede escribir el código a mano.
    } finally {
      _autoCouponChecking = false;
    }
  }

  /// Cupón elegido antes de tener la ruta; se pone al llegar la tarifa.
  String? _pendingCoupon;

  Future<void> _usePendingCoupon(String code) async {
    if (!_couponAllowed) {
      // Sigue guardado: vale si cambia a un servicio con precio fijo.
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Los cupones solo se pueden usar con precio fijo.'),
      ));
      return;
    }
    _pendingCoupon = null;
    if (!couponAppliesToPayment(payment)) setState(() => payment = 'cash');
    await _addAvailableCoupon(code);
  }

  void _clearBenefitCoupon() {
    benefitCouponAuto = false;
    benefitCoupon.clear();
    benefitCouponDiscount = 0;
    benefitCouponFare = null;
  }

  String? _couponForRequest(String serviceType) {
    final code = benefitCoupon.text.trim().toUpperCase();
    if (code.isEmpty ||
        serviceType == 'delivery' ||
        !_couponAllowed ||
        _couponOnHold) {
      return null;
    }
    return code;
  }

  // Cupones disponibles del pasajero (interruptor del panel:
  // app_settings.passenger_available_coupons_enabled).
  List<Map<String, dynamic>> availableCoupons = const [];
  int _availableCouponsEpoch = 0;

  /// Los cupones disponibles que todavía no están puestos.
  List<Map<String, dynamic>> _couponsToOffer() {
    if (serviceType == 'delivery' || !_couponAllowed) {
      return const [];
    }
    final applied = benefitCoupon.text.trim().toUpperCase();
    return markCouponsForPayment([
      for (final c in availableCoupons)
        if (c['code']?.toString().toUpperCase() != applied) c,
    ], payment);
  }

  Future<void> _loadAvailableCoupons() async {
    if (serviceType == 'delivery' || !_couponAllowed) {
      _availableCouponsEpoch++;
      if (availableCoupons.isNotEmpty && mounted) {
        setState(() => availableCoupons = const []);
      }
      return;
    }
    final origin = pickup;
    if (origin == null) return;
    final epoch = ++_availableCouponsEpoch;
    final quoteMinimum = _couponBaseFare();
    final checkFare =
        (quoteMinimum != null && quoteMinimum > 0) ? quoteMinimum : fare;
    try {
      final list = await BenefitsService().availableCoupons(
        latitude: origin.latitude,
        longitude: origin.longitude,
        category: category,
        fare: checkFare,
        // Con billetera el servidor no valida cupones: se consulta como efectivo
        // y la lista se muestra marcada «solo efectivo».
        paymentMethod: couponListingPayment(payment),
      );
      if (!mounted || epoch != _availableCouponsEpoch) return;
      setState(() => availableCoupons = list);
    } catch (_) {
      // Es un aviso: si falla, el pasajero puede escribir el código a mano.
    }
  }

  /// Al cambiar el método de pago los cupones se recalculan al instante: con
  /// billetera el cupón puesto se quita (solo vale en efectivo/QR) y al volver a
  /// efectivo se recarga la lista y se reintenta el cupón automático.
  void _onPaymentChangedForCoupons() {
    if (serviceType == 'delivery') return;
    if (!couponAppliesToPayment(payment) &&
        benefitCoupon.text.trim().isNotEmpty) {
      setState(_clearBenefitCoupon);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('$couponCashOnlyNote. Se quitó de este viaje.')));
    }
    if (mounted) setState(() {});
    unawaited(_loadAvailableCoupons());
    if (couponAppliesToPayment(payment)) {
      unawaited(_tryAutoFirstTripCoupon());
    }
  }

  /// «Tienes un cupón de 30%, agrégalo»: lo pone el pasajero con un toque.
  Future<void> _addAvailableCoupon(String code) async {
    if (!couponAppliesToPayment(payment)) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('$couponCashOnlyNote. Cambia el método de pago a efectivo.')));
      return;
    }
    benefitCouponAuto = false;
    _autoCouponDismissed = false;
    await _validateBenefitCoupon(code, announce: true);
  }

  Future<void> _chooseCoupon() async {
    if (!_couponAllowed) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Los cupones solo se pueden usar con precio fijo.'),
      ));
      return;
    }
    final appliedCode = benefitCoupon.text.trim().toUpperCase();
    final offered = _couponsToOffer();
    final dialogCurrency = passengerRideCurrency(
      fareQuote: fareQuote,
      activeZone: activeZone,
      routeConfirmed: routeConfirmed,
    );
    Map<String, dynamic>? appliedInfo;
    for (final c in availableCoupons) {
      if (appliedCode.isNotEmpty &&
          c['code']?.toString().toUpperCase() == appliedCode) {
        appliedInfo = c;
      }
    }
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _CouponSheet(
        appliedCode: appliedCode,
        appliedInfo: appliedInfo,
        appliedDiscount: benefitCouponDiscount,
        available: offered,
        currency: dialogCurrency,
      ),
    );
    if (result == null || !mounted) return;
    if (result.isEmpty) {
      // Si lo quita a propósito, el cupón automático no se vuelve a poner solo.
      _autoCouponDismissed = true;
      setState(_clearBenefitCoupon);
      return;
    }
    // Lo escribió el cliente: ya no cuenta como cupón automático.
    benefitCouponAuto = false;
    // Un cupón solo para efectivo cambia el pago a efectivo al ponerlo.
    if (!couponAppliesToPayment(payment) &&
        offered.any((c) =>
            c['cash_only'] == true &&
            c['code']?.toString().toUpperCase() == result.toUpperCase())) {
      setState(() => payment = 'cash');
    }
    // Un cupón de regalo se carga primero en la cuenta; después se valida como cualquier cupón.
    try {
      final gift = await BenefitsService().claimGiftCoupon(result);
      final status = gift['status']?.toString();
      if (!mounted) return;
      if (status == 'taken' ||
          status == 'expired' ||
          status == 'disabled' ||
          status == 'throttled') {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(gift['message']?.toString() ?? 'No se pudo cargar el cupón.'),
        ));
        return;
      }
      if (status == 'claimed') {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Cupón de regalo guardado en tu cuenta.'),
        ));
      }
    } catch (_) {
      // Si falla la carga, se intenta validar como cupón normal.
    }
    await _validateBenefitCoupon(result, announce: true);
  }

  /// Valida el cupón para la tarifa actual. El descuento que se muestra es el que
  /// devuelve el servidor para esa tarifa, y es el mismo que se guarda y acredita.
  Future<void> _validateBenefitCoupon(String code, {required bool announce}) async {
    _couponValidations++;
    try {
      await _validateBenefitCouponNow(code, announce: announce);
    } finally {
      _couponValidations--;
      if (mounted) setState(() {});
    }
  }

  Future<void> _validateBenefitCouponNow(String code,
      {required bool announce}) async {
    final origin = pickup;
    // Con cupón la tarifa es la mínima del servidor: el pasajero no la puede subir ni bajar.
    // Con los dos precios, el cupón elige solo la fila «Precio fijo».
    final fromOffer = _couponOnHold;
    if (fromOffer) {
      if (!announce && !_autoCouponChecking) return;
      setState(() {
        priceChoice = 'fixed';
        fareManuallyEdited = false;
      });
    }
    final quoteMinimum = _couponBaseFare();
    if (quoteMinimum != null && quoteMinimum > 0 && fare.toDouble() != quoteMinimum) {
      setState(() => fare = quoteMinimum);
    }
    final requestedFare = fare;
    if (origin == null) {
      if (announce) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Selecciona el origen antes de usar un cupón.')));
      }
      return;
    }
    try {
      final check = await BenefitsService().validateCoupon(
        code: code,
        latitude: origin.latitude,
        longitude: origin.longitude,
        category: category,
        fare: requestedFare,
        paymentMethod: payment,
      );
      if (!mounted) return;
      // La tarifa cambió mientras se validaba: esta respuesta ya no aplica.
      if (fare != requestedFare) return;
      final valid = check['valid'] == true;
      final discount = (check['discount'] as num?)?.toDouble() ?? 0;
      final currency = passengerRideCurrency(
        fareQuote: fareQuote,
        activeZone: activeZone,
        routeConfirmed: routeConfirmed,
      );
      final applied = valid && discount > 0;
      setState(() {
        benefitCoupon.text = valid ? code : '';
        benefitCouponDiscount = applied ? discount : 0;
        benefitCouponFare = applied ? requestedFare : null;
        // El cupón no sirvió: se vuelve a la oferta que tenía.
        if (!applied && fromOffer && _bothPrices) {
          priceChoice = 'offer';
          fare = _offerAmount() ?? fare;
        }
      });
      if (!announce && applied) return;
      final message = applied
          ? 'Cupón aplicado: descuento de ' +
              _rideMoney(discount, currency) +
              '. Pagarás ' +
              _rideMoney(requestedFare - discount, currency) +
              '.'
          : check['message']?.toString() ??
              (valid ? 'Cupón válido' : 'Cupón no válido');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (!mounted) return;
      if (announce) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No se pudo validar el cupón. Intenta de nuevo.')));
      }
    }
  }

  Future<void> _createService() async {
    // Evita dos solicitudes de viaje o envío por doble toque mientras se
    // recalcula la ruta y se publica la primera solicitud.
    if (_createServiceInFlight) return;
    _createServiceInFlight = true;
    try {
      await _createServiceBody();
    } finally {
      _createServiceInFlight = false;
    }
  }

  Future<void> _createServiceBody() async {
    if (_expressOfflineBlocked(context)) return;
    if (serviceType == 'delivery' && (!parcelAvailable ||
        parcelSenderName.text.trim().isEmpty ||
        parcelSenderPhone.text.trim().isEmpty ||
        parcelRecipientName.text.trim().isEmpty ||
        parcelRecipientPhone.text.trim().isEmpty ||
        parcelPhotosUploading)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Completa remitente y destinatario para el envío.')));
      return;
    }
    final originalPickup = pickup;
    final to = destination;
    // If the first quote is still loading (or failed), never submit the
    // original default Bs 5 against a Chilean pickup.
    if (quoting || !passengerRideFareIsReady(fareQuote)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(
          'Espera una tarifa válida de tu zona antes de confirmar el viaje.',
        )),
      );
      if (!quoting) unawaited(_refreshFareQuote());
      return;
    }
    if (originalPickup == null || to == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecciona origen y destino.')),
      );
      return;
    }

    final confirmedPickup = await Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => PickupConfirmationPage(
          initial: originalPickup,
          parcel: serviceType == 'delivery',
          beforeConfirm: ensurePassengerVerified,
        ),
      ),
    );
    if (confirmedPickup == null || !mounted) return;

    final from = confirmedPickup;
    await _loadRideServices(
      latitude: from.latitude,
      longitude: from.longitude,
    );
    if (!mounted) return;

    if (zoneOutsideCoverage || rideServices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Este punto de origen está fuera de una zona activa de Express.',
          ),
        ),
      );
      return;
    }

    final categoryStillAvailable = rideServices.any(
      (service) =>
          service['service_key']?.toString() == category &&
          service['coming_soon'] != true,
    );
    if (!categoryStillAvailable) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'El servicio seleccionado no está disponible en esta zona. Elige uno de los servicios disponibles.',
          ),
        ),
      );
      return;
    }

    if (!_couponAllowed && benefitCoupon.text.trim().isNotEmpty) {
      setState(_clearBenefitCoupon);
    }
    final typedCoupon = _couponForRequest(serviceType) ?? '';
    if (typedCoupon.isNotEmpty && serviceType != 'delivery') {
      try {
        final check = await BenefitsService().validateCoupon(
          code: typedCoupon,
          latitude: from.latitude,
          longitude: from.longitude,
          category: category,
          fare: fare,
          paymentMethod: payment,
        );
        if (!mounted) return;
        if (check['valid'] != true) {
          setState(_clearBenefitCoupon);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(check['message']?.toString() ?? 'Cupón no válido')));
          return;
        }
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No se pudo validar el cupón. Intenta de nuevo.')));
        return;
      }
    }
    setState(() {
      pickup = from;
      creating = true;
    });

    // Al volver de confirmar la recogida no regresamos visualmente al selector
    // de categoría. La UI entra de inmediato en "Buscando conductores" mientras
    // recalculamos la ruta y publicamos la solicitud, evitando dobles toques.
    _movePassengerSheet(.36);

    try {
      // _fitRoute() ya actualiza la cotización cuando routeConfirmed=true.
      // Antes volvíamos a pedir _refreshFareQuote() aquí y duplicábamos la espera.
      // _fitRoute() reinicia la tarifa al mínimo del servidor. Si el pasajero
      // escribió su propia oferta, la guardamos para devolvérsela después.
      final keptFare = fareManuallyEdited ? fare : null;
      await _fitRoute();
      if (!mounted) return;
      if (keptFare != null) {
        final quoteFloor = asDouble(fareQuote['minimum_allowed_fare']) ??
            asDouble(fareQuote['recommended_fare']);
        if (quoteFloor != null &&
            keptFare.toDouble() >= quoteFloor &&
            fare != keptFare) {
          setState(() {
            fare = keptFare;
            fareManuallyEdited = true;
          });
        }
      }
      // Pickup confirmation can change the route, zone and currency.
      // Use only the just-verified quote; a temporary network failure must
      // not let an outdated BOB/CLP amount reach createRideRequest.
      if (!passengerRideFareIsReady(fareQuote)) {
        _movePassengerSheet(_rideChooserSheetFraction(context));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(
            'No se pudo actualizar la tarifa del origen. Reintenta el precio.',
          )),
        );
        return;
      }

      final distanceMeters = const Distance().as(
        LengthUnit.Meter,
        LatLng(from.latitude, from.longitude),
        LatLng(to.latitude, to.longitude),
      );
      if (distanceMeters < 25) {
        setState(() {
          destination = null;
          routeConfirmed = false;
          routeDistanceKm = null;
          routeDurationMinutes = null;
          roadRoute = const [];
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_pickDestination());
        });
        return;
      }

      final resolvedAddresses = await Future.wait<String>([
        () async {
          if (!_isExpressPlaceholderAddress(from.label)) {
            return from.label.trim();
          }
          final resolved = await _expressReverseGeocodeAddress(
            LatLng(from.latitude, from.longitude),
          );
          return resolved ?? '';
        }(),
        () async {
          if (!_isExpressPlaceholderAddress(to.label)) {
            return to.label.trim();
          }
          final resolved = await _expressReverseGeocodeAddress(
            LatLng(to.latitude, to.longitude),
          );
          return resolved ?? '';
        }(),
      ]);
      if (!mounted) return;
      final resolvedPickupAddress = resolvedAddresses[0];
      final resolvedDestinationAddress = resolvedAddresses[1];
      // No descartes ni reinicies el punto cuando una búsqueda previa no
      // resolvió el texto. createRideRequest vuelve a resolver las coordenadas
      // con Photon y Nominatim antes de guardar la operación.

      // Carga central solo durante la publicación; al confirmar el servidor se
      // retira y la pantalla normal de búsqueda toma el control.
      // El pago previo del taxista extra va por fuera: la carga solo se ve
      // mientras se publica, no encima del diálogo de pago.
      if (_composingExtraTrip &&
          serviceType != 'delivery' &&
          (category == 'motorcycle' || category == 'motorcycle_comfort')) {
        await chooseExtraTripPayment(
          context,
          widget.service,
          fare.toDouble(),
          fareQuote['currency']?.toString() ?? '',
        );
        if (!mounted) return;
      }
      final createdRide = await runWithExtraPrepay<Map<String, dynamic>>(
        context,
        widget.service,
        currency: fareQuote['currency']?.toString() ?? '',
        () => runExpressPublishing<Map<String, dynamic>>(
          context,
          () => runWithWhatsAppVerification<Map<String, dynamic>>(context, () => widget.service.createRideRequest(
          category: category,
          serviceMode: serviceType == 'delivery' ? 'parcel' : 'taxi',
          parcelKind: serviceType == 'delivery' ? parcelKind : null,
          senderName: serviceType == 'delivery' ? parcelSenderName.text : null,
          senderPhone: serviceType == 'delivery' ? parcelSenderPhone.text : null,
          recipientName: serviceType == 'delivery' ? parcelRecipientName.text : null,
          recipientPhone: serviceType == 'delivery' ? parcelRecipientPhone.text : null,
          packageDetails: serviceType == 'delivery'
              ? parcelDescription.text : null,
          parcelPhotos: serviceType == 'delivery'
              ? List<String>.from(parcelPhotoPaths) : const [],
          pickupAddress: resolvedPickupAddress,
          destinationAddress: resolvedDestinationAddress,
          proposedFare: fare,
          pricingMode:
              _fixedChosen && serviceType != 'delivery' ? 'fixed' : null,
          paymentMethod: payment,
          useWallet: useWalletMixed &&
              serviceType != 'delivery' &&
              (payment == 'cash' || payment == 'driver_qr'),
          benefitCouponCode: _couponForRequest(serviceType),
          benefitCouponAuto: benefitCouponAuto,
          pickupLatitude: from.latitude,
          pickupLongitude: from.longitude,
          destinationLatitude: to.latitude,
          destinationLongitude: to.longitude,
          routeDistanceKm: routeDistanceKm,
          routeDurationMinutes: routeDurationMinutes,
          scheduledFor: scheduledFor,
          baseFare: fareQuote['base_amount'] as num?,
          demandMultiplier: fareQuote['demand_multiplier'] as num?,
          demandLevel: fareQuote['demand_level']?.toString(),
          demandRequests: (fareQuote['demand_requests'] as num?)?.toInt(),
          demandDrivers: (fareQuote['demand_drivers'] as num?)?.toInt(),
          demandSectorKey: fareQuote['demand_sector_key']?.toString(),
        )),
        ),
      );

      if (!mounted) return;
      setState(_clearBenefitCoupon);

      // Segundo (o tercer) mototaxi: ya está pagado. La pantalla principal pasa
      // a mostrar su búsqueda (como un viaje normal) hasta que un conductor lo
      // acepte; para cambiar de viaje se sale con la flecha y se ve la lista.
      if (createdRide['extra_trip'] == true) {
        ExpressService.setFocusedRideRequest(createdRide['id']?.toString());
        setState(() => passengerFlowMinimized = false);
      }

      final previous = cachedData;
      final optimistic = _PassengerStateData(
        service: widget.service,
        openRide: createdRide,
        saved: previous?.saved ?? const [],
        counterpart: previous?.counterpart,
        driverProfile: previous?.driverProfile,
        pendingRating: previous?.pendingRating,
        nearbyDrivers: previous?.nearbyDrivers ?? const [],
      );

      setState(() {
        loadRevision++;
        panelRevision++;
        passengerOfferOverlayRideId = createdRide['id']?.toString();
        passengerOfferOverlayRide = null;
        passengerOfferOverlayOffers = <Map<String, dynamic>>[];
        passengerOfferPresentationActive = false;
        passengerOfferPresentationEpoch++;
        cachedData = optimistic;
        homeFuture = Future.value(optimistic);
        destination = null;
        routeConfirmed = false;
        scheduledFor = null;
        routeDistanceKm = null;
        routeDurationMinutes = null;
        roadRoute = const [];
        fareManuallyEdited = false;
        parcelPhotoPaths.clear();
        parcelSenderName.clear();
        parcelSenderPhone.clear();
        parcelRecipientName.clear();
        parcelRecipientPhone.clear();
        parcelDescription.clear();
        parcelKind = 'moto';
      });

      mapController.move(
        LatLng(from.latitude, from.longitude),
        14.2,
      );
      _movePassengerSheet(.36);

      // La escucha debe arrancar en el mismo instante en que nace la solicitud.
      // Antes esperaba a que terminara _load(), y si una consulta secundaria
      // demoraba, la primera oferta quedaba invisible hasta recargar/tocar push.
      _syncPassengerOfferRealtime(optimistic);

      widget.onChanged();
      _refreshHome();
    } catch (e) {
      if (!mounted) return;
      if (e is ExtraPrepayCancelled) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se completó el pago del segundo mototaxi.'),
          ),
        );
        return;
      }
      final debtAction = await showCancellationDebtBlock(
        context,
        e,
        driver: false,
      );
      if (debtAction != null) {
        if (debtAction) {
          await Navigator.push<void>(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ExpressWalletPage(
                service: widget.service,
                driver: false,
              ),
            ),
          );
        }
        return;
      }
      // El mínimo cambió entre la cotización y la publicación (por ejemplo,
      // empezó o terminó una tarifa por horario). Se vuelve a cotizar y la
      // oferta solo sube si quedó por debajo del nuevo mínimo.
      if (e.toString().contains('tarifa mínima recomendada')) {
        unawaited(_refreshFareQuote());
        _movePassengerSheet(_rideChooserSheetFraction(context));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'La tarifa mínima cambió (por ejemplo, por el horario). '
              'Revisa el nuevo precio y confirma otra vez.',
            ),
          ),
        );
        return;
      }
      if ((e.toString().contains('Moto Plus está disponible') ||
          e.toString().contains('Moto Confort está disponible'))) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Moto Plus está disponible de 6:00 a 18:00. '
              'Puedes pedir Moto Express.',
            ),
          ),
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo solicitar el viaje. Inténtalo nuevamente.'),
        ),
      );
    } finally {
      if (mounted) setState(() => creating = false);
    }
  }

  Future<void> _selectOffer(Map<String, dynamic> offer) async {
    if (_expressOfflineBlocked(context)) return;
    if (passengerOfferActionBusy) return;
    setState(() => passengerOfferActionBusy = true);
    stopExpressAlertSound();
    try {
      final selectedTripId = await runExpressStateTransition<String>(
        context,
        processingTitle: 'Confirmando conductor…',
        processingSubtitle: 'Estamos reservando esta oferta para ti.',
        successTitle: 'Conductor confirmado',
        successSubtitle: 'Ya puedes seguir su llegada desde el mapa.',
        eventName: 'OFFER_SELECTED',
        action: () => widget.service.selectRideOffer(offer['id'].toString()),
      );
      lastAnimatedPassengerTripId = selectedTripId;
      lastAnimatedPassengerTripStatus = 'driver_assigned';
      if (!mounted) return;
      setState(() {
        passengerOfferPresentationActive = false;
        passengerOfferPresentationEpoch++;
        panelRevision++;
        passengerOfferOverlayRide = null;
        passengerOfferOverlayOffers = <Map<String, dynamic>>[];
        final current = cachedData;
        if (current != null) {
          cachedData = _PassengerStateData(
            service: current.service,
            openRide: current.openRide,
            activeTrip: current.activeTrip,
            activeDelivery: current.activeDelivery,
            offers: const [],
            saved: current.saved,
            counterpart: current.counterpart,
            driverProfile: current.driverProfile,
            driverVehicle: current.driverVehicle,
            pendingRating: current.pendingRating,
            viewedCount: current.viewedCount,
            viewers: current.viewers,
            nearbyDrivers: current.nearbyDrivers,
          );
          homeFuture = Future.value(cachedData!);
        }
      });
      _refreshHome();
      widget.onChanged();
    } catch (e, stack) {
      if (!mounted) return;
      unawaited(AppErrorReporter.capture(e, stack,
          source: 'offer_accept', screen: 'driver_offer', eventName: 'OFFER_ACCEPT_FAILED'));
      final debtAction = await showCancellationDebtBlock(
        context,
        e,
        driver: false,
      );
      if (debtAction != null) {
        if (debtAction) {
          await Navigator.push<void>(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ExpressWalletPage(
                service: widget.service,
                driver: false,
              ),
            ),
          );
        }
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyRideOfferError(e))),
      );
      _refreshHome();
    } finally {
      if (mounted) setState(() => passengerOfferActionBusy = false);
    }
  }

  Future<void> _declineOffer(Map<String, dynamic> offer) async {
    if (passengerOfferActionBusy) return;
    setState(() => passengerOfferActionBusy = true);
    stopExpressAlertSound();
    try {
      await widget.service.declineRideOffer(offer['id'].toString());
      if (!mounted) return;
      setState(() {
        passengerOfferOverlayOffers = passengerOfferOverlayOffers
            .where((row) => row['id']?.toString() != offer['id']?.toString())
            .toList();
        if (passengerOfferOverlayOffers.isEmpty) {
          passengerOfferOverlayRide = null;
          passengerOfferPresentationActive = false;
          passengerOfferPresentationEpoch++;
          panelRevision++;
        }
      });
      _refreshHome();
    } catch (_) {
      if (!mounted) return;
      _refreshHome();
    } finally {
      if (mounted) setState(() => passengerOfferActionBusy = false);
    }
  }

  void _showCancellingMessage(String label) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Row(
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Text('Cancelando $label…'),
            ],
          ),
        ),
      );
  }

  void _showCancelledMessage(String label) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('$label cancelado correctamente.')),
      );
  }

  Future<bool> _rideStillOpen(String rideId) async {
    try {
      final state = await widget.service
          .passengerHomeState()
          .timeout(const Duration(seconds: 6));

      final rawRide = state['open_ride'];
      if (rawRide is Map && rawRide['id']?.toString() == rideId) {
        return true;
      }

      final rawTrip = state['active_trip'];
      if (rawTrip is Map) {
        final linkedRideId = rawTrip['ride_request_id']?.toString() ??
            (rawTrip['ride_requests'] is Map
                ? (rawTrip['ride_requests'] as Map)['id']?.toString()
                : null);
        if (linkedRideId == rideId) return true;
      }

      return false;
    } catch (_) {
      return true;
    }
  }

  Future<bool> _tripStillActive(String tripId) async {
    try {
      final state = await widget.service
          .passengerHomeState()
          .timeout(const Duration(seconds: 6));
      final raw = state['active_trip'];
      return raw is Map && raw['id']?.toString() == tripId;
    } catch (_) {
      return true;
    }
  }

  Future<bool> _deliveryStillActive(String deliveryId) async {
    try {
      final state = await widget.service
          .passengerHomeState()
          .timeout(const Duration(seconds: 6));
      final raw = passengerActiveDeliveryOrNull(state['active_delivery']);
      return raw != null && raw['id']?.toString() == deliveryId;
    } catch (_) {
      return true;
    }
  }

  Future<void> _cancelOpenRide(Map<String, dynamic> ride) async {
    final reason = await askExpressCancellationReason(context, 'solicitud');
    if (reason == null || !mounted) return;

    final rideId = ride['id'].toString();
    final confirmedFee = await confirmRideRequestCancellationFee(
      context,
      widget.service,
      rideId,
    );
    if (confirmedFee == null || !mounted) return;
    final previous = cachedData;

    setState(() {
      loadRevision++;
      panelRevision++;
      cancellingRideId = rideId;
      locallyCancelledRideIds.add(rideId);
      if (previous != null) {
        cachedData = _PassengerStateData(
          service: previous.service,
          activeTrip: previous.activeTrip,
          activeDelivery: previous.activeDelivery,
          saved: previous.saved,
          counterpart: previous.counterpart,
          driverProfile: previous.driverProfile,
          pendingRating: previous.pendingRating,
          nearbyDrivers: previous.nearbyDrivers,
        );
        homeFuture = Future.value(cachedData!);
      }
      routeConfirmed = false;
      destination = null;
      routeDistanceKm = null;
      routeDurationMinutes = null;
      roadRoute = const [];
    });
    _movePassengerSheet(.50);
    _showCancellingMessage('la solicitud');

    try {
      await widget.service
          .cancelRideRequest(
            rideId,
            reason: reason,
            confirmedFee: confirmedFee,
          )
          .timeout(const Duration(seconds: 8));

      if (!mounted) return;
      _showCancelledMessage('Viaje');
      widget.onHardReset();
    } catch (_) {
      if (!mounted) return;

      final stillOpen = await _rideStillOpen(rideId);
      if (!mounted) return;

      if (!stillOpen) {
        _showCancelledMessage('Viaje');
        widget.onHardReset();
        return;
      }

      setState(() {
        cancellingRideId = null;
        locallyCancelledRideIds.remove(rideId);
        if (previous != null) {
          cachedData = previous;
          homeFuture = Future.value(previous);
        }
      });
      _refreshHome();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo confirmar la cancelación. Inténtalo nuevamente.',
            ),
          ),
        );
    }
  }

  Future<void> _cancelActiveTrip(Map<String, dynamic> trip) async {
    final reason = await askExpressCancellationReason(context, 'viaje');
    if (reason == null || !mounted) return;

    final tripId = trip['id'].toString();
    final confirmedFee = await confirmTripCancellationFee(
      context,
      widget.service,
      tripId,
    );
    if (confirmedFee == null || !mounted) return;
    final previous = cachedData;

    setState(() {
      loadRevision++;
      panelRevision++;
      cancellingTripId = tripId;
      locallyCancelledTripIds.add(tripId);
      if (previous != null) {
        cachedData = _PassengerStateData(
          service: previous.service,
          openRide: previous.openRide,
          activeDelivery: previous.activeDelivery,
          offers: previous.offers,
          saved: previous.saved,
          counterpart: previous.counterpart,
          driverProfile: previous.driverProfile,
          pendingRating: previous.pendingRating,
          viewedCount: previous.viewedCount,
          viewers: previous.viewers,
          nearbyDrivers: previous.nearbyDrivers,
        );
        homeFuture = Future.value(cachedData!);
      }
    });
    _showCancellingMessage('el viaje');

    try {
      await widget.service
          .cancelTrip(
            tripId,
            reason: reason,
            confirmedFee: confirmedFee,
          )
          .timeout(const Duration(seconds: 8));

      if (!mounted) return;
      _showCancelledMessage('Viaje');
      widget.onHardReset();
    } catch (_) {
      if (!mounted) return;

      final stillActive = await _tripStillActive(tripId);
      if (!mounted) return;

      if (!stillActive) {
        _showCancelledMessage('Viaje');
        widget.onHardReset();
        return;
      }

      setState(() {
        cancellingTripId = null;
        locallyCancelledTripIds.remove(tripId);
        if (previous != null) {
          cachedData = previous;
          homeFuture = Future.value(previous);
        }
      });
      _refreshHome();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo cancelar el viaje. Inténtalo nuevamente.',
            ),
          ),
        );
    }
  }

  Future<void> _cancelActiveDelivery(Map<String, dynamic> delivery) async {
    final reason = await askExpressCancellationReason(context, 'delivery');
    if (reason == null || !mounted) return;

    final deliveryId = delivery['id'].toString();
    final previous = cachedData;

    setState(() {
      loadRevision++;
      panelRevision++;
      cancellingDeliveryId = deliveryId;
      locallyCancelledDeliveryIds.add(deliveryId);
      if (previous != null) {
        cachedData = _PassengerStateData(
          service: previous.service,
          openRide: previous.openRide,
          activeTrip: previous.activeTrip,
          offers: previous.offers,
          saved: previous.saved,
          counterpart: previous.counterpart,
          driverProfile: previous.driverProfile,
          pendingRating: previous.pendingRating,
          viewedCount: previous.viewedCount,
          viewers: previous.viewers,
          nearbyDrivers: previous.nearbyDrivers,
        );
        homeFuture = Future.value(cachedData!);
      }
    });
    _showCancellingMessage('el delivery');

    try {
      await widget.service
          .cancelDelivery(deliveryId, reason: reason)
          .timeout(const Duration(seconds: 8));

      if (!mounted) return;
      _showCancelledMessage('Delivery');
      widget.onHardReset();
    } catch (_) {
      if (!mounted) return;

      final stillActive = await _deliveryStillActive(deliveryId);
      if (!mounted) return;

      if (!stillActive) {
        _showCancelledMessage('Delivery');
        widget.onHardReset();
        return;
      }

      setState(() {
        cancellingDeliveryId = null;
        locallyCancelledDeliveryIds.remove(deliveryId);
        if (previous != null) {
          cachedData = previous;
          homeFuture = Future.value(previous);
        }
      });
      _refreshHome();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo cancelar el delivery. Inténtalo nuevamente.',
            ),
          ),
        );
    }
  }

  Future<void> _openPassengerTripInWaze(Map<String, dynamic> trip) async {
    final rawRide = trip['ride_requests'];
    final ride = rawRide is Map
        ? Map<String, dynamic>.from(rawRide)
        : <String, dynamic>{};
    final status = trip['status']?.toString() ?? 'driver_assigned';
    final beforePickup = const {
      'driver_assigned',
      'driver_arriving',
      'driver_waiting',
      'passenger_on_way',
    }.contains(status);
    final latitude = asDouble(
      ride[beforePickup ? 'pickup_latitude' : 'destination_latitude'],
    );
    final longitude = asDouble(
      ride[beforePickup ? 'pickup_longitude' : 'destination_longitude'],
    );
    if (latitude == null || longitude == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Este viaje todavía no tiene coordenadas para abrir Waze.'),
        ),
      );
      return;
    }

    final latLng = '$latitude,$longitude';
    final appUri = Uri.parse('waze://?ll=$latLng&navigate=yes');
    // La coma de «lat,lng» va literal: con Uri.https se codifica como %2C y
    // Waze web no la interpreta como coordenadas.
    final webUri = Uri.parse(
      'https://waze.com/ul?ll=$latLng&navigate=yes&zoom=17',
    );
    try {
      if (await canLaunchUrl(appUri)) {
        final opened = await launchUrl(
          appUri,
          mode: LaunchMode.externalApplication,
        );
        if (opened) return;
      }
      final opened = await launchUrl(
        webUri,
        mode: LaunchMode.externalApplication,
      );
      if (opened) return;
    } catch (_) {}

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No se pudo abrir Waze.')),
    );
  }

  void _openDeliveryTracking(Map<String, dynamic> delivery) {
    final driverId = delivery['courier_id']?.toString();
    if (driverId == null) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceTrackingPage(
          title: 'Seguimiento del delivery',
          status: delivery['status']?.toString() ?? '',
          driverId: driverId,
          pickupLatitude: asDouble(delivery['pickup_latitude']),
          pickupLongitude: asDouble(delivery['pickup_longitude']),
          destinationLatitude: asDouble(delivery['dropoff_latitude']),
          destinationLongitude: asDouble(delivery['dropoff_longitude']),
        ),
      ),
    );
  }

  void _onConnectivityChanged() {
    // Al recuperar la conexión se sincroniza una sola vez, sin duplicar lecturas.
    if (!mounted || !ExpressConnectivityMonitor.instance.isOnline) return;
    _refreshHome();
  }

  @override
  void dispose() {
    ExpressMapProvider.vectorMapEnabled.removeListener(_onMapStyleChanged);
    ExpressMapProvider.vectorMapFailed.removeListener(_onMapStyleChanged);
    _nearby.dispose();
    ExpressConnectivityMonitor.instance.removeListener(_onConnectivityChanged);
    benefitCoupon.dispose();
    if (renewalDecisionOpen && renewalDecisionRideId != null) {
      unawaited(
        widget.service.cancelRideRequest(
          renewalDecisionRideId!,
          reason: 'Sin respuesta al vencer la búsqueda',
        ),
      );
    }
    passengerMapPositionSubscription?.cancel();
    passengerCompassSubscription?.cancel();
    _tripActions.dispose();
    WidgetsBinding.instance.removeObserver(this);
    searchRenewalWatch?.cancel();
    _searchCameraTimer?.cancel();
    timer?.cancel();
    passengerOfferRealtimeDebounce?.cancel();
    zoneServiceCatalogDebounce?.cancel();
    passengerOfferBootstrapTimer?.cancel();
    passengerCriticalStateTimer?.cancel();
    passengerLiveOfferTimer?.cancel();
    zoneServiceCatalogChannel?.unsubscribe();
    passengerDriverLocationChannel?.unsubscribe();
    unawaited(passengerOfferRealtimeSubscription?.cancel());
    unawaited(passengerForegroundPushSubscription?.cancel());
    mapController.dispose();
    sheetController.dispose();
    for (final field in [
      parcelSenderName, parcelSenderPhone, parcelRecipientName,
      parcelRecipientPhone, parcelDescription,
    ]) { field.dispose(); }
    super.dispose();
  }

  /// Botones de la notificación de seguimiento (Contactar, Compartir, Ya voy,
  /// SOS, Calificar): acceso directo a la MISMA función que el botón de la app.
  late final PassengerTripActionBridge _tripActions = PassengerTripActionBridge(
    onAvailable: () => unawaited(_consumeTripNotificationAction()),
  );
  bool _tripActionRunning = false;

  Future<void> _consumeTripNotificationAction() async {
    if (_tripActionRunning) return;
    _tripActionRunning = true;
    try {
      final item = await _tripActions.consume();
      if (item == null) return;
      // En arranque en frío los datos del viaje tardan: se espera un poco.
      for (var attempt = 0; attempt < 10; attempt++) {
        if (!mounted) return;
        if (_runTripNotificationAction(item)) return;
        await Future<void>.delayed(const Duration(milliseconds: 700));
      }
    } finally {
      _tripActionRunning = false;
    }
  }

  /// Devuelve true si ya se resolvió (ejecutada o descartada por no aplicar) y
  /// false si aún faltan datos. Solo actúa si trip_id es el viaje activo del
  /// pasajero (o, para «Calificar», el viaje recién terminado pendiente de calificar).
  bool _runTripNotificationAction(TripNotificationAction item) {
    final data = cachedData;
    if (data == null) return false;
    final trip = data.activeTrip;
    final activeId = trip?['id']?.toString();
    if (item.action == 'rate') {
      final pending = data.pendingRating;
      if (pending == null) return false;
      if (pending['kind']?.toString() != 'trip' ||
          pending['id']?.toString() != item.tripId) {
        return true;
      }
      unawaited(_ratePending(pending));
      return true;
    }
    if (trip == null || activeId != item.tripId) {
      // Sin viaje coincidente solo se abre la app.
      return data.activeTrip != null || data.activeDelivery != null ||
          data.openRide != null;
    }
    switch (item.action) {
      case 'contact':
        // Igual que el botón del viaje: contacto si está visible, si no el chat.
        final visible = tripContactButtonVisible(
          switches: TripContactSwitches.fromSettings(runtimeSettings),
          status: trip['status']?.toString(),
          isParcel: _expressIsParcelTrip(trip),
          isRestaurant: tripIsRestaurantOrder(trip),
        );
        if (visible) {
          unawaited(openTripContact(
            context: context,
            service: data.service,
            trip: trip,
            asDriver: false,
            switches: TripContactSwitches.fromSettings(runtimeSettings),
          ));
        } else {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ServiceChatPage(
                service: data.service,
                title: _expressIsParcelTrip(trip)
                    ? 'Chat del envío' : 'Chat del viaje',
                tripId: activeId!,
              ),
            ),
          );
        }
        return true;
      case 'share':
        unawaited(shareExpressTrip(
          context, data.service, trip, data.counterpart, data.driverVehicle,
        ));
        return true;
      case 'sos':
        // raiseExpressTripEmergency pide su confirmación antes de registrar nada.
        unawaited(raiseExpressTripEmergency(context, data.service, activeId!));
        return true;
      case 'coming':
        if (trip['status']?.toString() == 'driver_waiting' &&
            trip['passenger_on_way_at']?.toString().isNotEmpty != true) {
          unawaited(data.service
              .acknowledgeDriverWaiting(activeId!)
              .catchError((Object _) => false));
        }
        return true;
    }
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_consumeTripNotificationAction());
      ExpressConnectivityMonitor.instance.onAppResumed();
      ExpressCallPresence.start(widget.service);
      unawaited(syncDriverPushOverlayState(widget.service));
      unawaited(syncOverlayCallPreference(widget.service).then((granted) {
        if (mounted) setState(() => overlayAllowed = granted);
      }));
      unawaited(_refreshPassengerLiveOfferState());
      unawaited(_refreshPassengerCriticalState());
      _refreshHome();
    }

    if (state == AppLifecycleState.paused) {
      ExpressCallPresence.stop();
    }

    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.inactive ||
            state == AppLifecycleState.detached) &&
        renewalDecisionOpen &&
        renewalDecisionRideId != null) {
      final rideId = renewalDecisionRideId!;
      renewalDecisionOpen = false;
      renewalDecisionRideId = null;
      unawaited(
        widget.service.cancelRideRequest(
          rideId,
          reason: 'Sin respuesta al vencer la búsqueda',
        ),
      );
    }
  }

  Widget _buildPassengerBottomPanel(
    ScrollController? controller,
    _PassengerStateData data,
  ) {
    if (destination != null) _ensurePickupGpsAddress();
    return _PassengerBottomPanel(
                      controller: controller,
                      data: data,
                    zoneId: activeZone?['id']?.toString(),
                    services: rideServices,
                    settings: runtimeSettings,
                    zoneName: activeZone?['name']?.toString(),
                    currencyCode: passengerRideCurrency(
                      fareQuote: fareQuote,
                      activeZone: activeZone,
                      routeConfirmed: routeConfirmed,
                    ),
                    serviceType: serviceType,
                    parcelAvailable: parcelAvailable,
                    parcelKind: parcelKind,
                    onParcelKind: (kind) {
                      final changed = parcelKind != kind;
                      setState(() {
                        parcelKind = kind;
                        if (changed && routeConfirmed) {
                          fareManuallyEdited = false;
                          fareQuote = const <String, dynamic>{};
                          quoting = true;
                          ++fareQuoteEpoch;
                        }
                      });
                      if (changed && routeConfirmed) {
                        unawaited(_refreshFareQuote());
                      }
                    },
                    parcelSenderName: parcelSenderName,
                    parcelSenderPhone: parcelSenderPhone,
                    parcelRecipientName: parcelRecipientName,
                    parcelRecipientPhone: parcelRecipientPhone,
                    parcelDescription: parcelDescription,
                    parcelPhotoCount: parcelPhotoPaths.length,
                    parcelPhotosUploading: parcelPhotosUploading,
                    onAddParcelPhotos: _addParcelPhotos,
                    category: category,
                    payment: payment,
                    fare: fare,
                    fareReady: passengerRideFareIsReady(fareQuote),
                    fixedPrice: _fixedChosen,
                    serviceFares: serviceFares,
                    priceChoice: _bothPrices
                        ? RidePriceChoice(
                            selected: priceChoice,
                            fixedAmount: _fixedAmount(),
                            offerAmount: _offerAmount(),
                            onSelect: _choosePriceMode,
                          )
                        : null,
                    demandQuote: fareQuote,
                    minimumFare: (_bothPrices && _fixedChosen
                            ? _fixedAmount()
                            : null) ??
                        asDouble(fareQuote['minimum_allowed_fare']) ??
                            asDouble(fareQuote['recommended_fare']) ??
                            fare.toDouble(),
                    fareIncrement:
                        asDouble(fareQuote['fare_rounding_increment']) ??
                            (passengerRideCurrency(
                              fareQuote: fareQuote,
                              activeZone: activeZone,
                              routeConfirmed: routeConfirmed,
                            ) == 'CLP' ? 1.0 : 0.01),
                    scheduledFor: scheduledFor,
                    pickup: pickup,
                    destination: destination,
                    routeDistanceKm: routeDistanceKm,
                    routeDurationMinutes: routeDurationMinutes,
                    routing: routing,
                    quoting: quoting,
                    creating: creating,
                    routeConfirmed: routeConfirmed,
                    autoAcceptNearest: autoAcceptNearest,
                    onAutoAcceptNearest: _setAutoAcceptNearest,
                    onType: _setServiceType,
                    onCategory: (value) {
                      if (category == value) return;
                      setState(() {
                        category = value;
                        fareManuallyEdited = false;
                        fareQuote = const <String, dynamic>{};
                        quoting = true;
                        ++fareQuoteEpoch;
                      });
                      _refreshHome();
                      unawaited(_refreshFareQuote());
                    },
                    onRetryFare: () => unawaited(_refreshFareQuote()),
                    onPayment: (value) {
                      setState(() {
                        payment = value;
                        paymentChosenByUser = true;
                        if (value != 'wallet' && walletFixedPrice) {
                          walletFixedPrice = false;
                          // Vuelve a la tarifa de la fila que tenía elegida.
                          if (_bothPrices && !_fixedChosen) {
                            fare = _offerAmount() ?? fare;
                          }
                        }
                      });
                      if (value == 'wallet') unawaited(_refreshWalletFixedPrice());
                      _onPaymentChangedForCoupons();
                    },
                    useWalletMixed: useWalletMixed,
                    onUseWalletMixed: (value) => setState(() => useWalletMixed = value),
                    benefitCouponCode: benefitCoupon.text.trim(),
                    benefitCouponDiscount: (benefitCouponFare ==
                                (_couponOnHold ? _fixedAmount() : fare) ||
                            (_couponValidations > 0 &&
                                benefitCoupon.text.trim().isNotEmpty))
                        ? benefitCouponDiscount
                        : 0,
                    benefitCouponAuto: benefitCouponAuto,
                    onRemoveCoupon: () {
                      // Si lo quita a propósito, el cupón automático no se vuelve a poner solo.
                      setState(() {
                        _autoCouponDismissed = true;
                        _clearBenefitCoupon();
                      });
                    },
                    couponsAllowed: _couponAllowed,
                    onCoupon: () => _chooseCoupon(),
                    availableCoupons: _couponsToOffer(),
                    onAddCoupon: _addAvailableCoupon,
                    onFare: (value) {
                      setState(() {
                        final floor =
                            asDouble(fareQuote['minimum_allowed_fare']) ??
                                asDouble(fareQuote['recommended_fare']) ??
                                fare.toDouble();
                        fare = value.toDouble() < floor ? floor : value;
                        fareManuallyEdited = true;
                        // El cupón se vuelve a validar con la tarifa nueva. Si está
                        // en espera del precio fijo, la oferta no lo cambia.
                        if (!_couponOnHold && benefitCouponFare != fare) {
                          benefitCouponDiscount = 0;
                          benefitCouponFare = null;
                        }
                      });
                      final code = benefitCoupon.text.trim();
                      if (code.isNotEmpty &&
                          !_couponOnHold &&
                          serviceType != 'delivery') {
                        unawaited(_validateBenefitCoupon(code, announce: false));
                      }
                    },
                    onSchedule: (value) {
                      setState(() => scheduledFor = value);
                      unawaited(_refreshScheduledFixedPrice());
                      // La tarifa por horario depende de la hora del viaje: se vuelve a cotizar.
                      if (routeConfirmed) unawaited(_refreshFareQuote());
                    },
                    pickupFromGps: _pickupFromGps,
                    pickupGpsAddress: _pickupGpsAddress,
                    onPickup: _pickPickup,
                    onDestination: _pickDestination,
                    onConfirmRoute: _confirmRoute,
                    onReviewRoute: _editRoute,
                    onCreate: _createService,
                    onOffer: _selectOffer,
                    onDeclineOffer: _declineOffer,
                    onExpireOffer: _expirePassengerOffer,
                    onCancelRide: _cancelOpenRide,
                    onFixedExpired: _cancelExpiredRideSilently,
                    onFixedAdvanced: _refreshHome,
                    onQueuedChanged: _onQueuedDriverChanged,
                    onSearchDriverChanged: _onSearchDriverChanged,
                    onCancelTrip: _cancelActiveTrip,
                    onCancelDelivery: _cancelActiveDelivery,
                    onTripTracking: _openPassengerTripInWaze,
                    onDeliveryTracking: _openDeliveryTracking,
                    onRatePending: _ratePending,
                    onHistory: widget.onHistory,
                  
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_PassengerStateData>(
      future: homeFuture,
      builder: (context, snapshot) {
            final homePanelFraction = _passengerHomeSheetFraction(context);
        final rideChooserFraction =
            _rideChooserSheetFraction(context);

        // cachedData es la fuente visual de verdad. FutureBuilder conserva
        // temporalmente snapshot.data de la Future anterior al cambiar de
        // consulta; usar ese snapshot podía resucitar una solicitud que ya
        // había sido cancelada y mantener vivo el contador de búsqueda.
        final data = _visiblePassengerData(cachedData ?? snapshot.data);
        _observePassengerTripTransition(data);
        _observePassengerCompletion(data);
        // La tarjeta de calificación se muestra solo sin servicio activo: la
        // hoja de confirmación debe crecer con ella para no recortarla.
        final hasPendingRatingCard = data?.pendingRating != null &&
            data?.activeTrip == null &&
            data?.activeDelivery == null &&
            data?.openRide == null;
        final confirmRouteFraction = _routeConfirmationSheetFraction(
          context,
          hasPendingRating: hasPendingRatingCard,
        );
        final initialLoading = data == null;
        final nowUtc = DateTime.now().toUtc();

        final dataRideId = data?.openRide?['id']?.toString();
        final overlayRideMatches = passengerOfferOverlayRideId != null &&
            (passengerOfferOverlayRideId == dataRideId ||
                passengerOfferOverlayRide != null);
        final useOfferOverlay =
            overlayRideMatches && passengerOfferOverlayOffers.isNotEmpty;

        final Map<String, dynamic>? offerRide;
        final List<Map<String, dynamic>> offerSource;
        if (passengerLiveOfferStateReady) {
          offerRide = passengerLiveOfferRide;
          offerSource = passengerLiveOffers;
        } else if (useOfferOverlay) {
          offerRide = passengerOfferOverlayRide ?? data?.openRide;
          offerSource = passengerOfferOverlayOffers;
        } else {
          offerRide = data?.openRide;
          offerSource = data?.offers ?? const <Map<String, dynamic>>[];
        }

        final usingAuthoritativeLiveOffers =
            passengerLiveOfferStateReady &&
            identical(offerSource, passengerLiveOffers);

        final effectivePassengerOffers = offerSource.where((offer) {
          if (offer['status']?.toString() != 'pending') return false;

          // El feed vivo viene directamente del RPC autoritativo del servidor.
          // Una expiración local antigua nunca puede ocultar una oferta que
          // Supabase todavía devuelve como pendiente y vigente.
          if (!usingAuthoritativeLiveOffers &&
              locallyExpiredPassengerOfferKeys.contains(
                _passengerOfferPresentationKey(offer),
              )) {
            return false;
          }

          final expiresAt =
              DateTime.tryParse(offer['expires_at']?.toString() ?? '')?.toUtc();
          return expiresAt == null || expiresAt.isAfter(nowUtc);
        }).toList();

        final hasPassengerOffers = offerRide != null &&
            !_isScheduledLater(offerRide) &&
            effectivePassengerOffers.isNotEmpty;

        final compactSearching = data != null &&
            data.openRide != null &&
            !_isScheduledLater(data.openRide!) &&
            !hasPassengerOffers;
        final submittingRide = creating &&
            data?.openRide == null &&
            data?.activeTrip == null &&
            data?.activeDelivery == null;
        final hasActivePassengerService =
            data?.activeTrip != null || data?.activeDelivery != null;
        final activePassengerStatus =
            data?.activeTrip?['status']?.toString() ?? '';
        final passengerTripNavigationLocked =
            _passengerTripNavigationLocked(data?.activeTrip);
        final effectivePassengerFlowMinimized =
            passengerTripNavigationLocked ? false : passengerFlowMinimized;
        final rawPassengerFlowActive = destination != null ||
            submittingRide ||
            data?.openRide != null ||
            hasPassengerOffers ||
            hasActivePassengerService;
        final passengerFlowActive =
            rawPassengerFlowActive && !effectivePassengerFlowMinimized;
        // Pidiendo otro viaje desde el inicio tampoco se ve la barra inferior.
        _reportPassengerFlowState(passengerFlowActive ||
            (effectivePassengerFlowMinimized &&
                _composingExtraTrip &&
                destination != null));
        _reportPassengerTripNavigationLock(passengerTripNavigationLocked);
        if (passengerTripNavigationLocked && passengerFlowMinimized) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && passengerFlowMinimized) {
              setState(() => passengerFlowMinimized = false);
            }
          });
        }

        final activePassengerPanelFraction = data?.activeDelivery != null
            ? .56
            : switch (activePassengerStatus) {
                'driver_assigned' || 'driver_arriving' => .62,
                'driver_waiting' || 'passenger_on_way' => .58,
                'in_progress' => .43,
                'emergency' => .48,
                _ => .52,
              };
        final passengerSetupFlow = destination != null &&
            data?.openRide == null &&
            data?.activeTrip == null &&
            data?.activeDelivery == null &&
            !creating;
        final minimizedFlowTitle = hasActivePassengerService
            ? 'Viaje activo'
            : data?.openRide != null
                ? 'Solicitud activa'
                : 'Preparando viaje';

        ExpressDiagnosticsHub.updatePassengerUi(
          openRideId: data?.openRide?['id']?.toString(),
          uiOfferCount: effectivePassengerOffers.length,
          searchPanelMounted: compactSearching,
          offersCardMounted: hasPassengerOffers,
          loadRevision: loadRevision,
          panelRevision: panelRevision,
        );

        if (passengerLiveOfferStateReady &&
            passengerLiveOffers.isNotEmpty &&
            !hasPassengerOffers) {
          unawaited(
            AppErrorReporter.warning(
              'El feed vivo tiene ofertas pero la tarjeta no está montada.',
              source: 'passenger_offer_ui',
              screen: 'passenger_home',
              eventName: 'LIVE_OFFERS_NOT_MOUNTED',
              context: {
                'live_offer_count': passengerLiveOffers.length,
                'effective_offer_count': effectivePassengerOffers.length,
                'live_ride_id': passengerLiveOfferRide?['id']?.toString(),
                'data_ride_id': data?.openRide?['id']?.toString(),
                'panel_revision': panelRevision,
                'load_revision': loadRevision,
              },
            ),
          );
        } else if (passengerLiveOffers.isNotEmpty && hasPassengerOffers) {
          unawaited(
            AppErrorReporter.event(
              'LIVE_OFFERS_CARD_MOUNTED',
              source: 'passenger_offer_ui',
              screen: 'passenger_home',
              context: {
                'offer_count': effectivePassengerOffers.length,
                'ride_id': offerRide['id']?.toString(),
              },
            ),
          );
        }

        final searchingNow = data != null &&
            data.openRide != null &&
            !_isScheduledLater(data.openRide!);
        final markers = <Marker>[];
        final lines = <Polyline>[];

        // «Varios mototaxis»: al salir del viaje con la flecha, el mapa vuelve
        // a ser el del inicio (sin la ruta ni el conductor del viaje).
        final activeTrip = (effectivePassengerFlowMinimized &&
                extraTripsAllowLeave)
            ? null
            : data?.activeTrip;
        if (activeTrip != null) {
          final status = activeTrip['status']?.toString() ?? 'driver_assigned';
          final ride = activeTrip['ride_requests'] is Map
              ? Map<String, dynamic>.from(activeTrip['ride_requests'] as Map)
              : <String, dynamic>{};
          final driverLat = asDouble(data?.driverProfile?['latitude']);
          final driverLng = asDouble(data?.driverProfile?['longitude']);
          final driverPoint = driverLat != null && driverLng != null
              ? LatLng(driverLat, driverLng)
              : null;
          final pickupLat = asDouble(ride['pickup_latitude']);
          final pickupLng = asDouble(ride['pickup_longitude']);
          final pickupPoint = pickupLat != null && pickupLng != null
              ? LatLng(pickupLat, pickupLng)
              : null;
          final destinationLat = asDouble(ride['destination_latitude']);
          final destinationLng = asDouble(ride['destination_longitude']);
          final destinationPoint =
              destinationLat != null && destinationLng != null
                  ? LatLng(destinationLat, destinationLng)
                  : null;

          final beforePickup =
              status == 'driver_assigned' || status == 'driver_arriving';
          final inTrip = status == 'in_progress' || status == 'emergency';
          final target = beforePickup
              ? pickupPoint
              : inTrip
                  ? destinationPoint
                  : null;

          if (driverPoint != null) {
            final activeVehicleType = expressMapVehicleType(
              data?.driverVehicle?['vehicle_type'],
              summary: data?.driverProfile?['vehicle_summary']?.toString(),
            );
            // Minutos de llegada que se ven arriba del marcador compacto.
            String? driverEtaTag;
            if (target != null) {
              final meters = const Distance().as(
                LengthUnit.Meter,
                driverPoint,
                target,
              );
              driverEtaTag =
                  '${math.max(1, (meters / 1000 / 22 * 60).round())} min';
            }
            final tripRide = activeTrip['ride_requests'] is Map
                ? Map<String, dynamic>.from(activeTrip['ride_requests'] as Map)
                : const <String, dynamic>{};
            markers.add(
              mapVehicleMarker(
                key: ValueKey('passenger-driver-${activeTrip['id']}'),
                point: driverPoint,
                kind: mapVehicleKind(
                  vehicleType: activeVehicleType,
                  category: tripRide['category']?.toString(),
                ),
                headingDegrees:
                    asDouble(data?.driverProfile?['heading_degrees']),
                tag: driverEtaTag,
                scale: _expressMapMarkerScale(passengerMapZoom),
              ),
            );
          }
          if (target != null) {
            markers.add(
              mapPointMarker(
                point: target,
                width: 50,
                height: 50,
                color: beforePickup ? expressBlue : const Color(0xFF12B76A),
                label: beforePickup ? 'A' : 'B',
                stick: true,
                // Mismo lenguaje visual que el conductor: A azul (recogida),
                // B verde (destino). Antes el destino era un pin oscuro.
                classic: beforePickup
                    ? const _RoutePointMapPin(
                        label: 'A',
                        background: expressBlue,
                      )
                    : const _RoutePointMapPin(
                        label: 'B',
                        background: Color(0xFF12B76A),
                      ),
              ),
            );
          }
          if (driverPoint != null && target != null) {
            _refreshPassengerActiveRoadRoute(
              activeTrip['id'].toString(),
              status,
              driverPoint,
              target,
            );
            if (passengerActiveRoadRoute.length >= 2) {
              lines.add(
                Polyline(
                  points: passengerActiveRoadRoute,
                  strokeWidth: 5,
                  color: expressBlue,
                ),
              );
            }
            final stageKey = activeTrip['id'].toString() + ':' + status;
            _followPassengerActiveTrip(stageKey, driverPoint, target);
          }
        } else {
          passengerMapTripStageKey = null;
          passengerLastMapFollowPoint = null;
          passengerLastMapFollowAt = null;
          passengerActiveRoadRouteKey = null;
          passengerActiveRoadRoute = const [];

          if (data?.openRide != null &&
              !_isScheduledLater(data!.openRide!)) {
            final radarLat = asDouble(data.openRide!['pickup_latitude']);
            final radarLng = asDouble(data.openRide!['pickup_longitude']);
            if (radarLat != null && radarLng != null) {
              markers.add(
                Marker(
                  point: LatLng(radarLat, radarLng),
                  width: 250,
                  height: 250,
                  child: const IgnorePointer(child: _MapSearchRadar()),
                ),
              );
            }
          }

          final pickupNearMe = pickup != null &&
              current != null &&
              const Distance().as(
                    LengthUnit.Meter,
                    LatLng(pickup!.latitude, pickup!.longitude),
                    current!,
                  ) <
                  15;
          if (pickup != null && searchingNow) {
            // Buscando conductor: solo el ícono de recogida con el radar.
            markers.add(
              Marker(
                point: LatLng(pickup!.latitude, pickup!.longitude),
                width: 44,
                height: 66,
                alignment: Alignment.topCenter,
                child: SquarePointPin(
                  icon: Icons.person_rounded,
                  dark: Theme.of(context).brightness == Brightness.dark,
                ),
              ),
            );
          } else if (pickup != null &&
              !pickupNearMe &&
              (destination != null ||
                  data?.openRide != null ||
                  data?.activeTrip != null ||
                  data?.activeDelivery != null)) {
            // En el inicio solo se ve tu ubicación; el punto A aparece cuando
            // hay ruta, precio o viaje.
            markers.add(
              Marker(
                point: LatLng(pickup!.latitude, pickup!.longitude),
                width: 24,
                height: 24,
                child: const _RouteOriginDot(),
              ),
            );
          }

          if (destination != null && !searchingNow) {
            markers.add(
              Marker(
                point: LatLng(
                  destination!.latitude,
                  destination!.longitude,
                ),
                width: 24,
                height: 24,
                child: const _RouteDestinationSquare(),
              ),
            );
          }

          if (searchingNow && data.openRide != null) {
            final ride = data.openRide!;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              final lat = asDouble(ride['pickup_latitude']);
              final lng = asDouble(ride['pickup_longitude']);
              if (lat == null || lng == null) return;
              final camera = mapController.camera;
              final center = camera.center;
              final farFromPickup = const Distance().as(
                    LengthUnit.Meter,
                    center,
                    LatLng(lat, lng),
                  ) >
                  900;
              if (searchDriver == null &&
                  (farFromPickup || camera.zoom < 13.8 || camera.zoom > 15.4)) {
                _focusSearchCamera(ride);
              }
            });
          }

          if (data != null &&
              data.nearbyDrivers.isNotEmpty &&
              !(searchingNow && searchDriver != null)) {
            for (final driver in data.nearbyDrivers) {
              final lat = asDouble(driver['latitude']);
              final lng = asDouble(driver['longitude']);
              if (lat == null || lng == null) continue;
              final kind = mapVehicleKind(
                vehicleType: driver['vehicle_type']?.toString(),
                category: category,
              );
              // Antes de pedir, solo se ven los vehículos del servicio elegido.
              if (data.openRide == null) {
                final wantsMoto = category == 'motorcycle' ||
                    category == 'motorcycle_comfort';
                final wantsMotocar = category == 'motocar';
                final isMoto = kind == MapVehicleKind.moto ||
                    kind == MapVehicleKind.motoPlus;
                final isMotocar = kind == MapVehicleKind.motocar;
                if (wantsMoto != isMoto || wantsMotocar != isMotocar) continue;
              }
              markers.add(
                mapVehicleMarker(
                  point: LatLng(lat, lng),
                  kind: kind,
                  headingDegrees: asDouble(driver['heading_degrees']),
                  scale: _expressMapMarkerScale(passengerMapZoom),
                ),
              );
            }
          }

          if (searchingNow &&
              searchDriver != null &&
              data.openRide?['id']?.toString() == _searchRideId) {
            final point = _searchPoint(searchDriver);
            final pLat = asDouble(data.openRide!['pickup_latitude']);
            final pLng = asDouble(data.openRide!['pickup_longitude']);
            for (final passed in searchPassed) {
              markers.add(
                Marker(
                  point: passed,
                  width: 34,
                  height: 34,
                  child: Opacity(
                    opacity: .5,
                    child: ColorFiltered(
                      colorFilter: const ColorFilter.mode(
                        Color(0xFF98A2B3),
                        BlendMode.modulate,
                      ),
                      child: ExpressMapVehicleMarker(
                        vehicleType: expressMapVehicleType(
                          searchDriver!['vehicle_type'],
                        ),
                        scale: .8,
                      ),
                    ),
                  ),
                ),
              );
            }
            if (point != null) {
              if (pLat != null && pLng != null) {
                lines.add(
                  Polyline(
                    points: [point, LatLng(pLat, pLng)],
                    strokeWidth: 3,
                    color: const Color(0xFF2E6BFF),
                    pattern: StrokePattern.dashed(segments: const [8, 7]),
                  ),
                );
              }
              markers.add(
                Marker(
                  point: point,
                  width: 190,
                  height: 190,
                  child: SearchRadarMarker(
                    vehicleType: expressMapVehicleType(
                      searchDriver!['vehicle_type'],
                    ),
                    headingDegrees: asDouble(searchDriver!['heading_degrees']),
                  ),
                ),
              );
            }
          }

          if (searchingNow && queuedDriver != null) {
            final q = queuedDriver!;
            final qLat = asDouble(q['latitude']);
            final qLng = asDouble(q['longitude']);
            if (qLat != null && qLng != null) {
              final qPoint = LatLng(qLat, qLng);
              markers.add(
                mapVehicleMarker(
                  point: qPoint,
                  kind: mapVehicleKind(
                    vehicleType: q['vehicle_type']?.toString(),
                    category: category,
                  ),
                  headingDegrees: asDouble(q['heading_degrees']),
                  scale: _expressMapMarkerScale(passengerMapZoom),
                ),
              );
              final pLat = asDouble(q['pickup_latitude']);
              final pLng = asDouble(q['pickup_longitude']);
              if (pLat != null && pLng != null) {
                lines.add(
                  Polyline(
                    points: [qPoint, LatLng(pLat, pLng)],
                    strokeWidth: 4,
                    color: expressBlue,
                  ),
                );
              }
            }
          }

          if (pickup != null && destination != null && !searchingNow &&
              roadRoute.length >= 2) {
            lines.add(
              Polyline(
                points: roadRoute,
                strokeWidth: 5,
                color: expressBlue,
              ),
            );
          }
        }

        // El inicio blanco tapa el mapa (que sigue montado). También se ve al
        // salir de un viaje en curso, con la tarjeta del viaje arriba.
        final composingExtra = effectivePassengerFlowMinimized &&
            _composingExtraTrip &&
            destination != null;
        final showHome = !(initialLoading && snapshot.hasError) &&
            (effectivePassengerFlowMinimized
                ? !composingExtra
                : !rawPassengerFlowActive);
        final openingRoute = destination != null &&
            !routeConfirmed &&
            data?.openRide == null &&
            !hasActivePassengerService &&
            !creating;

        final choosingPrice = destination != null &&
            routeConfirmed &&
            data?.openRide == null &&
            (composingExtra || !hasActivePassengerService) &&
            !submittingRide;

        // Tú: punto azul con franja de dirección (sin palito). Dentro del
        // vehículo, durante el viaje, no se dibuja aparte.
        final myTripStatus = data?.activeTrip?['status']?.toString();
        if (current != null &&
            !searchingNow &&
            myTripStatus != 'in_progress' &&
            myTripStatus != 'emergency') {
          markers.add(
            mapMeDotMarker(
              point: current!,
              headingDegrees: passengerCompassDegrees,
            ),
          );
        }

        return Scaffold(
          body: Stack(
            children: [
              // Hijo no posicionado que ocupa todo el cuerpo: sin él, al llegar
              // ofertas (solo quedan Positioned) el Stack mide cero y la
              // pantalla del pasajero se vuelve blanca.
              const SizedBox.expand(),
              Positioned.fill(
                child: FlutterMap(
                  mapController: mapController,
                  options: MapOptions(
                    minZoom: 9,
                    // Fondo del estilo mientras llegan las teselas: sin cuadrícula.
                    backgroundColor: ExpressMapProvider.mapBackground(
                        _riderHomeDark(context)),
                    // Última posición conocida (aterrizaje) en vez de saltar
                    // desde el punto por defecto.
                    initialCenter: pickup == null
                        ? current ?? _bootCenter ?? expressFallback
                        : LatLng(pickup!.latitude, pickup!.longitude),
                    initialZoom: current == null &&
                            pickup == null &&
                            _bootCenter == null
                        ? 13
                        : 14.6,
                    // El selector de ubicaciones es otra pantalla.
                    // Durante un viaje el pasajero puede mover y acercar el mapa.
                    interactionOptions: InteractionOptions(
                      flags: data?.activeTrip != null
                          ? InteractiveFlag.drag |
                              InteractiveFlag.pinchZoom |
                              InteractiveFlag.doubleTapZoom |
                              InteractiveFlag.flingAnimation
                          : InteractiveFlag.none,
                    ),
                    onPositionChanged: (camera, hasGesture) {
                      if (hasGesture) passengerMapUserMovedAt = DateTime.now();
                      if ((camera.zoom - passengerMapZoom).abs() < .15) return;
                      setState(() => passengerMapZoom = camera.zoom);
                    },
                  ),
                  children: [
                    _expressMapTileLayer(context),
                    if (lines.isNotEmpty) PolylineLayer(polylines: lines),
                    if (markers.isNotEmpty) MarkerLayer(markers: markers),
                    const ExpressMapAttribution(),
                  ],
                ),
              ),
              // Franja suave detrás de la barra de estado: la hora y los iconos
              // se leen sobre el mapa y las etiquetas no se mezclan con ellos.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: MediaQuery.paddingOf(context).top + 14,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withValues(alpha: .86),
                          Colors.white.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if ((!initialLoading || snapshot.hasError) &&
                  effectivePassengerOffers.isEmpty &&
                  hasActivePassengerService &&
                  !effectivePassengerFlowMinimized)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // «QR de pago»: sobre el mapa, sin fondo, para que se
                      // siga viendo la ubicación del conductor.
                      if (data!.activeTrip != null &&
                          !_expressIsParcelTrip(data!.activeTrip!))
                        _PassengerTripQrFloat(data: data!),
                      Flexible(
                        child: AnimatedSize(
                          duration: data!.activeTrip != null
                              ? Duration.zero
                              : const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.bottomCenter,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight:
                                  MediaQuery.sizeOf(context).height * .72,
                            ),
                            child: _MeasureSize(
                              enabled: true,
                              onChange: (size) =>
                                  _onPanelResized('active', size.height),
                              child: _buildPassengerBottomPanel(null, data!),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              // Search/radar has variable content (drivers looking, offers,
              // auto-accept and actions). Give it its natural height rather
              // than the old fixed 36% sheet with an empty white bottom area.
              // AnimatedSize grows upward when rows appear and shrinks back
              // to the bottom when they disappear.
              if (!initialLoading &&
                  effectivePassengerOffers.isEmpty &&
                  !hasActivePassengerService &&
                  !effectivePassengerFlowMinimized &&
                  (compactSearching || submittingRide))
                Align(
                  alignment: Alignment.bottomCenter,
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeInOutCubic,
                    alignment: Alignment.bottomCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height * .76,
                      ),
                      child: _buildPassengerBottomPanel(null, data),
                    ),
                  ),
                ),
              // The Taxi / Envíos chooser must size to its actual content.
              // Scrolling, when necessary on short phones, moves the *entire*
              // sheet; the card itself must never contain a vertical scroller.
              // AnimatedSize grows from the lower edge as parcel fields appear.
              if ((!initialLoading || snapshot.hasError) &&
                  data != null &&
                  data.openRide == null &&
                  effectivePassengerOffers.isEmpty &&
                  !hasActivePassengerService &&
                  !effectivePassengerFlowMinimized &&
                  !(compactSearching || submittingRide) &&
                  destination != null &&
                  routeConfirmed)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * .84,
                    ),
                    child: SingleChildScrollView(
                      primary: false,
                      physics: const ClampingScrollPhysics(),
                      child: _MeasureSize(
                        enabled: true,
                        onChange: (size) =>
                            _onPanelResized('chooser', size.height),
                        child: _buildPassengerBottomPanel(null, data),
                      ),
                    ),
                  ),
                ),
              if (openingRoute && !effectivePassengerFlowMinimized)
                const Align(
                  alignment: Alignment.bottomCenter,
                  child: _OpeningRoutePanel(),
                ),
              if (!showHome &&
                  !openingRoute &&
                  (!initialLoading || snapshot.hasError) &&
                  effectivePassengerOffers.isEmpty &&
                  !hasActivePassengerService &&
                  !effectivePassengerFlowMinimized &&
                  !(compactSearching || submittingRide) &&
                  !(data != null &&
                      data.openRide == null &&
                      destination != null &&
                      routeConfirmed))
                DraggableScrollableSheet(
                  key: ValueKey(
                    hasPassengerOffers
                        ? 'passenger-offers-' +
                            (data!.openRide?['id']?.toString() ?? 'active')
                        : (compactSearching
                                    ? 'passenger-searching-'
                                    : 'passenger-home-') +
                                panelRevision.toString(),
                  ),
                  initialChildSize: hasPassengerOffers
                      ? .72
                      : (compactSearching || submittingRide)
                          ? .36
                          : hasActivePassengerService
                              ? activePassengerPanelFraction
                              : destination == null
                                  ? homePanelFraction
                                  : routeConfirmed
                                      ? rideChooserFraction
                                      : confirmRouteFraction,
                  minChildSize: hasPassengerOffers
                      ? .52
                      : (compactSearching || submittingRide)
                          ? .36
                          : hasActivePassengerService
                              ? activePassengerPanelFraction
                              : destination == null
                                  ? homePanelFraction
                                  : routeConfirmed
                                      ? rideChooserFraction
                                      : confirmRouteFraction,
                  maxChildSize: hasPassengerOffers
                      ? .92
                      : (compactSearching || submittingRide)
                          ? .68
                          : hasActivePassengerService
                              ? activePassengerPanelFraction
                              : destination == null
                                  ? homePanelFraction
                                  : routeConfirmed
                                      ? rideChooserFraction
                                      : confirmRouteFraction,
                  snap: compactSearching ||
                      submittingRide ||
                      hasPassengerOffers,
                  snapSizes: hasPassengerOffers
                      ? const [.52, .72, .92]
                      : (compactSearching || submittingRide)
                          ? const [.36, .42, .68]
                          : null,
                  builder: (context, scrollController) {
                    if (initialLoading) {
                      return _PassengerInitialPanel(
                        controller: scrollController,
                        hasError: snapshot.hasError,
                        error: snapshot.error,
                        onRetry: _refreshHome,
                      );
                    }

                    return KeyedSubtree(
                      key: _passengerPanelKey,
                      child: _buildPassengerBottomPanel(scrollController, data),
                    );
                },
              ),
              if (composingExtra)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: openingRoute || !routeConfirmed
                      ? const _OpeningRoutePanel()
                      : ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: MediaQuery.sizeOf(context).height * .84,
                          ),
                          child: SingleChildScrollView(
                            primary: false,
                            physics: const ClampingScrollPhysics(),
                            child: _buildPassengerBottomPanel(
                              null,
                              _PassengerStateData(
                                service: widget.service,
                                saved: data?.saved ?? const [],
                                nearbyDrivers: data?.nearbyDrivers ?? const [],
                              ),
                            ),
                          ),
                        ),
                ),
              if (showHome)
                Positioned.fill(
                  child: _buildHome(
                    data,
                    effectivePassengerFlowMinimized && rawPassengerFlowActive
                        ? ActiveRequestsCard(
                            service: widget.service,
                            inline: true,
                            onOpenMain: () => unawaited(_openFocusedTrip()),
                            onChanged: _refreshHome,
                            fallback: Material(
                      elevation: 8,
                      color: _riderSurface(context),
                      borderRadius: BorderRadius.circular(22),
                      child: InkWell(
                        onTap: _restorePassengerFlow,
                        borderRadius: BorderRadius.circular(22),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                          child: Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: expressBlue.withValues(alpha: .12),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Icon(
                                  Icons.route_rounded,
                                  color: expressBlue,
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      minimizedFlowTitle,
                                      style: TextStyle(
                                        color: _riderText(context),
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    Text(
                                      'Toca para volver al seguimiento',
                                      style: TextStyle(
                                        color: _riderMuted(context),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.arrow_upward_rounded,
                                color: expressBlue,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                          )
                        : null,
                  ),
                ),
              if (hasPassengerOffers && !passengerFlowMinimized)
                Positioned.fill(
                  child: SafeArea(
                    child: _OffersScroller(
                      redesign: true,
                      child: _OffersCard(
                        redesign: true,
                        zoneId: activeZone?['id']?.toString(),
                        key: ValueKey(
                          'passenger-map-offers-' +
                              offerRide['id'].toString() +
                              '-' +
                              effectivePassengerOffers
                                  .map(_passengerOfferPresentationKey)
                                  .join('|'),
                        ),
                        ride: offerRide,
                        offers: effectivePassengerOffers,
                        viewedCount: data?.viewedCount ?? 0,
                        viewers: data?.viewers ?? const [],
                        nearbyCount: data?.nearbyDrivers.length ?? 0,
                        autoAcceptNearest: autoAcceptNearest,
                        onAutoAcceptNearest: _setAutoAcceptNearest,
                        onOffer: _selectOffer,
                        onDecline: _declineOffer,
                        onExpire: _expirePassengerOffer,
                        onCancel: () => _cancelOpenRide(offerRide!),
                      ),
                    ),
                  ),
                ),
              // Place the small map controls LAST in the Stack so the
              // full-screen, transparent quote scroller cannot intercept
              // taps on Volver or the GPS button in Taxi / Envíos.
              if (!showHome &&
                  (composingExtra || effectivePassengerOffers.isEmpty))
                Positioned(
                  top: 10,
                  left: 14,
                  right: 14,
                child: SafeArea(
                  bottom: false,
                  child: Row(
                    children: [
                      _CircleButton(
                        icon: passengerTripNavigationLocked
                            ? Icons.lock_rounded
                            : Icons.arrow_back_rounded,
                        onPressed: passengerTripNavigationLocked
                            ? () {}
                            : passengerSetupFlow || composingExtra
                                ? _backFromPassengerSetup
                                : _backFromPassengerFlow,
                      ),
                      if (choosingPrice)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: _PassengerRouteBox(
                              origin: _routeOriginLabel(),
                              destination: destination!.label,
                              onTap: _editRoute,
                            ),
                          ),
                        )
                      else ...[
                        const Spacer(),
                        _CircleButton(
                          icon: routing
                              ? Icons.route_rounded
                              : Icons.my_location_rounded,
                          onPressed: data?.activeTrip != null
                              ? _recenterPassengerTrip
                              : () => _locate(resetPickupToGps: true),
                          busy:
                              (locating || routing) && data?.activeTrip == null,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            
              const ExpressOfflineBanner(),
            ],
          ),
        );
      },
    );
  }


}

/// Mientras se calcula la ruta y se comprueba la cobertura.
class _OpeningRoutePanel extends StatelessWidget {
  const _OpeningRoutePanel();

  @override
  Widget build(BuildContext context) => Material(
        color: PassengerPalette.surface(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 150,
            width: double.infinity,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox.square(
                  dimension: 26,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
                const SizedBox(height: 14),
                Text(
                  'Calculando tu ruta…',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: PassengerPalette.text(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _PassengerInitialPanel extends StatelessWidget {
  final ScrollController controller;
  final bool hasError;
  final Object? error;
  final VoidCallback onRetry;

  const _PassengerInitialPanel({
    required this.controller,
    required this.hasError,
    required this.error,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return _PanelShell(
      controller: controller,
      children: [
        if (hasError) ...[
          const _NoticeCard(
            icon: Icons.error_outline_rounded,
            title: 'No pudimos cargar el inicio',
            subtitle: 'Reintenta sin cerrar sesión.',
          ),
          const SizedBox(height: 8),
          if (error != null)
            Text(
              friendlyAppError(error),
              style: const TextStyle(
                color: expressMuted,
                fontSize: 11,
              ),
            ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Reintentar'),
            ),
          ),
        ],
      ],
    );
  }
}

class _PassengerBottomPanel extends StatelessWidget {
  final ScrollController? controller;
  final _PassengerStateData data;
  final String? zoneId;
  final List<Map<String, dynamic>> services;
  final Map<String, dynamic> settings;
  final String? zoneName;
  final String currencyCode;
  final String serviceType;
  final bool parcelAvailable;
  final String? parcelKind;
  final ValueChanged<String> onParcelKind;
  final TextEditingController parcelSenderName;
  final TextEditingController parcelSenderPhone;
  final TextEditingController parcelRecipientName;
  final TextEditingController parcelRecipientPhone;
  final TextEditingController parcelDescription;
  final int parcelPhotoCount;
  final bool parcelPhotosUploading;
  final VoidCallback onAddParcelPhotos;
  final String category;
  final String payment;
  final String benefitCouponCode;
  final double benefitCouponDiscount;
  final bool benefitCouponAuto;

  /// Falso si el servicio solo tiene precio ofertado: no se muestran cupones.
  final bool couponsAllowed;
  final VoidCallback? onRemoveCoupon;
  final VoidCallback onCoupon;
  final List<Map<String, dynamic>> availableCoupons;
  final ValueChanged<String>? onAddCoupon;
  final num fare;
  final num minimumFare;
  final double fareIncrement;
  final bool fareReady;
  final bool fixedPrice;
  final Map<String, double> serviceFares;
  final Map<String, dynamic>? demandQuote;
  final RidePriceChoice? priceChoice;
  final DateTime? scheduledFor;
  final PickedLocation? pickup;
  final PickedLocation? destination;
  final double? routeDistanceKm;
  final int? routeDurationMinutes;
  final bool routing;
  final bool quoting;
  final bool creating;
  final bool routeConfirmed;
  final bool autoAcceptNearest;
  final ValueChanged<bool> onAutoAcceptNearest;
  final ValueChanged<String> onType;
  final ValueChanged<String> onCategory;
  final ValueChanged<String> onPayment;
  final bool useWalletMixed;
  final ValueChanged<bool>? onUseWalletMixed;
  final ValueChanged<num> onFare;
  final ValueChanged<DateTime?> onSchedule;
  final bool pickupFromGps;
  final String? pickupGpsAddress;
  final VoidCallback onPickup;
  final VoidCallback onDestination;
  final VoidCallback onConfirmRoute;
  final VoidCallback onReviewRoute;
  final VoidCallback onRetryFare;
  final VoidCallback onCreate;
  final ValueChanged<Map<String, dynamic>> onOffer;
  final ValueChanged<Map<String, dynamic>> onDeclineOffer;
  final ValueChanged<Map<String, dynamic>> onExpireOffer;
  final ValueChanged<Map<String, dynamic>> onCancelRide;
  final ValueChanged<String> onFixedExpired;
  final VoidCallback onFixedAdvanced;
  final ValueChanged<Map<String, dynamic>?> onQueuedChanged;
  final void Function(Map<String, dynamic> ride, Map<String, dynamic>? current)
      onSearchDriverChanged;
  final ValueChanged<Map<String, dynamic>> onCancelTrip;
  final ValueChanged<Map<String, dynamic>> onCancelDelivery;
  final ValueChanged<Map<String, dynamic>> onTripTracking;
  final ValueChanged<Map<String, dynamic>> onDeliveryTracking;
  final ValueChanged<Map<String, dynamic>> onRatePending;
  final VoidCallback onHistory;

  const _PassengerBottomPanel({
    required this.controller,
    required this.data,
    this.zoneId,
    required this.services,
    required this.settings,
    required this.zoneName,
    required this.currencyCode,
    required this.serviceType,
    required this.parcelAvailable,
    required this.parcelKind,
    required this.onParcelKind,
    required this.parcelSenderName,
    required this.parcelSenderPhone,
    required this.parcelRecipientName,
    required this.parcelRecipientPhone,
    required this.parcelDescription,
    required this.parcelPhotoCount,
    required this.parcelPhotosUploading,
    required this.onAddParcelPhotos,
    required this.category,
    required this.payment,
    required this.benefitCouponCode,
    this.benefitCouponDiscount = 0,
    this.benefitCouponAuto = false,
    this.couponsAllowed = true,
    this.onRemoveCoupon,
    required this.onCoupon,
    this.availableCoupons = const [],
    this.onAddCoupon,
    required this.fare,
    required this.minimumFare,
    required this.fareIncrement,
    required this.fareReady,
    this.fixedPrice = false,
    this.serviceFares = const <String, double>{},
    this.demandQuote,
    this.priceChoice,
    required this.scheduledFor,
    required this.pickup,
    required this.destination,
    required this.routeDistanceKm,
    required this.routeDurationMinutes,
    required this.routing,
    required this.quoting,
    required this.creating,
    required this.routeConfirmed,
    required this.autoAcceptNearest,
    required this.onAutoAcceptNearest,
    required this.onType,
    required this.onCategory,
    required this.onPayment,
    this.useWalletMixed = false,
    this.onUseWalletMixed,
    required this.onFare,
    required this.onSchedule,
    this.pickupFromGps = false,
    this.pickupGpsAddress,
    required this.onPickup,
    required this.onDestination,
    required this.onConfirmRoute,
    required this.onReviewRoute,
    required this.onRetryFare,
    required this.onCreate,
    required this.onOffer,
    required this.onDeclineOffer,
    required this.onExpireOffer,
    required this.onCancelRide,
    required this.onFixedExpired,
    required this.onFixedAdvanced,
    required this.onQueuedChanged,
    required this.onSearchDriverChanged,
    required this.onCancelTrip,
    required this.onCancelDelivery,
    required this.onTripTracking,
    required this.onDeliveryTracking,
    required this.onRatePending,
    required this.onHistory,
  });

  @override
  Widget build(BuildContext context) {
    final submittingRide = creating &&
        data.activeTrip == null &&
        data.activeDelivery == null &&
        data.openRide == null;

    // Mientras se publica, la única indicación es la carga central
    // (ExpressPublishLoader). "Ofreciendo tu tarifa" aparece solo cuando el
    // servidor ya confirmó la solicitud y hay búsqueda abierta.
    if (submittingRide) {
      return const SizedBox.shrink();
    }

    final showRideChooser = data.activeTrip == null &&
        data.activeDelivery == null &&
        data.openRide == null &&
        destination != null &&
        routeConfirmed;

    if (showRideChooser) {
      return _RideServiceChooserPanel(
        pickup: pickup,
        service: data.service,
        zoneId: zoneId,
        serviceFares: serviceFares,
        services: services,
        serviceType: serviceType,
        parcelAvailable: parcelAvailable,
        parcelKind: parcelKind,
        onParcelKind: onParcelKind,
        parcelSenderName: parcelSenderName,
        parcelSenderPhone: parcelSenderPhone,
        parcelRecipientName: parcelRecipientName,
        parcelRecipientPhone: parcelRecipientPhone,
        parcelDescription: parcelDescription,
        parcelPhotoCount: parcelPhotoCount,
        parcelPhotosUploading: parcelPhotosUploading,
        onAddParcelPhotos: onAddParcelPhotos,
        onType: onType,
        settings: settings,
        zoneName: zoneName,
        currencyCode: currencyCode,
        category: category,
        payment: payment,
        fare: fare,
        minimumFare: minimumFare,
        fareReady: fareReady,
        fixedPrice: fixedPrice,
        priceChoice: priceChoice,
        demandQuote: demandQuote,
        scheduledFor: scheduledFor,
        routeDistanceKm: routeDistanceKm,
        routeDurationMinutes: routeDurationMinutes,
        routing: routing,
        quoting: quoting,
        creating: creating,
        onReviewRoute: onReviewRoute,
        onRetryFare: onRetryFare,
        onCategory: onCategory,
        onFare: onFare,
        onEditFare: () => _editFare(context),
        onSchedule: () => _chooseSchedule(context),
        onPayment: () => _choosePayment(context),
        useWalletMixed: useWalletMixed,
        onUseWalletMixed: onUseWalletMixed,
        benefitCouponCode: benefitCouponCode,
        benefitCouponDiscount: benefitCouponDiscount,
        benefitCouponAuto: benefitCouponAuto,
        couponsAllowed: couponsAllowed,
        onRemoveCoupon: onRemoveCoupon,
        onCoupon: onCoupon,
        availableCoupons: availableCoupons,
        onAddCoupon: onAddCoupon,
        onCreate: onCreate,
      );
    }

    // La tarjeta del viaje flota sobre el mapa, sin panel detrás.
    if (data.activeTrip != null) {
      return SingleChildScrollView(
        controller: controller,
        primary: false,
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          12,
          0,
          12,
          14 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: _PassengerActiveTripCard(
            trip: data.activeTrip!,
            driver: data.counterpart,
            driverProfile: data.driverProfile,
            vehicle: data.driverVehicle,
            adSettings: settings,
            onMap: () => onTripTracking(data.activeTrip!),
            onChat: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ServiceChatPage(
                  service: data.service,
                  title: _expressIsParcelTrip(data.activeTrip!)
                       ? 'Chat del envío' : 'Chat del viaje',
                  tripId: data.activeTrip!['id'].toString(),
                ),
              ),
            ),
            contactVisible: tripContactButtonVisible(
              switches: TripContactSwitches.fromSettings(settings),
              status: data.activeTrip!['status']?.toString(),
              isParcel: _expressIsParcelTrip(data.activeTrip!),
              isRestaurant: tripIsRestaurantOrder(data.activeTrip!),
            ),
            onCall: () => openTripContact(
              context: context,
              service: data.service,
              trip: data.activeTrip!,
              asDriver: false,
              switches: TripContactSwitches.fromSettings(settings),
            ),
            onShare: () => shareExpressTrip(
              context,
              data.service,
              data.activeTrip!,
              data.counterpart,
              data.driverVehicle,
            ),
            onEmergency: () => raiseExpressTripEmergency(
              context,
              data.service,
              data.activeTrip!['id'].toString(),
            ),
            onPassengerOnWay: () => data.service.acknowledgeDriverWaiting(
              data.activeTrip!['id'].toString(),
            ),
            onCancel: ['driver_assigned', 'driver_arriving', 'driver_waiting']
                    .contains(data.activeTrip!['status']?.toString())
                ? () => onCancelTrip(data.activeTrip!)
                : null,
          ),
      );
    }

    return _PanelShell(
      controller: controller,
      darkSurface: _riderHomeDark(context),
      soft: data.openRide != null &&
          data.openRide!['reserved_driver_id'] == null &&
          !_isScheduledLater(data.openRide!),
      handle: data.openRide != null &&
          (data.openRide!['reserved_driver_id'] != null ||
              _isScheduledLater(data.openRide!)),
      children: [
        if (data.activeDelivery != null &&
            data.activeDelivery!['courier_id'] != null)
          ExpressActiveCard(
            icon: Icons.local_shipping_rounded,
            title: data.counterpart?['full_name']?.toString().trim().isNotEmpty == true
                ? data.counterpart!['full_name'].toString()
                : 'Repartidor asignado',
            subtitle:
                _deliveryStatus(data.activeDelivery!['status']?.toString()),
            detail: data.driverProfile?['vehicle_summary']?.toString(),
            rating: data.driverProfile?['rating']?.toString(),
            onMap: () => onDeliveryTracking(data.activeDelivery!),
            onChat: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ServiceChatPage(
                  service: data.service,
                  title: 'Chat del delivery',
                  deliveryId: data.activeDelivery!['id'].toString(),
                ),
              ),
            ),
            onCall: () => callExpressNumber(
              context,
              data.counterpart?['phone']?.toString(),
            ),
            dangerLabel: data.activeDelivery!['status'] == 'accepted'
                ? 'Cancelar'
                : null,
            onDanger: data.activeDelivery!['status'] == 'accepted'
                ? () => onCancelDelivery(data.activeDelivery!)
                : null,
          )
        else if (data.openRide != null &&
            data.openRide!['reserved_driver_id'] != null)
          _ReservedScheduledRideCard(
            key: const ValueKey('passenger-scheduled-reserved'),
            ride: data.openRide!,
            driver: data.counterpart,
            driverProfile: data.driverProfile,
            onCancel: () => onCancelRide(data.openRide!),
          )
        else if (data.openRide != null &&
            _isScheduledLater(data.openRide!))
          _ScheduledRideCard(
            ride: data.openRide!,
            onCancel: () => onCancelRide(data.openRide!),
          )
        else if (data.openRide != null &&
            data.openRide!['dispatch_style'] == 'sequential')
          FixedDispatchSearchCard(
            key: ValueKey('fixed-${data.openRide!['id']}'),
            service: data.service,
            ride: data.openRide!,
            onCancel: () => onCancelRide(data.openRide!),
            onExpired: () => onFixedExpired(data.openRide!['id'].toString()),
            onAdvanced: onFixedAdvanced,
            onQueuedChanged: onQueuedChanged,
            onCurrentChanged: (rideId, current) =>
                onSearchDriverChanged(data.openRide!, current),
            queuedBuilder: (queued) => _PassengerQueuedTripView(
              ride: data.openRide!,
              queued: queued,
              onCancel: () => onCancelRide(data.openRide!),
            ),
          )
        else if (data.openRide != null)
          Column(
            children: [
              _PassengerSearchStatusCard(
                ride: data.openRide!,
                viewedCount: data.viewedCount,
                viewers: data.viewers,
                nearbyCount: data.nearbyDrivers.length,
                autoAcceptNearest: autoAcceptNearest,
                onAutoAcceptNearest: onAutoAcceptNearest,
                onCancel: () => onCancelRide(data.openRide!),
              ),
              const SizedBox(height: 10),
              PassengerAdSlot(
                service: data.service,
                zoneId: zoneId,
                placement: 'taxi_search',
                compact: true,
              ),
            ],
          )
        else if (data.activeDelivery != null)
          Column(
            children: [
              const _NoticeCard(
                icon: Icons.radar_rounded,
                title: 'Buscando repartidor…',
                subtitle: 'La solicitud está activa y se actualizará automáticamente.',
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => onCancelDelivery(data.activeDelivery!),
                  icon: const Icon(Icons.close_rounded),
                  label: const Text('Cancelar delivery'),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Future<void> _editFare(BuildContext context) async {
    final clp = currencyCode.toUpperCase() == 'CLP';
    // Use the same step returned by the authoritative Supabase fare quote.
    final step = fareIncrement > 0 ? fareIncrement : (clp ? 1.0 : 0.01);
    double rounded(num value) => double.parse(
      ((value.toDouble() / step).round() * step).toStringAsFixed(2),
    );
    final floor = minimumFare.toDouble();
    final controller = TextEditingController(
      text: clp
          ? fare.round().toString()
          : (fare.toDouble() == fare.roundToDouble()
              ? fare.round().toString()
              : fare.toStringAsFixed(2)),
    );
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<num>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tu oferta'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            keyboardType: TextInputType.numberWithOptions(decimal: !clp),
            decoration: InputDecoration(
              labelText: clp ? 'Monto en CLP' : 'Monto en Bs',
              helperText: 'Mínimo recomendado: ' +
                  _rideMoney(floor, currencyCode) +
                  (step > 0.01 ? ' · saltos de ${step.toStringAsFixed(2)}' : ''),
              prefixIcon: const Icon(Icons.payments_outlined),
            ),
            validator: (raw) {
              final value = num.tryParse(
                (raw ?? '').trim().replaceAll(',', '.'),
              );
              if (value == null) return 'Ingresa un monto válido.';
              if (rounded(value) + .001 < floor) {
                return 'No puedes ofrecer menos de ' +
                    _rideMoney(floor, currencyCode) +
                    '.';
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() != true) return;
              final value = num.tryParse(
                controller.text.trim().replaceAll(',', '.'),
              );
              if (value != null) Navigator.pop(dialogContext, value);
            },
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result != null) onFare(rounded(result));
  }

  Future<void> _chooseSchedule(BuildContext context) async {
    if (settings['scheduled_rides_enabled'] == false) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Los viajes programados están desactivados temporalmente.'),
        ),
      );
      return;
    }

    final choice = await showPassengerScheduleSheet(
      context,
      selected: scheduledFor,
      fromRoute: true,
    );
    if (choice != null) onSchedule(choice.when);
  }

  Future<void> _choosePayment(BuildContext context) async {
    // Billetera: el servidor revisa el saldo al pedir; aquí se muestra y se apaga la opción
    // si no alcanza para esta tarifa (sin regla activa no cambia nada).
    Map<String, dynamic> walletStatus = const <String, dynamic>{};
    final walletService = data.service;
    if (settings['allow_wallet'] == true && walletService != null) {
      try {
        walletStatus = await walletService
            .passengerWalletBalance(fare, zoneId: zoneId)
            .timeout(const Duration(seconds: 4));
      } catch (_) {}
    }
    if (!context.mounted) return;
    final walletChecked = walletStatus['enabled'] == true;
    final walletEnough = walletStatus['sufficient'] != false;
    final walletAvailable = asDouble(walletStatus['available']) ?? 0;
    final walletMixed = walletStatus['mixed'] == true;
    final walletCurrency =
        walletStatus['currency']?.toString() ?? currencyCode;
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final dark = _riderHomeDark(sheetContext);
        final surface = dark ? const Color(0xFF171717) : Colors.white;
        final options = <Map<String, Object>>[
          if (settings['allow_cash'] != false)
            {
              'value': 'cash',
              'label': 'Efectivo',
              'icon': Icons.payments_rounded,
              'color': PassengerPalette.green,
            },
          if (settings['allow_driver_qr'] == true)
            {
              'value': 'driver_qr',
              'label': 'QR del conductor',
              'icon': Icons.qr_code_2_rounded,
              'color': PassengerPalette.blue,
            },
          if (settings['allow_card'] == true)
            {
              'value': 'card',
              'label': 'Tarjeta',
              'icon': Icons.credit_card_rounded,
              'color': PassengerPalette.blue,
            },
          if (settings['allow_wallet'] == true)
            {
              'value': 'wallet',
              'label': 'Billetera Express',
              'icon': Icons.account_balance_wallet_rounded,
              'color': PassengerPalette.blue,
            },
          if (settings['allow_pagorut'] == true)
            {
              'value': 'pagorut',
              'label': 'QR Bolivia',
              'icon': Icons.account_balance_rounded,
              'color': PassengerPalette.blue,
            },
          if (settings['allow_mercadopago'] == true)
            {
              'value': 'mercado_pago',
              'label': 'Mercado Pago',
              'icon': Icons.wallet_rounded,
              'color': PassengerPalette.blue,
            },
          if (settings['allow_santander'] == true)
            {
              'value': 'santander',
              'label': 'Banco Santander',
              'icon': Icons.account_balance_rounded,
              'color': PassengerPalette.red,
            },
          if (settings['allow_mach'] == true)
            {
              'value': 'mach',
              'label': 'MACH',
              'icon': Icons.phone_android_rounded,
              'color': PassengerPalette.blue,
            },
          if (settings['allow_tenpo'] == true)
            {
              'value': 'tenpo',
              'label': 'Tenpo',
              'icon': Icons.phone_android_rounded,
              'color': PassengerPalette.orange,
            },
        ];

        return Container(
          decoration: BoxDecoration(
            color: surface,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sheetContext).height * .72,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 9),
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: dark
                          ? const Color(0xFF4B5563)
                          : PassengerPalette.fieldLine,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 8, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Métodos de pago',
                            style: TextStyle(
                              color: PassengerPalette.text(sheetContext),
                              fontSize: 21,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          icon: Icon(
                            Icons.close_rounded,
                            color: PassengerPalette.text(sheetContext),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        options.length <= 1
                            ? 'Este es el método de pago disponible para tu viaje.'
                            : 'Elige cómo prefieres pagar tu viaje.',
                        style: TextStyle(
                          color: PassengerPalette.muted(sheetContext),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: options.length,
                      itemBuilder: (context, index) {
                        final option = options[index];
                        final value = option['value']! as String;
                        final color = option['color']! as Color;
                        final selectedOption = payment == value;
                        final walletBlocked =
                            value == 'wallet' &&
                                walletChecked &&
                                !walletEnough &&
                                !walletMixed;
                        final walletSubtitle = value == 'wallet' && walletChecked
                            ? (walletEnough
                                ? 'Saldo ${_rideMoney(walletAvailable, walletCurrency)}'
                                : walletMixed
                                    ? 'Billetera ${_rideMoney(walletAvailable, walletCurrency)} + efectivo ${_rideMoney(fare - walletAvailable, walletCurrency)} al conductor'
                                    : 'Saldo insuficiente · tienes ${_rideMoney(walletAvailable, walletCurrency)}')
                            : null;
                        final detail = walletSubtitle ??
                            switch (value) {
                              'cash' => 'Pagas al conductor al llegar',
                              'driver_qr' => 'Escaneas el QR del conductor',
                              _ => null,
                            };
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color: PassengerPalette.surface(sheetContext),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: selectedOption
                                    ? PassengerPalette.accent(sheetContext)
                                    : PassengerPalette.border(sheetContext),
                                width: selectedOption ? 2 : 1,
                              ),
                            ),
                            child: InkWell(
                              key: ValueKey('payment-option-$value'),
                              borderRadius: BorderRadius.circular(16),
                              onTap: walletBlocked
                                  ? null
                                  : () => Navigator.pop(sheetContext, value),
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(minHeight: 60),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 8),
                                  child: Row(
                                    children: [
                                      Icon(option['icon']! as IconData,
                                          color: color, size: 24),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              option['label']! as String,
                                              style: TextStyle(
                                                color: walletBlocked
                                                    ? PassengerPalette.muted(
                                                        sheetContext)
                                                    : PassengerPalette.text(
                                                        sheetContext),
                                                fontSize: 15,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            if (detail != null)
                                              Text(
                                                detail,
                                                key: walletSubtitle == null
                                                    ? null
                                                    : const ValueKey(
                                                        'wallet-balance-line'),
                                                style: TextStyle(
                                                  color: walletBlocked
                                                      ? PassengerPalette.red
                                                      : PassengerPalette.muted(
                                                          sheetContext),
                                                  fontSize: 12.5,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      if (selectedOption)
                                        Icon(
                                          Icons.check_circle_rounded,
                                          color: PassengerPalette.accent(
                                              sheetContext),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (selected != null) onPayment(selected);
  }
}

// Resumen liviano: un RPC de historial cada 2 minutos, no en cada punto GPS.
// Los importes corresponden únicamente a viajes completados del conductor.
class _DriverDailyEarningsBadge extends StatefulWidget {
  final ExpressService service;
  final VoidCallback onDetails;

  const _DriverDailyEarningsBadge({
    required this.service,
    required this.onDetails,
  });

  @override
  State<_DriverDailyEarningsBadge> createState() =>
      _DriverDailyEarningsBadgeState();
}

class _DriverDailyEarningsBadgeState extends State<_DriverDailyEarningsBadge> {
  Timer? refreshTimer;
  bool showAmount = true;
  int rides = 0;
  int deliveries = 0;
  Map<String, num> amounts = <String, num>{};
  DateTime? lastDay;
  bool fetching = false;
  bool loaded = false;
  bool loadFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    refreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      final today = DateTime.now();
      final changedDay = lastDay == null ||
          lastDay!.year != today.year || lastDay!.month != today.month ||
          lastDay!.day != today.day;
      if (changedDay) {
        // El contador reinicia con el día local, el historial permanece.
        setState(() {
          rides = 0;
          deliveries = 0;
          amounts = <String, num>{};
        });
      }
      if (changedDay || today.minute.isEven) unawaited(_refresh());
    });
  }

  Future<void> _refresh() async {
    if (fetching) return;
    fetching = true;
    try {
      final now = DateTime.now();
      final dayStart = DateTime(now.year, now.month, now.day);
      // One aggregate: counts and amounts only, never 400 full records.
      final response = await widget.service.driverDailyIncome(
        from: dayStart,
        to: DateTime(now.year, now.month, now.day + 1),
      );
      if (response['channel'] != widget.service.runtimeChannel) {
        throw StateError('El servidor devolvió otro entorno.');
      }
      final rawTotals = response['totals'];
      if (rawTotals is! Map) {
        throw const FormatException('Totales de ingresos inválidos.');
      }
      final totals = <String, num>{};
      for (final entry in rawTotals.entries) {
        final amount = asDouble(entry.value);
        if (amount == null || !amount.isFinite) continue;
        totals[entry.key.toString().toUpperCase()] = amount;
      }
      final count = (response['trips'] as num?)?.toInt() ?? 0;
      final deliveryCount = (response['deliveries'] as num?)?.toInt() ?? 0;
      if (!mounted) return;
      final currentDate = DateTime.now();
      // Responses from before midnight must never overwrite the new day.
      if (currentDate.year != now.year || currentDate.month != now.month ||
          currentDate.day != now.day) return;
      setState(() {
        lastDay = now;
        rides = count;
        deliveries = deliveryCount;
        amounts = totals;
        loaded = true;
        loadFailed = false;
      });
      _summaryEntry?.markNeedsBuild();
    } catch (_) {
      // Do not display a fake zero when the backend is unavailable.
      if (mounted) {
        setState(() => loadFailed = true);
        _summaryEntry?.markNeedsBuild();
      }
    } finally {
      fetching = false;
    }
  }

  @override
  void dispose() {
    final entry = _summaryEntry;
    _summaryEntry = null;
    entry?.remove();
    entry?.dispose();
    refreshTimer?.cancel();
    super.dispose();
  }

  OverlayEntry? _summaryEntry;

  void _dismissSummary() {
    final entry = _summaryEntry;
    if (entry == null) return;
    _summaryEntry = null;
    entry.remove();
    entry.dispose();
    if (mounted) setState(() {});
  }

  void _toggleAmount() {
    setState(() => showAmount = !showAmount);
    _summaryEntry?.markNeedsBuild();
  }

  // The white card expands from the earnings capsule, never from the bottom.
  void _showSummary() {
    if (_summaryEntry != null) { _dismissSummary(); return; }
    final media = MediaQuery.of(context);
    final render = context.findRenderObject();
    final y = render is RenderBox
        ? render.localToGlobal(Offset.zero).dy : media.padding.top + 12.0;
    final top = math.max(media.padding.top + 6.0, y - 8.0);
    final maxHeight = math.max(
        180.0, media.size.height - top - media.padding.bottom - 12.0);
    final dark = _riderHomeDark(context);
    final surfaceColor = dark ? const Color(0xFF202329) : Colors.white;
    final foregroundColor = dark ? const Color(0xFFF8FAFC)
        : const Color(0xFF101828);
    final mutedColor = dark ? const Color(0xFFBBC2CF)
        : const Color(0xFF475467);
    _summaryEntry = OverlayEntry(
      builder: (overlayContext) => Material(
        color: Colors.transparent,
        child: Stack(children: [
          Positioned.fill(child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _dismissSummary,
            // Sin velo oscuro: el resumen se cierra tocando fuera, sin oscurecer el mapa.
            child: const SizedBox.expand(),
          )),
          Positioned(
            top: top, left: 14, right: 14,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: Material(
                elevation: 20,
                color: surfaceColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                  side: BorderSide(
                    color: dark ? const Color(0xFF454B56)
                        : const Color(0xFFE5E7EB),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        Expanded(child: Text('Resumen de hoy',
                          style: TextStyle(color: foregroundColor,
                            fontSize: 20, fontWeight: FontWeight.w800))),
                        IconButton(
                          tooltip: showAmount
                              ? 'Ocultar ganancias' : 'Mostrar ganancias',
                          onPressed: _toggleAmount,
                          icon: Icon(showAmount
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                          color: foregroundColor,
                        ),
                      ]),
                      const SizedBox(height: 14),
                      Divider(height: 1,
                        color: dark ? const Color(0xFF414751)
                            : const Color(0xFFE5E7EB)),
                      const SizedBox(height: 22),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Viajes completados', style: TextStyle(
                                color: mutedColor, fontSize: 13)),
                              const SizedBox(height: 10),
                              Text(loaded ? '$rides' : '—', style: TextStyle(
                                color: foregroundColor, fontSize: 27,
                                fontWeight: FontWeight.w800)),
                              if (loaded && deliveries > 0) ...[
                                const SizedBox(height: 8),
                                Text('Entregas completadas: $deliveries',
                                  style: TextStyle(
                                    color: mutedColor, fontSize: 11)),
                              ],
                            ],
                          )),
                          const SizedBox(width: 16),
                          Expanded(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Ganancias', style: TextStyle(
                                color: mutedColor, fontSize: 13)),
                              const SizedBox(height: 10),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  showAmount
                                      ? (loaded ? _amountLabel() : '—')
                                      : '••••',
                                  maxLines: 1,
                                  style: TextStyle(color: foregroundColor,
                                    fontSize: 26,
                                    fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                          )),
                        ],
                      ),
                      if (loadFailed) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'No se pudieron actualizar las ganancias.',
                          style: TextStyle(color: Color(0xFFEF4444)),
                        ),
                      ],
                      const SizedBox(height: 22),
                      InkWell(
                        onTap: () {
                          _dismissSummary();
                          widget.onDetails();
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 12, horizontal: 2),
                          child: Row(children: [
                            Expanded(child: Text(
                              'Ver detalle diario y semanal',
                              style: TextStyle(
                                color: mutedColor, fontSize: 13,
                                fontWeight: FontWeight.w600))),
                            Icon(Icons.arrow_forward_rounded,
                              size: 20, color: foregroundColor),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
    Overlay.of(context).insert(_summaryEntry!);
    setState(() {});
  }

  String _amountLabel() {
    if (amounts.isEmpty) return '0';
    return amounts.entries.map((entry) =>
      _rideMoney(entry.value, entry.key)).join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final text = !loaded ? '—' : _amountLabel();
    // Width is defined by the independently centered header slot, not by
    // the online-status badge or the amount's number of digits.
    return Material(
      color: const Color(0xFF22252D).withValues(alpha: .98),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(44),
        side: BorderSide(
          color: const Color(0xFF7B8390).withValues(alpha: .75),
          width: 1.2,
        ),
      ),
      elevation: 5,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _showSummary,
        borderRadius: BorderRadius.circular(44),
        child: SizedBox(
          width: double.infinity,
          height: 74,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(children: [
                  // Equal leading/trailing space keeps the amount centered
                  // with only the chevron visible on the right.
                  const SizedBox(width: 21),
                  Expanded(child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.center,
                    child: Text(showAmount ? text : '••••',
                      maxLines: 1,
                      style: const TextStyle(
                        color: Colors.white, fontSize: 21,
                        fontWeight: FontWeight.w900)),
                  )),
                  const SizedBox(width: 2),
                  const Icon(Icons.keyboard_arrow_down_rounded,
                    size: 19, color: Colors.white),
                ]),
                const SizedBox(height: 5),
                const Text('Ganancia de hoy', maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11, color: Color(0xFFE5E7EB),
                    fontWeight: FontWeight.w500)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DriverMapHome extends StatefulWidget {
  final ExpressService service;
  final int revision;
  final VoidCallback onChanged;
  final VoidCallback onSwitchMode;
  final VoidCallback onHistory;
  final VoidCallback onEarnings;
  final VoidCallback onProfile;
  final VoidCallback onSafety;
  final ValueChanged<int>? onRequestCountChanged;
  final ValueChanged<bool>? onOfferPendingChanged;

  const DriverMapHome({
    super.key,
    required this.service,
    required this.revision,
    required this.onChanged,
    required this.onSwitchMode,
    required this.onHistory,
    required this.onEarnings,
    required this.onProfile,
    required this.onSafety,
    this.onRequestCountChanged,
    this.onOfferPendingChanged,
  });

  @override
  State<DriverMapHome> createState() => _DriverMapHomeState();
}

class _DriverMapHomeState extends State<DriverMapHome>
    with WidgetsBindingObserver {
  bool _entryAdChecked = false;
  // Ventana flotante de ofertas: el conductor la activa voluntariamente y
  // Admin debe tenerla encendida. Sin permiso o sin ajuste, no muestra nada.
  late final DriverFloatingOfferController _floatingOffers =
      DriverFloatingOfferController(
    bridge: DriverFloatingOfferBridge(onBubbleEvent: _onBubbleEvent),
    settings: DriverFloatingOfferSettings(accountId: widget.service.userId),
  );

  /// Burbuja de acceso directo: 'dismissed' recuerda la decisión del conductor
  /// hasta que vuelva a abrir Express o reactive el ajuste. 'open_app' no
  /// requiere nada más: Android trae Express al frente.
  void _onBubbleEvent(String action) {
    if (action == 'dismissed') {
      unawaited(_floatingOffers.settings.setBubbleDismissed(true));
    }
  }
  bool _appInForeground = true;
  String? _pendingFloatingFocusId;
  DateTime? _pendingFloatingFocusAt;
  bool _pendingFocusFromNotification = false;
  // Acción elegida en la tarjeta nativa (null = abrir el detalle como siempre).
  FloatingOfferIntent? _pendingFloatingIntent;
  // Perfil leído al aceptar en arranque en frío (antes de que cargue la pantalla).
  Map<String, dynamic>? _coldAcceptProfile;

  bool _floatingAdminEnabled = false;
  // Error de consulta distinto de "deshabilitado": no se cachea y el modal lo dice.
  bool _floatingAdminUnavailable = false;
  DateTime? _floatingAdminCheckedAt;

  Future<bool> _loadFloatingOfferAdminFlag({bool force = false}) async {
    final now = DateTime.now().toUtc();
    if (!force && !_floatingAdminUnavailable && _floatingAdminCheckedAt != null &&
        now.difference(_floatingAdminCheckedAt!) < const Duration(minutes: 15)) {
      return _floatingAdminEnabled;
    }
    bool enabled = false;
    bool unavailable = false;
    try {
      final raw = await supabase.rpc(
        'driver_floating_offer_config',
        params: {'p_channel': ExpressRuntimeChannel.name},
      );
      enabled = raw == true;
    } catch (error) {
      // Fail closed: sin overlay mientras la consulta no responda.
      unavailable = true;
      debugPrint('[EXPRESS_DIAG] floating_admin_config_error channel=${ExpressRuntimeChannel.name} error=$error');
    }
    _floatingAdminUnavailable = unavailable;
    _floatingAdminCheckedAt = unavailable ? null : DateTime.now().toUtc();
    _floatingAdminEnabled = enabled;
    if (mounted && !_appInForeground) unawaited(_syncFloatingOffer());
    return enabled;
  }

  /// Select only authorized requests returned by the existing Taxi/Envíos APIs.
  FloatingOfferCard? _firstFloatingOfferCard() {
    final data = cachedData;
    if (data == null) return null;
    // La oferta ya vista en la app (ventana cerrada, rechazada o descartada con ✕)
    // no vuelve a salir afuera. Solo la entregada a la tarjeta al salir de la app
    // se quita de «vistas» (ver _handOffAutomaticPopupToNativeCard).
    final card = firstDriverFloatingCard(
      rides: data.rides
          .where((r) => !viewedRideRequestIds.contains(r['id']?.toString()) ||
              r['id']?.toString() == driverRequestPopupId)
          .toList(),
      deliveries: data.deliveries
          .where((d) =>
              !viewedDeliveryRequestIds.contains(d['id']?.toString()) ||
              d['id']?.toString() == driverDeliveryPopupId)
          .toList(),
      now: DateTime.now().toUtc(),
      formatPrice: (amount, currency) => _rideMoney(amount, currency),
      pickupDistanceKmOf: (row) => _pickupDistanceKm(
        current,
        asDouble(row['pickup_latitude']),
        asDouble(row['pickup_longitude']),
      ),
      paymentLabel: _paymentLabel,
    );
    final handoff = _nativeHandoffDeadline;
    if (card != null &&
        handoff != null &&
        card.offerId == _nativeHandoffOfferId) {
      return card.withSharedDeadline(handoff);
    }
    return card;
  }

  /// Centra al conductor en el área del mapa visible sobre su panel inferior compacto.
  void _centerDriverMap(LatLng point, double zoom) {
    if (!mounted || driverNav.active) return;
    final size = MediaQuery.sizeOf(context);
    final offset = visibleAreaCenterOffset(
      viewportHeight: size.height,
      topInset: MediaQuery.paddingOf(context).top + 72,
      bottomOccludedHeight: .36 * size.height,
    );
    try {
      mapController.move(point, zoom, offset: offset);
    } catch (_) {}
  }

  Future<void> _syncFloatingOffer() async {
    if (!mounted) return;
    // Prefetched while active: no new network RPC required in paused.
    if (!_floatingAdminEnabled) {
      await _floatingOffers.close();
      return;
    }
    final data = cachedData;
    final online = data?.profile['online_status'] == 'online' &&
        data?.profile['approval_status'] == 'approved';
    await _floatingOffers.sync(
      offer: _firstFloatingOfferCard(),
      driverOnline: online,
      driverAvailable: online &&
          data?.activeTrip == null &&
          data?.activeDelivery == null &&
          driverOfferPendingRideId == null,
      appInForeground: _appInForeground,
      now: DateTime.now().toUtc(),
    );
  }

  /// Respaldo breve mientras una barra está realmente dibujada en Android.
  /// Realtime la retira inmediatamente; esta consulta autenticada detecta
  /// cambios perdidos, incluso si la barra nació por FCM y no por Flutter.
  /// Sin conexión se conserva hasta su vencimiento visual (máximo 30 s).
  bool _driverFloatingBarCheckInFlight = false;
  Timer? _driverFloatingBarValidityTimer;

  /// Refresco rápido solo mientras el viaje está en 'emergency'. Cuando el
  /// administrador resuelve la alerta, el viaje vuelve a su estado normal y el
  /// conductor recupera el servicio sin esperar el respaldo de 12 s.
  Timer? _driverEmergencyRefreshTimer;
  Timer? _driverSubscriptionWatchTimer;
  bool _driverSubscriptionNoticeShown = false;

  Future<void> _checkActiveDriverFloatingBar() async {
    if (!mounted || _appInForeground || _driverFloatingBarCheckInFlight) {
      return;
    }
    _driverFloatingBarCheckInFlight = true;
    try {
      final offerId = await _floatingOffers.bridge.activeOfferId();
      if (offerId == null || offerId.isEmpty) return;

      final ride = await supabase
          .from('ride_requests')
          .select('status,expires_at,channel')
          .eq('id', offerId)
          .maybeSingle();
      if (!mounted || _appInForeground) return;

      final status = ride?['status']?.toString();
      final expiresAt =
          DateTime.tryParse(ride?['expires_at']?.toString() ?? '')?.toUtc();
      final live = ride != null &&
          (status == 'searching' || status == 'offers_received') &&
          expiresAt != null &&
          expiresAt.isAfter(DateTime.now().toUtc()) &&
          ride['channel']?.toString() == ExpressRuntimeChannel.name;

      if (!live) {
        final closed = await _floatingOffers.invalidateOffer(offerId);
        if (closed && mounted) {
          debugPrint('[EXPRESS_DIAG] bar_backend_invalidated id=$offerId');
          _refreshDriverHome();
        }
      }
    } catch (error) {
      // No confundir una caída de red con una cancelación del pasajero.
      debugPrint('[EXPRESS_DIAG] bar_backend_check_failed error=$error');
    } finally {
      _driverFloatingBarCheckInFlight = false;
    }
  }

  // Mientras el detalle esté abierto, comprobación liviana de respaldo.
  // Realtime sigue siendo la vía principal; este sondeo solo se ejecuta
  // con popup visible y evita dejar aceptar una oferta ya cancelada.
  bool _driverPopupValidityCheckInFlight = false;

  Future<void> _checkDriverPopupValidity() async {
    final id = driverRequestPopupId;
    if (!mounted || !_appInForeground || id == null ||
        _driverPopupValidityCheckInFlight) return;
    if (shouldIgnoreRideDrop(
        guard: _acceptGuard, rideId: id, now: DateTime.now().toUtc())) return;
    _driverPopupValidityCheckInFlight = true;
    try {
      final ride = await supabase
          .from('ride_requests')
          .select('status,expires_at,channel')
          .eq('id', id)
          .maybeSingle();
      if (!mounted || !_appInForeground || driverRequestPopupId != id) return;
      final status = ride?['status']?.toString();
      final expiry = DateTime.tryParse(
        ride?['expires_at']?.toString() ?? '',
      )?.toUtc();
      final available = ride != null &&
          (status == 'searching' || status == 'offers_received') &&
          expiry != null &&
          expiry.isAfter(DateTime.now().toUtc()) &&
          ride['channel']?.toString() == ExpressRuntimeChannel.name;
      if (!available) {
        _closeDriverRequestPopup(showNext: false);
        _dropUnavailableRide(id);
        unawaited(_floatingOffers.invalidateOffer(id));
        _refreshDriverHome();
      }
    } catch (error) {
      // Ante una caída de red no asumir que el pasajero canceló.
      debugPrint('[EXPRESS_DIAG] driver_popup_check_failed error=$error');
    } finally {
      _driverPopupValidityCheckInFlight = false;
    }
  }

  /// Only opens a fresh authorized offer in the original bid UI.
  void _onFloatingOfferFocus() {
    final id = driverFloatingOfferFocus.value;
    if (id == null || !mounted) return;
    driverFloatingOfferFocus.value = null;
    final rawIntent = driverFloatingOfferIntent.value;
    driverFloatingOfferIntent.value = null;
    final intent = rawIntent != null && rawIntent.offerId == id
        ? rawIntent
        : FloatingOfferIntent(offerId: id);
    if (intent.action == 'decline' || intent.action == 'dismiss') {
      // ✕ (decline) o deslizar (dismiss) en la tarjeta: no abre la app; la
      // tarjeta ya se cerró sola. Ambos dejan la oferta como vista.
      _declineFloatingOffer(
        id,
        dismissOnly: intent.action == 'dismiss',
        sequential: intent.sequential,
        service: intent.service,
      );
      return;
    }
    unawaited(_floatingOffers.close());
    // Android sends Accept before bringing its Activity to the foreground.
    // Keep the action only in this mounted driver's State, never globally.
    _pendingFloatingFocusId = id;
    _pendingFloatingFocusAt = DateTime.now().toUtc();
    _pendingFocusFromNotification = false;
    _pendingFloatingIntent = intent;
    if (isConsumingNativeAction(intent.action)) _markOfferActionInProgress(id);
    if (_appInForeground) _consumePendingFloatingFocus();
  }

  /// Tocar el aviso de Android abre el detalle directamente. La ventana
  /// flotante es opcional y su ajuste no bloquea esta apertura; la oferta
  /// igual se revalida en el servidor antes de mostrarse.
  /// ✕ de la tarjeta nativa. Mismo efecto que el ✕ de la ventana de la app:
  /// precio fijo uno a uno pasa al siguiente conductor, y en cualquier caso la
  /// oferta queda vista (viewedRideRequestIds + markRideRequestsViewed) para que
  /// al volver a la app no salga de nuevo como recién llegada. Deslizar
  /// ([dismissOnly]) solo marca vista: nunca rechaza el precio fijo.
  /// Idempotente: el mismo id se procesa una sola vez (el aviso en vivo y la
  /// lista guardada por la tarjeta pueden traer el mismo descarte).
  final Set<String> _floatingDismissHandledIds = <String>{};

  void _declineFloatingOffer(
    String id, {
    bool dismissOnly = false,
    bool? sequential,
    String? service,
  }) {
    if (!_floatingDismissHandledIds.add(id)) return;
    final rides = cachedData?.rides ?? const <Map<String, dynamic>>[];
    Map<String, dynamic>? ride;
    for (final row in rides) {
      if (row['id']?.toString() == id) {
        ride = row;
        break;
      }
    }
    final isDelivery = service == 'delivery';
    final isSequential = sequential ??
        (ride != null && ride['dispatch_style'] == 'sequential');
    unawaited(AppErrorReporter.event(
      'FLOATING_OFFER_ACTION_SENT',
      source: 'driver_floating_offer_open',
      screen: 'driver_home',
      context: {'action': dismissOnly ? 'dismiss' : 'decline'},
    ));
    if (_nativeHandoffOfferId == id) _nativeHandoffOfferId = null;
    if (isDelivery) {
      viewedDeliveryRequestIds.add(id);
    } else {
      viewedRideRequestIds.add(id);
      unawaited(() async {
        try {
          await widget.service.markRideRequestsViewed(<String>[id]);
        } catch (_) {}
      }());
    }
    if (!dismissOnly && !isDelivery && isSequential) {
      unawaited(widget.service
          .declineFixedDispatch(id)
          .catchError((Object _) {}));
      _dropUnavailableRide(id);
    }
    if (!_appInForeground) unawaited(_syncFloatingOffer());
  }

  void _onNotificationOfferFocus() {
    final id = driverNotificationOfferFocus.value;
    if (id == null || !mounted) return;
    driverNotificationOfferFocus.value = null;
    _pendingFloatingIntent = null;
    _pendingFloatingFocusId = id;
    _pendingFloatingFocusAt = DateTime.now().toUtc();
    _pendingFocusFromNotification = true;
    if (_appInForeground) _consumePendingFloatingFocus();
  }

  void _consumePendingFloatingFocus() {
    // A cold Android launch can resume before the driver's first query
    // completes. Keep the user's tap pending until the screen has a usable
    // authenticated state, rather than silently discarding it.
    if (!mounted || !_appInForeground) return;
    // Aceptar/contraofertar desde la tarjeta nativa no espera a la carga
    // completa de la pantalla: basta la sesión; el servidor valida todo.
    // Abrir el detalle sí necesita la pantalla lista.
    if (cachedData == null &&
        !isConsumingNativeAction(_pendingFloatingIntent?.action)) return;
    final id = _pendingFloatingFocusId;
    final at = _pendingFloatingFocusAt;
    final fromNotification = _pendingFocusFromNotification;
    final intent = _pendingFloatingIntent;
    _pendingFloatingFocusId = null;
    _pendingFloatingFocusAt = null;
    _pendingFocusFromNotification = false;
    _pendingFloatingIntent = null;
    final consuming = isConsumingNativeAction(intent?.action);
    if (id == null || at == null ||
        !driverFloatingActionIsRecent(at, DateTime.now().toUtc())) {
      // Acción vieja o inválida: la guarda encendida al recibirla se libera.
      if (consuming && id != null) {
        _acceptGuard.settle(id, DateTime.now().toUtc(), accepted: false);
      }
      return;
    }
    if (consuming) _markOfferActionInProgress(id);
    unawaited(_revalidateFloatingOfferFocus(
      id,
      fromNotification: fromNotification,
      intent: intent,
    ).whenComplete(() {
      // Si la acción no terminó en un viaje (oferta ya no disponible, error),
      // se libera la guarda para que el flujo normal retire la solicitud.
      if (consuming &&
          cachedData?.activeTrip == null &&
          driverOfferPendingRideId != id) {
        _acceptGuard.settle(id, DateTime.now().toUtc(), accepted: false);
      }
    }));
  }

  /// Acción de aceptar/contraofertar tomada en la tarjeta nativa: la solicitud
  /// queda como vista y protegida contra bajas/popups hasta resolverse.
  void _markOfferActionInProgress(String id) {
    viewedRideRequestIds.add(id);
    _acceptGuard.begin(id, DateTime.now().toUtc());
  }

  /// When Android starts a fresh Flutter engine after tapping an overlay,
  /// the in-memory MethodChannel event has been lost. Read the native tap
  /// only after the driver data is initialized. Every action is revalidated
  /// for the signed-in account, current channel and server-side expiry.
  Future<void> _restoreNativeFloatingOfferOpen() async {
    // Consume native intent independently of expensive Supabase initialization.
    // The offer itself is not opened until cachedData is ready and a fresh
    // authorized, unexpired row has been fetched from the backend.
    // ✕ / deslizar que la tarjeta guardó mientras el motor no vivía.
    final dismissals = await _floatingOffers.bridge.consumeDismissed();
    if (!mounted) return;
    for (final item in dismissals) {
      _declineFloatingOffer(
        item.offerId,
        dismissOnly: item.action == 'dismiss',
        sequential: item.sequential,
        service: item.service,
      );
    }
    final pending = await _floatingOffers.bridge.consumePendingAction();
    final id = pending?.offerId;
    if (!mounted || id == null || id.isEmpty) return;
    _pendingFloatingFocusId = id;
    _pendingFloatingFocusAt = DateTime.now().toUtc();
    _pendingFloatingIntent = pending;
    if (isConsumingNativeAction(pending?.action)) _markOfferActionInProgress(id);
    unawaited(AppErrorReporter.event(
      'FLOATING_OFFER_TAP_RECOVERED',
      source: 'driver_floating_offer_open',
      screen: 'driver_home',
      context: {'foreground': _appInForeground},
    ));
    if (_appInForeground) _consumePendingFloatingFocus();
  }

  void _reportFloatingOfferBlock(String reason) {
    unawaited(AppErrorReporter.event(
      'FLOATING_OFFER_OPEN_BLOCKED',
      source: 'driver_floating_offer_open',
      screen: 'driver_home',
      context: {'reason': reason},
    ));
    if (mounted && _appInForeground) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text(
          'No se pudo abrir el detalle. Revisa la oferta en Solicitudes.',
        )),
      );
    }
  }

  /// Ejecuta aceptar/contraofertar elegido en la tarjeta con las MISMAS
  /// funciones de los botones de la ventana. El servidor sigue validando saldo,
  /// verificación y turno. Devuelve false si debe abrirse el detalle en su lugar
  /// (precio cambiado, contraoferta no permitida o índice inválido).
  Future<bool> _runFloatingOfferAction(
    Map<String, dynamic> row,
    FloatingOfferIntent intent,
  ) async {
    if (driverOfferPendingRideId != null) return false;
    final fresh = asDouble(row['proposed_fare']);
    final shown = asDouble(intent.fareAmount);
    if (fresh == null || shown == null || (fresh - shown).abs() > 0.0001) {
      if (mounted && _appInForeground) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('El precio cambió, revisa la oferta.')),
        );
      }
      return false;
    }
    if (intent.action == 'accept') {
      unawaited(AppErrorReporter.event(
        'FLOATING_OFFER_ACTION_SENT',
        source: 'driver_floating_offer_open',
        screen: 'driver_home',
        context: {'action': 'accept'},
      ));
      await _acceptRideAtPassengerFare(row);
      return true;
    }
    if (intent.action == 'counter') {
      final rules = driverCounterOfferRules(row);
      final index = intent.stepIndex;
      if (!rules.allowed ||
          index == null ||
          index < 0 ||
          index >= rules.steps.length) {
        return false;
      }
      unawaited(AppErrorReporter.event(
        'FLOATING_OFFER_ACTION_SENT',
        source: 'driver_floating_offer_open',
        screen: 'driver_home',
        context: {'action': 'counter', 'step_index': index},
      ));
      await _quickOfferRide(row, fresh + rules.steps[index]);
      return true;
    }
    return false;
  }

  Future<void> _revalidateFloatingOfferFocus(
    String id, {
    bool fromNotification = false,
    FloatingOfferIntent? intent,
  }) async {
    final account = widget.service.userId;
    if (!mounted || !_appInForeground ||
        supabase.auth.currentUser?.id != account) {
      _reportFloatingOfferBlock('not_foreground_or_wrong_account');
      return;
    }
    // Aceptar/aumentar desde la tarjeta cuando la ventana ya muestra esa misma
    // oferta: la acción se ejecuta igual (no se pierde el toque).
    final samePopupAction = driverRequestPopupId == id &&
        intent != null &&
        (intent.action == 'accept' || intent.action == 'counter');
    var data = cachedData;
    // Arranque en frío con aceptar: la pantalla aún no cargó. Se lee solo el
    // perfil (en paralelo con lo demás) y el servidor valida el resto.
    final coldAccept = data == null && intent?.action == 'accept';
    Map<String, dynamic>? coldProfile;
    if (!coldAccept &&
        (data == null ||
        data.profile['online_status'] != 'online' ||
        data.profile['approval_status'] != 'approved' ||
        data.activeTrip != null || data.activeDelivery != null ||
        (driverRequestPopupId != null && !samePopupAction) ||
        driverDeliveryPopupId != null)) {
      // Si el popup ya muestra esta misma oferta (llegó sola por tiempo real),
      // el toque solo la enfoca: no es un bloqueo ni debe mostrar error.
      if (driverRequestPopupId != id) {
        _reportFloatingOfferBlock('driver_unavailable_or_popup_busy');
      }
      return;
    }
    try {
      // The driver or Admin may have disabled permission after the overlay
      // appeared. Never open a stale notification from an old authorization.
      // Las consultas independientes van en paralelo (antes en serie).
      // Los envíos solo se piden si la acción no es aceptar un taxi.
      final wantsDeliveries = !isConsumingNativeAction(intent?.action);
      List<Map<String, dynamic>> rides = [];
      List<Map<String, dynamic>> deliveries = [];
      Future<List<Map<String, dynamic>>> guarded(
        Future<List<Map<String, dynamic>>> Function() load,
        String eventName,
      ) async {
        // Refetch each authorized service independently. One failing endpoint
        // must never block a valid Taxi request from opening (or vice versa).
        try {
          return await load();
        } catch (error, stack) {
          unawaited(AppErrorReporter.capture(
            error, stack,
            source: 'driver_floating_offer_open',
            screen: 'driver_home',
            eventName: eventName,
            fatal: false,
          ));
          return <Map<String, dynamic>>[];
        }
      }

      late bool adminEnabled;
      late bool driverEnabled;
      late bool androidGranted;
      await Future.wait<void>([
        _loadFloatingOfferAdminFlag(force: true).then((v) => adminEnabled = v),
        _floatingOffers.settings.isEnabled().then((v) => driverEnabled = v),
        _floatingOffers.bridge.hasPermission().then((v) => androidGranted = v),
        guarded(widget.service.availableRideRequests,
                'FLOATING_RIDE_REFRESH_FAILED')
            .then((v) => rides = v),
        if (wantsDeliveries)
          guarded(widget.service.availableDeliveries,
                  'FLOATING_DELIVERY_REFRESH_FAILED')
              .then((v) => deliveries = v),
        if (coldAccept)
          Future<void>(() async {
            coldProfile = await widget.service.myDriverProfile();
          }),
        if (coldAccept) _loadDriverApprovedWork(),
      ]);
      // Los avisos de Android no dependen del overlay; el permiso y el ajuste
      // solo bloquean los toques de la ventana flotante.
      if (!fromNotification &&
          (!adminEnabled || !driverEnabled || !androidGranted)) {
        _reportFloatingOfferBlock(!adminEnabled
            ? 'admin_setting_disabled'
            : !driverEnabled
                ? 'driver_setting_disabled'
                : 'android_permission_disabled');
        return;
      }
      if (!mounted || !_appInForeground ||
          widget.service.userId != account ||
          supabase.auth.currentUser?.id != account) return;
      if (coldAccept) {
        final p = coldProfile;
        if (p == null ||
            p['online_status'] != 'online' ||
            p['approval_status'] != 'approved') {
          _reportFloatingOfferBlock('driver_unavailable_or_popup_busy');
          return;
        }
        _coldAcceptProfile = p;
      } else {
        data = cachedData;
        if (data == null ||
            data.profile['online_status'] != 'online' ||
            data.profile['approval_status'] != 'approved' ||
            data.activeTrip != null || data.activeDelivery != null) return;
      }
      final target = resolveFloatingOfferFocus(
        offerId: id,
        rides: rides,
        deliveries: deliveries,
        driverOnline: true,
        now: DateTime.now().toUtc(),
      );
      if (target == null) {
        unawaited(AppErrorReporter.event(
          'FLOATING_OFFER_NO_LONGER_AVAILABLE',
          source: 'driver_floating_offer_open',
          screen: 'driver_home',
          context: {'ride_refresh_ok': rides.isNotEmpty,
                    'delivery_refresh_ok': deliveries.isNotEmpty},
        ));
        if (mounted && _appInForeground) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(content: Text(
              'Esta solicitud ya no está disponible. Revisa Solicitudes.',
            )),
          );
        }
        return;
      }
      if (target.kind == FloatingOfferFocusKind.taxi) {
        final workKey = target.item['service_mode'] == 'parcel'
            ? 'parcel' : 'ride';
        if (!driverApprovedWorkKeys.contains(workKey)) {
          _reportFloatingOfferBlock('taxi_or_parcel_not_authorized');
          return;
        }
        if (intent != null &&
            (intent.action == 'accept' || intent.action == 'counter') &&
            await _runFloatingOfferAction(target.item, intent)) {
          return;
        }
        if (!mounted) return;
        // La ventana de esta oferta ya está abierta: no se vuelve a abrir.
        if (samePopupAction && driverRequestPopupId == id) return;
        _openRequestFromList(target.item);
        if (driverRequestPopupId != id) {
          _reportFloatingOfferBlock('taxi_popup_not_presented');
          return;
        }
      } else {
        if (!driverApprovedWorkKeys.contains(_deliveryCategory(target.item)) ||
            !expressPrimaryDriverMayReceiveDelivery(
                target.item, driverApprovedWorkKeys)) {
          _reportFloatingOfferBlock('delivery_not_authorized');
          return;
        }
        _openDeliveryRequestPopup(target.item, automatic: false);
        if (driverDeliveryPopupId != id) {
          _reportFloatingOfferBlock('delivery_popup_not_presented');
          return;
        }
      }
      unawaited(AppErrorReporter.event(
        'FLOATING_OFFER_POPUP_PRESENTED',
        source: 'driver_floating_offer_open',
        screen: 'driver_home',
      ));
    } catch (error, stack) {
      // The native tap was genuine, but Supabase may have disconnected while
      // Android resumed the Activity. Do not leave a silent/blank result.
      unawaited(AppErrorReporter.capture(
        error,
        stack,
        source: 'driver_floating_offer_open',
        screen: 'driver_home',
        eventName: 'FLOATING_OFFER_OPEN_FAILED',
        fatal: false,
      ));
      if (mounted && _appInForeground) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text(
            'No se pudo abrir la solicitud. Comprueba tu conexión e inténtalo desde Solicitudes.',
          )),
        );
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appInForeground = state == AppLifecycleState.resumed;
    if (_appInForeground) {
      ExpressCallPresence.start(widget.service);
      unawaited(syncDriverPushOverlayState(widget.service));
      unawaited(syncOverlayCallPreference(widget.service).then((granted) {
        if (mounted) setState(() => overlayAllowed = granted);
      }));
      // Nueva sesión en primer plano: la decisión de descartar la burbuja expira.
      unawaited(_floatingOffers.settings.setBubbleDismissed(false));
      unawaited(_floatingOffers.close());
      unawaited(_checkDriverPopupValidity());
      unawaited(_checkIntegrityStatus());
      _consumePendingFloatingFocus();
      // Al volver, primero se procesa el ✕/deslizar de la tarjeta (marca la
      // oferta como vista) y enseguida se refresca la lista: sin esto la oferta
      // llegada por push mientras la app dormía no estaba en memoria y
      // «Solicitudes» se quedaba en 0 hasta el siguiente sondeo (12-30 s).
      // Primero se lee la acción pendiente de la tarjeta nativa: si es aceptar
      // o contraofertar, ni el refresco completo ni la cola de solicitudes se
      // lanzan hasta resolverla (la aceptación pinta el viaje y reconcilia).
      _nativeActionResolvers++;
      final restoreDone = _restoreNativeFloatingOfferOpen()
          .catchError((Object _) {})
          .whenComplete(() {
        if (_nativeActionResolvers > 0) _nativeActionResolvers--;
        // Con aceptación en curso también se refresca (forzado): lo pintado
        // está protegido por `shouldKeepPaintedTrip`, y así nada queda sin leer.
        if (mounted && _appInForeground && !_nativeActionResolving) {
          _refreshDriverHome(
              force: _acceptGuard.isActive(DateTime.now().toUtc()));
        }
      });
      unawaited(restoreDone);
      // Afuera → adentro: la ventana vuelve con lo que reste del reloj de la tarjeta.
      _nativeHandoffOfferId = null;
      _nativeHandoffDeadline = null;
      // Los 900 ms corren a la vez que la lectura nativa; la cola solo avanza
      // cuando ambas terminaron y no hay acción ni aceptación en curso.
      unawaited(Future.wait<void>([
        restoreDone,
        Future<void>.delayed(const Duration(milliseconds: 900)),
      ]).then((_) {
        if (mounted &&
            _appInForeground &&
            shouldAdvanceRequestQueueOnResume(
              nativeActionResolving: _nativeActionResolving,
              guardActive: _acceptGuard.isActive(DateTime.now().toUtc()),
              pendingFocus: _pendingFloatingFocusId != null,
            )) {
          unawaited(_advanceDriverRequestQueue());
        }
      }));
    } else if (state == AppLifecycleState.paused) {
      ExpressCallPresence.stop();
      // Adentro → afuera: un solo reloj y un solo sonido.
      _handOffAutomaticPopupToNativeCard();
      unawaited(_syncFloatingOffer());
    }
  }

  // Sobreposición activa: muestra las opciones que dependen de ella (burbuja, ofertas emergentes, llamadas).
  bool overlayAllowed = false;
  String? overlayPromptTripId;
  final mapController = MapController();
  double? _driverPanelHeight;

  void _onDriverPanelResized(double height) {
    final prev = _driverPanelHeight;
    _driverPanelHeight = height;
    if (prev == null || (height - prev).abs() < 2) return;
    shiftMapForPanelChange(mapController, height - prev);
  }
  final locationService = const ExpressLocationService();
  StreamSubscription? positionSubscription;
  StreamSubscription<String>? driverForegroundPushSubscription;
  RealtimeChannel? driverRideRequestsChannel;
  // Respaldo de solicitudes (lib/driver_backup_policy.dart): si Realtime está
  // suscrito y la pantalla se actualizó hace poco, el respaldo no consulta.
  bool driverRideChannelSubscribed = false;
  DateTime? driverScreenRefreshedAt;
  RealtimeChannel? driverDeliveriesChannel;
  RealtimeChannel? driverNotificationsChannel;
  RealtimeChannel? driverZoneServicesChannel;
  Timer? timer;

  LatLng? current;
  double driverMapZoom = 15.0;
  bool busy = false;
  bool driverRefreshInFlight = false;

  // Modo de moto del conductor (Económico / Confort).
  Map<String, dynamic> motoModeStatus = const {};
  DateTime? motoModeCheckedAt;
  DateTime? motoModeEndedBannerUntil;

  bool get _motoModeVisible =>
      motoModeStatus['has_motorcycle'] == true &&
      motoModeStatus['zone_enabled'] == true;

  Future<void> _refreshMotoMode({bool force = false}) async {
    final last = motoModeCheckedAt;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 45)) {
      return;
    }
    motoModeCheckedAt = DateTime.now();
    try {
      final raw = await supabase.rpc('driver_moto_mode_status_v1');
      if (raw is! Map || !mounted) return;
      var status = Map<String, dynamic>.from(raw);
      // Terminó el horario de Moto Plus: pasa solo a Económico sin
      // desconectarlo y se lo avisamos.
      if (status['mode'] == 'comfort' && status['window_open'] != true) {
        try {
          final next = await supabase.rpc('driver_set_moto_mode_v1',
              params: {'p_mode': 'economy', 'p_accept': false});
          if (next is Map) status = Map<String, dynamic>.from(next);
          motoModeEndedBannerUntil =
              DateTime.now().add(const Duration(seconds: 20));
          Future<void>.delayed(const Duration(seconds: 21), () {
            if (mounted) setState(() {});
          });
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => motoModeStatus = status);
    } catch (_) {
      // Sin conexión o sin modo de moto: la etiqueta simplemente no se muestra.
    }
  }

  Future<void> _onMotoModePillTap() async {
    if (motoModeStatus['can_choose'] != true) {
      final blocked = motoModeStatus['blocked'] == true;
      final suspended = motoModeStatus['suspended'] == true;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(blocked
              ? 'Moto Plus está inhabilitado para tu cuenta. Contacta a soporte.'
              : suspended
                  ? 'Moto Plus vuelve mañana desde las 6:00.'
                  : 'Moto Plus está disponible de 6:00 a 18:00.'),
        ));
      return;
    }
    await _chooseMotoMode();
    await _refreshMotoMode(force: true);
  }
  bool driverPriorityEnforced = false;
  Map<String, dynamic> driverPrioritySummary = const {};
  _DriverStateData? cachedData;
  late Future<_DriverStateData> driverFuture;
  final ValueNotifier<LatLng?> driverPosition = ValueNotifier<LatLng?>(null);
  // Navegación giro a giro dentro del mismo mapa (interruptor del panel).
  final DriverNavController driverNav = DriverNavController();
  bool driverNavStarting = false;
  // Guía de Navegar: se abre sola la primera vez (por dispositivo) o desde el menú.
  bool driverNavTourOpen = false;
  bool driverNavTourChecked = false;
  bool driverNavLastOverview = false;
  bool driverNavLastActive = false;
  final driverMapHeading = MapVehicleHeading();
  final ValueNotifier<double?> driverCompass = ValueNotifier<double?>(null);
  StreamSubscription<double>? driverCompassSubscription;
  String driverMapVehicleType = 'unknown';
  final Set<String> viewedRideRequestIds = <String>{};
  bool viewedRideRequestIdsLoaded = false;
  String? driverRequestPopupId;
  // Viaje en espera: oferta que llega mientras el conductor termina otro viaje.
  Map<String, dynamic>? queuedOfferRide;
  String? _queuedOfferDismissedId;
  Timer? _queuedOfferTimer;
  Timer? _driverNavSwitchTimer;
  bool _queuedOfferChecking = false;
  // The shell hides navigation for *every* foreground driver task, not just
  // the 30-second offer acceptance wait.
  bool? lastReportedDriverFocusLocked;
  bool driverRequestPopupAutomatic = false;
  int driverRequestPopupRemaining = 0;
  DateTime? driverRequestPopupExpiresAt;
  Timer? driverRequestPopupTimer;
  String? driverOfferPendingRideId;
  int driverOfferPendingRemaining = 0;
  DateTime? driverOfferPendingExpiresAt;
  Timer? driverOfferPendingTimer;
  // Oferta enviada que se espera: se vigila su estado en el servidor.
  String? driverOfferPendingOfferId;
  bool driverOfferStatusCheckInFlight = false;
  List<LatLng> driverPopupRoadRoute = const [];
  int driverPopupRouteSplit = 0;
  bool driverRequestQueueAdvancing = false;
  // Work-service approval belongs to Admin, not the selected vehicle category.
  Set<String> driverApprovedWorkKeys = {'ride'};
  DateTime? driverApprovedWorkCheckedAt;
  String? driverDeliveryPopupId;
  bool driverDeliveryPopupAutomatic = false;
  int driverDeliveryPopupRemaining = 0;
  DateTime? driverDeliveryPopupExpiresAt;
  Timer? driverDeliveryPopupTimer;
  final Set<String> viewedDeliveryRequestIds = <String>{};

  Future<void> _loadDriverApprovedWork() async {
    final now = DateTime.now().toUtc();
    if (driverApprovedWorkCheckedAt != null &&
        now.difference(driverApprovedWorkCheckedAt!) < const Duration(minutes: 2)) {
      return;
    }
    driverApprovedWorkCheckedAt = now;
    try {
      final raw = await supabase.rpc('my_driver_work_permissions',
          params: {'p_channel': ExpressRuntimeChannel.name});
      if (raw is! List) return;
      // Restaurant deliveries use the same driver experience and require the
      // separate `market` approval just like parcels require `parcel`.
      final approved = expressPrimaryDriverApprovedServices(
        raw.whereType<Map>().where(
          (row) => row['status']?.toString() == 'approved',
        ).map((row) => row['service_key']?.toString() ?? ''),
      );
      driverApprovedWorkKeys = approved;
    } catch (_) {
      // Before the new RPC is deployed, do not expose unapproved courier work.
      driverApprovedWorkKeys = {'ride'};
    }
  }

  String _deliveryCategory(Map<String, dynamic> delivery) =>
      delivery['marketplace_order_id'] == null ? 'parcel' : 'market';

  // Same Taxi presentation and route, with courier data mapped to its keys.
  Map<String, dynamic> _asDriverRequest(Map<String, dynamic> delivery) => {
        ...delivery,
        '_express_delivery': true,
        'destination_address': delivery['dropoff_address'],
        'destination_latitude': delivery['dropoff_latitude'],
        'destination_longitude': delivery['dropoff_longitude'],
        'category': delivery['marketplace_order_id'] == null ? 'Envíos' : 'Restaurante',
      };

  List<Map<String, dynamic>> _deliveryItemsFor(
      List<Map<String, dynamic>> deliveries, String category) {
    return deliveries.where((d) => _deliveryCategory(d) == category)
        .map((d) => <String, dynamic>{
          ...d,
          '_express_delivery': true,
          'pickup_address': d['pickup_address'],
          'destination_address': d['dropoff_address'],
          'destination_latitude': d['dropoff_latitude'],
          'destination_longitude': d['dropoff_longitude'],
          'category': category == 'parcel' ? 'Envíos' : 'Restaurante',
        }).toList();
  }

  bool driverRideActionBusy = false;
  String? lastAnimatedDriverTripId;
  String? lastAnimatedDriverTripStatus;
  String? driverMapTripStageKey;
  String? driverActiveRoadRouteKey;
  List<LatLng> driverActiveRoadRoute = const [];
  bool driverActiveRoadRouteLoading = false;
  LatLng? driverLastCameraPoint;
  DateTime? driverLastCameraAt;
  DateTime? driverMapUserMovedAt;
  static const Duration _mapUserPause = Duration(seconds: 30);
  // Rumbo arriba (como Waze): el mapa gira con la marcha. La preferencia dura
  // solo la sesión (memoria), no se guarda en el teléfono.
  static bool _driverHeadingUpPref = true;
  final ValueNotifier<double> driverMapRotation = ValueNotifier<double>(0);
  double? driverSpeedMps;
  Timer? driverHeadingResumeTimer;
  bool driverFollowLocation = true;
  bool driverMapContextLoading = false;
  List<Map<String, dynamic>> driverHeatCells = const [];
  Timer? driverHeatTimer;
  DateTime? driverLastLocationSyncAt;
  LatLng? driverLastSyncedPoint;
  double? driverLastSyncedHeading;
  bool driverLocationSyncInFlight = false;
  bool? driverTrackingHighFrequency;
  DateTime? driverPriorityLoadedAt;
  DateTime? driverVehiclesLoadedAt;
  DateTime? driverPendingRatingLoadedAt;
  final Set<String> driverAddressHydrationInFlight = <String>{};

  List<CircleMarker> driverHeatCircles = const [];
  List<Marker> driverHeatMarkers = const [];

  void _updateHeatCells(List<Map<String, dynamic>> cells) {
    if (sameHeatCells(driverHeatCells, cells)) return;
    final heatCircles = <CircleMarker>[];
    final heatMarkers = <Marker>[];
    for (final cell in cells) {
      final latitude = asDouble(cell['latitude']);
      final longitude = asDouble(cell['longitude']);
      final multiplier = asDouble(cell['multiplier']);
      if (latitude == null || longitude == null ||
          multiplier == null || multiplier <= 1.05) continue;
      final level = multiplier >= 4 ? const Color(0xFFEF4444)
          : multiplier >= 3 ? const Color(0xFFF97316)
          : const Color(0xFFF59E0B);
      final point = LatLng(latitude, longitude);
      heatCircles.add(CircleMarker(
        point: point,
        radius: asDouble(cell['radius_m']) ?? 230,
        useRadiusInMeter: true,
        color: level.withValues(alpha: .24),
        borderColor: level.withValues(alpha: .48),
        borderStrokeWidth: 1,
      ));
      final label = multiplier == multiplier.roundToDouble()
          ? multiplier.toStringAsFixed(0)
          : multiplier.toStringAsFixed(1);
      heatMarkers.add(Marker(
        point: point, width: 58, height: 34,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: level, borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Colors.white,width: 1.5),
          ),
          child: Text('x$label',style: const TextStyle(
            color: Colors.white,fontWeight: FontWeight.w900)),
        ),
      ));
    }
    setState(() {
      driverHeatCells = cells;
      driverHeatCircles = heatCircles;
      driverHeatMarkers = heatMarkers;
    });
  }

  // One scoped backend aggregation every ~90s, never per GPS point.
  Future<void> _refreshDriverMapContext() async {
    if (driverMapContextLoading || !mounted) return;
    driverMapContextLoading = true;
    try {
      final contextData = await widget.service.driverHeatmapContext();
      if (!mounted) return;
      final raw = contextData['heat'];
      final cells = raw is List ? raw.whereType<Map>()
          .map((row) => Map<String,dynamic>.from(row)).toList()
          : <Map<String,dynamic>>[];
      _updateHeatCells(cells);
      // Demand-zone bounds must not override the driver's street-level zoom.
    } catch (_) {
      // Network outages keep the last valid map, never crash driver mode.
    } finally {
      driverMapContextLoading = false;
    }
  }

  void _refreshDriverActiveRoadRoute(
    String tripId,
    String status,
    LatLng from,
    LatLng target,
  ) {
    final key = tripId + ':' + status + ':' +
        (from.latitude * 10000).round().toString() + ':' +
        (from.longitude * 10000).round().toString();
    if (driverActiveRoadRouteKey == key || driverActiveRoadRouteLoading) {
      return;
    }
    driverActiveRoadRouteLoading = true;
    unawaited(() async {
      try {
        final points = await _expressRoadRoute(from, target);
        if (!mounted) return;
        driverActiveRoadRouteKey = key;
        setState(() => driverActiveRoadRoute = points);
      } finally {
        driverActiveRoadRouteLoading = false;
      }
    }());
  }

  LatLng? _driverTripTarget(Map<String, dynamic>? trip) {
    if (trip == null) return null;
    final rawRide = trip['ride_requests'];
    if (rawRide is! Map) return null;
    final ride = Map<String, dynamic>.from(rawRide);
    final status = trip['status']?.toString() ?? 'driver_assigned';
    final beforePickup = status == 'driver_assigned' ||
        status == 'driver_arriving' ||
        status == 'driver_waiting';
    final lat = asDouble(
      ride[beforePickup ? 'pickup_latitude' : 'destination_latitude'],
    );
    final lng = asDouble(
      ride[beforePickup ? 'pickup_longitude' : 'destination_longitude'],
    );
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  /// Viaje de taxi o pedido/envío activo: la cámara sigue al vehículo con zoom
  /// de manejo (ya no encuadra conductor + destino; el destino se ve por la
  /// ruta dibujada). Con «rumbo arriba» el mapa gira con la marcha.
  void _followActiveDriverTrip(LatLng point) {
    if (driverNav.active) return;
    if (cachedData?.activeTrip == null && cachedData?.activeDelivery == null) {
      return;
    }
    final now = DateTime.now();
    if (!DriverHeadingCamera.shouldFollow(
        userMovedAt: driverMapUserMovedAt, now: now)) {
      return;
    }
    final elapsed = driverLastCameraAt == null
        ? const Duration(days: 1)
        : now.difference(driverLastCameraAt!);
    if (elapsed < const Duration(seconds: 1)) return;
    driverLastCameraPoint = point;
    driverLastCameraAt = now;
    _followDriverCamera(point, zoom: DriverHeadingCamera.drivingZoom);
  }

  /// Mueve la cámara al vehículo. «Rumbo arriba»: gira el mapa a `-rumbo` por
  /// el camino más corto y deja el vehículo abajo (~68 % de la altura visible)
  /// corriendo el centro hacia adelante. «Norte arriba» (o sin rumbo todavía):
  /// centra en el área visible como siempre y, si venía girado, vuelve al norte.
  void _followDriverCamera(LatLng point, {required double zoom}) {
    if (!mounted || driverNav.active) return;
    final MapCamera cam;
    try {
      cam = mapController.camera;
    } catch (_) {
      return;
    }
    final headingUp = _driverHeadingUpPref;
    if (!headingUp) {
      if (cam.rotation.abs() > .5) {
        _animateMap(
          toCenter: point,
          toZoom: zoom,
          toRotation: MapVehicleHeading.shortestTurn(cam.rotation, 0),
          duration: const Duration(milliseconds: 500),
        );
      } else {
        _centerDriverMap(point, zoom);
      }
      return;
    }
    if (!driverMapHeading.hasCourse) {
      _centerDriverMap(point, zoom);
      return;
    }
    final rotation = DriverHeadingCamera.nextRotation(
      currentRotation: cam.rotation,
      courseDegrees: driverMapHeading.degrees,
      hasCourse: true,
      speedMps: driverSpeedMps,
    );
    final size = MediaQuery.sizeOf(context);
    final active =
        cachedData?.activeTrip != null || cachedData?.activeDelivery != null;
    final vehicleY = DriverHeadingCamera.vehicleScreenY(
      viewportHeight: size.height,
      topInset: MediaQuery.paddingOf(context).top + 72,
      bottomOccludedHeight: active ? 330 : .36 * size.height,
    );
    // Arriba de la pantalla = -rotación (el rumbo que queda hacia arriba).
    final center = DriverHeadingCamera.forwardCenter(
      vehicle: point,
      courseDegrees: DriverHeadingCamera.normalize(-rotation),
      viewportHeight: size.height,
      vehicleY: vehicleY,
      zoom: zoom,
    );
    _animateMap(
      toCenter: center,
      toZoom: zoom,
      toRotation: rotation,
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOut,
    );
  }

  /// Rotación del mapa para Navegar: mismo criterio que el seguimiento normal.
  double _navMapRotation() {
    final current = mapController.camera.rotation;
    if (!_driverHeadingUpPref) {
      return MapVehicleHeading.shortestTurn(current, 0);
    }
    return DriverHeadingCamera.nextRotation(
      currentRotation: current,
      courseDegrees: driverMapHeading.degrees,
      hasCourse: driverMapHeading.hasCourse,
      speedMps: driverSpeedMps,
    );
  }

  /// Brújula: alterna «norte arriba» y «rumbo arriba» (solo en la sesión).
  void _toggleDriverHeadingUp() {
    setState(() => _driverHeadingUpPref = !_driverHeadingUpPref);
    driverFollowLocation = true;
    driverMapUserMovedAt = null;
    driverHeadingResumeTimer?.cancel();
    final p = driverPosition.value ?? current;
    if (p == null) return;
    final active =
        cachedData?.activeTrip != null || cachedData?.activeDelivery != null;
    driverLastCameraAt = DateTime.now();
    _followDriverCamera(p,
        zoom: active ? DriverHeadingCamera.drivingZoom : driverMapZoom);
  }

  /// Si el conductor movió el mapa, a los 10 s sin tocar vuelve solo a seguir.
  void _scheduleDriverFollowResume() {
    driverHeadingResumeTimer?.cancel();
    driverHeadingResumeTimer = Timer(
      DriverHeadingCamera.resumeAfter + const Duration(milliseconds: 200),
      () {
        final p = driverPosition.value;
        if (!mounted || p == null || driverNav.active) return;
        if (!driverFollowLocation) return;
        if (!DriverHeadingCamera.shouldFollow(
            userMovedAt: driverMapUserMovedAt, now: DateTime.now())) {
          return;
        }
        final active = cachedData?.activeTrip != null ||
            cachedData?.activeDelivery != null;
        driverLastCameraAt = DateTime.now();
        _followDriverCamera(p,
            zoom: active ? DriverHeadingCamera.drivingZoom : driverMapZoom);
      },
    );
  }

  Future<void> _hydrateDriverRideAddresses(
    Map<String, dynamic> ride,
  ) async {
    final rideId = ride['id']?.toString() ?? identityHashCode(ride).toString();
    if (driverAddressHydrationInFlight.contains(rideId)) return;

    if (!_isExpressPlaceholderAddress(ride['pickup_address']) &&
        !_isExpressPlaceholderAddress(ride['destination_address'])) return;

    driverAddressHydrationInFlight.add(rideId);
    try {
      final changed = await resolveExpressRouteAddressLabels(ride);
      if (mounted && changed) {
        setState(() {});
      }
    } finally {
      driverAddressHydrationInFlight.remove(rideId);
    }
  }

  bool driverInAppNavigationEnabled = false;
  TripContactSwitches contactSwitches = TripContactSwitches.beforeLoad;

  // Prueba del mapa vectorial (interruptor del panel, solo web).
  // Arranca con el último valor guardado (se lee antes de runApp): sin pasar
  // por el raster y cambiar después (destello en blanco).
  bool driverVectorMapTest = vectorBasemapSupported &&
      ExpressMapProvider.vectorMapEnabled.value &&
      !ExpressMapProvider.vectorMapFailed.value &&
      ExpressMapProvider.publicTokenForVectorMap.isNotEmpty;
  final VectorBasemapController driverVectorMap = VectorBasemapController();
  int? driverVectorMapMs;
  bool? _lastVectorSetting;

  Future<void> _loadDriverNavigationSwitch() async {
    try {
      final config = await widget.service.runtimeConfig(forceRefresh: true);
      final settings = config['settings'];
      final loadedContact = TripContactSwitches.fromSettings(
          settings is Map ? settings : null);
      if (mounted &&
          (loadedContact.internet != contactSwitches.internet ||
              loadedContact.phone != contactSwitches.phone ||
              loadedContact.whatsapp != contactSwitches.whatsapp)) {
        setState(() => contactSwitches = loadedContact);
      }
      final on = settings is Map &&
          settings['driver_in_app_navigation_enabled'] == true;
      if (mounted && on != driverInAppNavigationEnabled) {
        setState(() => driverInAppNavigationEnabled = on);
      }
      // Si el panel cambia el interruptor, el fallo anterior se descarta.
      final vectorSetting = settings is Map &&
          settings['driver_vector_map_test_enabled'] == true;
      if (_lastVectorSetting != null && _lastVectorSetting != vectorSetting) {
        ExpressMapProvider.resetVectorMapFailed();
      }
      _lastVectorSetting = vectorSetting;
      final vectorOn = vectorBasemapSupported &&
          !ExpressMapProvider.vectorMapFailed.value &&
          settings is Map &&
          settings['driver_vector_map_test_enabled'] == true &&
          ExpressMapProvider.publicTokenForVectorMap.isNotEmpty;
      if (mounted && vectorOn != driverVectorMapTest) {
        setState(() {
          driverVectorMapTest = vectorOn;
          driverVectorMapMs = null;
        });
      }
      // Si el panel apaga el interruptor, la navegación en curso se cierra.
      if (mounted && !on && driverNav.active) driverNav.stop();
    } catch (_) {}
  }

  /// Tramo que se puede navegar ahora (interruptor del panel
  /// driver_in_app_navigation_enabled; Waze sigue disponible):
  /// - viaje: A antes de recoger, B en viaje; esperando al pasajero, nada;
  /// - pedido de restaurante o envío: el local o el retiro mientras está
  ///   aceptado y el cliente después de recoger; al tocar «Llegué», nada.
  DriverNavJob? _driverNavJob(_DriverStateData? data) {
    final trip = data?.activeTrip;
    if (trip != null) return driverTripNavJob(trip);
    final delivery = data?.activeDelivery;
    if (delivery == null) return null;
    return driverDeliveryNavJob(
      delivery,
      restaurantStep:
          _isRestaurantDelivery(delivery) ? _restaurantStepOf(delivery) : null,
    );
  }

  void _driverNavSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _maybeOpenDriverNavTour() {
    if (driverNavTourChecked) return;
    driverNavTourChecked = true;
    unawaited(() async {
      if (await driverNavigationTourSeen() || !mounted) return;
      // Se marca al abrir: aunque algo falle, no vuelve a salir sola.
      unawaited(markDriverNavigationTourSeen());
      setState(() => driverNavTourOpen = true);
    }());
  }

  void _closeDriverNavTour() {
    setState(() => driverNavTourOpen = false);
    unawaited(markDriverNavigationTourSeen());
  }

  Future<void> _startDriverNavigation(DriverNavJob job) async {
    if (driverNavStarting) return;
    final from = driverPosition.value ?? current;
    if (from == null) {
      _driverNavSnack('Aún no tenemos tu ubicación. Espera un momento.');
      return;
    }
    setState(() => driverNavStarting = true);
    final ok = await driverNav.start(from, job.target, key: job.key);
    if (!mounted) return;
    setState(() => driverNavStarting = false);
    if (!ok) {
      _driverNavSnack(
        'La navegación no está disponible ahora. Usa Waze o inténtalo en un momento.',
      );
      return;
    }
    _maybeOpenDriverNavTour();
  }

  void _onDriverPositionForNav() {
    final p = driverPosition.value;
    if (p != null) driverNav.onPosition(p);
  }

  // Puntos que quedan por delante en una ruta: desde el vértice más cercano
  // al conductor. La vista ampliada se achica a medida que se avanza.
  List<LatLng> _routeAhead(List<LatLng> pts, LatLng me) {
    if (pts.length < 2) return pts;
    var best = 0;
    var bestD = double.infinity;
    for (var i = 0; i < pts.length; i++) {
      final dx = pts[i].latitude - me.latitude;
      final dy = pts[i].longitude - me.longitude;
      final d = dx * dx + dy * dy;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return pts.sublist(best);
  }

  // Animación de cámara: en vez de saltar de golpe entre seguimiento y vista
  // ampliada, el mapa se desliza y hace zoom despacio hacia el nuevo encuadre.
  Timer? _cameraAnim;

  void _animateMap({
    required LatLng toCenter,
    required double toZoom,
    Offset toOffset = Offset.zero,
    double? toRotation,
    Duration duration = const Duration(milliseconds: 900),
    Curve curve = Curves.easeInOutCubic,
  }) {
    _cameraAnim?.cancel();
    final MapCamera cam;
    try {
      cam = mapController.camera;
    } catch (_) {
      return;
    }
    final fromCenter = cam.center;
    final fromZoom = cam.zoom;
    final fromRotation = cam.rotation;
    final startedAt = DateTime.now();
    final userAtStart = driverMapUserMovedAt;
    _cameraAnim = Timer.periodic(const Duration(milliseconds: 16), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      // Si el conductor toca o arrastra el mapa, la animación se detiene.
      if (driverMapUserMovedAt != userAtStart) {
        timer.cancel();
        return;
      }
      final raw = DateTime.now().difference(startedAt).inMilliseconds /
          duration.inMilliseconds;
      final t = raw >= 1 ? 1.0 : curve.transform(raw.clamp(0.0, 1.0));
      final center = LatLng(
        fromCenter.latitude + (toCenter.latitude - fromCenter.latitude) * t,
        fromCenter.longitude + (toCenter.longitude - fromCenter.longitude) * t,
      );
      try {
        if (toRotation != null) {
          mapController.rotate(fromRotation + (toRotation - fromRotation) * t);
        }
        mapController.move(
          center,
          fromZoom + (toZoom - fromZoom) * t,
          offset: toOffset * t,
        );
      } catch (_) {
        timer.cancel();
        return;
      }
      if (raw >= 1) timer.cancel();
    });
  }

  void _animateToFit(
    CameraFit fit, {
    Duration duration = const Duration(milliseconds: 900),
  }) {
    try {
      final target = fit.fit(mapController.camera);
      _animateMap(
        toCenter: target.center,
        toZoom: target.zoom,
        duration: duration,
      );
    } catch (_) {
      try {
        mapController.fitCamera(fit);
      } catch (_) {}
    }
  }

  bool driverNavJustStarted = false;
  DateTime? driverNavLastFitAt;
  LatLng? driverNavLastFitPoint;

  void _onDriverNavChanged() {
    if (!mounted) return;
    final active = driverNav.active;
    if (active != driverNavLastActive) {
      driverNavLastActive = active;
      if (active) driverNavJustStarted = true;
      setState(() {});
      if (!active) {
        // Salir de Navegar: vuelve a centrarse en los dos puntos, sin ruta azul.
        driverMapUserMovedAt = null;
        driverLastCameraPoint = null;
        driverLastCameraAt = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final p = driverPosition.value;
          if (mounted && p != null) {
            _followDriverCamera(p, zoom: DriverHeadingCamera.drivingZoom);
          }
        });
      }
    }
    if (!active) {
      driverNavLastOverview = false;
      driverNavLastFitAt = null;
      return;
    }
    final overview = driverNav.overview;
    final route = driverNav.route;
    final point = driverPosition.value;
    try {
      if (overview && route != null) {
        // Vista ampliada: se queda hasta que el conductor la vuelva a tocar.
        // Muestra mi ubicación, el destino, lo que falta de la ruta azul y de
        // la gris; y se va acercando sola a medida que la ruta se achica.
        final now = DateTime.now();
        final lastAt = driverNavLastFitAt;
        final lastPoint = driverNavLastFitPoint;
        final movedM = (point == null || lastPoint == null)
            ? double.infinity
            : const Distance().as(LengthUnit.Meter, lastPoint, point);
        if (!driverNavLastOverview ||
            lastAt == null ||
            now.difference(lastAt) > const Duration(seconds: 3) &&
                movedM > 12) {
          driverNavLastFitAt = now;
          driverNavLastFitPoint = point;
          final me = point ?? route.points.first;
          final pts = <LatLng>[
            me,
            ..._routeAhead(route.points, me),
            ..._routeAhead(driverNav.altRoute, me),
          ];
          final raw = LatLngBounds.fromPoints(pts);
          final c = raw.center;
          // Margen mínimo ~90 m: una ruta muy corta no se pega al borde.
          final halfLat = math.max((raw.north - raw.south) / 2, 0.0008);
          final halfLng = math.max((raw.east - raw.west) / 2, 0.0008);
          _animateToFit(
            CameraFit.bounds(
              bounds: LatLngBounds(
                LatLng(c.latitude - halfLat, c.longitude - halfLng),
                LatLng(c.latitude + halfLat, c.longitude + halfLng),
              ),
              padding: const EdgeInsets.fromLTRB(40, 190, 40, 330),
              maxZoom: 17,
            ),
            // Al entrar a la vista ampliada, zoom lento; los ajustes mientras
            // se avanza son más cortos.
            duration: driverNavLastOverview
                ? const Duration(milliseconds: 700)
                : const Duration(milliseconds: 1100),
          );
        }
      } else if (point != null) {
        final movedAt = driverMapUserMovedAt;
        final userPaused =
            movedAt != null && DateTime.now().difference(movedAt) < _mapUserPause;
        if (driverNavLastOverview || !userPaused) {
          final size = MediaQuery.sizeOf(context);
          final offset = visibleAreaCenterOffset(
            viewportHeight: size.height,
            topInset: MediaQuery.paddingOf(context).top + 150,
            bottomOccludedHeight: .30 * size.height,
          );
          // Cambio de modo (ampliar -> seguir o recién iniciada): zoom lento.
          // Seguimiento normal con GPS: deslizamiento corto y suave.
          _animateMap(
            toCenter: point,
            toZoom: 17.2,
            toOffset: offset,
            toRotation: _navMapRotation(),
            duration: driverNavLastOverview || driverNavJustStarted
                ? const Duration(milliseconds: 1100)
                : const Duration(milliseconds: 600),
            curve: driverNavLastOverview || driverNavJustStarted
                ? Curves.easeInOutCubic
                : Curves.easeOut,
          );
          driverNavJustStarted = false;
        }
      }
    } catch (_) {}
    driverNavLastOverview = overview;
  }

  Future<void> _openTripInWaze(Map<String, dynamic> trip) async {
    final target = _driverTripTarget(trip);
    if (target == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Este viaje todavía no tiene coordenadas de navegación.'),
        ),
      );
      return;
    }

    final latLng = '${target.latitude},${target.longitude}';
    final appUri = Uri.parse('waze://?ll=$latLng&navigate=yes');
    // La coma de «lat,lng» va literal: con Uri.https se codifica como %2C y
    // Waze web no la interpreta como coordenadas.
    final webUri = Uri.parse(
      'https://waze.com/ul?ll=$latLng&navigate=yes&zoom=17',
    );

    try {
      if (await canLaunchUrl(appUri)) {
        final opened = await launchUrl(
          appUri,
          mode: LaunchMode.externalApplication,
        );
        if (opened) return;
      }
      final opened = await launchUrl(
        webUri,
        mode: LaunchMode.externalApplication,
      );
      if (opened) return;
    } catch (_) {}

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No se pudo abrir Waze.')),
    );
  }

  Future<bool> _confirmTripCompletion(Map<String, dynamic> trip) async {
    final isParcel = _expressIsParcelTrip(trip);
    final rawRide = trip['ride_requests'];
    final ride = rawRide is Map
        ? Map<String, dynamic>.from(rawRide)
        : <String, dynamic>{};
    final fare = asDouble(trip['final_fare']) ??
        asDouble(ride['proposed_fare']) ??
        0;
    final currency =
        ride['currency']?.toString() ?? trip['currency']?.toString() ?? 'BOB';
    final fareLabel = _rideMoney(fare, currency);
    final rainExtra = asDouble(ride['rain_surcharge']) ?? 0;
    final payment = ride['payment_method']?.toString() ?? 'cash';
    final isCash = payment == 'cash';
    final isDriverQr = payment == 'driver_qr';
    // Cupón que cubre todo el viaje: el pasajero debe 0 y Express acredita la
    // tarifa al conductor. No se le pide cobrar la tarifa completa.
    final passengerDue = asDouble(trip['passenger_due_amount']);
    final couponCredit = asDouble(trip['promotion_credit_amount']) ?? 0;
    final walletPaid = asDouble(trip['wallet_paid_amount']) ?? 0;
    final freeByCoupon = !isParcel &&
        (isCash || isDriverQr) &&
        (couponCredit > 0 || walletPaid > 0) &&
        passengerDue != null &&
        passengerDue <= 0;
    // Pago mixto: parte con billetera Express, el resto se cobra en mano / QR.
    final partWallet = !isParcel &&
        (isCash || isDriverQr) &&
        walletPaid > 0 &&
        passengerDue != null &&
        passengerDue > 0;
    // Pago completo con billetera Express: el pasajero no paga nada en mano.
    final fullWallet = !isParcel && payment == 'wallet' && !freeByCoupon;
    final walletAmount = passengerDue != null && passengerDue > 0 ? passengerDue : fare;
    // Envío pedido por un restaurante: el cobro depende de si es «cobrar» o «solo entregar».
    final cash = isParcel ? MerchantCourierCash.fromRide(ride, fee: fare) : null;
    final cashChange = cash?.change;
    final cashLabel = cash == null
        ? null
        : cash.isCollect
            ? 'MONTO A COBRAR AL CLIENTE'
            : 'NO COBRAR AL CLIENTE';
    final cashBig = cash == null
        ? (freeByCoupon
            ? (couponCredit > 0 ? 'Viaje gratis' : 'Ya está pagado')
            : fullWallet ? 'Ya está pagado'
            : partWallet ? _rideMoney(passengerDue, currency) : fareLabel)
        : cash.isCollect
            ? _rideMoney(cash.total, currency)
            : 'Ya está pagado';
    final cashDetail = cash == null
        ? null
        : cash.isCollect
            ? 'Pedido ${_rideMoney(cash.order, currency)} + delivery $fareLabel.'
                '${cash.paysWith != null && cash.paysWith! > 0 ? ' El cliente paga con ${_rideMoney(cash.paysWith, currency)}' : ''}'
                '${cashChange != null ? ': devuélvele ${_rideMoney(cashChange, currency)}.' : (cash.paysWith != null && cash.paysWith! > 0 ? '.' : '')}'
                ' Verifica que recibiste el efectivo antes de continuar.'
            : 'El local ya te pagó el delivery ($fareLabel) antes de recoger el pedido. '
                'No recibas dinero del cliente.';

    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => ExpressJourneyDialog(
            icon: freeByCoupon ? Icons.task_alt_rounded
                : isCash ? Icons.payments_rounded
                : isDriverQr ? Icons.qr_code_rounded
                : Icons.task_alt_rounded,
            title: cash != null
                ? (cash.isCollect ? 'Confirmar entrega y cobro' : 'Confirmar entrega')
                : isParcel
                ? (isCash ? 'Confirmar entrega y cobro'
                    : 'Confirmar entrega del paquete')
                : (freeByCoupon ? '¿Finalizar este viaje?'
                    : isCash ? 'Confirmar cobro del viaje'
                    : isDriverQr ? 'Confirmar pago por QR'
                    : '¿Finalizar este viaje?'),
            subtitle: isParcel
                ? 'Verifica que entregaste el paquete al destinatario '
                    'antes de completar el servicio.'
                : 'Asegúrate de que el pasajero llegó a su destino '
                    'antes de marcar el viaje como completado.',
            content: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF0B57D0).withValues(alpha: .08),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: const Color(0xFF0B57D0).withValues(alpha: .14),
                ),
              ),
              child: Column(
                children: [
                  Text(
                    cashLabel ??
                    (freeByCoupon || fullWallet ? 'NO COBRAR AL PASAJERO' :
                    isCash ? 'MONTO A COBRAR EN EFECTIVO'
                        : isDriverQr ? 'MONTO RECIBIDO POR QR'
                        : isParcel ? 'IMPORTE DEL ENVÍO' : 'IMPORTE DEL VIAJE'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .5,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 5),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      cashBig,
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        color: Theme.of(dialogContext).colorScheme.onSurface,
                      ),
                    ),
                  ),
                  if (rainExtra > 0 && fare > rainExtra) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Viaje ' + _rideMoney(fare - rainExtra, currency),
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    RainSurchargeLine(
                      key: const ValueKey('rain-surcharge-finish-line'),
                      compact: true,
                      text: 'Adicional por lluvia + ' +
                          _rideMoney(rainExtra, currency),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    cashDetail ?? (freeByCoupon
                        ? (couponCredit > 0
                            ? 'El cupón cubre todo el viaje. Express te acredita '
                                '${_rideMoney(couponCredit, currency)} en tu billetera. '
                                'No recibas dinero del pasajero.'
                            : 'Pagó todo con su billetera Express: '
                                '${_rideMoney(walletPaid, currency)} se acreditan en tu billetera. '
                                'No recibas dinero del pasajero.')
                        : fullWallet
                        ? 'Pagó con su billetera Express: ${_rideMoney(walletAmount, currency)} '
                            'se descuentan de su saldo y se acreditan en tu billetera. '
                            'No recibas dinero del pasajero.'
                        : partWallet
                        ? 'Tarifa ${_rideMoney(passengerDue + walletPaid + couponCredit, currency)}: '
                            '${_rideMoney(walletPaid, currency)} ya los pagó con su billetera Express '
                            'y se acreditan en la tuya. Cobra solo ${_rideMoney(passengerDue, currency)}.'
                        : isCash
                        ? 'Verifica que recibiste el efectivo antes de continuar.'
                        : isDriverQr
                            ? 'Comprueba la transferencia en tu cuenta.'
                            : 'Medio de pago: ${_paymentLabel(payment)}.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              FilledButton.icon(
                onPressed: () => Navigator.pop(dialogContext, true),
                icon: const Icon(Icons.check_circle_rounded),
                label: Text(cash != null
                     ? (cash.isCollect ? 'Entregado y cobrado' : 'Entregado')
                     : isParcel
                     ? (isCash ? 'Entregado y cobrado' : 'Marcar entregado')
                     : (freeByCoupon ? 'Finalizar viaje'
                         : isCash ? 'Ya cobré · Finalizar' : 'Finalizar viaje')),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
              OutlinedButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(isParcel ? 'Volver a la entrega' : 'Volver al viaje'),
              ),
            ],
          ),
        ) ??
        false;
  }

  bool get _driverFocusLocked => shouldLockDriverNavigation(
        incomingOffer: driverRequestPopupId != null ||
            driverDeliveryPopupId != null,
        waitingPassenger: driverOfferPendingRideId != null,
        processingTransition: driverRideActionBusy,
        hasActiveTrip: cachedData?.activeTrip != null,
        hasActiveDelivery: cachedData?.activeDelivery != null,
      );

  void _syncDriverFocusNavigation() {
    final locked = _driverFocusLocked;
    if (lastReportedDriverFocusLocked == locked) return;
    lastReportedDriverFocusLocked = locked;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        // Read current state here: a backend response may arrive between
        // scheduling this callback and the next frame.
        widget.onOfferPendingChanged?.call(_driverFocusLocked);
      }
    });
  }

  void _clearDriverOfferWait({bool refresh = false}) {
    driverOfferPendingTimer?.cancel();
    driverOfferPendingTimer = null;
    final changed =
        driverOfferPendingRideId != null || driverOfferPendingRemaining != 0;

    if (mounted && changed) {
      setState(() {
        driverOfferPendingRideId = null;
        driverOfferPendingOfferId = null;
        driverOfferPendingRemaining = 0;
        driverOfferPendingExpiresAt = null;
      });
    } else {
      driverOfferPendingRideId = null;
      driverOfferPendingOfferId = null;
      driverOfferPendingRemaining = 0;
      driverOfferPendingExpiresAt = null;
    }

    _syncDriverFocusNavigation();
    if (refresh && mounted) _refreshDriverHome();
  }

  /// Cierra la espera con su aviso cuando el pasajero rechaza la oferta, cancela
  /// la solicitud o la toma otro conductor. Mientras la oferta siga pendiente
  /// (o haya sido elegida) no hace nada.
  Future<void> _checkDriverOfferStatus() async {
    final rideKey = driverOfferPendingRideId;
    final offerId = driverOfferPendingOfferId;
    if (!mounted || rideKey == null || offerId == null ||
        driverOfferStatusCheckInFlight) return;
    driverOfferStatusCheckInFlight = true;
    try {
      final isDelivery = rideKey.startsWith('delivery:');
      final offer = await supabase
          .from(isDelivery ? 'delivery_driver_offers' : 'driver_offers')
          .select('status,expires_at')
          .eq('id', offerId)
          .maybeSingle();
      if (!mounted || driverOfferPendingOfferId != offerId) return;
      String? rideStatus;
      if (!isDelivery) {
        final ride = await supabase
            .from('ride_requests')
            .select('status')
            .eq('id', rideKey)
            .maybeSingle();
        if (!mounted || driverOfferPendingOfferId != offerId) return;
        rideStatus = ride?['status']?.toString();
      }
      // Caso B: el pasajero eligió esta oferta. El viaje ya existe: se entra
      // directo, sin esperar a que el contador termine ni a la notificación.
      if (!isDelivery &&
          driverOfferWaitConfirmed(
            offerStatus: offer?['status']?.toString(),
            rideStatus: rideStatus,
          )) {
        _acceptGuard.begin(rideKey, DateTime.now().toUtc());
        _clearDriverOfferWait();
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('¡Viaje confirmado!')));
        await _enterAcceptedTripDirect(
          rideRequestId: rideKey,
          fallbackProfile: cachedData?.profile,
        );
        _acceptGuard.settle(rideKey, DateTime.now().toUtc(), accepted: true);
        return;
      }
      final message = driverOfferWaitEndMessage(
        offerStatus: offer?['status']?.toString(),
        rideStatus: rideStatus,
        offerExpiresAt:
            DateTime.tryParse(offer?['expires_at']?.toString() ?? ''),
        now: DateTime.now().toUtc(),
        delivery: isDelivery,
      );
      if (message == null) return;
      _clearDriverOfferWait(refresh: true);
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      // Una caída de red no cierra la espera; el contador sigue su curso.
      debugPrint('[EXPRESS_DIAG] driver_offer_status_failed error=$error');
    } finally {
      driverOfferStatusCheckInFlight = false;
    }
  }

  void _startDriverOfferWait(
    Map<String, dynamic> offer,
    String rideRequestId,
  ) {
    if (!mounted) return;
    _closeDriverRequestPopup(showNext: false);

    final now = DateTime.now().toUtc();
    final expiresAt =
        DateTime.tryParse(offer['expires_at']?.toString() ?? '')?.toUtc() ??
            now.add(const Duration(seconds: 30));
    final remaining = math.max(
      1,
      (expiresAt.difference(now).inMilliseconds + 999) ~/ 1000,
    ).toInt();

    driverOfferPendingTimer?.cancel();
    setState(() {
      driverOfferPendingRideId = rideRequestId;
      driverOfferPendingOfferId = offer['id']?.toString();
      driverOfferPendingExpiresAt = expiresAt;
      driverOfferPendingRemaining = remaining;
    });
    _syncDriverFocusNavigation();

    driverOfferPendingTimer =
        Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || driverOfferPendingRideId != rideRequestId) {
        timer.cancel();
        return;
      }

      final deadline = driverOfferPendingExpiresAt ?? expiresAt;
      final next = math.max(
        0,
        (deadline.difference(DateTime.now().toUtc()).inMilliseconds + 999) ~/
            1000,
      ).toInt();

      if (next <= 0) {
        timer.cancel();
        _clearDriverOfferWait(refresh: true);
        return;
      }

      if (next != driverOfferPendingRemaining) {
        setState(() => driverOfferPendingRemaining = next);
      }
      // Respaldo del rechazo/cancelación: consulta cada 2 s la oferta.
      if (next % 2 == 0) unawaited(_checkDriverOfferStatus());
    });
    unawaited(_checkDriverOfferStatus());
  }

  /// El fondo del mapa depende del interruptor vectorial y de su caída al
  /// raster: se redibuja si cambian (sin recrear el mapa).
  void _onMapStyleChanged() {
    if (!mounted) return;
    setState(() {
      // Tras reintentar (fallo descartado) se vuelve al vectorial si el
      // panel lo tiene encendido.
      if (!driverVectorMapTest &&
          vectorBasemapSupported &&
          _lastVectorSetting == true &&
          !ExpressMapProvider.vectorMapFailed.value &&
          ExpressMapProvider.publicTokenForVectorMap.isNotEmpty) {
        driverVectorMapTest = true;
        driverVectorMapMs = null;
      }
    });
  }

  @override
  void initState() {
    ExpressMapProvider.vectorMapEnabled.addListener(_onMapStyleChanged);
    ExpressMapProvider.vectorMapFailed.addListener(_onMapStyleChanged);
    ExpressConnectivityMonitor.instance.probe =
        () => _expressConnectivityProbe(widget.service);
    ExpressConnectivityMonitor.instance.addListener(_onConnectivityChanged);
    super.initState();
    driverPosition.addListener(_onDriverPositionForNav);
    driverNav.addListener(_onDriverNavChanged);
    driverCompassSubscription = deviceCompassHeading().listen(
      (degrees) => driverCompass.value = degrees,
      onError: (_) {},
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_checkIntegrityStatus());
      unawaited(_loadDriverNavigationSwitch());
      ExpressCallPresence.start(widget.service);
      unawaited(syncDriverPushOverlayState(widget.service));
      unawaited(syncOverlayCallPreference(widget.service).then((granted) {
        if (mounted) setState(() => overlayAllowed = granted);
      }));
      // La sugerencia de sobreposición aparece al empezar un viaje, no al abrir la app.
    });
    WidgetsBinding.instance.addObserver(this);
    _queuedOfferTimer =
        Timer.periodic(const Duration(seconds: 3), (_) => _checkQueuedOffer());
    // El interruptor del panel se vuelve a leer cada 30 s sin usar la copia guardada.
    _driverNavSwitchTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_loadDriverNavigationSwitch()),
    );
    // Never replay an action received while this driver screen was unmounted.
    driverFloatingOfferFocus.value = null;
    driverFloatingOfferFocus.addListener(_onFloatingOfferFocus);
    // Un toque en el aviso puede montar esta pantalla (arranque en frío o
    // cambio de pasajero a conductor) antes de que exista el listener. Ese
    // único toque pendiente se conserva; se revalida al cargar los datos.
    final pendingNotificationOffer = driverNotificationOfferFocus.value;
    driverNotificationOfferFocus.value = null;
    driverNotificationOfferFocus.addListener(_onNotificationOfferFocus);
    if (pendingNotificationOffer != null) {
      _pendingFloatingFocusId = pendingNotificationOffer;
      _pendingFloatingFocusAt = DateTime.now().toUtc();
      _pendingFocusFromNotification = true;
    }
    unawaited(_loadFloatingOfferAdminFlag());
    driverFuture = _load();
    // Arranque en frío: la acción nativa se lee antes de mostrar anuncios.
    _nativeActionResolvers++;
    unawaited(_restoreNativeFloatingOfferOpen()
        .catchError((Object _) {})
        .whenComplete(() {
      if (_nativeActionResolvers > 0) _nativeActionResolvers--;
    }));
    _locate();
    unawaited(_refreshDriverMapContext());
    driverHeatTimer = Timer.periodic(const Duration(seconds: 90), (_) {
      if (!mounted) return;
      if (cachedData?.profile['online_status'] == 'online') {
        unawaited(_refreshDriverMapContext());
      }
    });

    driverForegroundPushSubscription =
        expressForegroundPushEvents().listen((type) {
      if (!mounted) return;
      if (type == 'ride_request' || type == 'delivery_request') {
        if (driverOfferPendingRideId == null &&
            driverDeliveryPopupId == null) _refreshDriverHome();
        return;
      }
      if (type == 'ride_offer_declined') {
        if (driverOfferPendingRideId != null) {
          unawaited(_checkDriverOfferStatus());
        } else {
          _refreshDriverHome();
        }
        return;
      }
      if (type == 'ride_assigned' ||
          type == 'trip_status' ||
          type == 'passenger_on_way' ||
          type == 'trip_cancelled') {
        if (cachedData?.activeTrip != null) {
          _reconcileDriverHomeInBackground();
        } else {
          _refreshDriverHome();
        }
      }
    });

    // La recepción de solicitudes no puede depender únicamente de FCM.
    // Realtime despierta la pantalla ante INSERT/UPDATE de ride_requests.
    driverRideRequestsChannel = supabase
        .channel('driver-ride-requests-${widget.service.userId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'ride_requests',
          callback: (payload) {
            // Cierre reactivo: cancellation / driver_selected / expiración.
            // Una barra de otra solicitud nunca se toca.
            final updated = payload.newRecord;
            final updatedStatus = updated['status']?.toString();
            final changedId =
                (updated.isNotEmpty ? updated : payload.oldRecord)['id']
                    ?.toString();
            final removed = payload.newRecord.isEmpty &&
                payload.oldRecord.isNotEmpty;
            final invalidated = changedId != null &&
                (removed ||
                    (updatedStatus != null &&
                        updatedStatus != 'searching' &&
                        updatedStatus != 'offers_received'));
            if (changedId != null && changedId == driverOfferPendingRideId) {
              unawaited(_checkDriverOfferStatus());
            }
            // Aceptación en curso o recién resuelta: el cambio de estado de esa
            // solicitud es la propia aceptación; no se retira ni se recarga.
            final acceptingThis = invalidated &&
                shouldIgnoreRideDrop(
                    guard: _acceptGuard,
                    rideId: changedId,
                    now: DateTime.now().toUtc());
            if (acceptingThis) {
              // Solo se omite la baja y el cierre del popup; la recarga sigue
              // (siempre si la solicitud se canceló o venció) para que una
              // cancelación justo después de aceptar se vea enseguida.
              if (updatedStatus == 'cancelled' ||
                  updatedStatus == 'canceled' ||
                  updatedStatus == 'expired') {
                if (mounted) _refreshDriverHome(force: true);
                return;
              }
            }
            if (invalidated && !acceptingThis) {
              // Un evento de otra zona no debe disparar lecturas innecesarias.
              // La barra nativa solo se cierra si coincide el ID.
              unawaited(_floatingOffers.invalidateOffer(changedId));
              final isOpen = driverRequestPopupId == changedId;
              final isCached = cachedData?.rides.any(
                (ride) => ride['id']?.toString() == changedId,
              ) ?? false;
              if (isOpen || isCached) {
                if (isOpen) _closeDriverRequestPopup(showNext: false);
                _dropUnavailableRide(changedId);
                if (mounted) _refreshDriverHome();
                return;
              }
            }
            if (!expressDriverRealtimeShouldRefresh(
              record: payload.newRecord.isNotEmpty
                  ? payload.newRecord
                  : payload.oldRecord,
              zoneId: cachedData?.profile['zone_id']?.toString(),
              channel: ExpressRuntimeChannel.name,
            )) return;
            if (!mounted || busy || driverRequestPopupId != null) return;
            _refreshDriverHome();
          },
        )
        .subscribe((status, error) {
          driverRideChannelSubscribed =
              status == RealtimeSubscribeStatus.subscribed;
        });

    driverDeliveriesChannel = supabase
        .channel('driver-deliveries-${widget.service.userId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'delivery_requests',
          callback: (payload) {
            if (!expressDriverRealtimeShouldRefresh(
              record: payload.newRecord.isNotEmpty
                  ? payload.newRecord
                  : payload.oldRecord,
              zoneId: cachedData?.profile['zone_id']?.toString(),
              channel: ExpressRuntimeChannel.name,
            )) return;
            if (!mounted || busy || driverDeliveryPopupId != null ||
                driverRequestPopupId != null) return;
            _refreshDriverHome();
          },
        )
        .subscribe();

    driverNotificationsChannel = supabase
        .channel('driver-notifications-${widget.service.userId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: widget.service.userId,
          ),
          callback: (payload) {
            // El rechazo del pasajero cierra la espera aunque haya otra
            // ventana abierta o una acción en curso.
            if (mounted &&
                payload.newRecord['type']?.toString() ==
                    'ride_offer_declined' &&
                driverOfferPendingRideId != null) {
              unawaited(_checkDriverOfferStatus());
            }
            if (!mounted || busy || driverRequestPopupId != null) return;
            // Solicitudes nuevas y cambios del viaje (iniciar, completar,
            // cancelar, reasignar, también desde soporte): refresca al instante.
            const refreshTypes = {
              'ride_request',
              'delivery_request',
              'trip_status',
              'trip_completed',
              'trip_cancelled',
              'ride_cancelled',
              'ride_assigned',
              'driver_subscription_expired',
            };
            // El servidor desconectó al conductor porque venció su plan.
            if (payload.newRecord['type']?.toString() ==
                'driver_subscription_expired') {
              cachedData?.profile['online_status'] = 'offline';
              unawaited(positionSubscription?.cancel());
              positionSubscription = null;
              if (!_driverSubscriptionNoticeShown) {
                _driverSubscriptionNoticeShown = true;
                unawaited(_showSubscriptionExpiredDialog());
              }
            }
            if (refreshTypes.contains(payload.newRecord['type']?.toString())) {
              // Precio fijo: la ventana del conductor de turno es corta, así
              // que el popup se abre con solo la lista de solicitudes y la
              // carga completa de la pantalla llega después.
              final meta = payload.newRecord['metadata'];
              if (payload.newRecord['type']?.toString() == 'ride_request' &&
                  meta is Map &&
                  meta['dispatch_style']?.toString() == 'sequential') {
                unawaited(_openFixedOfferFast());
              }
              _refreshDriverHome();
            }
          },
        )
        .subscribe();

    // Si el administrador cambia disponibilidad/visibilidad por zona, el modo
    // conductor también se refresca de inmediato para retirar solicitudes de
    // servicios deshabilitados sin esperar el polling de respaldo.
    driverZoneServicesChannel = supabase
        .channel('driver-zone-services-${widget.service.userId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'zone_service_catalog_base',
          callback: (payload) {
            if (!expressDriverRealtimeShouldRefresh(
              record: payload.newRecord.isNotEmpty
                  ? payload.newRecord
                  : payload.oldRecord,
              zoneId: cachedData?.profile['zone_id']?.toString(),
              channel: ExpressRuntimeChannel.name,
            )) return;
            if (!mounted || busy || driverRequestPopupId != null) return;
            _refreshDriverHome();
          },
        )
        .subscribe();

    // Respaldo de red: si push o Realtime se interrumpen, el conductor
    // consulta solicitudes disponibles sin depender del foco de Android.
    timer = Timer.periodic(driverBackupFallbackInterval, (_) {
      if (!mounted || busy || driverRequestPopupId != null) return;
      if (!driverBackupDue(
        channelSubscribed: driverRideChannelSubscribed,
        lastActivityAt: driverScreenRefreshedAt,
        now: DateTime.now().toUtc(),
      )) {
        return;
      }
      _refreshDriverHome();
    });
    // Lightweight backup while the native bar or popup is visible.
    _driverFloatingBarValidityTimer =
        Timer.periodic(const Duration(seconds: 3), (_) {
      unawaited(_checkActiveDriverFloatingBar());
      unawaited(_checkDriverPopupValidity());
    });
    _driverEmergencyRefreshTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) {
        _refreshDriverEmergencyIfNeeded();
        _refreshDriverActiveTripIfNeeded();
      },
    );
    // Si la suscripción vence mientras está en línea, se le avisa y se le
    // ofrece comprar otra (antes seguía «en línea» sin recibir viajes).
    _driverSubscriptionWatchTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => unawaited(_checkDriverSubscriptionExpired()),
    );
    Future<void>.delayed(
      const Duration(seconds: 5),
      () {
        if (mounted) unawaited(_checkDriverSubscriptionExpired());
      },
    );
  }

  Future<void> _checkDriverSubscriptionExpired() async {
    if (!mounted || busy) return;
    final state = cachedData;
    if (state == null || state.profile['online_status'] != 'online') {
      return;
    }
    // Nunca se saca de línea a quien está en medio de un viaje o delivery.
    if (state.activeTrip != null || state.activeDelivery != null) return;
    final bool allowed;
    try {
      allowed = await widget.service.driverSubscriptionAllowsDispatch();
    } catch (_) {
      return;
    }
    if (!mounted) return;
    if (allowed) {
      _driverSubscriptionNoticeShown = false;
      return;
    }
    if (_driverSubscriptionNoticeShown) return;
    _driverSubscriptionNoticeShown = true;
    try {
      await widget.service.setDriverOnline(false);
      await positionSubscription?.cancel();
      positionSubscription = null;
      state.profile['online_status'] = 'offline';
    } catch (_) {}
    if (!mounted) return;
    widget.onChanged();
    await _showSubscriptionExpiredDialog();
  }

  /// Tras finalizar un viaje (que nunca se bloquea), si la suscripción ya no
  /// permite despacho, el conductor queda desconectado y se le avisa.
  Future<void> _noticeSubscriptionAfterTrip() async {
    try {
      final allowed = await widget.service.driverSubscriptionAllowsDispatch();
      if (allowed || !mounted || _driverSubscriptionNoticeShown) return;
      _driverSubscriptionNoticeShown = true;
      await _showSubscriptionExpiredDialog();
    } catch (_) {}
  }

  Future<void> _showSubscriptionExpiredDialog() async {
    if (!mounted) return;
    final buy = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tu suscripción venció'),
        content: const Text(
          'Sin una suscripción activa no puedes recibir viajes, así que te '
          'pusimos fuera de línea. Compra una suscripción para volver a '
          'conectarte.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Ahora no'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Ver planes'),
          ),
        ],
      ),
    );
    if (buy == true && mounted) {
      _openDriverBlockerAction(DriverBlockerAction.plans);
    }
  }

  /// Consulta el viaje cada 4 s solo si está en emergencia. Fuera de esa
  /// condición no hace nada: el respaldo normal sigue siendo el de 12 s.
  void _refreshDriverEmergencyIfNeeded() {
    if (!mounted || busy) return;
    if (cachedData?.activeTrip?['status']?.toString() != 'emergency') return;
    _refreshDriverHome();
  }

  /// Viaje en curso: respaldo ligero para que los cambios hechos desde soporte
  /// o por el pasajero se vean en pocos segundos (sin esperar a los 30 s).
  void _refreshDriverActiveTripIfNeeded() {
    if (!mounted || busy) return;
    final status = cachedData?.activeTrip?['status']?.toString();
    if (status == null || status == 'emergency') return;
    final last = driverScreenRefreshedAt;
    if (last != null &&
        DateTime.now().toUtc().difference(last) < const Duration(seconds: 6)) {
      return;
    }
    _refreshDriverHome();
  }

  @override
  void didUpdateWidget(covariant DriverMapHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) {
      if (cachedData?.activeTrip != null) {
        _reconcileDriverHomeInBackground();
      } else {
        _refreshDriverHome();
      }
    }
  }

  // Si llega un pedido de refresco mientras otro está en curso, antes se
  // descartaba y la pantalla esperaba al respaldo (hasta 30 s): ahora se
  // repite una vez apenas termina el actual.
  bool driverRefreshQueued = false;

  // Entrada directa al viaje tras aceptar: ver driver_accept_entry_policy.dart.
  final AcceptEntryGuard _acceptGuard = AcceptEntryGuard();
  // Sube cada vez que se pinta un viaje aceptado; las cargas que empezaron
  // antes no pueden pisarlo.
  int _driverLoadGeneration = 0;
  // True mientras se lee la acción pendiente de la tarjeta nativa al volver.
  int _nativeActionResolvers = 0;
  bool get _nativeActionResolving => _nativeActionResolvers > 0;

  /// Abre cuanto antes el popup de una solicitud de precio fijo: pide solo
  /// las solicitudes disponibles y reutiliza el resto de la pantalla en caché.
  Future<void> _openFixedOfferFast() async {
    final base = cachedData;
    if (!mounted ||
        base == null ||
        base.activeTrip != null ||
        base.activeDelivery != null ||
        base.profile['online_status'] != 'online') return;
    try {
      final available = await widget.service.availableRideRequests();
      if (!mounted || driverRequestPopupId != null) return;
      final rides = available.where((job) {
        final key = job['service_mode'] == 'parcel' ? 'parcel' : 'ride';
        return driverApprovedWorkKeys.contains(key);
      }).toList();
      if (!rides.any((r) =>
          r['dispatch_style'] == 'sequential' &&
          r['fixed_attempt_expires_at'] != null)) return;
      final next = _DriverStateData(
        service: base.service,
        profile: base.profile,
        rides: rides,
        deliveries: base.deliveries,
        activeTrip: base.activeTrip,
        activeDelivery: base.activeDelivery,
        counterpart: base.counterpart,
        pendingRating: base.pendingRating,
      );
      cachedData = next;
      _syncDriverRequestPopup(next);
    } catch (_) {
      // La carga completa de la pantalla sigue en marcha como respaldo.
    }
  }

  void _refreshDriverHome({bool force = false}) {
    if (!mounted) return;
    if (driverRefreshInFlight && !force) {
      driverRefreshQueued = true;
      return;
    }
    driverRefreshInFlight = true;
    driverScreenRefreshedAt = DateTime.now().toUtc();
    final nextFuture = _load().then((value) {
      ExpressConnectivityMonitor.instance.recordSuccess('driver_home');
      return value;
    }, onError: (Object error, StackTrace stack) {
      ExpressConnectivityMonitor.instance.recordFailure(error);
      // Never replace a working conductor screen with an error state during
      // a temporary HTTP abort. Preserve the last server-authorized view;
      // the existing 12-second retry/realtime subscriptions will refresh it.
      final previous = cachedData;
      if (previous != null) {
        unawaited(AppErrorReporter.capture(
          error, stack,
          source: 'driver_refresh',
          screen: 'driver_home',
          eventName: 'DRIVER_REFRESH_STALE_DATA_PRESERVED',
          fatal: false,
        ));
        return previous;
      }
      Error.throwWithStackTrace(error, stack);
    }).whenComplete(() {
      driverRefreshInFlight = false;
      if (driverRefreshQueued && mounted) {
        driverRefreshQueued = false;
        _refreshDriverHome();
      }
    });
    setState(() {
      driverFuture = nextFuture;
    });
  }

  /// Respaldo cuando no se pudo pintar el viaje al instante: refresca ya (sin
  /// quedar en cola detrás de una carga vieja) y vuelve a comprobar en 2 y 5 s
  /// hasta que el viaje activo aparezca en la pantalla del conductor.
  void _refreshDriverHomeAfterAccept() {
    _driverLoadGeneration++;
    _refreshDriverHome(force: true);
    for (final seconds in const [2, 5]) {
      Future<void>.delayed(Duration(seconds: seconds), () {
        if (!mounted) return;
        if (cachedData?.activeTrip != null) return;
        _refreshDriverHome(force: true);
      });
    }
  }

  /// Pinta el viaje recién aceptado sin pasar por «Buscando viajes» ni recargas
  /// completas. Devuelve false si no hay base de pantalla o viaje que pintar.
  bool _paintAcceptedTrip(
    Map<String, dynamic>? trip, {
    Map<String, dynamic>? fallbackProfile,
  }) {
    if (!mounted || trip == null) return false;
    if (!isActiveTripForDriver(trip, widget.service.userId)) return false;
    final base = cachedData ??
        (fallbackProfile == null
            ? null
            : _DriverStateData(
                service: widget.service, profile: fallbackProfile));
    if (base == null) return false;
    var active = trip;
    final rawRide = trip['ride_requests'];
    if (rawRide is Map) {
      final mutableRide = Map<String, dynamic>.from(rawRide);
      active = <String, dynamic>{...trip, 'ride_requests': mutableRide};
      unawaited(_hydrateDriverRideAddresses(mutableRide));
    }
    _driverLoadGeneration++;
    final next = _DriverStateData(
      service: base.service,
      profile: base.profile,
      rides: const [],
      deliveries: const [],
      activeTrip: active,
      activeDelivery: null,
      counterpart: base.counterpart,
      pendingRating: base.pendingRating,
    );
    cachedData = next;
    driverFuture = Future.value(next);
    // Ya no hay solicitud que atender: espera de oferta y ventanas se cierran.
    _clearDriverOfferWait();
    _closeDriverRequestPopup(showNext: false);
    unawaited(_syncFloatingOffer());
    _maybePromptOverlayOnDriverTrip(next.activeTrip);
    _observeDriverTripTransition(next);
    _syncDriverFocusNavigation();
    _startTracking(highFrequency: true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onRequestCountChanged?.call(0);
    });
    setState(() {});
    return true;
  }

  /// Aceptación confirmada: trae ese viaje por id (misma forma que `_load`),
  /// lo pinta y reconcilia en segundo plano. Nunca lanza; si falla, cae al
  /// refresco completo de antes.
  Future<void> _enterAcceptedTripDirect({
    String? tripId,
    String? rideRequestId,
    Map<String, dynamic>? fallbackProfile,
  }) async {
    var painted = false;
    try {
      final trip = await widget.service.findMyTrip(
        tripId: tripId,
        rideRequestId: rideRequestId,
      );
      painted = _paintAcceptedTrip(trip, fallbackProfile: fallbackProfile);
    } catch (error) {
      debugPrint('[EXPRESS_DIAG] accept_direct_trip_failed error=$error');
    }
    if (!mounted) return;
    if (painted) {
      _reconcileDriverHomeInBackground();
    } else {
      _refreshDriverHomeAfterAccept();
    }
  }

  // Después de una acción confirmada conservamos inmediatamente el estado
  // optimista visible. La lectura completa se hace en segundo plano y solo
  // reemplaza la UI cuando ya terminó, evitando un segundo estado de carga.
  void _reconcileDriverHomeInBackground() {
    unawaited(() async {
      try {
        final next = await _load();
        if (!mounted) return;
        driverFuture = Future.value(next);
        setState(() {});
      } catch (error, stack) {
        unawaited(
          AppErrorReporter.capture(
            error,
            stack,
            source: 'driver_background_reconcile',
            screen: 'driver_home',
            eventName: 'DRIVER_BACKGROUND_RECONCILE_FAILED',
          ),
        );
      }
    }());
  }

  Future<void> _locate({bool recenter = false}) async {
    try {
      // Primero la última posición conocida: el mapa no arranca en el punto
      // por defecto para saltar después.
      if (current == null) {
        final cached = await locationService.cachedPosition(
          maxAge: ExpressLocationService.persistentFallbackMaxAge,
        );
        if (cached != null && mounted && current == null) {
          final p = LatLng(cached.latitude, cached.longitude);
          setState(() => current = p);
          try {
            mapController.move(p, 15);
          } catch (_) {}
        }
      }
    } catch (_) {}
    try {
      final position = await locationService.currentPosition();
      final point = LatLng(position.latitude, position.longitude);
      if (!mounted) return;
      current = point;
      driverSpeedMps = kIsWeb ? null : position.speed;
      driverMapHeading.update(point, reportedDegrees: kIsWeb ? null : position.heading,
          speedMps: kIsWeb ? null : position.speed);
      driverPosition.value = point;
      // Keep a close driver camera on reload; recenter resets the zoom.
      if (recenter) {
        driverMapUserMovedAt = null;
        driverLastCameraAt = null;
      }
      final active =
          cachedData?.activeTrip != null || cachedData?.activeDelivery != null;
      if (recenter && !active) driverMapZoom = 15.2;
      _followDriverCamera(point,
          zoom: active ? DriverHeadingCamera.drivingZoom : driverMapZoom);
    } catch (_) {}
  }

  void _followDriverWhenIdle(LatLng point) {
    if (!driverFollowLocation || cachedData?.activeTrip != null ||
        cachedData?.activeDelivery != null || driverRequestPopupId != null) return;
    final now = DateTime.now();
    final elapsed = driverLastCameraAt == null ? const Duration(minutes: 1)
        : now.difference(driverLastCameraAt!);
    final previous = driverLastCameraPoint;
    final distance = previous == null ? double.infinity :
        locationService.distanceMeters(
          fromLatitude: previous.latitude,
          fromLongitude: previous.longitude,
          toLatitude: point.latitude,
          toLongitude: point.longitude,
        );
    if (!DriverHeadingCamera.shouldFollow(
        userMovedAt: driverMapUserMovedAt, now: now)) {
      return;
    }
    if (distance < 12 && elapsed < const Duration(seconds: 12)) return;
    if (elapsed < const Duration(seconds: 1)) return;
    driverLastCameraPoint = point;
    driverLastCameraAt = now;
    _followDriverCamera(point, zoom: driverMapZoom);
  }

  void _startTracking({required bool highFrequency}) {
    if (positionSubscription != null &&
        driverTrackingHighFrequency == highFrequency) {
      return;
    }

    if (positionSubscription != null) {
      unawaited(positionSubscription?.cancel());
      positionSubscription = null;
    }
    driverTrackingHighFrequency = highFrequency;

    positionSubscription =
        locationService.positionStream(
          highFrequency: highFrequency,
          driverBackgroundTracking: true,
          driverHeartbeat: true,
        ).listen(
      (position) async {
        final point = LatLng(position.latitude, position.longitude);
        current = point;

        driverSpeedMps = kIsWeb ? null : position.speed;
        final heading = driverMapHeading.update(
          point, reportedDegrees: kIsWeb ? null : position.heading,
          speedMps: kIsWeb ? null : position.speed,
        );

        if (mounted) {
          driverPosition.value = point;
          _followDriverWhenIdle(point);
          if (cachedData?.activeTrip != null ||
              cachedData?.activeDelivery != null) {
            _followActiveDriverTrip(point);
          }
          if (cachedData?.activeTrip != null) setState(() {});
        }

        // The device GPS remains live for every emitted tracking point. Backend
        // writes are deduplicated by movement/heading plus a heartbeat so the
        // passenger still sees a fluid route without unnecessary RPC traffic.
        final now = DateTime.now().toUtc();
        final hasActiveService =
            cachedData?.activeTrip != null || cachedData?.activeDelivery != null;
        final shouldSync = shouldSyncDriverLocation(
          inFlight: driverLocationSyncInFlight,
          active: hasActiveService,
          elapsed: driverLastLocationSyncAt == null
              ? null
              : now.difference(driverLastLocationSyncAt!),
          heading: heading,
          previousHeading: driverLastSyncedHeading,
          distanceMeters: () => driverLastSyncedPoint == null
              ? double.infinity
              : locationService.distanceMeters(
                  fromLatitude: driverLastSyncedPoint!.latitude,
                  fromLongitude: driverLastSyncedPoint!.longitude,
                  toLatitude: point.latitude,
                  toLongitude: point.longitude,
                ),
        );

        if (shouldSync) {
          driverLocationSyncInFlight = true;
          try {
            await widget.service.updateDriverDetails(
              latitude: position.latitude,
              longitude: position.longitude,
              headingDegrees: heading,
            );
            driverLastLocationSyncAt = now;
            driverLastSyncedPoint = point;
            driverLastSyncedHeading = heading;
          } catch (_) {
            // El siguiente punto vuelve a intentar sin bloquear el mapa.
          } finally {
            driverLocationSyncInFlight = false;
          }
        }


      },
      onError: (_) {},
    );
  }

  Map<String, dynamic>? driverReservation;
  NavRoute? driverNavTrimRoute;
  int driverNavTrimIndex = 0;

  Future<void> _releaseDriverReservation(Map<String, dynamic> reservation) async {
    try {
      await widget.service.releaseScheduledRide(reservation['id'].toString());
      if (!mounted) return;
      setState(() => driverReservation = null);
      _refreshDriverHomeAfterAccept();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyRideOfferError(e))),
      );
    }
  }

  Future<_DriverStateData> _load() async {
    // Generación al empezar: si mientras tanto se pintó un viaje recién
    // aceptado, el resultado de esta carga no debe pisarlo (ver más abajo).
    final loadGeneration = _driverLoadGeneration;
    // Consultas independientes en paralelo (antes iban en serie).
    Map<String, dynamic>? profileValue;
    List<Map<String, dynamic>> trips = const [];
    List<Map<String, dynamic>> mineDeliveries = const [];

    Future<void> loadProfileAndVehicles() async {
      final profile = await widget.service.myDriverProfile() ??
          await widget.service.ensureDriverProfile();
      profileValue = profile;
      // El tipo de vehículo solo cambia el icono del mapa y cambia pocas veces:
      // se consulta cada 10 min, no en cada refresco de la pantalla.
      final vehiclesNow = DateTime.now().toUtc();
      final vehiclesStale = driverVehiclesLoadedAt == null ||
          vehiclesNow.difference(driverVehiclesLoadedAt!) >
              const Duration(minutes: 10);
      if (!vehiclesStale) return;
      try {
        final vehicles = await widget.service.myVehicles();
        final activeVehicles =
            vehicles.where((v) => v['is_active'] == true).toList()
              ..sort((a, b) => (b['updated_at'] ?? b['created_at'] ?? '')
                  .toString()
                  .compareTo((a['updated_at'] ?? a['created_at'] ?? '')
                      .toString()));
        driverMapVehicleType = expressMapVehicleType(
          activeVehicles.isEmpty ? null : activeVehicles.first['vehicle_type'],
          summary: profile['vehicle_summary']?.toString(),
        );
        driverVehiclesLoadedAt = vehiclesNow;
      } catch (_) {
        // Keep last scoped vehicle on transient failures. Never infer type by city.
      }
    }

    Future<void> loadPriority() async {
      final driverNow = DateTime.now().toUtc();
      final priorityStale = driverPriorityLoadedAt == null ||
          driverNow.difference(driverPriorityLoadedAt!) >
              const Duration(minutes: 5);
      if (!priorityStale) return;
      try {
        driverPrioritySummary =
            await widget.service.myDriverPrioritySummary();
        driverPriorityEnforced =
            driverPrioritySummary['enabled'] == true &&
            driverPrioritySummary['enforcement_enabled'] == true;
      } catch (_) {
        driverPrioritySummary = const {};
        driverPriorityEnforced = false;
      } finally {
        // También aplicamos backoff ante un fallo temporal para no martillar
        // el endpoint en cada refresco de respaldo.
        driverPriorityLoadedAt = driverNow;
      }
    }

    // La RPC ordena por fecha descendente y aquí solo se busca el viaje activo
    // del conductor: 30 filas bastan y evitan descargar todo el historial.
    await Future.wait<void>([
      _loadDriverApprovedWork(),
      loadProfileAndVehicles(),
      loadPriority(),
      widget.service.myTrips(limit: 30).then((v) => trips = v),
      widget.service.myDeliveries().then((v) => mineDeliveries = v),
    ]);
    final profile = profileValue!;

    // Independientes del resto: se piden ya y se esperan al final.
    final pendingRatingNow = DateTime.now().toUtc();
    final pendingRatingStale = driverPendingRatingLoadedAt == null ||
        pendingRatingNow.difference(driverPendingRatingLoadedAt!) >
            const Duration(minutes: 5);
    final Future<Map<String, dynamic>?>? pendingRatingFuture =
        pendingRatingStale ? widget.service.pendingRatingService() : null;
    pendingRatingFuture?.ignore();
    final reservationFuture = widget.service
        .driverScheduledReservation()
        .then<Map<String, dynamic>?>((v) => v, onError: (Object _) => null);

    Map<String, dynamic>? activeTrip;
    for (final row in trips) {
      if (row['driver_id'] == widget.service.userId) {
        final status = row['status']?.toString();
        if (status != 'completed' && status != 'cancelled') {
          activeTrip = row;
          break;
        }
      }
    }

    if (activeTrip != null) {
      final rawActiveRide = activeTrip['ride_requests'];
      if (rawActiveRide is Map) {
        final mutableRide = Map<String, dynamic>.from(rawActiveRide);
        activeTrip = <String, dynamic>{
          ...activeTrip,
          'ride_requests': mutableRide,
        };
        unawaited(_hydrateDriverRideAddresses(mutableRide));
      }

      if (driverOfferPendingRideId != null) {
        driverOfferPendingTimer?.cancel();
        driverOfferPendingTimer = null;
        driverOfferPendingRideId = null;
        driverOfferPendingOfferId = null;
        driverOfferPendingRemaining = 0;
        _syncDriverFocusNavigation();
      }

      if (activeTrip['status']?.toString() == 'driver_waiting') {
        try {
          final history =
              await widget.service.tripHistory(activeTrip['id'].toString());
          String? waitingSince;
          String? passengerOnWayAt;
          for (final event in history) {
            final eventStatus = event['status']?.toString();
            final createdAt = event['created_at']?.toString();
            if (eventStatus == 'driver_waiting' && createdAt != null) {
              waitingSince = createdAt;
            } else if (eventStatus == 'passenger_on_way' &&
                createdAt != null) {
              passengerOnWayAt = createdAt;
            }
          }
          activeTrip = <String, dynamic>{
            ...activeTrip,
            'driver_waiting_since': waitingSince,
            'passenger_on_way_at': passengerOnWayAt,
          };
        } catch (_) {
          // El viaje sigue siendo utilizable aunque el historial tarde.
        }
      }
    }

    Map<String, dynamic>? activeDelivery;
    for (final row in mineDeliveries) {
      if (row['courier_id'] == widget.service.userId) {
        final status = row['status']?.toString();
        if (status != 'delivered' && status != 'cancelled') {
          activeDelivery = row;
          break;
        }
      }
    }

    if (activeDelivery != null &&
        driverOfferPendingRideId?.startsWith('delivery:') == true) {
      _clearDriverOfferWait();
    }

    // El pasajero/cliente se pide sin frenar el resto de la carga.
    final counterpartId = activeTrip?['passenger_id']?.toString() ??
        activeDelivery?['customer_id']?.toString();
    final Future<Map<String, dynamic>?>? counterpartFuture =
        counterpartId == null ? null : widget.service.userById(counterpartId);
    counterpartFuture?.ignore();

    final driverStatus = profile['online_status']?.toString();
    final hasActiveDriverService =
        activeTrip != null || activeDelivery != null;
    final shouldTrackDriverLocation =
        profile['approval_status'] == 'approved' &&
        (hasActiveDriverService ||
            driverStatus == 'online' ||
            driverStatus == 'busy');

    // El tracking pertenece exclusivamente al runtime del conductor. Se
    // reactiva al reconstruir la app si hay un servicio activo y se corta
    // también cuando el backend deja al conductor fuera de línea.
    if (shouldTrackDriverLocation) {
      _startTracking(highFrequency: hasActiveDriverService);
    } else if (positionSubscription != null) {
      await positionSubscription?.cancel();
      positionSubscription = null;
      driverTrackingHighFrequency = null;
      driverLastLocationSyncAt = null;
      driverLastSyncedPoint = null;
      driverLastSyncedHeading = null;
      driverLocationSyncInFlight = false;
    }

    List<Map<String, dynamic>> rides = [];
    List<Map<String, dynamic>> deliveries = [];
    if (profile['approval_status'] == 'approved' &&
        profile['online_status'] == 'online' &&
        activeTrip == null &&
        activeDelivery == null) {
      final offers = await loadDriverOffers(
        approved: driverApprovedWorkKeys,
        loadRides: widget.service.availableRideRequests,
        loadDeliveries: widget.service.availableDeliveries,
      );
      rides = offers.rides.where((job) {
        final key = job['service_mode'] == 'parcel' ? 'parcel' : 'ride';
        return driverApprovedWorkKeys.contains(key);
      }).toList();
      deliveries = offers.deliveries.where((d) =>
          expressPrimaryDriverMayReceiveDelivery(d, driverApprovedWorkKeys)).toList();
      // Con prioridad activa el backend ya entrega las solicitudes ordenadas
      // según nivel, cercanía, reputación del pasajero y valor relativo.
      // Cuando el filtro está apagado conservamos el comportamiento anterior.
      if (!driverPriorityEnforced) {
        sortDriverRides(rides, (ride) => _pickupDistanceKm(
          current,
          asDouble(ride['pickup_latitude']),
          asDouble(ride['pickup_longitude']),
        ));
      }
      if (!viewedRideRequestIdsLoaded) {
        try {
          final serverViewedIds =
              await widget.service.myViewedRideRequestIds();
          viewedRideRequestIds.addAll(serverViewedIds);
          viewedRideRequestIdsLoaded = true;
        } catch (_) {}
      }
    }

    Map<String, dynamic>? counterpart;
    if (counterpartFuture != null) counterpart = await counterpartFuture;

    Map<String, dynamic>? pendingRating = cachedData?.pendingRating;
    if (pendingRatingFuture != null) {
      pendingRating = await pendingRatingFuture;
      driverPendingRatingLoadedAt = pendingRatingNow;
    }

    driverReservation = await reservationFuture;

    // Una aceptación pintó el viaje mientras esta carga corría: si esta lectura
    // es anterior y no lo trae, se conserva lo pintado (la siguiente carga lo
    // confirma con datos del servidor).
    final painted = cachedData;
    if (painted != null &&
        shouldKeepPaintedTrip(
          loadGeneration: loadGeneration,
          currentGeneration: _driverLoadGeneration,
          loadedHasActiveTrip: activeTrip != null,
          paintedHasActiveTrip: painted.activeTrip != null,
        )) {
      return painted;
    }

    final next = _DriverStateData(
      service: widget.service,
      profile: profile,
      rides: rides,
      deliveries: deliveries,
      activeTrip: activeTrip,
      activeDelivery: activeDelivery,
      counterpart: counterpart,
      pendingRating: pendingRating,
    );
    cachedData = next;
    _maybePromptOverlayOnDriverTrip(next.activeTrip);
    if (_pendingFloatingFocusId != null && _appInForeground) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _consumePendingFloatingFocus();
      });
    }
    // Realtime and fallback polling both update _load(): resync existing
    // native card on new/expired/cancelled requests even when backgrounded.
    if (!_appInForeground) unawaited(_syncFloatingOffer());
    unawaited(_loadFloatingOfferAdminFlag());
    _syncDriverFocusNavigation();
    _observeDriverTripTransition(next);
    final requestCount =
        _listableRides(next.rides).length + _listableDeliveries(next.deliveries).length;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onRequestCountChanged?.call(requestCount);
      }
    });
    _syncDriverRequestPopup(next);
    if (profile['online_status'] == 'online') unawaited(_refreshMotoMode());
    return next;
  }

  void _observeDriverTripTransition(_DriverStateData data) {
    final trip = data.activeTrip;
    final tripId = trip?['id']?.toString();
    final status = trip?['status']?.toString();
    if (tripId == null || status == null) return;

    if (lastAnimatedDriverTripId == tripId &&
        lastAnimatedDriverTripStatus == status) {
      return;
    }

    final previous = lastAnimatedDriverTripStatus;
    lastAnimatedDriverTripId = tripId;
    lastAnimatedDriverTripStatus = status;

    // La asignación es un cambio remoto para el conductor: la destacamos
    // aunque sea el primer estado del nuevo viaje.
    if (status != 'driver_assigned' && previous == null) return;

    final isParcel = _expressIsParcelTrip(trip!);
    String? title;
    String? subtitle;
    switch (status) {
      case 'driver_assigned':
        title = isParcel ? '¡Envío confirmado!' : '¡Viaje confirmado!';
        subtitle = isParcel
            ? 'Recoge el paquete del remitente y llévalo al destinatario.'
            : 'Tu oferta fue aceptada. Dirígete al punto de recogida.';
        break;
      case 'emergency':
        title = 'Alerta de emergencia';
        subtitle = 'El viaje cambió a estado de emergencia.';
        break;
    }
    if (title == null || subtitle == null) return;
    unawaited(HapticFeedback.selectionClick());
    unawaited(
      AppErrorReporter.event(
        'DRIVER_TRIP_STATE_' + status.toUpperCase(),
        source: 'ride_state_change',
        screen: 'driver_home',
        context: {'status': status},
      ),
    );
  }

  Future<void> _ratePending(Map<String, dynamic> pending) async {
    final saved = await showExpressRatingDialog(
      context,
      widget.service,
      pending,
      counterpartLabel: pending['service_mode'] == 'parcel'
          ? 'cliente del envío' : 'pasajero',
    );
    if (saved && mounted) {
      final current = cachedData;
      if (current != null) {
        final cleared = _DriverStateData(
          service: current.service,
          profile: current.profile,
          rides: current.rides,
          deliveries: current.deliveries,
          activeTrip: current.activeTrip,
          activeDelivery: current.activeDelivery,
          counterpart: current.counterpart,
          pendingRating: null,
        );
        cachedData = cleared;
        driverFuture = Future.value(cleared);
        setState(() {});
      }
      _reconcileDriverHomeInBackground();
      widget.onChanged();
    }
  }

  bool _integrityNoticeShown = false;

  /// Si la cuenta está suspendida (o en revisión) por irregularidades en sus
  /// viajes, se lo dice con claridad al abrir el modo conductor.
  Future<void> _checkIntegrityStatus() async {
    if (_integrityNoticeShown) return;
    try {
      final raw = await supabase.rpc('driver_integrity_status_v1');
      if (!mounted || raw is! Map) return;
      final suspended = raw['suspended'] == true;
      final review = raw['under_review'] == true;
      if (!suspended && !review) return;
      _integrityNoticeShown = true;
      final until = DateTime.tryParse(raw['suspended_until']?.toString() ?? '')
          ?.toLocal();
      String two(int n) => n.toString().padLeft(2, '0');
      final untilText = until == null
          ? ''
          : ' Podrás conectarte de nuevo el ${two(until.day)}/${two(until.month)}/${until.year} '
              '${two(until.hour)}:${two(until.minute)}.';
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.gpp_bad_outlined, size: 36),
          title: Text(suspended
              ? 'Cuenta suspendida por un día'
              : 'Tu cuenta está en revisión'),
          content: Text(suspended
              ? 'Estás suspendido por un día por irregularidad en tu cuenta.'
                  '$untilText'
              : 'Detectamos irregularidades repetidas en tus viajes. Un '
                  'administrador de Express está revisando tu cuenta.'),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Entendido'),
            ),
          ],
        ),
      );
    } catch (_) {}
  }

  /// Pregunta cómo se conecta un conductor de moto cuando su ciudad tiene
  /// Moto Plus. Devuelve false si cancela la conexión. Si algo falla, el
  /// conductor se conecta como Moto Express.
  Future<bool> _chooseMotoMode() async {
    Map<String, dynamic> status;
    try {
      final raw = await supabase.rpc('driver_moto_mode_status_v1');
      if (raw is! Map) return true;
      status = Map<String, dynamic>.from(raw);
    } catch (_) {
      return true;
    }
    if (status['has_motorcycle'] != true || status['zone_enabled'] != true) {
      return true;
    }
    if (status['can_choose'] != true) {
      // Fuera de horario o inhabilitado: se conecta como Económico.
      if (status['mode'] == 'comfort') {
        try {
          await supabase.rpc('driver_set_moto_mode_v1',
              params: {'p_mode': 'economy', 'p_accept': false});
        } catch (_) {}
      }
      return true;
    }
    if (!mounted) return false;
    var comfort = status['mode'] == 'comfort';
    var accepted = false;
    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('¿Cómo quieres conectarte?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Moto Plus se ofrece de 6:00 a 18:00.'),
                const SizedBox(height: 10),
                RadioListTile<bool>(
                  contentPadding: EdgeInsets.zero,
                  value: false,
                  groupValue: comfort,
                  onChanged: (v) => setLocal(() => comfort = v == true),
                  title: const Text('Moto Express'),
                  subtitle: const Text('Con o sin sombrilla. Precio económico.'),
                ),
                RadioListTile<bool>(
                  contentPadding: EdgeInsets.zero,
                  value: true,
                  groupValue: comfort,
                  onChanged: (v) => setLocal(() => comfort = v == true),
                  title: const Text('Moto Plus'),
                  subtitle: const Text(
                      'Solo si tu moto tiene sombrilla. Tarifa Plus.'),
                ),
                if (comfort) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0x1FFF5A4A),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'Regla de Moto Plus: si un pasajero reporta que tu '
                      'moto no tenía sombrilla, tu cuenta puede quedar '
                      'inhabilitada para Moto Plus. Verifica que la tengas '
                      'antes de conectarte.',
                      style: TextStyle(fontSize: 12.5),
                    ),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: accepted,
                    onChanged: (v) => setLocal(() => accepted = v == true),
                    title: const Text(
                      'Mi moto tiene sombrilla y acepto la regla.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'cancel'),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: comfort && !accepted
                  ? null
                  : () => Navigator.pop(
                      dialogContext, comfort ? 'comfort' : 'economy'),
              child: Text(comfort
                  ? 'Conectarme como Moto Plus'
                  : 'Conectarme como Moto Express'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || choice == 'cancel') return false;
    try {
      await supabase.rpc('driver_set_moto_mode_v1',
          params: {'p_mode': choice, 'p_accept': choice == 'comfort'});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(choice == 'comfort'
                ? 'No se pudo activar Moto Plus. Inténtalo de nuevo.'
                : 'No se pudo guardar tu modo. Inténtalo de nuevo.'),
          ));
      }
      return false;
    }
    unawaited(_refreshMotoMode(force: true));
    return true;
  }

  /// Acceso directo desde un aviso que bloquea al conductor.
  void _openDriverBlockerAction(DriverBlockerAction action) {
    if (!mounted) return;
    final Widget page = switch (action) {
      DriverBlockerAction.plans => const DriverSubscriptionPage(),
      DriverBlockerAction.documents =>
        DriverVehicleDocumentsPage(service: widget.service),
    };
    Navigator.push<void>(context, MaterialPageRoute<void>(builder: (_) => page))
        .then((_) {
      if (mounted) widget.onChanged();
    });
  }

  Future<void> _toggleOnline(Map<String, dynamic> profile) async {
    if (busy) return;

    final state = cachedData;
    final hasActiveService =
        state?.activeTrip != null || state?.activeDelivery != null;
    if (hasActiveService) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'No puedes ponerte en línea mientras tienes un servicio activo. '
              'Finaliza el viaje o delivery primero.',
            ),
          ),
        );
      return;
    }

    final wasOnline = profile['online_status'] == 'online';
    setState(() => busy = true);

    try {
      if (wasOnline) {
        await widget.service.setDriverOnline(false);
        await positionSubscription?.cancel();
        positionSubscription = null;
      } else {
        // Compuerta de registro: documentos/vehículo siempre según onboarding.
        // La suscripción solo bloquea si la zona tiene enforce_access=true.
        final List<String> missing;
        try {
          missing = await driverRegistrationMissing(widget.service);
        } catch (_) {
          if (mounted) {
            setState(() => busy = false);
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                const SnackBar(
                  content: Text('No pudimos verificar tu registro. Intenta nuevamente.'),
                ),
              );
          }
          return;
        }
        if (missing.isNotEmpty) {
          if (!mounted) return;
          setState(() => busy = false);
          final notice = driverBlockerNoticeFor(missing);
          await showDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(notice.title),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(notice.message),
                  if (notice.items.isNotEmpty) const SizedBox(height: 10),
                  for (final item in notice.items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text('• $item'),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Ahora no'),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                    _openDriverBlockerAction(notice.action);
                  },
                  child: Text(driverBlockerActionLabel(notice.action)),
                ),
              ],
            ),
          );
          return;
        }

        // Videos obligatorios (solo conductores sin servicios completados).
        if (!await driverTutorialGateAllows(context, widget.service)) {
          if (mounted) setState(() => busy = false);
          return;
        }

        // Moto Express o Moto Plus (con sombrilla): se pregunta al conectar.
        if (!await _chooseMotoMode()) {
          if (mounted) setState(() => busy = false);
          return;
        }

        // Al conectar, renovamos/registramos el token FCM en segundo plano.
        // Así un token que Firebase haya marcado inválido no deja al conductor
        // sin alertas hasta el próximo reinicio de la app.
        final accessToken = supabase.auth.currentSession?.accessToken;
        if (accessToken != null && accessToken.isNotEmpty) {
          unawaited(enablePushNotifications(accessToken));
        }

        // Never enable dispatch before the server has committed the fresh
        // GPS fix. Future.wait caused the online trigger to see stale
        // coordinates and reject valid Iquique drivers (P0001).
        final position = await locationService.currentPosition(
          allowCachedFallback: false,
        );
        if (!locationService.isUsablePosition(
          position,
          maxAccuracyMeters: 180,
          allowMocked: expressPreviewDemandMode,
        )) {
          throw StateError(
            'No se pudo validar un GPS reciente y preciso. '
            'Activa la ubicación precisa e inténtalo nuevamente.',
          );
        }
        final point = LatLng(position.latitude, position.longitude);
        await saveDriverGpsThenConnect(
          savePosition: () => widget.service.updateDriverDetails(
            latitude: position.latitude,
            longitude: position.longitude,
            headingDegrees: position.heading.isFinite &&
                    position.heading >= 0 &&
                    position.heading <= 360
                ? position.heading
                : null,
          ),
          setOnline: () => runWithWhatsAppVerification<void>(
            context,
            () => widget.service.setDriverOnline(true),
          ),
        );
        current = point;
        driverMapHeading.update(point, reportedDegrees: kIsWeb ? null : position.heading,
          speedMps: kIsWeb ? null : position.speed);
        driverPosition.value = point;
        // Al ponerse online todavía no hay servicio activo: usamos el nivel
        // reducido hasta que _load detecte un viaje/delivery y eleve tracking.
        _startTracking(highFrequency: false);
      }

      if (!mounted) return;
      // Reflejo optimista inmediato: el conductor ve el cambio en cuanto el
      // backend confirma, sin esperar otra lectura completa de perfil.
      profile['online_status'] = wasOnline ? 'offline' : 'online';
      setState(() => busy = false);
      widget.onChanged();
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      // Deuda sobre el tope: avisa cuánto debe y lleva a pagar, en vez del mensaje genérico.
      final debtAction = await showCancellationDebtBlock(
        context,
        e,
        driver: true,
      );
      if (debtAction != null) {
        if (debtAction && mounted) {
          await Navigator.push<void>(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ExpressWalletPage(
                service: widget.service,
                driver: true,
              ),
            ),
          );
        }
        return;
      }
      if (!mounted) return;
      final rawMessage = e is PostgrestException
          ? e.message.trim()
          : e.toString().replaceFirst('Bad state: ', '').trim();
      final normalized = rawMessage.toLowerCase();
      final String displayMessage;
      SnackBarAction? blockerAction;
      if (normalized.contains('no coincide con tu zona')) {
        displayMessage = 'Tu GPS actual no coincide con tu zona registrada. '
            'Comprueba tu zona en Perfil y vuelve a intentarlo dentro '
            'de su cobertura.';
      } else if (normalized.contains('todavía no está disponible') ||
          normalized.contains('todavia no esta disponible')) {
        displayMessage = 'Express todavía no está disponible para '
            'conductores en esta ubicación.';
      } else if (normalized.contains('activa el gps') ||
          normalized.contains('ubicación') ||
          normalized.contains('ubicacion') ||
          normalized.contains('señal gps') ||
          normalized.contains('gps reciente')) {
        displayMessage = 'No fue posible validar tu GPS. '
            'Activa la ubicación precisa y vuelve a intentarlo.';
        blockerAction = SnackBarAction(
          label: 'Abrir ajustes',
          onPressed: () => Geolocator.openAppSettings(),
        );
      } else if (isDocumentReviewPendingError(e)) {
        displayMessage = documentReviewOnlineBlockedText;
      } else if (normalized.contains('suspendido por irregularidad')) {
        displayMessage = rawMessage;
      } else if (normalized.contains('suscripci')) {
        displayMessage = 'Necesitas una suscripción activa '
            'para conectarte en esta zona.';
        blockerAction = SnackBarAction(
          label: 'Ver planes',
          onPressed: () => _openDriverBlockerAction(DriverBlockerAction.plans),
        );
      } else {
        // Si el servidor explica el motivo en español, se muestra; si no,
        // el aviso genérico de reintento.
        displayMessage = friendlyActionError('No pudimos conectarte', e);
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(displayMessage),
          action: blockerAction,
          duration: blockerAction == null
              ? const Duration(seconds: 4)
              : const Duration(seconds: 8),
        ));
    }
  }

  Future<void> _offerRide(Map<String, dynamic> ride) async {
    final input = await showDialog<DriverOfferInput>(
      context: context,
      builder: (_) => DriverOfferDialog(
        title: 'Enviar oferta',
        fareLabel: 'Tu tarifa',
        initialFare: ride['proposed_fare']?.toString() ?? '',
        summary: Text(
          (isExpressPlaceholderAddress(ride['pickup_address'])
                  ? 'Resolviendo ubicación…'
                  : ride['pickup_address'].toString()) +
              ' → ' +
              (isExpressPlaceholderAddress(ride['destination_address'])
                  ? 'Resolviendo ubicación…'
                  : ride['destination_address'].toString()),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );

    if (input == null) return;
    final amount = num.tryParse(input.fareText.trim().replaceAll(',', '.'));
    final eta = int.tryParse(input.etaText.trim());

    if (amount == null || eta == null) return;

    try {
      final offer = await runExpressStateTransition<Map<String, dynamic>>(
        context,
        processingTitle: 'Enviando oferta…',
        processingSubtitle: 'El pasajero la verá en unos instantes.',
        successTitle: 'Oferta enviada',
        successSubtitle: 'Esperando confirmación del pasajero.',
        eventName: 'DRIVER_OFFER_SENT',
        action: () => widget.service.createRideOffer(
          rideRequestId: ride['id'].toString(),
          fare: amount,
          etaMinutes: eta,
          currencyCode: ride['currency']?.toString(),
        ),
      );
      if (!mounted) return;
      _startDriverOfferWait(offer, ride['id'].toString());
      _refreshDriverHome();
    } catch (e) {
      if (!mounted) return;
      final debtAction = await showCancellationDebtBlock(
        context,
        e,
        driver: true,
      );
      if (debtAction != null) {
        if (debtAction) {
          await Navigator.push<void>(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ExpressWalletPage(
                service: widget.service,
                driver: true,
              ),
            ),
          );
        }
        return;
      }
      if (isRideOfferUnavailableError(e)) {
        _closeDriverRequestPopup(showNext: false);
        _dropUnavailableRide(ride['id']?.toString() ?? '');
        unawaited(_syncFloatingOffer());
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyRideOfferError(e))),
      );
    }
  }

  Future<void> _quickOfferRide(
    Map<String, dynamic> ride,
    num amount,
  ) async {
    stopExpressAlertSound();
    // Precio fijo uno a uno: no hay contraoferta, solo se acepta.
    if (ride['dispatch_style'] == 'sequential') {
      await _acceptRideAtPassengerFare(ride);
      return;
    }
    final distanceKm = _pickupDistanceKm(
      current,
      asDouble(ride['pickup_latitude']),
      asDouble(ride['pickup_longitude']),
    );
    final eta =
        (((distanceKm ?? 1.5) * 3).ceil()).clamp(2, 30).toInt();

    try {
      final offer = await runExpressStateTransition<Map<String, dynamic>>(
        context,
        processingTitle: 'Enviando oferta…',
        processingSubtitle: 'Confirmando tu propuesta con Express.',
        successTitle: 'Oferta enviada',
        successSubtitle: 'Ahora esperamos la respuesta del pasajero.',
        eventName: 'DRIVER_QUICK_OFFER_SENT',
        action: () => widget.service.createRideOffer(
          rideRequestId: ride['id'].toString(),
          fare: amount,
          etaMinutes: eta,
          currencyCode: ride['currency']?.toString(),
        ),
      );
      if (!mounted) return;
      _startDriverOfferWait(offer, ride['id'].toString());
      _refreshDriverHome();
    } catch (e) {
      if (!mounted) return;
      final debtAction = await showCancellationDebtBlock(
        context,
        e,
        driver: true,
      );
      if (debtAction != null) {
        if (debtAction) {
          await Navigator.push<void>(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ExpressWalletPage(
                service: widget.service,
                driver: true,
              ),
            ),
          );
        }
        return;
      }
      if (isRideOfferUnavailableError(e)) {
        _closeDriverRequestPopup(showNext: false);
        _dropUnavailableRide(ride['id']?.toString() ?? '');
        unawaited(_syncFloatingOffer());
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(friendlyRideOfferError(e)),
        ),
      );
    }
  }

  /// Quita de la vista una solicitud que el servidor ya no considera disponible
  /// (vencida, tomada o cancelada). La lista se reconcilia en memoria; el
  /// siguiente refresco confirma el estado real del servidor.
  void _dropUnavailableRide(String rideId) {
    final current = cachedData;
    if (current == null || rideId.isEmpty) return;
    // Esta solicitud se está aceptando (o acaba de aceptarse): su cambio de
    // estado es la propia aceptación, no una baja; no se tapa el viaje bueno.
    if (shouldIgnoreRideDrop(
        guard: _acceptGuard, rideId: rideId, now: DateTime.now().toUtc())) {
      return;
    }
    final rides = current.rides
        .where((ride) => ride['id']?.toString() != rideId)
        .toList();
    final next = _DriverStateData(
      service: current.service,
      profile: current.profile,
      rides: rides,
      deliveries: current.deliveries,
      activeTrip: current.activeTrip,
      activeDelivery: current.activeDelivery,
      counterpart: current.counterpart,
      pendingRating: current.pendingRating,
    );
    cachedData = next;
    driverFuture = Future.value(next);
    if (mounted) setState(() {});
  }

  Future<void> _acceptRideAtPassengerFare(
    Map<String, dynamic> ride,
  ) async {
    // Vencida según el servidor: no se intenta aceptar, se retira de la vista.
    if (isRideOfferExpiredAt(ride['expires_at'], DateTime.now().toUtc())) {
      _closeDriverRequestPopup();
      _dropUnavailableRide(ride['id']?.toString() ?? '');
      unawaited(_syncFloatingOffer());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyRideOfferError('Oferta vencida o no disponible'))),
      );
      return;
    }
    final amount = asDouble(ride['proposed_fare']);
    if (amount == null || amount <= 0) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('La tarifa de esta solicitud no es válida.')),
      );
      return;
    }

    // Viaje en espera: queda reservado y empieza al completar el viaje actual.
    if (ride['queued_offer'] == true) {
      try {
        await widget.service.acceptQueuedDispatch(ride['id'].toString());
        if (!mounted) return;
        _closeDriverRequestPopup(showNext: false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Viaje en espera confirmado. Empieza al terminar el actual.'),
        ));
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyRideOfferError(e))),
        );
        _closeDriverRequestPopup(showNext: false);
      }
      return;
    }

    final acceptRideId = ride['id']?.toString() ?? '';
    // Precio fijo con asignación uno a uno: aceptar confirma el viaje directo.
    if (ride['dispatch_style'] == 'sequential') {
      _acceptGuard.begin(acceptRideId, DateTime.now().toUtc());
      try {
        await runExpressStateTransition<String>(
          context,
          processingTitle: 'Confirmando viaje…',
          processingSubtitle: 'Asignando el viaje con precio fijo.',
          successTitle: _driverScheduledAt(ride) != null &&
                  _driverScheduledAt(ride)!
                      .isAfter(DateTime.now().add(const Duration(minutes: 3)))
              ? 'Viaje programado aceptado'
              : 'Viaje confirmado',
          successSubtitle: _driverScheduledAt(ride) != null &&
                  _driverScheduledAt(ride)!
                      .isAfter(DateTime.now().add(const Duration(minutes: 3)))
              ? 'Comenzará a las ${_driverScheduleLabel(_driverScheduledAt(ride)!)}.'
              : 'Ya puedes ir al punto de recogida.',
          eventName: 'DRIVER_FIXED_DISPATCH_ACCEPTED',
          action: () => widget.service.acceptFixedDispatch(
            ride['id'].toString(),
          ),
          // Con el cartel de «Confirmando» aún visible se trae y pinta el
          // viaje: al cerrarse ya se ve el viaje, sin pantallas intermedias.
          onSuccess: (tripId) => _enterAcceptedTripDirect(
            tripId: tripId,
            rideRequestId: acceptRideId,
            fallbackProfile: cachedData?.profile ?? _coldAcceptProfile,
          ),
        );
        _acceptGuard.settle(acceptRideId, DateTime.now().toUtc(),
            accepted: true);
      } catch (e, stack) {
        _acceptGuard.settle(acceptRideId, DateTime.now().toUtc(),
            accepted: false);
        if (!mounted) return;
        unawaited(AppErrorReporter.capture(e, stack,
            source: 'offer_accept', screen: 'driver_offer',
            eventName: 'FIXED_DISPATCH_ACCEPT_FAILED'));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyRideOfferError(e))),
        );
        _closeDriverRequestPopup();
        _dropUnavailableRide(ride['id']?.toString() ?? '');
        unawaited(_syncFloatingOffer());
      }
      return;
    }

    // Viaje con precio fijo por cupón: aceptar confirma el viaje directo, sin oferta.
    final couponDiscount = asDouble(ride['benefit_discount_amount']) ?? 0;
    if (ride['pricing_mode'] == 'fixed' && couponDiscount > 0) {
      _acceptGuard.begin(acceptRideId, DateTime.now().toUtc());
      try {
        await runExpressStateTransition<String>(
          context,
          processingTitle: 'Confirmando viaje…',
          processingSubtitle: 'Asignando el viaje con precio fijo.',
          successTitle: 'Viaje confirmado',
          successSubtitle: 'Ya puedes ir al punto de recogida.',
          eventName: 'DRIVER_FIXED_PRICE_ACCEPTED',
          action: () => widget.service.acceptFixedPriceRide(
            ride['id'].toString(),
          ),
          onSuccess: (tripId) => _enterAcceptedTripDirect(
            tripId: tripId,
            rideRequestId: acceptRideId,
            fallbackProfile: cachedData?.profile ?? _coldAcceptProfile,
          ),
        );
        _acceptGuard.settle(acceptRideId, DateTime.now().toUtc(),
            accepted: true);
      } catch (e, stack) {
        _acceptGuard.settle(acceptRideId, DateTime.now().toUtc(),
            accepted: false);
        if (!mounted) return;
        unawaited(AppErrorReporter.capture(e, stack,
            source: 'offer_accept', screen: 'driver_offer', eventName: 'FIXED_PRICE_ACCEPT_FAILED'));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyRideOfferError(e))),
        );
        if (isRideOfferUnavailableError(e)) {
          _closeDriverRequestPopup();
          _dropUnavailableRide(ride['id']?.toString() ?? '');
          unawaited(_syncFloatingOffer());
        }
      }
      return;
    }

    final distanceKm = _pickupDistanceKm(
      current,
      asDouble(ride['pickup_latitude']),
      asDouble(ride['pickup_longitude']),
    );
    final eta =
        (((distanceKm ?? 1.5) * 3).ceil()).clamp(2, 30).toInt();

    _acceptGuard.begin(acceptRideId, DateTime.now().toUtc());
    try {
      final offer = await runExpressStateTransition<Map<String, dynamic>>(
        context,
        processingTitle: 'Aceptando tarifa…',
        processingSubtitle: 'Enviando tu confirmación al pasajero.',
        successTitle: 'Tarifa aceptada',
        successSubtitle: 'Esperando que el pasajero confirme el viaje.',
        eventName: 'DRIVER_PASSENGER_FARE_ACCEPTED',
        action: () => widget.service.createRideOffer(
          rideRequestId: ride['id'].toString(),
          fare: amount,
          etaMinutes: eta,
          currencyCode: ride['currency']?.toString(),
        ),
      );
      if (!mounted) return;
      _startDriverOfferWait(offer, ride['id'].toString());
      _acceptGuard.settle(acceptRideId, DateTime.now().toUtc(),
          accepted: true);
      _refreshDriverHome();
    } catch (e, stack) {
      _acceptGuard.settle(acceptRideId, DateTime.now().toUtc(),
          accepted: false);
      if (!mounted) return;
      unawaited(AppErrorReporter.capture(e, stack,
          source: 'offer_accept', screen: 'driver_offer', eventName: 'OFFER_ACCEPT_FAILED'));
      final debtAction = await showCancellationDebtBlock(
        context,
        e,
        driver: true,
      );
      if (debtAction != null) {
        if (debtAction) {
          await Navigator.push<void>(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ExpressWalletPage(
                service: widget.service,
                driver: true,
              ),
            ),
          );
        }
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyRideOfferError(e))),
      );
      if (isRideOfferUnavailableError(e)) {
        // Ya no está disponible: se retira popup, lista y tarjeta flotante.
        _closeDriverRequestPopup();
        _dropUnavailableRide(ride['id']?.toString() ?? '');
        unawaited(_syncFloatingOffer());
      }
    }
  }

  Future<void> _customDeliveryOffer(Map<String, dynamic> delivery) async {
    if (delivery['marketplace_order_id'] != null) return;
    final input = await showDialog<DriverOfferInput>(
      context: context,
      builder: (_) => DriverOfferDialog(
        title: 'Enviar oferta de envío',
        fareLabel: 'Tu tarifa',
        initialFare: delivery['proposed_fare']?.toString() ?? '',
      ),
    );
    if (input == null) return;
    final amount = num.tryParse(input.fareText.trim().replaceAll(',', '.'));
    final eta = int.tryParse(input.etaText.trim());
    if (amount == null || amount <= 0 ||
        eta == null || eta < 1 || eta > 120) return;
    await _submitDriverDeliveryOffer(delivery, amount, etaMinutes: eta);
  }

  Future<void> _submitDriverDeliveryOffer(
    Map<String, dynamic> delivery, num amount, {int? etaMinutes}
  ) async {
    if (amount <= 0 || busy || driverOfferPendingRideId != null) return;
    // Orders already paid in Marketplace cannot be repriced by a driver.
    if (delivery['marketplace_order_id'] != null) {
      if (amount == (asDouble(delivery['proposed_fare']) ?? -1)) {
        await _claimDelivery(delivery);
      }
      return;
    }
    final distance = _pickupDistanceKm(current,
      asDouble(delivery['pickup_latitude']),
      asDouble(delivery['pickup_longitude']));
    final eta = etaMinutes ??
        (((distance ?? 1.5) * 3).ceil()).clamp(2, 30).toInt();
    try {
      final offer = await runExpressStateTransition<Map<String, dynamic>>(
        context,
        processingTitle: 'Enviando oferta…',
        processingSubtitle: 'El cliente podrá aprobar tu tarifa.',
        successTitle: 'Oferta enviada',
        successSubtitle: 'Esperando la confirmación del cliente.',
        eventName: 'DRIVER_PARCEL_OFFER_SENT',
        action: () => widget.service.createDeliveryDriverOffer(
          deliveryId: delivery['id'].toString(), fare: amount,
          etaMinutes: eta,
        ),
      );
      if (!mounted) return;
      _closeDriverDeliveryPopup(showNext: false);
      _startDriverOfferWait(offer, 'delivery:' + delivery['id'].toString());
      _refreshDriverHome();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(friendlyActionError('No se pudo enviar la oferta', error)),
      ));
    }
  }

  Future<void> _claimDelivery(Map<String, dynamic> delivery) async {
    if (busy || driverOfferPendingRideId != null ||
        cachedData?.activeTrip != null || cachedData?.activeDelivery != null) return;
    setState(() => busy = true);
    if (driverDeliveryPopupId != null) {
      _closeDriverDeliveryPopup(showNext: false);
    }
    try {
      await widget.service.claimDelivery(delivery['id'].toString());
      if (!mounted) return;
      _refreshDriverHome();
      widget.onChanged();
    } catch (e, stack) {
      if (!mounted) return;
      unawaited(AppErrorReporter.capture(e, stack,
          source: 'delivery_accept', screen: 'driver_delivery', eventName: 'DELIVERY_ACCEPT_FAILED'));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyRideOfferError(e))),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _openDeliveryTracking(Map<String, dynamic> delivery) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceTrackingPage(
          title: 'Ruta del delivery',
          status: delivery['status']?.toString() ?? '',
          driverId: widget.service.userId,
          pickupLatitude: asDouble(delivery['pickup_latitude']),
          pickupLongitude: asDouble(delivery['pickup_longitude']),
          destinationLatitude: asDouble(delivery['dropoff_latitude']),
          destinationLongitude: asDouble(delivery['dropoff_longitude']),
        ),
      ),
    );
  }

  String? _nextTripStatus(String? status) {
    switch (status) {
      case 'driver_assigned':
        return 'driver_waiting';
      case 'driver_arriving':
        return 'driver_waiting';
      case 'driver_waiting':
        return 'in_progress';
      case 'in_progress':
        return 'completed';
      default:
        return null;
    }
  }

  String? _nextDeliveryStatus(String? status) {
    switch (status) {
      case 'accepted':
        return 'picked_up';
      case 'picked_up':
        return 'in_transit';
      case 'in_transit':
        return 'delivered';
      default:
        return null;
    }
  }

  Future<void> _advanceTrip(Map<String, dynamic> trip) async {
    if (_expressOfflineBlocked(context)) return;
    if (driverRideActionBusy) return;
    final isParcel = _expressIsParcelTrip(trip);
    final next = _nextTripStatus(trip['status']?.toString());
    if (next == null) return;

    if (next == 'completed') {
      // Pago con QR: el pasajero recibe el popup antes de confirmar el cobro.
      final readyToCharge = await requestQrChargeBeforeCompletion(
        isDriverQr: !isParcel && isDriverQrPayment(trip),
        qrPath: widget.service.myPaymentQrPath,
        request: () => widget.service.requestTripPayment(trip['id'].toString()),
        onError: (message) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(message)),
          );
        },
      );
      if (!readyToCharge || !mounted) return;
      final confirmed = await _confirmTripCompletion(trip);
      if (!confirmed || !mounted) return;

      final previousData = cachedData;
      setState(() => driverRideActionBusy = true);
      try {
        await widget.service.advanceTrip(trip['id'].toString(), 'completed');
        if (!mounted) return;

        // Antes se conservaba hasta 30 s el pendingRating=null leído mientras
        // el viaje seguía activo. Al completar forzamos una lectura fresca para
        // que el conductor pueda calificar al pasajero inmediatamente.
        driverPendingRatingLoadedAt = null;
        final freshPendingRating =
            await widget.service.pendingRatingService();
        driverPendingRatingLoadedAt = DateTime.now().toUtc();

        if (previousData != null) {
          final optimistic = _DriverStateData(
            service: previousData.service,
            profile: previousData.profile,
            rides: previousData.rides,
            deliveries: previousData.deliveries,
            activeTrip: null,
            activeDelivery: previousData.activeDelivery,
            counterpart: previousData.counterpart,
            pendingRating: freshPendingRating,
          );
          cachedData = optimistic;
          driverFuture = Future.value(optimistic);
          setState(() {});
        }

        lastAnimatedDriverTripId = trip['id']?.toString();
        lastAnimatedDriverTripStatus = 'completed';
        _refreshDriverHome();
        widget.onChanged();

        if (freshPendingRating != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final currentPending = cachedData?.pendingRating;
            if (currentPending?['id']?.toString() !=
                freshPendingRating['id']?.toString()) {
              return;
            }
            unawaited(() async {
              await _ratePending(currentPending!);
              await _noticeSubscriptionAfterTrip();
            }());
          });
        } else {
          unawaited(_noticeSubscriptionAfterTrip());
        }
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyActionError('No se pudo finalizar', e))),
        );
      } finally {
        if (mounted) setState(() => driverRideActionBusy = false);
      }
      return;
    }

    String? pin;
    if (next == 'in_progress') {
      if (isParcel) {
        final pickupRide = trip['ride_requests'] is Map
            ? Map<String, dynamic>.from(trip['ride_requests'] as Map)
            : <String, dynamic>{};
        final pickupCash = MerchantCourierCash.fromRide(
          pickupRide,
          fee: asDouble(trip['final_fare']) ?? asDouble(pickupRide['proposed_fare']),
        );
        final pickupCurrency = pickupRide['currency']?.toString() ?? 'BOB';
        final pickupText = pickupCash == null
            ? 'Confirma únicamente cuando hayas recibido físicamente '
                'el paquete del remitente. Después irás al destinatario.'
            : pickupCash.isCollect
                ? 'Paga al local el pedido: ${_rideMoney(pickupCash.order, pickupCurrency)}. '
                    'Confirma cuando tengas el paquete en tus manos. Después cobrarás al cliente '
                    '${_rideMoney(pickupCash.total, pickupCurrency)} (pedido + delivery).'
                : 'Cobra al local el delivery: ${_rideMoney(pickupCash.fee, pickupCurrency)}, antes de recoger el pedido. '
                    'Confirma cuando tengas el pago y el paquete. Al entregar NO cobres al cliente: ya está pagado.';
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Confirmar recogida'),
            content: Text(pickupText),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Volver')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Paquete recogido')),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
      } else {
        pin = await _askBoardingPin();
        if (pin == null || !mounted) return;
      }
    }

    final processingTitle = switch (next) {
      'driver_arriving' => 'Preparando ruta…',
      'driver_waiting' => 'Confirmando llegada…',
      'in_progress' => 'Validando PIN…',
      _ => 'Actualizando viaje…',
    };
    final successTitle = switch (next) {
      'driver_arriving' => 'Ruta iniciada',
      'driver_waiting' => 'Llegada confirmada',
      'in_progress' => 'Viaje iniciado',
      _ => 'Estado actualizado',
    };
    final successSubtitle = switch (next) {
      'driver_arriving' => 'El pasajero ya sabe que vas en camino.',
      'driver_waiting' => 'Avisamos al pasajero que ya llegaste.',
      'in_progress' => 'PIN correcto. El viaje está en curso.',
      _ => 'El cambio quedó registrado.',
    };

    final parcelProcessing = isParcel && next == 'in_progress';

    // El estado del viaje solo cambia en pantalla cuando el servidor confirma
    // la transición (onSuccess). Mientras tanto se muestra el estado anterior
    // con el indicador de proceso: nunca se confirma un viaje sin respuesta.
    setState(() {
      driverRideActionBusy = true;
    });

    try {
      await runExpressStateTransition<void>(
        context,
        processingTitle: parcelProcessing ? 'Confirmando recogida…' : processingTitle,
        processingSubtitle: 'No cierres esta pantalla mientras confirmamos.',
        successTitle: parcelProcessing ? 'Paquete recogido' : successTitle,
        successSubtitle: parcelProcessing
            ? 'Ahora dirígete al destinatario.' : successSubtitle,
        eventName: 'DRIVER_TRIP_' + next.toUpperCase(),
        action: () async {
          if (next == 'in_progress') {
            if (isParcel) {
              await widget.service.confirmParcelPickup(trip['id'].toString());
            } else {
              await widget.service.startTripWithPin(
                tripId: trip['id'].toString(),
                pin: pin!,
              );
            }
          } else {
            await widget.service.advanceTrip(trip['id'].toString(), next);
          }
        },
        onSuccess: (_) {
          final currentData = cachedData;
          if (currentData?.activeTrip == null) return;
          final optimisticTrip =
              Map<String, dynamic>.from(currentData!.activeTrip!);
          optimisticTrip['status'] = next;
          final optimistic = _DriverStateData(
            service: currentData.service,
            profile: currentData.profile,
            rides: currentData.rides,
            deliveries: currentData.deliveries,
            activeTrip: optimisticTrip,
            activeDelivery: currentData.activeDelivery,
            counterpart: currentData.counterpart,
            pendingRating: currentData.pendingRating,
          );
          cachedData = optimistic;
          driverFuture = Future.value(optimistic);
          lastAnimatedDriverTripId = trip['id']?.toString();
          lastAnimatedDriverTripStatus = next;
          if (mounted) setState(() {});
        },
      );

      if (!mounted) return;
      lastAnimatedDriverTripId = trip['id']?.toString();
      lastAnimatedDriverTripStatus = next;
      _refreshDriverHome();
      widget.onChanged();
    } catch (e) {
      if (!mounted) return;
      // Releer el estado real del servidor: el fallo puede haber ocurrido
      // después de que el viaje cambiara.
      _refreshDriverHome();
      final message = e.toString().contains('PIN incorrecto')
          ? 'El PIN no coincide. Pídeselo nuevamente al pasajero.'
          : friendlyActionError('No se pudo avanzar', e);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } finally {
      if (mounted) setState(() => driverRideActionBusy = false);
    }
  }

  Future<String?> _askBoardingPin() {
    return showExpressBoardingPinDialog(context);
  }

  // Pasos de pantalla del pedido de restaurante que no cambian el estado del
  // servidor: «Llegué al local» y «Llegué con el cliente».
  final Set<String> restaurantSteps = <String>{};
  String? restaurantLegKey;
  List<LatLng> restaurantLegRoute = const [];

  void _refreshRestaurantLeg(String id, LatLng from, LatLng to) {
    if (restaurantLegKey == id) return;
    restaurantLegKey = id;
    unawaited(() async {
      final points = await _expressRoadRoute(from, to);
      if (!mounted || restaurantLegKey != id) return;
      setState(() => restaurantLegRoute = points);
    }());
  }

  /// 1 camino al local · 2 en el local · 3 camino al cliente · 4 entrega.
  int _restaurantStepOf(Map<String, dynamic> d) {
    final id = d['id'].toString();
    if (d['status']?.toString() == 'accepted') {
      return restaurantSteps.contains('$id:local') ? 2 : 1;
    }
    return restaurantSteps.contains('$id:customer') ? 4 : 3;
  }

  void _restaurantMarkStep(Map<String, dynamic> d, String step) {
    setState(() => restaurantSteps.add('${d['id']}:$step'));
  }

  /// Devuelve `true` solo si el servidor aceptó el retiro.
  Future<bool> _restaurantPickedUp(Map<String, dynamic> delivery) async {
    final id = delivery['id'].toString();
    try {
      await widget.service.advanceDelivery(id, 'picked_up');
    } catch (e) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyActionError('No se pudo avanzar', e))),
      );
      return false;
    }
    // Al recoger ya sale hacia el cliente: el cliente ve «En camino».
    try {
      await widget.service.advanceDelivery(id, 'in_transit');
    } catch (_) {}
    if (!mounted) return true;
    _refreshDriverHome();
    widget.onChanged();
    return true;
  }

  /// Se llama cuando el servidor ya confirmó la entrega con el código del
  /// cliente (`marketplace_driver_deliver_with_code_v1`, desde la tarjeta).
  Future<void> _restaurantDelivered(Map<String, dynamic> delivery) async {
    final id = delivery['id'].toString();
    if (!mounted) return;
    restaurantSteps.removeWhere((k) => k.startsWith('$id:'));
    _refreshDriverHome();
    widget.onChanged();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Pedido entregado')),
    );
  }

  Future<void> _advanceDelivery(Map<String, dynamic> delivery) async {
    final next = _nextDeliveryStatus(delivery['status']?.toString());
    if (next == null) return;
    try {
      await widget.service.advanceDelivery(delivery['id'].toString(), next);
      if (!mounted) return;
      _refreshDriverHome();
      widget.onChanged();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyActionError('No se pudo avanzar', e))),
      );
    }
  }

  Future<void> _cancelDriverTrip(Map<String, dynamic> trip) async {
    final reason = await askExpressCancellationReason(context, 'viaje');
    if (reason == null || !mounted) return;
    final tripId = trip['id'].toString();
    final confirmedFee = await confirmTripCancellationFee(
      context,
      widget.service,
      tripId,
    );
    if (confirmedFee == null || !mounted) return;
    try {
      await widget.service.cancelTrip(
        tripId,
        reason: reason,
        confirmedFee: confirmedFee,
      );
      if (!mounted) return;
      _refreshDriverHome();
      widget.onChanged();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyActionError('No se pudo cancelar', e))),
      );
    }
  }

  Future<void> _cancelDriverDelivery(Map<String, dynamic> delivery) async {
    final reason = await askExpressCancellationReason(context, 'delivery');
    if (reason == null || !mounted) return;
    try {
      await widget.service.cancelDelivery(
        delivery['id'].toString(),
        reason: reason,
      );
      if (!mounted) return;
      _refreshDriverHome();
      widget.onChanged();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyActionError('No se pudo cancelar', e))),
      );
    }
  }

  /// Driver-only opt-in, never displayed to a passenger.
  Future<void> _showFloatingOfferSettings() async {
    final adminOn = await _loadFloatingOfferAdminFlag(force: true);
    final adminUnavailable = _floatingAdminUnavailable;
    var enabled = await _floatingOffers.settings.isEnabled();
    var permissionGranted = await _floatingOffers.bridge.hasPermission();
    var lockScreenGranted = await _floatingOffers.bridge.canShowOnLockScreen();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => AlertDialog(
          title: const Text('Ventana flotante'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Puede mostrar la burbuja sobre otras aplicaciones cuando '
                  'Express está en segundo plano. Es opcional y depende de los '
                  'permisos del teléfono. Puedes desactivarla cuando quieras.'),
              const SizedBox(height: 12),
              if (!adminOn)
                Text(adminUnavailable
                    ? 'No pudimos verificar esta función. Revisa tu conexión e inténtalo de nuevo.'
                    : 'Esta función no está habilitada en tu entorno.'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Activar ventana flotante'),
                subtitle: Text(permissionGranted
                    ? 'Permiso Android concedido'
                    : 'Primero autoriza el permiso de Android'),
                value: enabled && adminOn && permissionGranted,
                onChanged: !adminOn || !permissionGranted
                    ? null
                    : (value) async {
                        await _floatingOffers.settings.setEnabled(value);
                        unawaited(syncDriverPushOverlayState(widget.service, force: true));
                        // Reactivar el ajuste devuelve la burbuja si el conductor la descartó.
                        if (value) {
                          await _floatingOffers.settings.setBubbleDismissed(false);
                        }
                        if (!dialogContext.mounted) return;
                        refresh(() => enabled = value);
                        if (!value) await _floatingOffers.close();
                      },
              ),
              if (adminOn)
                TextButton.icon(
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: Text(permissionGranted
                      ? 'Volver a comprobar permiso'
                      : 'Abrir ajustes de Android / Comprobar'),
                  onPressed: () async {
                    if (!permissionGranted) {
                      await _floatingOffers.bridge.openPermissionSettings();
                    }
                    final granted =
                        await _floatingOffers.bridge.hasPermission();
                    if (!dialogContext.mounted) return;
                    refresh(() => permissionGranted = granted);
                    if (!granted) {
                      await _floatingOffers.settings.setEnabled(false);
                      unawaited(syncDriverPushOverlayState(widget.service, force: true));
                      if (!dialogContext.mounted) return;
                      refresh(() => enabled = false);
                      await _floatingOffers.close();
                    }
                  },
                ),
              // Ofertas con el teléfono bloqueado: la pantalla se enciende y la
              // barra aparece encima del bloqueo. Android 14 o más pide permiso.
              if (adminOn && permissionGranted)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    lockScreenGranted
                        ? Icons.lock_open_rounded
                        : Icons.lock_outline_rounded,
                  ),
                  title: const Text('Ofertas con el teléfono bloqueado'),
                  subtitle: Text(lockScreenGranted
                      ? 'Permitido: la pantalla se enciende con la oferta'
                      : 'Permite que la oferta encienda la pantalla bloqueada'),
                  trailing: lockScreenGranted
                      ? null
                      : TextButton(
                          onPressed: () async {
                            await _floatingOffers.bridge
                                .openLockScreenSettings();
                            final granted = await _floatingOffers.bridge
                                .canShowOnLockScreen();
                            if (!dialogContext.mounted) return;
                            refresh(() => lockScreenGranted = granted);
                          },
                          child: const Text('Permitir'),
                        ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      ),
    );
  }

  // Conductor: la sugerencia aparece una sola vez por viaje, al aceptarlo.
  void _maybePromptOverlayOnDriverTrip(Map<String, dynamic>? trip) {
    final tripId = trip?['id']?.toString();
    if (tripId == null || tripId.isEmpty || tripId == overlayPromptTripId) return;
    overlayPromptTripId = tripId;
    unawaited(_promptOverlayForDriverTrip(tripId));
  }

  Future<void> _promptOverlayForDriverTrip(String tripId) async {
    final isNew = await claimTripOverlayPrompt(tripId, driver: true);
    if (!isNew || !mounted) return;
    await promptOverlayIfNeeded(context, widget.service, driver: true);
  }

  void _showDriverMenu() {
    final data = cachedData;
    if (data?.activeTrip != null || data?.activeDelivery != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Finaliza o cancela el servicio activo antes de abrir el menú.',
          ),
        ),
      );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      // La hoja crece con su contenido (sin el límite de media pantalla) y solo
      // desplaza si el contenido supera la altura disponible.
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
          // El menú ya tiene más opciones que la altura de la hoja en pantallas
          // pequeñas: sin desplazamiento, la parte inferior se corta.
          child: SingleChildScrollView(
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                leading: CircleAvatar(
                  backgroundColor: expressBlue,
                  child: Icon(Icons.drive_eta_rounded, color: Colors.white),
                ),
                title: Text(
                  'Modo Conductor',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                subtitle: Text('Viajes'),
                trailing: ExpressSocialLinksRow(audience: 'driver'),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: const Text('Retos'),
                subtitle: const Text('Inscríbete y revisa tu progreso'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  Navigator.push(context, MaterialPageRoute<void>(
                    builder: (_) => const BenefitsPage(driver: true, initialModule: 'driver_challenge'),
                  ));
                },
              ),
              ListTile(
                leading: const Icon(Icons.people_alt_outlined),
                title: const Text('Referidos'),
                subtitle: const Text('Invita a otro conductor'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  Navigator.push(context, MaterialPageRoute<void>(
                    builder: (_) => const BenefitsPage(driver: true, initialModule: 'referral'),
                  ));
                },
              ),
              DriverTutorialsMenuTile(
                service: widget.service,
                onTap: () {
                  Navigator.pop(sheetContext);
                  openDriverTutorials(context, widget.service);
                },
              ),
              ListTile(
                leading: const Icon(Icons.bar_chart_rounded),
                title: const Text('Ganancias'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  widget.onEarnings();
                },
              ),
              AvisosMenuTile(
                service: widget.service,
                onTap: () {
                  Navigator.pop(sheetContext);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          ExpressCenterPage(service: widget.service),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.checklist_rtl_rounded),
                title: const Text('Permisos y servicios'),
                subtitle: const Text('Qué está activo y qué falta activar'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DriverPermissionsPage(
                        service: widget.service,
                      ),
                    ),
                  );
                },
              ),
              // Siempre visible: es el único lugar para activar la burbuja y las
              // ofertas flotantes. Sin permiso, el interruptor queda deshabilitado
              // y el diálogo ofrece abrir los ajustes de Android.
              ListTile(
                leading: const Icon(Icons.layers_outlined),
                title: const Text('Ventana flotante'),
                subtitle: const Text('Burbuja fuera de la app'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  unawaited(_showFloatingOfferSettings());
                },
              ),
              ListTile(
                leading: const Icon(Icons.swap_horiz_rounded),
                title: const Text('Cambiar de modo'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  widget.onSwitchMode();
                },
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }

  void _syncDriverRequestPopup(_DriverStateData data) {
    if (driverOfferPendingRideId != null) {
      _closeDriverRequestPopup(showNext: false);
      return;
    }
    if (driverRequestQueueAdvancing) return;
    // Aceptando: no se abre ninguna ventana (ni la misma oferta) hasta resolver.
    if (_acceptGuard.isActive(DateTime.now().toUtc())) return;
    // Viaje en espera: la oferta llega justo cuando el conductor tiene un viaje
    // en curso y está «ocupado». Esta rutina cerraba cualquier ventana en ese
    // estado, por eso la oferta se cerraba al instante. Solo se cierra si el
    // viaje en curso ya terminó; el resto (tiempo, rechazo, cancelación) lo
    // controlan el contador, el servidor y el cierre en tiempo real.
    final queuedOpenId = queuedOfferRide?['id']?.toString();
    if (queuedOpenId != null && driverRequestPopupId == queuedOpenId) {
      if (data.activeTrip == null) {
        _closeDriverRequestPopup(showNext: false);
      }
      return;
    }
    if (!mounted ||
        data.profile['approval_status'] != 'approved' ||
        data.profile['online_status'] != 'online' ||
        data.activeTrip != null ||
        data.activeDelivery != null) {
      _closeDriverRequestPopup(showNext: false);
      return;
    }

    final currentDeliveryPopupId = driverDeliveryPopupId;
    if (currentDeliveryPopupId != null) {
      if (data.deliveries.any(
        (delivery) => delivery['id']?.toString() == currentDeliveryPopupId,
      )) return;
      _closeDriverDeliveryPopup(showNext: false);
    }

    final currentPopupId = driverRequestPopupId;
    if (currentPopupId != null) {
      final stillAvailable = data.rides.any(
        (ride) => ride['id']?.toString() == currentPopupId,
      );
      if (stillAvailable) return;
      _closeDriverRequestPopup(showNext: false);
    }

    final candidates = data.rides.where((ride) {
      final id = ride['id']?.toString();
      if (id == null ||
          id.isEmpty ||
          viewedRideRequestIds.contains(id)) {
        return false;
      }

      if (driverPriorityEnforced) return true;
      // Con anillos, el servidor ya filtró por el radio actual: no se vuelve a
      // filtrar aquí con 10 km, o el pop-up no avisaría en anillos más lejanos.
      if (ride['dispatch_ring_km'] != null) return true;

      final distanceKm = _pickupDistanceKm(
        current,
        asDouble(ride['pickup_latitude']),
        asDouble(ride['pickup_longitude']),
      );
      return distanceKm == null || distanceKm <= 10;
    }).toList();

    if (candidates.isEmpty) {
      for (final delivery in data.deliveries) {
        final id = delivery['id']?.toString();
        if (id != null && id.isNotEmpty &&
            !viewedDeliveryRequestIds.contains(_deliveryViewKey(delivery))) {
          _openDeliveryRequestPopup(delivery);
          break;
        }
      }
      return;
    }

    if (!driverPriorityEnforced) {
      candidates.sort((a, b) {
        final aDistance = _pickupDistanceKm(
              current,
              asDouble(a['pickup_latitude']),
              asDouble(a['pickup_longitude']),
            ) ??
            double.infinity;
        final bDistance = _pickupDistanceKm(
              current,
              asDouble(b['pickup_latitude']),
              asDouble(b['pickup_longitude']),
            ) ??
            double.infinity;

        final distanceCompare = aDistance.compareTo(bDistance);
        if (distanceCompare != 0) return distanceCompare;

        final aTime =
            DateTime.tryParse(a['created_at']?.toString() ?? '') ??
                DateTime.fromMillisecondsSinceEpoch(0);
        final bTime =
            DateTime.tryParse(b['created_at']?.toString() ?? '') ??
                DateTime.fromMillisecondsSinceEpoch(0);
        return aTime.compareTo(bTime);
      });
    }

    _openDriverRequestPopup(candidates.first);
  }

  Future<void> _loadDriverPopupRoadRoute(
    Map<String, dynamic> ride,
    String popupId, {
    bool delivery = false,
  }) async {
    bool isCurrentPopup() => delivery
        ? driverDeliveryPopupId == popupId : driverRequestPopupId == popupId;
    final pickupLat = asDouble(ride['pickup_latitude']);
    final pickupLng = asDouble(ride['pickup_longitude']);
    final destinationLat = asDouble(ride['destination_latitude']);
    final destinationLng = asDouble(ride['destination_longitude']);
    if (pickupLat == null ||
        pickupLng == null ||
        destinationLat == null ||
        destinationLng == null) {
      return;
    }

    try {
      final pickupPoint = LatLng(pickupLat, pickupLng);
      final destinationPoint = LatLng(destinationLat, destinationLng);
      final points = <LatLng>[];

      if (current != null) {
        final toPickup = await ExpressMapProvider.drivingRoute(
          from: current!,
          to: pickupPoint,
        );
        if (toPickup.provider != 'direct' && toPickup.points.length >= 2) {
          points.addAll(toPickup.points);
        }
      } else {
        points.add(pickupPoint);
      }
      final splitAt = points.length;

      final toDestination = await ExpressMapProvider.drivingRoute(
        from: pickupPoint,
        to: destinationPoint,
      );
      final destinationRoute = toDestination.provider != 'direct' &&
              toDestination.points.length >= 2
          ? toDestination.points
          : const <LatLng>[];
      if (points.isNotEmpty &&
          destinationRoute.isNotEmpty &&
          points.last == destinationRoute.first) {
        points.addAll(destinationRoute.skip(1));
      } else {
        points.addAll(destinationRoute);
      }

      if (!mounted ||
          !isCurrentPopup() ||
          points.length < 2) {
        return;
      }
      setState(() {
        driverPopupRoadRoute = points;
        driverPopupRouteSplit = splitAt;
      });
    } catch (_) {
      // Mantener el mapa utilizable sin dibujar una ruta vial ficticia.
    }
  }

  /// Una sola oferta con un solo reloj y un solo sonido. La ventana AUTOMÁTICA
  /// de la app (con contador y sonido) solo existe con la app en primer plano;
  /// en segundo plano la señal es la tarjeta nativa (o el aviso de respaldo).
  /// Al volver, si esa tarjeta ya mostró la oferta, la ventana usa SU reloj
  /// (lo que le quedaba) y si ya terminó o se descartó, no se abre.
  final Set<String> _automaticPopupGateIds = <String>{};

  /// Oferta cuya ventana de la app pasó a la tarjeta nativa al salir a segundo
  /// plano, con el mismo deadline (la tarjeta no calcula uno nuevo).
  String? _nativeHandoffOfferId;
  DateTime? _nativeHandoffDeadline;

  void _openDriverRequestPopup(
    Map<String, dynamic> ride, {
    bool automatic = true,
  }) {
    final id = ride['id']?.toString();
    if (!mounted || id == null || id.isEmpty) return;
    if (!automatic) {
      _presentDriverRequestPopup(ride, automatic: false);
      return;
    }
    if (!_appInForeground) return;
    if (!_automaticPopupGateIds.add(id)) return;
    unawaited(_openAutomaticDriverRequestPopup(ride, id));
  }

  Future<void> _openAutomaticDriverRequestPopup(
    Map<String, dynamic> ride,
    String id,
  ) async {
    try {
      final native = await _floatingOffers.bridge.offerDisplayState(id);
      if (!mounted || !_appInForeground || driverRequestPopupId != null) return;
      if (native != null && native.isOverAt(DateTime.now().toUtc())) {
        // Ya se vio (y terminó o se descartó) afuera: queda vista, sin ventana ni sonido.
        viewedRideRequestIds.add(id);
        unawaited(() async {
          try {
            await widget.service.markRideRequestsViewed(<String>[id]);
          } catch (_) {}
        }());
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_advanceDriverRequestQueue());
        });
        return;
      }
      _presentDriverRequestPopup(
        ride,
        automatic: true,
        nativeDeadline: native?.deadline,
      );
    } finally {
      _automaticPopupGateIds.remove(id);
    }
  }

  /// Adentro → afuera: al pasar a segundo plano con la ventana automática
  /// abierta, la app corta su sonido y su contador y entrega la oferta a la
  /// tarjeta nativa con el MISMO deadline. Al volver, la ventana se reabre con
  /// lo que reste (offerDisplayState). Funciona cuantas veces entre/salga.
  void _handOffAutomaticPopupToNativeCard() {
    final now = DateTime.now().toUtc();
    final id = driverRequestPopupId;
    final deadline = driverRequestPopupExpiresAt;
    if (id != null &&
        driverRequestPopupAutomatic &&
        deadline != null &&
        deadline.isAfter(now) &&
        queuedOfferRide?['id']?.toString() != id) {
      _nativeHandoffOfferId = id;
      _nativeHandoffDeadline = deadline;
      viewedRideRequestIds.remove(id);
      _closeDriverRequestPopup(showNext: false, invalidateNative: false);
      return;
    }
    final deliveryId = driverDeliveryPopupId;
    final deliveryDeadline = driverDeliveryPopupExpiresAt;
    if (deliveryId != null &&
        driverDeliveryPopupAutomatic &&
        deliveryDeadline != null &&
        deliveryDeadline.isAfter(now)) {
      _nativeHandoffOfferId = deliveryId;
      _nativeHandoffDeadline = deliveryDeadline;
      viewedDeliveryRequestIds.remove(deliveryId);
      _closeDriverDeliveryPopup(showNext: false);
    }
  }

  void _presentDriverRequestPopup(
    Map<String, dynamic> ride, {
    required bool automatic,
    DateTime? nativeDeadline,
  }) {
    final id = ride['id']?.toString();
    if (!mounted || id == null || id.isEmpty) return;

    driverRequestPopupTimer?.cancel();
    viewedRideRequestIds.add(id);

    unawaited(() async {
      try {
        await widget.service.markRideRequestsViewed(<String>[id]);
      } catch (_) {}
    }());

    unawaited(_hydrateDriverRideAddresses(ride));
    // La ventana nunca puede sobrevivir a la vigencia real del servidor.
    // En precio fijo con asignación uno a uno, el plazo es el del turno de este conductor.
    final sequentialDispatch = ride['dispatch_style'] == 'sequential';
    final serverDeadline = DateTime.tryParse(
      (sequentialDispatch
              ? ride['fixed_attempt_expires_at']
              : ride['expires_at'])
          ?.toString() ?? '',
    )?.toUtc();
    final visualDeadline = sequentialDispatch && serverDeadline != null
        ? serverDeadline
        : DateTime.now().toUtc().add(const Duration(seconds: _driverBiddingPopupSeconds));
    if (serverDeadline == null ||
        !serverDeadline.isAfter(DateTime.now().toUtc())) {
      _dropUnavailableRide(id);
      unawaited(_floatingOffers.invalidateOffer(id));
      return;
    }
    var popupDeadline =
        serverDeadline.isBefore(visualDeadline) ? serverDeadline : visualDeadline;
    // Reloj compartido con la tarjeta nativa: lo que le quedaba a ella.
    if (nativeDeadline != null && nativeDeadline.isBefore(popupDeadline)) {
      popupDeadline = nativeDeadline;
    }
    final popupExpiresAt = automatic ? popupDeadline : null;
    final popupSeconds = math.max(
      1,
      (popupDeadline.difference(DateTime.now().toUtc()).inMilliseconds + 999) ~/
          1000,
    );
    setState(() {
      driverRequestPopupId = id;
      driverRequestPopupAutomatic = automatic;
      driverRequestPopupExpiresAt = popupExpiresAt;
      driverRequestPopupRemaining = automatic ? popupSeconds : 0;
      driverPopupRoadRoute = const [];
    });
    _syncDriverFocusNavigation();
    unawaited(_loadDriverPopupRoadRoute(ride, id));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final points = <LatLng>[
        if (current != null) current!,
        if (asDouble(ride['pickup_latitude']) != null &&
            asDouble(ride['pickup_longitude']) != null)
          LatLng(
            asDouble(ride['pickup_latitude'])!,
            asDouble(ride['pickup_longitude'])!,
          ),
        if (asDouble(ride['destination_latitude']) != null &&
            asDouble(ride['destination_longitude']) != null)
          LatLng(
            asDouble(ride['destination_latitude'])!,
            asDouble(ride['destination_longitude'])!,
          ),
      ];
      if (points.length < 2) return;

      var minLat = points.first.latitude;
      var maxLat = points.first.latitude;
      var minLng = points.first.longitude;
      var maxLng = points.first.longitude;
      for (final point in points.skip(1)) {
        minLat = math.min(minLat, point.latitude);
        maxLat = math.max(maxLat, point.latitude);
        minLng = math.min(minLng, point.longitude);
        maxLng = math.max(maxLng, point.longitude);
      }

      mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds(
            LatLng(minLat, minLng),
            LatLng(maxLat, maxLng),
          ),
          padding: const EdgeInsets.fromLTRB(34, 94, 34, 340),
        ),
      );
    });

    if (!automatic) return;

    // Sonido de Express para el conductor: ofertado 30 s, precio fijo 15 s.
    // El sonido dura solo lo que queda del reloj (no reinicia 30 s).
    startExpressAlertSound(durationSeconds: popupSeconds);
    driverRequestPopupTimer =
        Timer.periodic(const Duration(milliseconds: 250), (timer) {
      if (!mounted || driverRequestPopupId != id) {
        timer.cancel();
        return;
      }

      final deadline = driverRequestPopupExpiresAt ?? popupExpiresAt;
      final next = deadline == null
          ? 0
          : math.max(
              0,
              (deadline
                          .difference(DateTime.now().toUtc())
                          .inMilliseconds +
                      999) ~/
                  1000,
            ).toInt();

      if (next <= 0) {
        timer.cancel();
        _closeDriverRequestPopup(showNext: true);
        return;
      }

      if (next != driverRequestPopupRemaining) {
        setState(() => driverRequestPopupRemaining = next);
      }
    });
  }

  /// Viaje en espera: si el conductor está por terminar su viaje y le ofrecieron
  /// otro, se abre la misma ventana completa que una solicitud normal.
  Future<void> _checkQueuedOffer() async {
    final base = cachedData;
    if (!mounted ||
        _queuedOfferChecking ||
        base == null ||
        base.activeTrip == null ||
        _expressIsParcelTrip(base.activeTrip!) ||
        base.activeTrip!['status']?.toString() != 'in_progress') {
      return;
    }
    // Solo se avisa «estoy viendo» con la app en primer plano y esta pantalla
    // al frente. Si el conductor sale de la app o abre otra pantalla, el
    // servidor deja de ofrecerle el viaje en espera y lo pasa a otro conductor.
    final viewing =
        _appInForeground && (ModalRoute.of(context)?.isCurrent ?? true);
    if (!viewing) return;
    _queuedOfferChecking = true;
    try {
      final data = await widget.service.driverQueuedOffer(viewing: true);
      if (driverRequestPopupId != null) return;
      final offer = data['offer'];
      if (!mounted || offer is! Map || driverRequestPopupId != null) return;
      final ride = Map<String, dynamic>.from(offer);
      final id = ride['id']?.toString();
      if (id == null || id.isEmpty || id == _queuedOfferDismissedId) return;
      ride['queued_offer'] = true;
      queuedOfferRide = ride;
      _openDriverRequestPopup(ride);
    } catch (_) {
      // Sin red: se reintenta en el próximo ciclo.
    } finally {
      _queuedOfferChecking = false;
    }
  }

  void _closeDriverRequestPopup({
    bool showNext = true,
    bool invalidateNative = true,
  }) {
    if (queuedOfferRide != null &&
        queuedOfferRide!['id']?.toString() == driverRequestPopupId) {
      _queuedOfferDismissedId = driverRequestPopupId;
    }
    final closedPopupId = driverRequestPopupId;
    stopExpressAlertSound();
    // ✕, aceptar, rechazar o vencer: la tarjeta nativa de esta oferta (si
    // hubiera) se oculta con la ventana. Solo el paso a segundo plano la conserva.
    if (invalidateNative && closedPopupId != null) {
      unawaited(_floatingOffers.invalidateOffer(closedPopupId));
    }
    driverRequestPopupTimer?.cancel();
    driverRequestPopupTimer = null;

    if (mounted &&
        (driverRequestPopupId != null || driverRequestPopupRemaining != 0)) {
      setState(() {
        driverRequestPopupId = null;
        driverRequestPopupAutomatic = false;
        driverRequestPopupRemaining = 0;
        driverRequestPopupExpiresAt = null;
        driverPopupRoadRoute = const [];
      });
    } else {
      driverRequestPopupId = null;
      driverRequestPopupAutomatic = false;
      driverRequestPopupRemaining = 0;
      driverRequestPopupExpiresAt = null;
    }

    // Reject, expire and cancel unlock unless another offer or trip is active.
    _syncDriverFocusNavigation();
    if (showNext) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_advanceDriverRequestQueue());
        }
      });
    }
  }

  Future<void> _advanceDriverRequestQueue() async {
    if (!mounted ||
        driverRequestQueueAdvancing ||
        driverRequestPopupId != null ||
        driverDeliveryPopupId != null ||
        driverOfferPendingRideId != null ||
        cachedData?.activeTrip != null ||
        cachedData?.activeDelivery != null) {
      return;
    }

    driverRequestQueueAdvancing = true;
    try {
      final freshRides = driverApprovedWorkKeys.contains('ride') ||
              driverApprovedWorkKeys.contains('parcel')
          ? (await widget.service.availableRideRequests()).where((job) =>
              driverApprovedWorkKeys.contains(
                  job['service_mode'] == 'parcel' ? 'parcel' : 'ride')).toList()
          : <Map<String, dynamic>>[];
      if (!mounted || driverRequestPopupId != null ||
          driverDeliveryPopupId != null) return;

      final candidates = freshRides.where((ride) {
        final id = ride['id']?.toString();
        if (id == null ||
            id.isEmpty ||
            viewedRideRequestIds.contains(id)) {
          return false;
        }

        final distanceKm = _pickupDistanceKm(
          current,
          asDouble(ride['pickup_latitude']),
          asDouble(ride['pickup_longitude']),
        );
        return distanceKm == null || distanceKm <= 10;
      }).toList();

      candidates.sort((a, b) {
        final aDistance = _pickupDistanceKm(
              current,
              asDouble(a['pickup_latitude']),
              asDouble(a['pickup_longitude']),
            ) ??
            double.infinity;
        final bDistance = _pickupDistanceKm(
              current,
              asDouble(b['pickup_latitude']),
              asDouble(b['pickup_longitude']),
            ) ??
            double.infinity;
        final distanceCompare = aDistance.compareTo(bDistance);
        if (distanceCompare != 0) return distanceCompare;

        final aTime =
            DateTime.tryParse(a['created_at']?.toString() ?? '') ??
                DateTime.fromMillisecondsSinceEpoch(0);
        final bTime =
            DateTime.tryParse(b['created_at']?.toString() ?? '') ??
                DateTime.fromMillisecondsSinceEpoch(0);
        return aTime.compareTo(bTime);
      });

      if (candidates.isNotEmpty) {
        _openDriverRequestPopup(candidates.first);
      } else if (driverApprovedWorkKeys.contains('parcel') ||
          driverApprovedWorkKeys.contains('market')) {
        final deliveries = await widget.service.availableDeliveries();
        if (!mounted || driverRequestPopupId != null ||
            driverDeliveryPopupId != null) return;
        for (final delivery in deliveries) {
          final id = delivery['id']?.toString();
          if (id != null && id.isNotEmpty &&
              expressPrimaryDriverMayReceiveDelivery(
                delivery, driverApprovedWorkKeys,
              ) &&
              !viewedDeliveryRequestIds.contains(_deliveryViewKey(delivery))) {
            _openDeliveryRequestPopup(delivery);
            break;
          }
        }
      }
    } catch (_) {
      // El refresco periódico volverá a consultar si la red falla.
    } finally {
      driverRequestQueueAdvancing = false;
    }
  }

  void _openRequestFromList(Map<String, dynamic> ride) {
    if (driverDeliveryPopupId != null) return;
    _openDriverRequestPopup(ride, automatic: false);
  }

  void _openDeliveryRequestPopup(
    Map<String, dynamic> delivery, {bool automatic = true}
  ) {
    final id = delivery['id']?.toString();
    if (automatic && id != null && id.isNotEmpty) {
      // Misma regla que Taxi: en segundo plano solo la tarjeta nativa señala.
      if (!_appInForeground) return;
      if (!_automaticPopupGateIds.add(id)) return;
      unawaited(() async {
        try {
          final native = await _floatingOffers.bridge.offerDisplayState(id);
          if (!mounted || !_appInForeground) return;
          if (native != null && native.isOverAt(DateTime.now().toUtc())) {
            viewedDeliveryRequestIds.add(id);
            return;
          }
          _presentDeliveryRequestPopup(
            delivery,
            automatic: true,
            nativeDeadline: native?.deadline,
          );
        } finally {
          _automaticPopupGateIds.remove(id);
        }
      }());
      return;
    }
    _presentDeliveryRequestPopup(delivery, automatic: automatic);
  }

  void _presentDeliveryRequestPopup(
    Map<String, dynamic> delivery, {
    required bool automatic,
    DateTime? nativeDeadline,
  }) {
    final id = delivery['id']?.toString();
    // Defense in depth: no restaurant courier popup in Express principal.
    if (!expressPrimaryDriverMayReceiveDelivery(
      delivery, driverApprovedWorkKeys,
    )) return;
    if (!mounted || id == null || id.isEmpty ||
        driverRequestPopupId != null || driverOfferPendingRideId != null ||
        driverDeliveryPopupId != null ||
        cachedData?.activeTrip != null || cachedData?.activeDelivery != null) {
      return;
    }
    viewedDeliveryRequestIds.add(_deliveryViewKey(delivery));
    // Pedido de restaurante uno a uno: la ventana dura el turno del servidor.
    final sequentialDelivery = delivery['dispatch_style'] == 'sequential';
    final turnDeadline = sequentialDelivery
        ? DateTime.tryParse(
                delivery['fixed_attempt_expires_at']?.toString() ?? '')
            ?.toUtc()
        : null;
    if (sequentialDelivery &&
        (turnDeadline == null ||
            !turnDeadline.isAfter(DateTime.now().toUtc()))) {
      return;
    }
    driverDeliveryPopupTimer?.cancel();
    var expiresAt = turnDeadline ??
        DateTime.now().toUtc()
            .add(const Duration(seconds: _driverOfferPopupSeconds));
    if (nativeDeadline != null && nativeDeadline.isBefore(expiresAt)) {
      expiresAt = nativeDeadline;
    }
    final isAutomatic = automatic || sequentialDelivery;
    final expires = isAutomatic ? expiresAt : null;
    final deliverySeconds = math.max(
      1,
      (expiresAt.difference(DateTime.now().toUtc()).inMilliseconds + 999) ~/ 1000,
    );
    setState(() {
      driverDeliveryPopupId = id;
      driverDeliveryPopupAutomatic = isAutomatic;
      driverDeliveryPopupExpiresAt = expires;
      driverDeliveryPopupRemaining = isAutomatic ? deliverySeconds : 0;
      driverPopupRoadRoute = const [];
    });
    _syncDriverFocusNavigation();
    unawaited(_loadDriverPopupRoadRoute(
      _asDriverRequest(delivery), id, delivery: true));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || driverDeliveryPopupId != id) return;
      final a = asDouble(delivery['pickup_latitude']);
      final b = asDouble(delivery['pickup_longitude']);
      final c = asDouble(delivery['dropoff_latitude']);
      final d = asDouble(delivery['dropoff_longitude']);
      if (a != null && b != null && c != null && d != null) {
        mapController.fitCamera(CameraFit.bounds(
          bounds: LatLngBounds.fromPoints([
            if (current != null) current!,
            LatLng(a,b), LatLng(c,d),
          ]),
          padding: const EdgeInsets.fromLTRB(34,94,34,340),
        ));
      }
    });
    if (!isAutomatic) return;
    startExpressAlertSound(durationSeconds: deliverySeconds);
    driverDeliveryPopupTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || driverDeliveryPopupId != id) {
        timer.cancel();
        return;
      }
      final remaining = math.max(0,
          (expires!.difference(DateTime.now().toUtc()).inMilliseconds + 999) ~/ 1000);
      if (remaining <= 0) {
        timer.cancel();
        _closeDriverDeliveryPopup(showNext: true);
        return;
      }
      if (driverDeliveryPopupRemaining != remaining) {
        setState(() => driverDeliveryPopupRemaining = remaining);
      }
    });
  }

  void _closeDriverDeliveryPopup({bool showNext = true}) {
    stopExpressAlertSound();
    driverDeliveryPopupTimer?.cancel();
    driverDeliveryPopupTimer = null;
    if (mounted) {
      setState(() {
        driverDeliveryPopupId = null;
        driverDeliveryPopupRemaining = 0;
        driverDeliveryPopupAutomatic = false;
        driverDeliveryPopupExpiresAt = null;
        driverPopupRoadRoute = const [];
      });
    }
    _syncDriverFocusNavigation();
    if (showNext && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refreshDriverHome();
      });
    }
  }

  Future<void> _acceptRideFromPopup(Map<String, dynamic> ride) async {
    _closeDriverRequestPopup(showNext: false);
    await _acceptRideAtPassengerFare(ride);
  }

  Future<void> _offerRideFromPopup(Map<String, dynamic> ride) async {
    _closeDriverRequestPopup(showNext: false);
    await _offerRide(ride);
  }

  Future<void> _showDriverRequests(
    List<Map<String, dynamic>> rides,
    List<Map<String, dynamic>> deliveries,
  ) async {
    final categories = <String>[
      for (final key in const ['ride', 'parcel', 'market'])
        if (driverApprovedWorkKeys.contains(key)) key,
    ];
    if (categories.isEmpty) return;
    // All approved jobs share one queue; permission checks stay in the backend.
    var requestAddressHydrationStarted = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(builder: (sheetContext, setSheetState) {
        final dark = _riderHomeDark(sheetContext);
        final surface = _riderSurface(sheetContext);
        final softSurface = _riderSoftSurface(sheetContext);
        final border = _riderBorder(sheetContext);
        final textColor = _riderText(sheetContext);
        final muted = _riderMuted(sheetContext);
        final visibleRequests = <Map<String, dynamic>>[
          if (categories.contains('ride'))
            ...rides.where((ride) => ride['service_mode'] != 'parcel'),
          if (categories.contains('parcel'))
            ...rides.where((ride) => ride['service_mode'] == 'parcel'),
          if (categories.contains('parcel'))
            ..._deliveryItemsFor(deliveries, 'parcel'),
          if (categories.contains('market'))
            ..._deliveryItemsFor(deliveries, 'market'),
        ];
        if (!requestAddressHydrationStarted) {
          requestAddressHydrationStarted = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!sheetContext.mounted) return;
            unawaited(() async {
              // Requests can have placeholder labels saved when reverse
              // geocoding was temporarily unavailable during creation. Resolve
              // those labels for the active queue as we already do for the
              // popup and assigned trip screens.
              for (final request in visibleRequests) {
                if (!sheetContext.mounted) break;
                await _hydrateDriverRideAddresses(request);
              }
              if (sheetContext.mounted) setSheetState(() {});
            }());
          });
        }
        return SafeArea(
          top: false,
          child: Container(
            height: MediaQuery.sizeOf(sheetContext).height * .72,
            decoration: BoxDecoration(
              color: surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(26),
              ),
            ),
            child: Column(
              children: [
                const SizedBox(height: 9),
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xFF4A4A4A)
                        : const Color(0xFFD0D5DD),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 10, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Solicitudes activas',
                          style: TextStyle(
                            color: textColor,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: expressBlue,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          visibleRequests.length.toString(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: Icon(Icons.close_rounded, color: textColor),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: border),
                Expanded(
                  child: visibleRequests.isEmpty
                      ? Center(
                          child: Text(
                            'No hay solicitudes activas.',
                            style: TextStyle(
                              color: muted,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(14),
                          itemCount: visibleRequests.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, index) {
                            final ride = visibleRequests[index];
                             final isDelivery = ride['_express_delivery'] == true;
                            final isParcel = ride['service_mode'] == 'parcel';
                            final pickup = _expressDriverRouteLabel(
                              ride,
                              addressKey: 'pickup_address',
                              latitudeKey: 'pickup_latitude',
                              longitudeKey: 'pickup_longitude',
                              fallback: 'Resolviendo ubicación…',
                            );
                            final destination = _expressDriverRouteLabel(
                              ride,
                              addressKey: 'destination_address',
                              latitudeKey: 'destination_latitude',
                              longitudeKey: 'destination_longitude',
                              fallback: 'Resolviendo ubicación…',
                            );
                            final amount =
                                asDouble(ride['proposed_fare']) ?? 0;
                            final distance = _pickupDistanceKm(
                              current,
                              asDouble(ride['pickup_latitude']),
                              asDouble(ride['pickup_longitude']),
                            );
                            final distanceLabel = distance == null
                                ? ''
                                : distance < 1
                                    ? (distance * 1000).round().toString() +
                                        ' m'
                                    : distance.toStringAsFixed(1) + ' km';
                            final tripDistance =
                                asDouble(ride['route_distance_km']);
                            final duration =
                                asDouble(ride['route_duration_minutes'])
                                    ?.round();
                            final category = isParcel ? 'Envíos'
                                : _rideCategoryLabel(ride['category']?.toString());
                            final payment =
                                ride['payment_method']?.toString();

                            Widget metaChip(IconData icon, String label) {
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: dark
                                      ? const Color(0xFF292929)
                                      : const Color(0xFFF2F4F7),
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(color: border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(icon, size: 12, color: muted),
                                    const SizedBox(width: 4),
                                    Text(
                                      label,
                                      style: TextStyle(
                                        color: textColor,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }

                            return Material(
                              color: softSurface,
                              borderRadius: BorderRadius.circular(18),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () {
                                  Navigator.pop(sheetContext);
                                  WidgetsBinding.instance
                                      .addPostFrameCallback((_) {
                                    if (mounted) {
                                      if (isDelivery) {
                                         _openDeliveryRequestPopup(
                                           ride,
                                           automatic: false,
                                         );
                                       } else {
                                         _openRequestFromList(ride);
                                       }
                                    }
                                  });
                                },
                                child: Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(12, 11, 10, 11),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Container(
                                        width: 42,
                                        height: 42,
                                        decoration: BoxDecoration(
                                          color: dark
                                              ? const Color(0xFF17315E)
                                              : const Color(0xFFEAF2FF),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          isDelivery || isParcel
                                               ? Icons.local_shipping_rounded
                                               : Icons.local_taxi_rounded,
                                          color: dark
                                              ? const Color(0xFF79A8FF)
                                              : expressBlue,
                                          size: 23,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.end,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    distanceLabel.isEmpty
                                                        ? category
                                                        : '~' +
                                                            distanceLabel +
                                                            ' al origen',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: muted,
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  _rideMoney(
                                                    amount,
                                                    ride['currency'],
                                                  ),
                                                  style: TextStyle(
                                                    color: dark
                                                        ? const Color(
                                                            0xFF79A8FF)
                                                        : expressBlue,
                                                    fontSize: 19,
                                                    height: 1,
                                                    fontWeight:
                                                        FontWeight.w900,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Row(
                                              children: [
                                                Icon(
                                                  Icons.trip_origin_rounded,
                                                  size: 13,
                                                  color: muted,
                                                ),
                                                const SizedBox(width: 5),
                                                Expanded(
                                                  child: Text(
                                                    pickup,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: textColor,
                                                      fontSize: 13.5,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Row(
                                              children: [
                                                Icon(
                                                  Icons.location_on_rounded,
                                                  size: 14,
                                                  color: muted,
                                                ),
                                                const SizedBox(width: 4),
                                                Expanded(
                                                  child: Text(
                                                    destination,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: muted,
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 5,
                                              children: [
                                                metaChip(
                                                  Icons.category_outlined,
                                                  category,
                                                ),
                                                if (tripDistance != null)
                                                  metaChip(
                                                    Icons.route_outlined,
                                                    tripDistance
                                                            .toStringAsFixed(1) +
                                                        ' km',
                                                  ),
                                                if (duration != null)
                                                  metaChip(
                                                    Icons.schedule_rounded,
                                                    duration.toString() +
                                                        ' min',
                                                  ),
                                                if (payment != null)
                                                  metaChip(
                                                    Icons.payments_outlined,
                                                    payment == 'wallet'
                                                        ? 'Billetera · no cobrar'
                                                        : (asDouble(ride['wallet_apply_amount']) ?? 0) > 0
                                                            ? 'Mixto · cobras ' +
                                                                _rideMoney(
                                                                  (asDouble(ride['proposed_fare']) ?? 0) -
                                                                      (asDouble(ride['wallet_apply_amount']) ?? 0),
                                                                  ride['currency'],
                                                                )
                                                            : _paymentLabel(payment),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        color: muted,
                                        size: 24,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  void _onConnectivityChanged() {
    // Al recuperar la conexión se sincroniza una sola vez, sin duplicar lecturas.
    if (!mounted || !ExpressConnectivityMonitor.instance.isOnline) return;
    _refreshDriverHome();
  }

  @override
  void dispose() {
    ExpressMapProvider.vectorMapEnabled.removeListener(_onMapStyleChanged);
    ExpressMapProvider.vectorMapFailed.removeListener(_onMapStyleChanged);
    ExpressConnectivityMonitor.instance.removeListener(_onConnectivityChanged);
    timer?.cancel();
    _driverFloatingBarValidityTimer?.cancel();
    _driverEmergencyRefreshTimer?.cancel();
    _driverSubscriptionWatchTimer?.cancel();
    _queuedOfferTimer?.cancel();
    _driverNavSwitchTimer?.cancel();
    _cameraAnim?.cancel();
    driverRequestPopupTimer?.cancel();
    driverDeliveryPopupTimer?.cancel();
    driverOfferPendingTimer?.cancel();
    driverHeatTimer?.cancel();
    positionSubscription?.cancel();
    driverForegroundPushSubscription?.cancel();
    driverCompassSubscription?.cancel();
    driverCompass.dispose();
    driverRideRequestsChannel?.unsubscribe();
    driverDeliveriesChannel?.unsubscribe();
    driverNotificationsChannel?.unsubscribe();
    driverZoneServicesChannel?.unsubscribe();
    WidgetsBinding.instance.removeObserver(this);
    driverFloatingOfferFocus.removeListener(_onFloatingOfferFocus);
    driverNotificationOfferFocus.removeListener(_onNotificationOfferFocus);
    driverNotificationOfferFocus.value = null;
    _pendingFloatingFocusId = null;
    _pendingFloatingFocusAt = null;
    _pendingFloatingIntent = null;
    driverFloatingOfferFocus.value = null;
    unawaited(_floatingOffers.close());
    _floatingOffers.bridge.dispose();
    driverPosition.removeListener(_onDriverPositionForNav);
    driverNav.removeListener(_onDriverNavChanged);
    driverNav.dispose();
    driverHeadingResumeTimer?.cancel();
    _cameraAnim?.cancel();
    driverMapRotation.dispose();
    driverPosition.dispose();
    mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_DriverStateData>(
      future: driverFuture,
      builder: (context, snapshot) {
        final data = snapshot.data ?? cachedData;
        // Banner a pantalla completa al entrar el conductor (una vez por entrada).
        if (!_entryAdChecked &&
            data != null &&
            data.profile['approval_status'] == 'approved' &&
            data.activeTrip == null &&
            data.activeDelivery == null &&
            shouldShowDriverEntryAd(
              nativeActionPending: _nativeActionResolving ||
                  isConsumingNativeAction(_pendingFloatingIntent?.action),
              guardActive: _acceptGuard.isActive(DateTime.now().toUtc()),
              hasActiveService: false,
            )) {
          _entryAdChecked = true;
          final entryZone = data.profile['zone_id']?.toString();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            unawaited(showPassengerPopupAds(
              context,
              service: widget.service,
              zoneId: entryZone,
              placement: 'popup_driver',
              driver: true,
            ));
          });
        }
        final markers = <Marker>[];
        final showHeat = data?.activeTrip == null && data?.activeDelivery == null;
        final heatCircles = showHeat ? driverHeatCircles : const <CircleMarker>[];
        final heatMarkers = showHeat ? driverHeatMarkers : const <Marker>[];

        Map<String, dynamic>? driverPopupRide;
        if (driverRequestPopupId != null && data != null) {
          for (final ride in data.rides) {
            if (ride['id']?.toString() == driverRequestPopupId) {
              driverPopupRide = ride;
              break;
            }
          }
          if (driverPopupRide == null &&
              queuedOfferRide != null &&
              queuedOfferRide!['id']?.toString() == driverRequestPopupId) {
            driverPopupRide = queuedOfferRide;
          }
        }

        Map<String, dynamic>? driverPopupDelivery;
        if (driverDeliveryPopupId != null && data != null) {
          for (final delivery in data.deliveries) {
            if (delivery['id']?.toString() == driverDeliveryPopupId) {
              driverPopupDelivery = delivery;
              break;
            }
          }
        }

        final driverPopupJob = driverPopupRide ??
            (driverPopupDelivery == null ? null : _asDriverRequest(driverPopupDelivery));

        LatLng? popupPickup;
        LatLng? popupDestination;
        if (driverPopupJob != null) {
          final pickupLat = asDouble(driverPopupJob['pickup_latitude']);
          final pickupLng = asDouble(driverPopupJob['pickup_longitude']);
          final destinationLat =
              asDouble(driverPopupJob['destination_latitude']);
          final destinationLng =
              asDouble(driverPopupJob['destination_longitude']);
          if (pickupLat != null && pickupLng != null) {
            popupPickup = LatLng(pickupLat, pickupLng);
          }
          if (destinationLat != null && destinationLng != null) {
            popupDestination = LatLng(destinationLat, destinationLng);
          }
        }

        if (driverPopupJob != null) {
          if (popupPickup != null) {
            final restaurantJob = driverPopupJob['marketplace_order_id'] != null;
            markers.add(
              mapPointMarker(
                point: popupPickup,
                width: 46,
                height: 46,
                color: expressBlue,
                label: restaurantJob ? null : 'A',
                icon: restaurantJob ? Icons.storefront_rounded : null,
                classic: const _RoutePointMapPin(
                  label: 'A',
                  background: expressBlue,
                ),
              ),
            );
          }
          if (popupDestination != null) {
            markers.add(
              mapPointMarker(
                point: popupDestination,
                width: 46,
                height: 46,
                color: const Color(0xFF12B76A),
                label: 'B',
                classic: const _RoutePointMapPin(
                  label: 'B',
                  background: Color(0xFF12B76A),
                ),
              ),
            );
          }
        }

        LatLng? activeTripTarget;
        bool activeTripBeforePickup = false;
        String? activeTripStatus;
        if (driverPopupRide == null && data?.activeTrip != null) {
          final trip = data!.activeTrip!;
          activeTripStatus = trip['status']?.toString() ?? 'driver_assigned';
          final ride = trip['ride_requests'] is Map
              ? Map<String, dynamic>.from(trip['ride_requests'] as Map)
              : <String, dynamic>{};
          final pickupLat = asDouble(ride['pickup_latitude']);
          final pickupLng = asDouble(ride['pickup_longitude']);
          final destinationLat = asDouble(ride['destination_latitude']);
          final destinationLng = asDouble(ride['destination_longitude']);

          activeTripBeforePickup = activeTripStatus == 'driver_assigned' ||
              activeTripStatus == 'driver_arriving';
          final inTrip =
              activeTripStatus == 'in_progress' || activeTripStatus == 'emergency';

          if (activeTripBeforePickup &&
              pickupLat != null &&
              pickupLng != null) {
            activeTripTarget = LatLng(pickupLat, pickupLng);
          } else if (inTrip &&
              destinationLat != null &&
              destinationLng != null) {
            activeTripTarget = LatLng(destinationLat, destinationLng);
          }

          if (activeTripTarget != null) {
            markers.add(
              mapPointMarker(
                point: activeTripTarget,
                width: 50,
                height: 50,
                color: activeTripBeforePickup
                    ? expressBlue
                    : const Color(0xFF12B76A),
                label: activeTripBeforePickup ? 'A' : 'B',
                stick: true,
                classic: _MapPin(
                  icon: activeTripBeforePickup
                      ? Icons.trip_origin_rounded
                      : Icons.location_on_rounded,
                  dark: true,
                ),
              ),
            );

            if (current != null) {
              // Raya azul del viaje (de mi ubicación al punto A o B), también sin Navegar.
              _refreshDriverActiveRoadRoute(
                trip['id'].toString(),
                activeTripStatus,
                current!,
                activeTripTarget,
              );
              final stageKey =
                  trip['id'].toString() + ':' + activeTripStatus.toString();
              if (driverMapTripStageKey != stageKey) {
                driverMapTripStageKey = stageKey;
                final origin = current!;
                // Cambio de etapa: la cámara vuelve a seguir al vehículo (ya no
                // encuadra los dos puntos; el destino se ve por la ruta dibujada).
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  driverMapUserMovedAt = null;
                  driverLastCameraAt = DateTime.now();
                  _followDriverCamera(origin,
                      zoom: DriverHeadingCamera.drivingZoom);
                });
              }
            }
          } else {
            driverMapTripStageKey = null;
            driverActiveRoadRouteKey = null;
            driverActiveRoadRoute = const [];
          }
        } else if (driverPopupRide == null && data?.activeDelivery != null) {
          // Pedido de restaurante / envío aceptado: mismo mapa que un viaje
          // (punto A = local o retiro, punto B = cliente) y ruta azul.
          final delivery = data!.activeDelivery!;
          activeTripStatus = delivery['status']?.toString() ?? 'accepted';
          activeTripBeforePickup = activeTripStatus == 'accepted';
          final lat = asDouble(delivery[
              activeTripBeforePickup ? 'pickup_latitude' : 'dropoff_latitude']);
          final lng = asDouble(delivery[
              activeTripBeforePickup ? 'pickup_longitude' : 'dropoff_longitude']);
          if (lat != null && lng != null) {
            activeTripTarget = LatLng(lat, lng);
            final restaurant = _isRestaurantDelivery(delivery);
            markers.add(
              mapPointMarker(
                point: activeTripTarget,
                width: 50,
                height: 50,
                color: activeTripBeforePickup
                    ? expressBlue
                    : const Color(0xFF12B76A),
                label: (activeTripBeforePickup && restaurant)
                    ? null
                    : (activeTripBeforePickup ? 'A' : 'B'),
                icon: (activeTripBeforePickup && restaurant)
                    ? Icons.storefront_rounded
                    : null,
                stick: true,
                classic: _MapPin(
                  icon: activeTripBeforePickup
                      ? Icons.trip_origin_rounded
                      : Icons.location_on_rounded,
                  dark: true,
                ),
              ),
            );
            // Pedido de restaurante antes de entregar: el cliente se ve en gris
            // y su tramo desde el local queda dibujado (como en la maqueta).
            final dropLat = asDouble(delivery['dropoff_latitude']);
            final dropLng = asDouble(delivery['dropoff_longitude']);
            if (restaurant &&
                activeTripBeforePickup &&
                dropLat != null &&
                dropLng != null) {
              final drop = LatLng(dropLat, dropLng);
              markers.add(
                mapPointMarker(
                  point: drop,
                  width: 46,
                  height: 46,
                  color: const Color(0xFF3A476A),
                  icon: Icons.location_on_rounded,
                  classic: const _MapPin(
                      icon: Icons.location_on_rounded, dark: true),
                ),
              );
              _refreshRestaurantLeg(delivery['id'].toString(), activeTripTarget, drop);
            }
            if (current != null) {
              _refreshDriverActiveRoadRoute(
                'delivery-' + delivery['id'].toString(),
                activeTripStatus,
                current!,
                activeTripTarget,
              );
              final stageKey = 'delivery-' +
                  delivery['id'].toString() +
                  ':' +
                  activeTripStatus.toString();
              if (driverMapTripStageKey != stageKey) {
                driverMapTripStageKey = stageKey;
                final origin = current!;
                // Cambio de etapa: la cámara vuelve a seguir al vehículo (ya no
                // encuadra los dos puntos; el destino se ve por la ruta dibujada).
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  driverMapUserMovedAt = null;
                  driverLastCameraAt = DateTime.now();
                  _followDriverCamera(origin,
                      zoom: DriverHeadingCamera.drivingZoom);
                });
              }
            }
          }
        }

        final hasActiveDriverService =
            data?.activeTrip != null || data?.activeDelivery != null;
        final hasPendingDriverRating = data?.pendingRating != null;
        if (driverNav.active && !driverNavStarting) {
          final navKey = _driverNavJob(data)?.key;
          // Llegué al punto A (o cambió el destino a B): la navegación se cierra y
          // el mapa vuelve a mostrar solo mi ubicación y el punto, sin ruta azul.
          // La ruta azul solo vuelve cuando el conductor toca Navegar otra vez.
          if (navKey == null || navKey != driverNav.targetKey) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) driverNav.stop();
            });
          }
        }

        return Scaffold(
          body: Stack(
            children: [
              // Hijo no posicionado que ocupa el cuerpo: sin él, el Stack
              // queda sin tamaño cuando aparece la oferta (popup) y la
              // pantalla se vuelve blanca.
              const SizedBox.expand(),
              if (driverVectorMapTest)
                Positioned.fill(
                  key: const ValueKey('driver-vector-basemap'),
                  child: ColoredBox(
                    color: _riderHomeDark(context)
                        ? const Color(0xFF17233A)
                        : const Color(0xFFF2EFE9),
                    child: ExpressVectorBasemap(
                      controller: driverVectorMap,
                      token: ExpressMapProvider.publicTokenForVectorMap,
                      dark: _riderHomeDark(context),
                      latitude: (current ?? expressFallback).latitude,
                      longitude: (current ?? expressFallback).longitude,
                      zoom: current == null ? 13 : 15,
                      onLoaded: (ms) {
                        if (mounted) setState(() => driverVectorMapMs = ms);
                      },
                      // Si el vectorial no carga, se cae al raster en vez de
                      // quedar en blanco.
                      onFailed: () {
                        ExpressMapProvider.noteVectorMapFailed();
                        if (mounted) {
                          setState(() => driverVectorMapTest = false);
                        }
                      },
                    ),
                  ),
                ),
              Positioned.fill(
                // Llave fija: al activar o quitar el mapa vectorial el
                // FlutterMap no se recrea.
                key: const ValueKey('driver-flutter-map'),
                child: FlutterMap(
                  mapController: mapController,
                  options: MapOptions(
                    minZoom: 9,
                    backgroundColor: driverVectorMapTest
                        ? Colors.transparent
                        : ExpressMapProvider.mapBackground(
                            _riderHomeDark(context)),
                    initialCenter: current ?? expressFallback,
                    initialZoom: current == null ? 13 : 15,
                    onPositionChanged: (camera, hasGesture) {
                      if (driverVectorMapTest) {
                        driverVectorMap.move(camera.center.latitude,
                            camera.center.longitude, camera.zoom,
                            rotation: camera.rotation);
                      }
                      if (driverMapRotation.value != camera.rotation) {
                        driverMapRotation.value = camera.rotation;
                      }
                      if (hasGesture) {
                        driverMapUserMovedAt = DateTime.now();
                        _scheduleDriverFollowResume();
                      }
                      if ((camera.zoom - driverMapZoom).abs() < .15) return;
                      setState(() => driverMapZoom = camera.zoom);
                    },
                  ),
                  children: [
                    if (!driverVectorMapTest) _expressMapTileLayer(context),
                    if (driverPopupJob == null && heatCircles.isNotEmpty)
                      CircleLayer(circles: heatCircles),
                    if (driverPopupJob == null && heatMarkers.isNotEmpty)
                      MarkerLayer(markers: heatMarkers, rotate: true),
                    if (driverPopupJob != null)
                      PolylineLayer(
                        polylines: [
                          if (driverPopupRoadRoute.length > 1 &&
                              driverPopupJob['marketplace_order_id'] != null &&
                              driverPopupRouteSplit > 1 &&
                              driverPopupRouteSplit < driverPopupRoadRoute.length) ...[
                            Polyline(
                              points: driverPopupRoadRoute
                                  .sublist(0, driverPopupRouteSplit),
                              strokeWidth: 5,
                              color: expressBlue,
                            ),
                            Polyline(
                              points: driverPopupRoadRoute
                                  .sublist(driverPopupRouteSplit - 1),
                              strokeWidth: 5,
                              color: const Color(0xFF12B76A),
                            ),
                          ] else if (driverPopupRoadRoute.length > 1)
                            Polyline(
                              points: driverPopupRoadRoute,
                              strokeWidth: 5,
                              color: expressBlue,
                            )
                        ],
                      ),
                    if (driverPopupJob == null &&
                        _isRestaurantDelivery(data?.activeDelivery) &&
                        data?.activeDelivery?['status'] == 'accepted' &&
                        !driverNav.active &&
                        restaurantLegRoute.length >= 2)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: restaurantLegRoute,
                            strokeWidth: 4,
                            color: const Color(0xFF6F7FA8),
                          ),
                        ],
                      ),
                    if (driverPopupJob == null &&
                        activeTripTarget != null &&
                        !driverNav.active &&
                        driverActiveRoadRoute.length >= 2)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: driverActiveRoadRoute,
                            strokeWidth: 5,
                            color: expressBlue,
                          ),
                        ],
                      ),
                    ListenableBuilder(
                      listenable: driverNav,
                      builder: (context, _) {
                        final navRoute = driverNav.route;
                        if (!driverNav.active || navRoute == null) {
                          return const SizedBox.shrink();
                        }
                        // Solo se pinta lo que falta: la franja ya recorrida no queda atrás del conductor.
                        if (!identical(driverNavTrimRoute, navRoute)) {
                          driverNavTrimRoute = navRoute;
                          driverNavTrimIndex = 0;
                        }
                        return ValueListenableBuilder<LatLng?>(
                          valueListenable: driverPosition,
                          builder: (context, point, _) {
                            var ahead = navRoute.points;
                            if (point != null) {
                              final trimmed = routeAhead(
                                navRoute.points,
                                point,
                                fromIndex: driverNavTrimIndex,
                              );
                              ahead = trimmed.points;
                              driverNavTrimIndex = trimmed.index;
                            }
                            return PolylineLayer(
                              polylines: [
                                if (driverNav.overview &&
                                    driverNav.altRoute.length > 1)
                                  Polyline(
                                    points: driverNav.altRoute,
                                    strokeWidth: 7,
                                    color: const Color(0xFF8E98AA),
                                  ),
                                Polyline(
                                  points: ahead,
                                  strokeWidth: 12,
                                  color: Colors.white,
                                ),
                                Polyline(
                                  points: ahead,
                                  strokeWidth: 8,
                                  color: expressBlue,
                                ),
                              ],
                            );
                          },
                        );
                      },
                    ),
                    ValueListenableBuilder<LatLng?>(
                      valueListenable: driverPosition,
                      builder: (context, point, _) => ValueListenableBuilder<double?>(
                      valueListenable: driverCompass,
                      builder: (context, compass, __) =>
                          ValueListenableBuilder<double>(
                      valueListenable: driverMapRotation,
                      builder: (context, mapRotation, ___) {
                        if (point == null) return const SizedBox.shrink();
                        // El marcador se mantiene derecho en pantalla
                        // (rotate: true) y el rumbo se le suma la rotación del
                        // mapa una sola vez: con rumbo arriba apunta arriba.
                        final course = driverMapHeading.hasCourse
                            ? DriverHeadingCamera.normalize(
                                driverMapHeading.degrees + mapRotation)
                            : null;
                        return MarkerLayer(
                          rotate: true,
                          markers: [
                            // El conductor se ve como punto azul con franja hacia
                            // donde mira (brújula; si no hay, el rumbo del GPS).
                            if (driverNav.active)
                              driverNavArrowMarker(
                                point: point,
                                degrees: course ??
                                    DriverHeadingCamera.normalize(
                                        (compass ?? 0) + mapRotation),
                              )
                            else
                              mapMeDotMarker(
                                point: point,
                                headingDegrees: course ??
                                    (compass == null
                                        ? null
                                        : DriverHeadingCamera.normalize(
                                            compass + mapRotation)),
                              ),
                          ],
                        );
                      },
                      ),
                      ),
                    ),
                    if (markers.isNotEmpty)
                      MarkerLayer(markers: markers, rotate: true),
                    const ExpressMapAttribution(),
                  ],
                ),
              ),
              if (driverVectorMapTest)
                Positioned(
                  left: 12,
                  bottom: 12,
                  child: SafeArea(
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .72),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          driverVectorMapMs == null
                              ? 'Mapa vectorial (prueba) · cargando…'
                              : 'Mapa vectorial (prueba) · listo en '
                                  '${(driverVectorMapMs! / 1000).toStringAsFixed(1)} s',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: 2,
                left: 10,
                right: 10,
                child: SafeArea(
                  bottom: false,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth;
                      // Stable independent slots: a status change, first-load
                      // placeholder or a larger earning never shifts center.
                      final statusWidth = width < 380 ? 100.0
                          : width < 520 ? 112.0 : 150.0;
                      final earningsWidth = math.min(
                        width < 520 ? 178.0 : 258.0,
                        math.max(110.0, width - 2 * (statusWidth + 8.0)),
                      );
                      // Con el detalle de una solicitud abierto, menú y "En línea"
                      // se ocultan para que la cabecera de la solicitud quede arriba.
                      // Also while an offer waits for the passenger (oferta enviada).
                      if (driverRequestPopupId != null ||
                          driverOfferPendingRideId != null ||
                          driverNav.active) {
                        return const SizedBox.shrink();
                      }
                      final showMotoMode = _motoModeVisible &&
                          data != null &&
                          data.profile['online_status'] == 'online';
                      // El botón Tutoriales cuelga en top 64 (alto ~56). La caja
                      // debe contenerlo entero: fuera de sus límites el Stack no
                      // recibe toques y, desconectado (alto 72), no respondía.
                      final showTutorialsFab =
                          !hasActiveDriverService && driverPopupJob == null;
                      return SizedBox(
                        height: math.max(showMotoMode ? 108.0 : 72.0,
                            showTutorialsFab ? 124.0 : 0.0),
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.topCenter,
                          children: [
                            if (showMotoMode)
                              Positioned(
                                top: 64,
                                left: 0,
                                child: _MotoModePill(
                                  comfort: motoModeStatus['mode'] == 'comfort',
                                  blocked: motoModeStatus['blocked'] == true,
                                  suspended: motoModeStatus['suspended'] == true,
                                  onTap: _onMotoModePillTap,
                                ),
                              ),
                            if (showMotoMode &&
                                motoModeEndedBannerUntil != null &&
                                DateTime.now().isBefore(motoModeEndedBannerUntil!))
                              Positioned(
                                top: 100,
                                left: 0,
                                right: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xF2161616),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Text(
                                    'Terminó el horario de Moto Plus. Sigues en '
                                    'línea como Moto Express. Mañana desde las '
                                    '6:00 puedes volver a Plus.',
                                    style: TextStyle(
                                        color: Colors.white, fontSize: 12),
                                  ),
                                ),
                              ),
                            Align(
                              alignment: Alignment.topLeft,
                              child: _CircleButton(
                                icon: Icons.menu_rounded,
                                onPressed: _showDriverMenu,
                                enabled: !hasActiveDriverService,
                              ),
                            ),
                            if (showTutorialsFab)
                              Positioned(
                                right: 0,
                                top: 64,
                                child: DriverTutorialsFab(service: widget.service),
                              ),
                            // Only the idle driver's main map shows earnings.
                            // Hide it during rides, deliveries and incoming offers.
                            if (!hasActiveDriverService && driverPopupJob == null)
                              Align(
                                alignment: Alignment.topCenter,
                                child: SizedBox(
                                  width: earningsWidth,
                                  child: _DriverDailyEarningsBadge(
                                    service: widget.service,
                                    onDetails: widget.onEarnings,
                                  ),
                                ),
                              ),
                            Align(
                              alignment: Alignment.topRight,
                              child: SizedBox(
                                width: statusWidth,
                                height: 50,
                                child: data == null
                                    ? Center(child: Material(
                                        color: const Color(0xFF22252D),
                                        borderRadius:
                                            BorderRadius.circular(30),
                                        child: const Padding(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 12),
                                          child: Text(
                                            'Verificando…',
                                            maxLines: 1,
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 11),
                                          ),
                                        ),
                                      ))
                                    : FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.topRight,
                                        child: _OnlineBadge(
                                          approved: data.profile[
                                              'approval_status'] == 'approved',
                                          // Con un servicio activo el servidor deja
                                          // al conductor en 'busy': sigue conectado.
                                          // El botón ya está bloqueado (locked), así
                                          // que el color verde no cambia.
                                          online: hasActiveDriverService
                                              ? (data.profile['online_status']
                                                      == 'online' ||
                                                  data.profile['online_status']
                                                      == 'busy')
                                              : data.profile['online_status']
                                                  == 'online',
                                          busy: busy,
                                          locked: hasActiveDriverService,
                                          onPressed: () =>
                                              _toggleOnline(data.profile),
                                        ),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
              if (driverNav.active)
                Positioned(
                  top: MediaQuery.paddingOf(context).top + 8,
                  left: 10,
                  right: 10,
                  child: KeyedSubtree(
                    key: DriverTourKeys.banner,
                    child: DriverNavOverlay(controller: driverNav),
                  ),
                ),
              if (driverPopupRide != null)
                Positioned.fill(
                  child: _DriverRequestPopup(
                    ride: driverPopupRide,
                    current: current,
                    remainingSeconds: driverRequestPopupRemaining,
                    automatic: driverRequestPopupAutomatic,
                    windowDeadline: driverRequestPopupExpiresAt,
                    onClose: () {
                      // Precio fijo uno a uno: rechazar pasa el viaje al siguiente conductor.
                      if (driverPopupRide!['dispatch_style'] == 'sequential') {
                        unawaited(widget.service
                            .declineFixedDispatch(
                                driverPopupRide['id'].toString())
                            .catchError((Object _) {}));
                        _dropUnavailableRide(
                            driverPopupRide['id']?.toString() ?? '');
                      }
                      _closeDriverRequestPopup(
                        showNext: driverRequestPopupAutomatic,
                      );
                    },
                    onOffer: () =>
                        _offerRideFromPopup(driverPopupRide!),
                    onQuickOffer: (amount) =>
                        _quickOfferRide(driverPopupRide!, amount),
                    onAccept: () =>
                        _acceptRideFromPopup(driverPopupRide!),
                    // Precio fijo: al terminar el turno la ventana se cierra sola,
                    // aunque se haya abierto sin el temporizador automático.
                    onExpired: driverPopupRide['dispatch_style'] == 'sequential'
                        ? () {
                            final expiredId =
                                driverPopupRide!['id']?.toString() ?? '';
                            if (driverRequestPopupId != expiredId) return;
                            _dropUnavailableRide(expiredId);
                            _closeDriverRequestPopup(showNext: true);
                          }
                        : null,
                  ),
                ),
              if (driverPopupDelivery != null)
                Positioned.fill(
                  child: _DriverRequestPopup(
                    ride: _asDriverRequest(driverPopupDelivery),
                    current: current,
                    automatic: driverDeliveryPopupAutomatic,
                    remainingSeconds: driverDeliveryPopupRemaining,
                    windowDeadline: driverDeliveryPopupExpiresAt,
                    onClose: () {
                      // Precio fijo uno a uno: rechazar pasa el pedido al siguiente repartidor.
                      if (driverPopupDelivery!['dispatch_style'] == 'sequential') {
                        unawaited(widget.service
                            .declineDeliveryFixedDispatch(
                                driverPopupDelivery['id'].toString())
                            .catchError((Object _) {}));
                      }
                      _closeDriverDeliveryPopup(
                        showNext: driverDeliveryPopupAutomatic,
                      );
                    },
                    onAccept: () => _submitDriverDeliveryOffer(
                      driverPopupDelivery!, asDouble(
                        driverPopupDelivery['proposed_fare']) ?? 0,
                    ),
                    onQuickOffer: (amount) =>
                        _submitDriverDeliveryOffer(driverPopupDelivery!, amount),
                    onOffer: () => _customDeliveryOffer(driverPopupDelivery!),
                  ),
                ),
              if (driverPopupRide == null && driverPopupDelivery == null)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: _MeasureSize(
                    enabled: true,
                    onChange: (size) => _onDriverPanelResized(size.height),
                    child: KeyedSubtree(
                      key: DriverTourKeys.panel,
                      child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 14, right: 14, bottom: 8),
                        child: ListenableBuilder(
                          listenable: driverNav,
                          builder: (context, _) {
                            final navJob = _driverNavJob(data);
                            final showNavigate = driverInAppNavigationEnabled &&
                                !driverNav.active &&
                                navJob != null;
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                if (showNavigate)
                                  DriverNavFloatingButton(
                                    busy: driverNavStarting,
                                    onTap: () => unawaited(_startDriverNavigation(navJob)),
                                  )
                                else if (driverNav.active)
                                  KeyedSubtree(
                                    key: DriverTourKeys.voice,
                                    child: _CircleButton(
                                      icon: driverNav.muted
                                          ? Icons.volume_off_rounded
                                          : Icons.volume_up_rounded,
                                      onPressed: driverNav.toggleMute,
                                    ),
                                  ),
                                // Aviso de lluvia: abajo, al lado del botón de centrar el mapa.
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: RainNoticeBanner(
                                      position: current,
                                      driver: true,
                                      margin: const EdgeInsets.symmetric(horizontal: 8),
                                    ),
                                  ),
                                ),
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (driverNav.active) ...[
                                      KeyedSubtree(
                                        key: DriverTourKeys.route,
                                        child: _CircleButton(
                                          icon: driverNav.overview
                                              ? Icons.navigation_rounded
                                              : Icons.alt_route_rounded,
                                          onPressed: driverNav.toggleOverview,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                    ],
                                    _DriverCompassButton(
                                      rotation: driverMapRotation,
                                      headingUp: _driverHeadingUpPref,
                                      onPressed: _toggleDriverHeadingUp,
                                    ),
                                    const SizedBox(height: 10),
                                    KeyedSubtree(
                                      key: DriverTourKeys.locate,
                                      child: _CircleButton(
                                      icon: Icons.my_location_rounded,
                                      onPressed: () async {
                                        driverFollowLocation = true;
                                        driverHeadingResumeTimer?.cancel();
                                        if (driverNav.active) {
                                          driverNav.setOverview(false);
                                          driverMapUserMovedAt = null;
                                          _onDriverNavChanged();
                                          return;
                                        }
                                        await _locate(recenter: true);
                                      },
                                    ),
                                    ),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.bottomCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height *
                            (hasActiveDriverService
                                ? .64
                                : hasPendingDriverRating
                                    ? .62
                                    : .78),
                      ),
                      child: Builder(
                        builder: (context) {
                          if (snapshot.connectionState ==
                                  ConnectionState.waiting &&
                              data == null) {
                            return _PanelShell(
                              controller: null,
                              children: const [
                                ExpressSkeleton.inline(ExpressSkeletonKind.list, count: 3),
                              ],
                            );
                          }
                          if (snapshot.hasError || data == null) {
                            return _PanelShell(
                              controller: null,
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  size: 42,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  snapshot.error?.toString() ??
                                      'No se pudo cargar el modo conductor.',
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            );
                          }
                          return _DriverBottomPanel(
                            contactSwitches: contactSwitches,
                            controller: null,
                            data: data,
                            transitionBusy: busy,
                            current: current,
                            onToggle: () => _toggleOnline(data.profile),
                            onRequests: () => _showDriverRequests(
                                _listableRides(data.rides), _listableDeliveries(data.deliveries)),
                            onDelivery: _claimDelivery,
                            onTripTracking: _openTripInWaze,
                            navigating: driverNav.active,
                            navSummary: driverNav.summary,
                            onExitNavigation: driverNav.stop,
                            onDeliveryTracking: _openDeliveryTracking,
                            onAdvanceTrip: _advanceTrip,
                            onAdvanceDelivery: _advanceDelivery,
                            restaurantStepOf: _restaurantStepOf,
                            onRestaurantStep: _restaurantMarkStep,
                            onRestaurantPickedUp: _restaurantPickedUp,
                            onRestaurantDelivered: _restaurantDelivered,
                            onCancelTrip: _cancelDriverTrip,
                            onCancelDelivery: _cancelDriverDelivery,
                            onRatePending: _ratePending,
                            reservation: driverReservation,
                            onReleaseReservation: _releaseDriverReservation,
                          );
                        },
                      ),
                    ),
                  ),
                    ],
                  ),
                  ),
                  ),
                ),
              if (driverOfferPendingRideId != null &&
                  data?.activeTrip == null)
                Positioned.fill(
                  child: _DriverOfferWaitingOverlay(
                    remainingSeconds: driverOfferPendingRemaining,
                  ),
                ),
            
              // Encima de todo, sin capa que bloquee: solo un aro y una tarjeta
              // pequeña medidos sobre los elementos reales. Se oculta con una
              // solicitud abierta o una oferta en espera.
              if (driverNavTourOpen &&
                  driverPopupRide == null &&
                  driverPopupDelivery == null &&
                  driverOfferPendingRideId == null)
                Positioned.fill(
                  child: ListenableBuilder(
                    listenable: driverNav,
                    builder: (context, _) => DriverNavigationTour(
                      navActive: driverNav.active,
                      onFinish: _closeDriverNavTour,
                    ),
                  ),
                ),
              const ExpressOfflineBanner(),
            ],
          ),
        );
      },
    );
  }
}

class _DriverOfferWaitingOverlay extends StatelessWidget {
  final int remainingSeconds;

  const _DriverOfferWaitingOverlay({
    required this.remainingSeconds,
  });

  @override
  Widget build(BuildContext context) {
    final seconds = remainingSeconds.clamp(0, 30);
    final progress = seconds / 30;
    final dark = _riderHomeDark(context);
    final surface = dark ? const Color(0xFF171717) : Colors.white;
    final muted = dark ? const Color(0xFFB7BDC8) : expressMuted;

    // Tarjeta centrada con velo transparente que absorbe todos los toques:
    // mientras la oferta espera respuesta no se usan mapa, botones ni navegación.
    return Stack(
      children: [
        const Positioned.fill(
          child: ModalBarrier(dismissible: false, color: Colors.transparent),
        ),
        Material(
          color: Colors.transparent,
          child: SafeArea(
            // Centro del área libre entre la cabecera y el panel inferior (no sobre el panel).
            child: Align(
              alignment: Alignment(
                0,
                visibleAreaCenterAlignmentY(
                  viewportHeight: MediaQuery.sizeOf(context).height,
                  topInset: MediaQuery.paddingOf(context).top + 72,
                  bottomOccludedHeight: .36 * MediaQuery.sizeOf(context).height,
                ),
              ),
              child: Container(
              width: 290,
              // Deja libre el botón de ubicación del lado derecho.
              // Márgenes simétricos: el cuadro queda centrado en el área libre.
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(28),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 30,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 72,
                    height: 72,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 6,
                          strokeCap: StrokeCap.round,
                        ),
                        Text(
                          '$seconds',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Esperando confirmación del pasajero',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _riderText(context),
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Tu oferta ya fue enviada. Mientras esperas no recibirás ni podrás aceptar otra solicitud.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: muted,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
    );
  }
}


class _DriverRequestPopup extends StatelessWidget {
  final Map<String, dynamic> ride;
  final LatLng? current;
  final int remainingSeconds;
  final bool automatic;
  final VoidCallback onClose;
  final VoidCallback onOffer;
  final ValueChanged<num> onQuickOffer;
  final VoidCallback onAccept;
  /// Fin de la ventana automática de una oferta (15 s). Null si se abrió a mano.
  final DateTime? windowDeadline;
  final VoidCallback? onExpired;

  const _DriverRequestPopup({
    required this.ride,
    required this.current,
    required this.remainingSeconds,
    required this.automatic,
    required this.onClose,
    required this.onOffer,
    required this.onQuickOffer,
    required this.onAccept,
    this.windowDeadline,
    this.onExpired,
  });

  @override
  Widget build(BuildContext context) {
    final pickup = _expressDriverRouteLabel(
      ride,
      addressKey: 'pickup_address',
      latitudeKey: 'pickup_latitude',
      longitudeKey: 'pickup_longitude',
      fallback: 'Resolviendo ubicación…',
    );
    final destination = _expressDriverRouteLabel(
      ride,
      addressKey: 'destination_address',
      latitudeKey: 'destination_latitude',
      longitudeKey: 'destination_longitude',
      fallback: 'Resolviendo ubicación…',
    );
    final fare = asDouble(ride['proposed_fare']) ?? 0;
    final rainExtra = asDouble(ride['rain_surcharge']) ?? 0;
    // Cupón con precio fijo: el conductor solo acepta o rechaza, sin ofertas.
    // Las mismas reglas que la tarjeta nativa (driverCounterOfferRules).
    // Cupón del 100 %: el servidor deja el descuento en 0 y la tarifa completa;
    // el pasajero no paga y Express acredita todo al conductor.
    final counterRules = driverCounterOfferRules(ride);
    final sequentialFixed = counterRules.sequentialFixed;
    final fixedCoupon = counterRules.fixedCoupon;
    final couponFree = counterRules.couponFree;
    // Pedido de restaurante: siempre precio fijo (nunca «Pedir más»).
    final marketplaceOrder = counterRules.marketplaceDelivery;
    final couponDiscount = asDouble(ride['benefit_discount_amount']) ?? 0;
    final tripKm = asDouble(ride['route_distance_km']);
    final category = ride['service_mode'] == 'parcel' ? 'Envíos'
        : _rideCategoryLabel(ride['category']?.toString());
    final payment = ride['payment_method']?.toString();
    final pickupDistance = _pickupDistanceKm(
      current,
      asDouble(ride['pickup_latitude']),
      asDouble(ride['pickup_longitude']),
    );
    final dark = _riderHomeDark(context);
    final panel = dark ? const Color(0xFF161616) : Colors.white;
    final soft = dark ? const Color(0xFF232323) : const Color(0xFFF5F7FA);
    final steps = counterRules.steps;

    // Pasajero visible antes de aceptar u ofertar. Restaurante/marketplace no lo muestra.
    final passenger = ride['marketplace_order_id'] == null &&
            ride['_express_delivery'] != true
        ? DriverRequestPassenger.fromRide(ride)
        : null;

    // MaterialType.transparency: un Material con color absorbe los toques de
    // toda la pantalla y el conductor no podía mover ni acercar el mapa.
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Stack(
          children: [
            // Con el detalle abierto la barra superior está oculta: la cabecera sube
            // hasta el área segura conservando sus controles.
            Positioned(
              top: 8,
              left: 10,
              right: 10,
              child: Row(
                children: [
                  IconButton.filledTonal(
                    onPressed: onClose,
                    icon: const Icon(Icons.close_rounded),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .58),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        ride['queued_offer'] == true
                            ? 'Viaje en espera'
                            : ride['_express_delivery'] == true
                            ? ride['marketplace_order_id'] == null
                                ? 'Solicitud de envío'
                                : 'Solicitud de restaurante'
                            : ride['service_mode'] == 'parcel'
                                ? 'Solicitud de envío'
                                : 'Solicitud de viaje',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    constraints: const BoxConstraints(minWidth: 54),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .64),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      automatic
                          ? '${remainingSeconds.clamp(0, 30)} s'
                          : 'Detalle',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 9, 14, 11),
                decoration: BoxDecoration(
                  color: panel,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x44000000),
                      blurRadius: 24,
                      offset: Offset(0, -6),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: dark
                              ? const Color(0xFF4A4A4A)
                              : const Color(0xFFD0D5DD),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Cabecera: cuenta atrás, quién pide y cuánto paga.
                    Row(
                      children: [
                        _RequestCountdownRing(
                          deadline: sequentialFixed
                              ? DateTime.tryParse(
                                  ride['fixed_attempt_expires_at']?.toString() ?? '')
                              : (automatic && windowDeadline != null)
                                  ? windowDeadline
                                  : (_driverScheduledAt(ride) ??
                                      DateTime.tryParse(
                                          ride['expires_at']?.toString() ?? '')),
                          fixedTurn: sequentialFixed,
                          shortWindow: !sequentialFixed &&
                              automatic &&
                              windowDeadline != null,
                          onExpired: onExpired,
                        ),
                        const SizedBox(width: 10),
                        if (passenger?.verified == true &&
                            passenger?.profilePhotoPath != null) ...[
                          DriverVerifiedPassengerPhoto(
                            path: passenger!.profilePhotoPath!,
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                passenger?.displayName ??
                                    ((ride['_express_delivery'] == true &&
                                            ride['marketplace_order_id'] != null &&
                                            (ride['merchant_name']
                                                    ?.toString()
                                                    .trim()
                                                    .isNotEmpty ??
                                                false))
                                        ? ride['merchant_name'].toString().trim()
                                        : category),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: _riderText(context),
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Wrap(
                                spacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (passenger?.verified == true)
                                    const _RequestTag(
                                      label: DriverRequestPassenger.verifiedLabel,
                                    ),
                                  if (passenger != null)
                                    Text(
                                      passenger.ratingLabel,
                                      style: TextStyle(
                                        color: _riderMuted(context),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  _RequestTag(label: category),
                                  if (_driverScheduledAt(ride) != null)
                                    _RequestTag(
                                        label:
                                            'PROGRAMADO · ${_driverScheduleLabel(_driverScheduledAt(ride)!)}'),
                                  if (couponFree)
                                    const _RequestTag(label: 'VIAJE GRATIS'),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _RequestPriceBox(
                          label: fixedCoupon
                              ? 'PAGA EL PASAJERO'
                              : couponFree
                                  ? 'EXPRESS TE PAGA'
                                  : marketplaceOrder
                                  ? 'TARIFA DEL PEDIDO'
                                  : sequentialFixed
                                  ? 'PRECIO FIJO'
                                  : ride['_express_delivery'] == true
                                      ? 'TARIFA DEL ENVÍO'
                                      : ride['service_mode'] == 'parcel'
                                          ? 'TARIFA DEL ENVÍO'
                                          : 'OFRECE',
                          amount: _rideMoney(
                              rainExtra > 0 && rainExtra < fare ? fare - rainExtra : fare,
                              ride['currency']),
                          fixed: fixedCoupon || couponFree || sequentialFixed || marketplaceOrder,
                        ),
                      ],
                    ),
                    if (_driverScheduledAt(ride) != null) ...[
                      const SizedBox(height: 8),
                      _driverScheduleBanner(
                        'Sale a las ${_driverScheduleLabel(_driverScheduledAt(ride)!)}',
                        'Viaje programado: el contador llega a la hora del viaje.',
                        key: const ValueKey('driver-scheduled-offer-line'),
                      ),
                    ],
                    if (rainExtra > 0) ...[
                      const SizedBox(height: 8),
                      Container(
                        key: const ValueKey('rain-surcharge-offer-line'),
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE8F1FB),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(children: [
                          const Icon(Icons.water_drop,
                              size: 18, color: Color(0xFF1565C0)),
                          const SizedBox(width: 8),
                          Text(
                            'Adicional por lluvia + ' + _rideMoney(rainExtra, ride['currency']),
                            style: const TextStyle(
                              color: Color(0xFF0D3C73),
                              fontWeight: FontWeight.w900,
                              fontSize: 13.5,
                            ),
                          ),
                        ]),
                      ),
                    ],
                    if (ride['queued_offer'] == true) ...[
                      const SizedBox(height: 8),
                      Container(
                        key: const ValueKey('queued-offer-note'),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF0C7),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(children: [
                          Icon(Icons.hourglass_top_rounded,
                              size: 18, color: Color(0xFFB54708)),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Empieza cuando dejes a tu pasajero actual. '
                              'Si rechazas, sigues con tu viaje.',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF93370D)),
                            ),
                          ),
                        ]),
                      ),
                    ],
                    if (_driverWalletNote(ride, fare) != null) ...[
                      const SizedBox(height: 8),
                      _driverWalletBanner(
                        _driverWalletNote(ride, fare)!,
                        key: const ValueKey('driver-wallet-offer-line'),
                      ),
                    ],
                    if (couponFree) ...[
                      const SizedBox(height: 8),
                      Container(
                        key: const ValueKey('free-coupon-offer-line'),
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE6F4EA),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(children: [
                          const Icon(Icons.card_giftcard_rounded,
                              size: 18, color: Color(0xFF1B6B3A)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Viaje gratis con cupón: el pasajero no te paga. Express te acredita ' +
                                  _rideMoney(fare, ride['currency']) +
                                  ' en tu billetera.',
                              style: const TextStyle(
                                color: Color(0xFF14522C),
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ]),
                      ),
                    ],
                    if (fixedCoupon) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Tarifa total ' +
                            _rideMoney(fare + couponDiscount, ride['currency']) +
                            ' · cupón ' +
                            _rideMoney(couponDiscount, ride['currency']) +
                            ' lo acredita Express a tu billetera',
                        style: TextStyle(
                          color: _riderMuted(context),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: soft,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _riderBorder(context)),
                      ),
                      child: Column(
                        children: [
                          _DriverRouteLine(
                            icon: Icons.trip_origin_rounded,
                            text: 'A · ' + pickup,
                          ),
                          const SizedBox(height: 5),
                          _DriverRouteLine(
                            icon: Icons.location_on_rounded,
                            text: 'B · ' + destination,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _RequestTile(
                            label: 'VIAJE',
                            value: tripKm == null
                                ? '—'
                                : '${tripKm.toStringAsFixed(1)} km',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _RequestTile(
                            label: 'A RECOGER',
                            value: pickupDistance == null
                                ? '—'
                                : pickupDistance < 1
                                    ? '${(pickupDistance * 1000).round()} m'
                                    : '${pickupDistance.toStringAsFixed(1)} km',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _RequestTile(
                            label: 'PAGO',
                            value: payment == null ? '—' : _paymentLabel(payment),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _RequestActions(
                      fare: fare,
                      steps: steps,
                      currency: ride['currency'],
                      showCounter: !fixedCoupon && !couponFree && !sequentialFixed && !marketplaceOrder,
                      counterEnabled: !marketplaceOrder,
                      fixedMode: fixedCoupon || couponFree || sequentialFixed || marketplaceOrder,
                      fixedNote: marketplaceOrder
                          ? sequentialFixed
                              ? 'Precio fijo: no se negocia. Si no respondes a tiempo, pasa al siguiente repartidor.'
                              : 'Precio fijo del pedido: no se negocia.'
                          : null,
                      scheduleLabel: _driverScheduledAt(ride) == null
                          ? null
                          : _driverScheduleLabel(_driverScheduledAt(ride)!),
                      onAccept: onAccept,
                      onQuickOffer: onQuickOffer,
                      onClose: onClose,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Segundos que la ventana de una oferta (viaje, envío o pedido) permanece a la
/// vista del conductor. El precio fijo usa el turno que fija el servidor (15 s).
const int _driverOfferPopupSeconds = 15;
/// Viajes ofertados (el conductor ve la oferta del pasajero): la ventana y el
/// sonido duran 30 s. El precio fijo sigue siendo el turno del servidor.
const int _driverBiddingPopupSeconds = 30;
/// Solicitudes que se listan en «Solicitudes»: las de precio fijo (asignación uno
/// a uno) solo llegan como ventana emergente al conductor al que le toca su
/// turno; nunca se listan para volver a abrirlas.
List<Map<String, dynamic>> _listableRides(List<Map<String, dynamic>> rides) =>
    rides.where((ride) => ride['dispatch_style'] != 'sequential').toList();
/// Lo mismo para pedidos de restaurante a precio fijo uno a uno: solo llegan como
/// ventana al repartidor de turno; nunca quedan en «Solicitudes».
List<Map<String, dynamic>> _listableDeliveries(
        List<Map<String, dynamic>> deliveries) =>
    deliveries
        .where((delivery) => delivery['dispatch_style'] != 'sequential')
        .toList();
/// Clave de «vista» de una entrega: en precio fijo uno a uno cada turno cuenta
/// aparte (una vuelta nueva vuelve a abrir la ventana al mismo repartidor).
String _deliveryViewKey(Map<String, dynamic> delivery) {
  final id = delivery['id']?.toString() ?? '';
  if (delivery['dispatch_style'] != 'sequential') return id;
  return '$id@${delivery['fixed_attempt_expires_at'] ?? ''}';
}

/// Anillo con la cuenta atrás de una solicitud. En precio fijo es el turno del
/// conductor (rojo); en ofertas es el tiempo que queda a la solicitud (ámbar,
/// rojo en los últimos 30 s). Si la solicitud dura más de una hora (viaje
/// programado) muestra «Abierta» en lugar de una cuenta atrás.
class _RequestCountdownRing extends StatefulWidget {
  final DateTime? deadline;
  final bool fixedTurn;
  /// Ventana corta (segundos): muestra segundos y pasa a rojo al final.
  final bool shortWindow;
  final VoidCallback? onExpired;

  const _RequestCountdownRing({
    required this.deadline,
    required this.fixedTurn,
    this.shortWindow = false,
    this.onExpired,
  });

  @override
  State<_RequestCountdownRing> createState() => _RequestCountdownRingState();
}

class _RequestCountdownRingState extends State<_RequestCountdownRing> {
  Timer? _timer;
  late int _total;
  late int _left;
  bool _expiredNotified = false;

  int _remaining() {
    final deadline = widget.deadline;
    if (deadline == null) return 0;
    // Redondeo hacia arriba y el mismo plazo que el contador de arriba, para
    // que ambos muestren siempre el mismo número de segundos.
    final ms = deadline.toUtc().difference(DateTime.now().toUtc()).inMilliseconds;
    return math.max(0, (ms + 999) ~/ 1000);
  }

  @override
  void initState() {
    super.initState();
    _left = _remaining();
    _total = widget.fixedTurn || widget.shortWindow
        ? math.max(_driverOfferPopupSeconds, _left)
        : math.max(1, _left);
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      final next = _remaining();
      if (next != _left) setState(() => _left = next);
      // Al terminar el turno el aviso se cierra solo.
      if (next <= 0 && widget.fixedTurn && !_expiredNotified) {
        _expiredNotified = true;
        widget.onExpired?.call();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.deadline == null) return const SizedBox.shrink();
    final dark = _riderHomeDark(context);
    final lastSeconds = _left <= (widget.shortWindow ? 5 : 30);
    final color = widget.fixedTurn || lastSeconds
        ? const Color(0xFFDC2626)
        : (dark ? const Color(0xFFF0A43C) : const Color(0xFFB45309));
    final track = dark ? const Color(0xFF2C3A4E) : const Color(0xFFE3E9F2);
    final long = _left > 3600;
    final label = long
        ? 'Abierta'
        : widget.fixedTurn || widget.shortWindow
            ? '$_left'
            : '${_left ~/ 60}:${(_left % 60).toString().padLeft(2, '0')}';
    return SizedBox(
      width: 56,
      height: 56,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 56,
            height: 56,
            child: CircularProgressIndicator(
              value: long ? 1 : (_left / _total).clamp(0.0, 1.0),
              strokeWidth: 5,
              backgroundColor: track,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          Text(
            label,
            style: TextStyle(
              color: _riderText(context),
              fontSize: long || !(widget.fixedTurn || widget.shortWindow) ? 13 : 20,
              fontWeight: FontWeight.w900,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestTag extends StatelessWidget {
  final String label;
  const _RequestTag({required this.label});

  @override
  Widget build(BuildContext context) {
    final dark = _riderHomeDark(context);
    final ink = dark ? const Color(0xFFF0A43C) : const Color(0xFFB45309);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: ink.withValues(alpha: .45)),
      ),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(color: ink, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: .6),
      ),
    );
  }
}

class _RequestPriceBox extends StatelessWidget {
  final String label;
  final String amount;
  final bool fixed;
  const _RequestPriceBox({required this.label, required this.amount, required this.fixed});

  @override
  Widget build(BuildContext context) {
    final dark = _riderHomeDark(context);
    final ink = fixed
        ? (dark ? const Color(0xFF7CE3A1) : const Color(0xFF0B6B32))
        : (dark ? const Color(0xFFF0A43C) : const Color(0xFFB45309));
    return Container(
      constraints: const BoxConstraints(minWidth: 92, maxWidth: 150),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ink.withValues(alpha: .5), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: ink, fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: .6)),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(amount,
                style: TextStyle(color: ink, fontSize: 26, height: 1.05, fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
  }
}

class _RequestTile extends StatelessWidget {
  final String label;
  final String value;
  const _RequestTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final dark = _riderHomeDark(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF232323) : const Color(0xFFF5F7FA),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _riderBorder(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(color: _riderMuted(context), fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: .6)),
          const SizedBox(height: 2),
          Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: _riderText(context), fontSize: 15, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }
}

/// Contraofertas y botones de la solicitud. En ofertas, elegir un monto cambia
/// el botón principal a «CONTRAOFERTAR»; sin monto elegido es «ACEPTAR».
class _RequestActions extends StatefulWidget {
  final double fare;
  final List<double> steps;
  final Object? currency;
  final bool showCounter;
  final bool counterEnabled;
  final bool fixedMode;
  /// Texto bajo los botones en precio fijo (null = el de viajes).
  final String? fixedNote;
  final String? scheduleLabel;
  final VoidCallback onAccept;
  final ValueChanged<num> onQuickOffer;
  final VoidCallback onClose;

  const _RequestActions({
    required this.fare,
    required this.steps,
    required this.currency,
    required this.showCounter,
    required this.counterEnabled,
    required this.fixedMode,
    this.fixedNote,
    this.scheduleLabel,
    required this.onAccept,
    required this.onQuickOffer,
    required this.onClose,
  });

  @override
  State<_RequestActions> createState() => _RequestActionsState();
}

class _RequestActionsState extends State<_RequestActions> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final dark = _riderHomeDark(context);
    final amber = dark ? const Color(0xFFF0A43C) : const Color(0xFFB45309);
    const green = Color(0xFF16A34A);
    const red = Color(0xFFDC2626);
    final selected = _selected;
    final counter = selected != null;
    final target = counter ? widget.fare + widget.steps[selected] : widget.fare;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showCounter) ...[
          Text('PEDIR MÁS POR ESTE VIAJE',
              style: TextStyle(color: _riderMuted(context), fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: .6)),
          const SizedBox(height: 6),
          Row(
            children: [
              for (var i = 0; i < widget.steps.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: OutlinedButton(
                      onPressed: widget.counterEnabled
                          ? () => setState(() => _selected = selected == i ? null : i)
                          : null,
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: selected == i ? amber : _riderText(context),
                        backgroundColor: selected == i ? amber.withValues(alpha: .14) : null,
                        side: BorderSide(color: selected == i ? amber : _riderBorder(context), width: 1.5),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text('+ ' + _rideMoney(widget.steps[i], widget.currency),
                          style: const TextStyle(fontWeight: FontWeight.w900)),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            SizedBox(
              width: 56,
              height: 56,
              child: Tooltip(
                message: widget.fixedMode ? 'Rechazar' : 'Ignorar oferta',
                child: OutlinedButton(
                  onPressed: widget.onClose,
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    foregroundColor: red,
                    backgroundColor: red.withValues(alpha: .1),
                    side: BorderSide(color: red.withValues(alpha: .5), width: 1.5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Icon(Icons.close_rounded, size: 26),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 56,
                child: FilledButton(
                  onPressed: counter ? () => widget.onQuickOffer(target) : widget.onAccept,
                  style: FilledButton.styleFrom(
                    backgroundColor: counter ? amber : green,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      (counter ? 'CONTRAOFERTAR · ' : 'ACEPTAR · ') +
                          _rideMoney(target, widget.currency) +
                          (widget.scheduleLabel != null && !counter
                              ? ' · ${widget.scheduleLabel}'
                              : ''),
                      maxLines: 1,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: .3),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          widget.fixedMode
              ? widget.fixedNote ??
                  'Precio fijo: no se negocia. Si no respondes a tiempo, pasa al siguiente conductor.'
              : counter
                  ? 'Le enviaremos tu contraoferta al pasajero. Puede aceptarla o no.'
                  : 'Acepta el precio del pasajero o pide más con un monto.',
          textAlign: TextAlign.center,
          style: TextStyle(color: _riderMuted(context), fontSize: 11),
        ),
      ],
    );
  }
}

class _DriverBottomPanel extends StatelessWidget {
  final TripContactSwitches contactSwitches;
  final ScrollController? controller;
  final _DriverStateData data;
  final bool transitionBusy;
  final LatLng? current;
  final VoidCallback onToggle;
  final VoidCallback onRequests;
  final ValueChanged<Map<String, dynamic>> onDelivery;
  final ValueChanged<Map<String, dynamic>> onTripTracking;
  final bool navigating;
  final String? navSummary;
  final VoidCallback? onExitNavigation;
  final ValueChanged<Map<String, dynamic>> onDeliveryTracking;
  final ValueChanged<Map<String, dynamic>> onAdvanceTrip;
  final ValueChanged<Map<String, dynamic>> onAdvanceDelivery;
  final int Function(Map<String, dynamic>)? restaurantStepOf;
  final void Function(Map<String, dynamic>, String)? onRestaurantStep;
  final Future<bool> Function(Map<String, dynamic>)? onRestaurantPickedUp;
  final Future<void> Function(Map<String, dynamic>)? onRestaurantDelivered;
  final ValueChanged<Map<String, dynamic>> onCancelTrip;
  final ValueChanged<Map<String, dynamic>> onCancelDelivery;
  final ValueChanged<Map<String, dynamic>> onRatePending;
  final Map<String, dynamic>? reservation;
  final ValueChanged<Map<String, dynamic>>? onReleaseReservation;

  const _DriverBottomPanel({
    this.contactSwitches = TripContactSwitches.beforeLoad,
    required this.controller,
    required this.data,
    required this.transitionBusy,
    required this.current,
    required this.onToggle,
    required this.onRequests,
    required this.onDelivery,
    required this.onTripTracking,
    this.navigating = false,
    this.navSummary,
    this.onExitNavigation,
    required this.onDeliveryTracking,
    required this.onAdvanceTrip,
    required this.onAdvanceDelivery,
    this.restaurantStepOf,
    this.onRestaurantStep,
    this.onRestaurantPickedUp,
    this.onRestaurantDelivered,
    required this.onCancelTrip,
    required this.onCancelDelivery,
    required this.onRatePending,
    this.reservation,
    this.onReleaseReservation,
  });

  @override
  Widget build(BuildContext context) {
    final approved = data.profile['approval_status'] == 'approved';
    final online = data.profile['online_status'] == 'online';
    final activeIsRestaurantOrder =
        data.activeDelivery?['marketplace_order_id'] != null;

    return _PanelShell(
      controller: controller,
      darkSurface: _riderHomeDark(context),
      // When the outer driver tabs are hidden, preserve Android's gesture
      // navigation safe area for the Arrived/Finish/Cancel trip actions.
      bottomPadding: data.activeTrip != null || data.activeDelivery != null
          ? 8 + MediaQuery.viewPaddingOf(context).bottom
          : 6,
      children: [
        if (approved && data.activeTrip == null && data.activeDelivery == null) ...[
          PassengerAdSlot(
            service: data.service,
            zoneId: data.profile['zone_id']?.toString(),
            placement: 'driver_home_top',
            audience: 'driver',
            compact: true,
          ),
          const SizedBox(height: 8),
        ],
        // Con un viaje o pedido en curso no se muestra la calificación pendiente.
        if (data.pendingRating != null &&
            data.activeTrip == null &&
            data.activeDelivery == null) ...[
          _PendingRatingCard(
            pending: data.pendingRating!,
            onTap: () => onRatePending(data.pendingRating!),
            counterpartLabel: data.pendingRating!['service_mode'] == 'parcel'
                ? 'cliente del envío' : 'pasajero',
          ),
          const SizedBox(height: 10),
        ],
        if (reservation != null &&
            data.activeTrip == null &&
            data.activeDelivery == null)
          _DriverScheduledReservationCard(
            reservation: reservation!,
            onRelease: onReleaseReservation == null
                ? null
                : () => onReleaseReservation!(reservation!),
          ),
        if (data.activeTrip != null &&
            !_expressIsParcelTrip(data.activeTrip!) &&
            data.activeTrip!['status']?.toString() == 'in_progress')
          DriverQueuedTripPanel(service: data.service),
        if (data.activeTrip != null)
          _DriverActiveTripCard(
            trip: data.activeTrip!,
            passenger: data.counterpart,
            onMap: () => onTripTracking(data.activeTrip!),
            navigating: navigating,
            navSummary: navSummary,
            onExitNavigation: onExitNavigation,
            onChat: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ServiceChatPage(
                  service: data.service,
                  title: _expressIsParcelTrip(data.activeTrip!)
                       ? 'Chat del envío' : 'Chat del viaje',
                  tripId: data.activeTrip!['id'].toString(),
                ),
              ),
            ),
            contactVisible: tripContactButtonVisible(
              switches: contactSwitches,
              status: data.activeTrip!['status']?.toString(),
              isParcel: _expressIsParcelTrip(data.activeTrip!),
              isRestaurant: tripIsRestaurantOrder(data.activeTrip!),
            ),
            onCall: () => openTripContact(
              context: context,
              service: data.service,
              trip: data.activeTrip!,
              asDriver: true,
              switches: contactSwitches,
            ),
            onEmergency: () => raiseExpressTripEmergency(
              context,
              data.service,
              data.activeTrip!['id'].toString(),
            ),
            primaryLabel: _driverTripNextLabel(
              data.activeTrip!['status']?.toString(),
              parcel: _expressIsParcelTrip(data.activeTrip!),
            ),
            onPrimary: _driverTripNextLabel(
                      data.activeTrip!['status']?.toString(),
                      parcel: _expressIsParcelTrip(data.activeTrip!),
                    ) !=
                    null
                ? () => onAdvanceTrip(data.activeTrip!)
                : null,
            onCancel: ['driver_assigned', 'driver_arriving', 'driver_waiting']
                    .contains(data.activeTrip!['status']?.toString())
                ? () => onCancelTrip(data.activeTrip!)
                : null,
          )
        else if (data.activeDelivery != null &&
            activeIsRestaurantOrder &&
            restaurantStepOf != null &&
            onRestaurantStep != null &&
            onRestaurantPickedUp != null &&
            onRestaurantDelivered != null)
          _DriverOrderTripCard(
            key: ValueKey('restaurant-sheet-${data.activeDelivery!['id']}-'
                '${restaurantStepOf!(data.activeDelivery!)}'),
            service: data.service,
            delivery: data.activeDelivery!,
            customer: data.counterpart,
            step: restaurantStepOf!(data.activeDelivery!),
            navigating: navigating,
            navSummary: navSummary,
            onExitNavigation: onExitNavigation,
            onWaze: () => onDeliveryTracking(data.activeDelivery!),
            onChat: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ServiceChatPage(
                  service: data.service,
                  title: 'Chat del pedido',
                  deliveryId: data.activeDelivery!['id'].toString(),
                ),
              ),
            ),
            onArrivedLocal: () =>
                onRestaurantStep!(data.activeDelivery!, 'local'),
            onArrivedCustomer: () =>
                onRestaurantStep!(data.activeDelivery!, 'customer'),
            onPickedUp: () => onRestaurantPickedUp!(data.activeDelivery!),
            onDelivered: () => onRestaurantDelivered!(data.activeDelivery!),
            onCancel: data.activeDelivery!['status'] == 'accepted'
                ? () => onCancelDelivery(data.activeDelivery!)
                : null,
          )
        else if (data.activeDelivery != null) ...[
          ExpressActiveCard(
            icon: Icons.local_shipping_rounded,
            title: data.counterpart?['full_name']?.toString().trim().isNotEmpty == true
                ? data.counterpart!['full_name'].toString()
                : 'Cliente',
            subtitle: _deliveryStatus(
              data.activeDelivery!['status']?.toString(),
              restaurantOrder: activeIsRestaurantOrder,
            ),
            detail: activeIsRestaurantOrder
                ? 'Cliente del restaurante'
                : 'Cliente del delivery',
            onMap: () => onDeliveryTracking(data.activeDelivery!),
            onChat: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ServiceChatPage(
                  service: data.service,
                  title: activeIsRestaurantOrder
                      ? 'Chat del pedido'
                      : 'Chat del delivery',
                  deliveryId: data.activeDelivery!['id'].toString(),
                ),
              ),
            ),
            onCall: () => callExpressNumber(
              context,
              data.counterpart?['phone']?.toString(),
            ),
            primaryLabel: _driverDeliveryNextLabel(
              data.activeDelivery!['status']?.toString(),
              restaurantOrder: activeIsRestaurantOrder,
            ),
            onPrimary: _driverDeliveryNextLabel(
                      data.activeDelivery!['status']?.toString(),
                      restaurantOrder: activeIsRestaurantOrder,
                    ) !=
                    null
                ? () => onAdvanceDelivery(data.activeDelivery!)
                : null,
            dangerLabel: data.activeDelivery!['status'] == 'accepted'
                ? 'Cancelar'
                : null,
            onDanger: data.activeDelivery!['status'] == 'accepted'
                ? () => onCancelDelivery(data.activeDelivery!)
                : null,
          ),
          if (activeIsRestaurantOrder)
            DriverSettlementCard(
              key: ValueKey(
                  'settle-${data.activeDelivery!['marketplace_order_id']}'),
              orderId: data.activeDelivery!['marketplace_order_id'].toString(),
              deliveryStatus: data.activeDelivery!['status']?.toString(),
              service: data.service,
            ),
        ]
        else if (!approved)
          const _NoticeCard(
            icon: Icons.hourglass_top_rounded,
            title: 'Aprobación pendiente',
            subtitle:
                'Completa tu licencia y los datos del vehículo. Te avisaremos cuando tu perfil esté listo.',
          )
        else if (!online) ...[
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF2FF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.power_settings_new_rounded,
                  color: expressBlue,
                ),
              ),
              const SizedBox(width: 11),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Estás fuera de línea',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Actívate para recibir solicitudes.',
                      style: TextStyle(
                        color: expressMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton.icon(
              onPressed: transitionBusy ? null : onToggle,
              icon: transitionBusy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(
                      Icons.power_settings_new_rounded,
                      size: 19,
                    ),
              label: Text(
                transitionBusy ? 'Activando…' : 'Ponerme en línea',
              ),
            ),
          ),
        ] else ...[
          _DriverRequestsButton(
            count: _listableRides(data.rides).length + _listableDeliveries(data.deliveries).length,
            onTap: onRequests,
          ),
          const SizedBox(height: 10),
          if (_listableRides(data.rides).isEmpty && _listableDeliveries(data.deliveries).isEmpty)
            const _NoticeCard(
              icon: Icons.radar_rounded,
              title: 'Esperando solicitudes…',
              subtitle:
                  'Cuando llegue un viaje o una entrega aparecerá aquí automáticamente.',
            )
          else if (_listableRides(data.rides).isNotEmpty)
            const _NoticeCard(
              icon: Icons.notifications_active_outlined,
              title: 'Buscando viajes cerca',
              subtitle:
                  'La solicitud prioritaria aparece arriba. Toca “Solicitudes” para ver todas.',
            )
          else
            _NoticeCard(
              icon: Icons.local_shipping_outlined,
              title: _listableDeliveries(data.deliveries).any(
                      (delivery) => delivery['marketplace_order_id'] != null)
                  ? 'Pedido de restaurante disponible'
                  : 'Envío disponible',
              subtitle:
                  'Toca Solicitudes para ver envíos y pedidos disponibles.',
            ),
        ],
        if (approved && data.activeTrip == null && data.activeDelivery == null) ...[
          const SizedBox(height: 8),
          PassengerAdSlot(
            service: data.service,
            zoneId: data.profile['zone_id']?.toString(),
            placement: 'driver_home_bottom',
            audience: 'driver',
            compact: true,
          ),
        ],
      ],
    );
  }
}

class _DriverRequestsButton extends StatelessWidget {
  final int count;
  final VoidCallback onTap;

  const _DriverRequestsButton({
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dark = _riderHomeDark(context);
    final surface = dark ? const Color(0xFF1E1E1E) : Colors.white;
    final border = _riderBorder(context);
    final textColor = _riderText(context);
    final muted = _riderMuted(context);
    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 13,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: dark
                      ? const Color(0xFF17315E)
                      : const Color(0xFFEAF2FF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.inbox_rounded,
                  color: expressBlue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Solicitudes',
                      style: TextStyle(
                        color: textColor,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Ver solicitudes activas',
                      style: TextStyle(
                        color: muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                constraints: const BoxConstraints(minWidth: 34),
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: count > 0
                      ? expressBlue
                      : dark
                          ? const Color(0xFF2A2A2A)
                          : const Color(0xFFF2F4F7),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  count.toString(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: count > 0 ? Colors.white : muted,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                color: muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PendingRatingCard extends StatelessWidget {
  final Map<String, dynamic> pending;
  final VoidCallback onTap;
  final String counterpartLabel;

  const _PendingRatingCard({
    required this.pending,
    required this.onTap,
    this.counterpartLabel = 'persona',
  });

  @override
  Widget build(BuildContext context) {
    final kind = pending['kind']?.toString() ?? 'trip';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF8E6),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFFFE2A8)),
        ),
        child: Row(
          children: [
            const CircleAvatar(
              backgroundColor: Color(0xFFFFEBC2),
              child: Icon(
                Icons.star_rounded,
                color: Color(0xFFD98A00),
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Califica al ${kind == 'delivery' ? 'repartidor' : counterpartLabel}',
                    style: TextStyle(
                      color: counterpartLabel != 'conductor'
                          ? expressDark
                          : PassengerPalette.ink,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Toca aquí para dejar tu calificación.',
                    style: TextStyle(
                      color: counterpartLabel != 'conductor'
                          ? expressMuted
                          : PassengerPalette.inkSoft,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: counterpartLabel != 'conductor'
                  ? expressMuted
                  : PassengerPalette.inkSoft,
            ),
          ],
        ),
      ),
    );
  }
}

double? _pickupDistanceKm(
  LatLng? current,
  double? latitude,
  double? longitude,
) {
  if (current == null || latitude == null || longitude == null) return null;
  final meters = const Distance().as(
    LengthUnit.Meter,
    current,
    LatLng(latitude, longitude),
  );
  return meters / 1000;
}

class _PanelShell extends StatelessWidget {
  final ScrollController? controller;
  final List<Widget> children;
  final bool darkSurface;
  final double? bottomPadding;

  /// Fondo gris claro (buscando conductor).
  final bool soft;

  /// Barrita superior aunque el panel no se arrastre.
  final bool handle;

  const _PanelShell({
    required this.controller,
    required this.children,
    this.darkSurface = false,
    this.bottomPadding,
    this.soft = false,
    this.handle = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: darkSurface
            ? const Color(0xFF121212)
            : soft
                ? PassengerPalette.gray
                : Colors.white,
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 24,
            offset: Offset(0, -5),
          ),
        ],
      ),
      child: Builder(
        builder: (context) {
          final content = <Widget>[
            if (controller != null || handle) ...[
              Center(
                child: Container(
                  width: 34,
                  height: 4,
                  decoration: BoxDecoration(
                    color: darkSurface
                        ? const Color(0xFF3A3A3A)
                        : const Color(0xFFD0D5DD),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ] else
              const SizedBox(height: 4),
            ...children,
          ];
          final padding = EdgeInsets.fromLTRB(
            16,
            6,
            16,
            bottomPadding ?? 18 + MediaQuery.viewPaddingOf(context).bottom,
          );

          if (controller == null) {
            return SingleChildScrollView(
              primary: false,
              physics: const ClampingScrollPhysics(),
              padding: padding,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: content,
              ),
            );
          }

          return ListView(
            controller: controller,
            primary: false,
            padding: padding,
            children: content,
          );
        },
      ),
    );
  }
}

class _RiderSectionTitle extends StatelessWidget {
  final String text;

  const _RiderSectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w900,
        color: _riderText(context),
      ),
    );
  }
}

class _HomeDestinationSearch extends StatelessWidget {
  final String serviceType;
  final VoidCallback onTap;

  const _HomeDestinationSearch({
    required this.serviceType,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        constraints: const BoxConstraints(minHeight: 68),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: _riderSoftSurface(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _riderBorder(context)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: _riderHomeDark(context)
                    ? const Color(0xFF262626)
                    : const Color(0xFFF2F4F7),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(
                Icons.search_rounded,
                color: _riderMuted(context),
                size: 23,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                serviceType == 'ride'
                    ? '¿A dónde quieres ir?'
                    : '¿Dónde te lo entregamos?',
                style: TextStyle(
                  color: _riderMuted(context),
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: _riderMuted(context),
              size: 23,
            ),
          ],
        ),
      ),
    );
  }
}

class _LoyaltyHomeBar extends StatefulWidget {
  /// Toque en el banner «Tu próximo viaje es gratis».
  /// Lleva el código del viaje gratis, para que se ponga solo.
  final ValueChanged<String?> onFreeTrip;
  final VoidCallback? onOpenBenefits;
  const _LoyaltyHomeBar({required this.onFreeTrip, this.onOpenBenefits});

  @override
  State<_LoyaltyHomeBar> createState() => _LoyaltyHomeBarState();
}

class _LoyaltyHomeBarState extends State<_LoyaltyHomeBar> {
  Map<String, dynamic>? item;
  FreeTripBackground _background = FreeTripBackground.blue;
  String? _freeTripCode;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await BenefitsService().loyaltyProgress();
    if (!mounted) return;
    Map<String, dynamic>? found;
    for (final row in rows) {
      if (((row['threshold'] as num?)?.toInt() ?? 0) > 0) {
        found = row;
        break;
      }
    }
    // El fondo solo hace falta con el viaje gratis ganado.
    var background = FreeTripBackground.blue;
    String? code;
    if (found?['coupon_available'] == true) {
      final results = await Future.wait<Object?>([
        FreeTripBackground.load(),
        BenefitsService()
            .passengerBenefits()
            .then<Object?>((data) => data['free_trip'])
            .catchError((Object _) => null),
      ]);
      background = results[0]! as FreeTripBackground;
      final free = results[1];
      if (free is Map) code = free['code']?.toString();
    }
    if (!mounted) return;
    setState(() {
      item = found;
      _freeTripCode = code;
      _background = background;
    });
  }

  @override
  Widget build(BuildContext context) {
    final row = item;
    if (row == null) return const SizedBox.shrink();
    final threshold = (row['threshold'] as num?)?.toInt() ?? 0;
    final done = (row['progress'] as num?)?.toInt() ?? 0;
    final remaining = (row['remaining'] as num?)?.toInt() ?? threshold;
    if (row['coupon_available'] == true) {
      return PassengerFreeTripBanner(
        onTap: () => widget.onFreeTrip(_freeTripCode),
        background: _background,
      );
    }
    final value = threshold <= 0 ? 0.0 : (done / threshold).clamp(0.0, 1.0);
    final accent = PassengerPalette.accent(context);
    final title =
        'Te faltan $remaining ${remaining == 1 ? 'viaje' : 'viajes'} para tu viaje gratis';
    final subtitle = 'Llevas $done de $threshold viajes pagados';
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: widget.onOpenBenefits,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
        decoration: BoxDecoration(
          color: PassengerPalette.accentSoft(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: PassengerPalette.isDark(context)
              ? PassengerPalette.border(context)
              : PassengerPalette.blueBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: .16),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.stars_rounded,
                color: accent,
                size: 22,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: PassengerPalette.text(context),
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: value,
                      minHeight: 6,
                      backgroundColor: PassengerPalette.border(context),
                      valueColor: AlwaysStoppedAnimation<Color>(accent),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: PassengerPalette.muted(context),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: PassengerPalette.muted(context)),
          ],
        ),
      ),
    ),
    );
  }
}

class _SavedPlacesGrid extends StatelessWidget {
  final List<Map<String, dynamic>> saved;
  final ValueChanged<Map<String, dynamic>> onSaved;
  final VoidCallback onManage;

  const _SavedPlacesGrid({
    required this.saved,
    required this.onSaved,
    required this.onManage,
  });

  Map<String, dynamic>? _byLabel(String value) {
    for (final row in saved) {
      if (row['label']?.toString().trim().toLowerCase() ==
          value.toLowerCase()) {
        return row;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final home = _byLabel('casa');
    final work = _byLabel('trabajo');
    return Row(
      children: [
        Expanded(
          child: _SavedPlaceTile(
            icon: Icons.home_outlined,
            title: 'Casa',
            subtitle: home?['address']?.toString(),
            onTap: home == null ? onManage : () => onSaved(home),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _SavedPlaceTile(
            icon: Icons.work_outline_rounded,
            title: 'Trabajo',
            subtitle: work?['address']?.toString(),
            onTap: work == null ? onManage : () => onSaved(work),
          ),
        ),
      ],
    );
  }
}

class _SavedPlaceTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const _SavedPlaceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final empty = subtitle == null || subtitle!.trim().isEmpty;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(17),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: _riderSurface(context),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: _riderBorder(context)),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _riderHomeDark(context)
                    ? const Color(0xFF262626)
                    : const Color(0xFFF2F4F7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: _riderText(context), size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: _riderText(context),
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    empty ? 'Agregar' : subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _riderMuted(context),
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Collapses parcel details inside the existing Taxi chooser (no new flow).
class _ParcelCollapsedFields extends StatefulWidget {
  final TextEditingController fromName;
  final TextEditingController fromPhone;
  final TextEditingController toName;
  final TextEditingController toPhone;
  final TextEditingController description;
  final int photos;
  final bool uploading;
  final VoidCallback onPhotos;
  const _ParcelCollapsedFields({
    required this.fromName, required this.fromPhone,
    required this.toName, required this.toPhone,
    required this.description, required this.photos,
    required this.uploading, required this.onPhotos,
  });
  @override
  State<_ParcelCollapsedFields> createState() => _ParcelCollapsedFieldsState();
}

class _ParcelCollapsedFieldsState extends State<_ParcelCollapsedFields> {
  // 0=sender, 1=recipient, 2=optional package description, -1=closed.
  int open = 0;
  bool complete(TextEditingController a, TextEditingController b) =>
      a.text.trim().isNotEmpty && b.text.trim().isNotEmpty;

  Widget field(TextEditingController c, String label, {bool phone = false,
      int? after}) => TextField(
    controller: c,
    onChanged: (_) => setState(() {}),
    keyboardType: phone ? TextInputType.phone : TextInputType.name,
    textInputAction: phone ? TextInputAction.done : TextInputAction.next,
    onSubmitted: (_) {
      if (phone && after != null) {
        FocusScope.of(context).unfocus();
        setState(() => open = after);
      } else if (!phone) {
        FocusScope.of(context).nextFocus();
      }
    },
    decoration: InputDecoration(labelText: label, isDense: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
  );

  Widget header(int which, String title, String summary, bool ready) =>
      InkWell(
        onTap: () {
          FocusScope.of(context).unfocus();
          setState(() => open = open == which ? -1 : which);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Icon(ready ? Icons.check_circle_rounded :
                Icons.circle_outlined, size: 17,
                color: ready ? PassengerPalette.green : PassengerPalette.blue),
            const SizedBox(width: 8),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: PassengerPalette.text(context),
                  fontWeight: FontWeight.w800, fontSize: 13)),
                if (open != which) Text(summary,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: PassengerPalette.muted(context), fontSize: 11)),
              ],
            )),
            Icon(open == which ? Icons.expand_less : Icons.expand_more,
              color: PassengerPalette.muted(context)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final fromReady = complete(widget.fromName, widget.fromPhone);
    final toReady = complete(widget.toName, widget.toPhone);
    final optional = widget.description.text.trim().isNotEmpty ||
        widget.photos > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: PassengerPalette.soft(context),
        border: Border.all(color: PassengerPalette.border(context)),
        borderRadius: BorderRadius.circular(16)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Datos del paquete', style: TextStyle(
            color: PassengerPalette.text(context), fontWeight: FontWeight.w900)),
          header(0, 'Remitente',
            fromReady ? widget.fromName.text.trim() :
              'Completar contacto de recogida', fromReady),
          if (open == 0) ...[
            field(widget.fromName, 'Nombre del remitente'),
            const SizedBox(height: 6),
            field(widget.fromPhone, 'Teléfono del remitente',
              phone: true, after: fromReady ? 1 : null),
          ],
          Divider(color: PassengerPalette.border(context), height: 13),
          header(1, 'Destinatario',
            toReady ? widget.toName.text.trim() :
              'Completar contacto de entrega', toReady),
          if (open == 1) ...[
            field(widget.toName, 'Nombre del destinatario'),
            const SizedBox(height: 6),
            field(widget.toPhone, 'Teléfono del destinatario',
              phone: true, after: toReady ? 2 : null),
          ],
          Divider(color: PassengerPalette.border(context), height: 13),
          header(2, 'Descripción y fotos (opcional)',
            optional ? 'Información guardada' :
              'Agregar solo si es necesario', optional),
          if (open == 2) ...[
            field(widget.description, 'Descripción del paquete'),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: widget.uploading || widget.photos >= 4
                  ? null : widget.onPhotos,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text('Tomar foto del paquete (' + widget.photos.toString() + '/4)')),
          ],
        ],
      ),
    );
  }
}

/// Two views of the original map bottom-sheet, not a separate request flow.
class _ParcelTwoPanels extends StatefulWidget {
  final Widget Function(bool details, VoidCallback forward,
      VoidCallback back) builder;
  const _ParcelTwoPanels({required this.builder});
  @override
  State<_ParcelTwoPanels> createState() => _ParcelTwoPanelsState();
}
class _ParcelTwoPanelsState extends State<_ParcelTwoPanels> {
  bool details = false;
  @override
  Widget build(BuildContext context) => widget.builder(
    details,
    () { FocusScope.of(context).unfocus(); setState(() => details = true); },
    () { FocusScope.of(context).unfocus(); setState(() => details = false); },
  );
}

/// The second panel shares the original trip/offer creation callback.
class _ParcelDetailsSecondPanel extends StatelessWidget {
  final TextEditingController senderName;
  final TextEditingController senderPhone;
  final TextEditingController recipientName;
  final TextEditingController recipientPhone;
  final TextEditingController description;
  final int photoCount;
  final bool photosUploading;
  final bool creating;
  final bool quoting;
  final bool fareReady;
  final VoidCallback onPhotos;
  final VoidCallback onBack;
  final VoidCallback onCreate;
  const _ParcelDetailsSecondPanel({
    required this.senderName, required this.senderPhone,
    required this.recipientName, required this.recipientPhone,
    required this.description, required this.photoCount,
    required this.photosUploading, required this.creating,
    required this.quoting, required this.fareReady,
    required this.onPhotos, required this.onBack,
    required this.onCreate,
  });
  @override
  Widget build(BuildContext context) {
    final dark = _riderHomeDark(context);
    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF121212) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: const [BoxShadow(
          color: Color(0x26000000), blurRadius: 28,
          offset: Offset(0, -6))],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 7),
            Center(child: Container(
              width: 42, height: 4,
              decoration: BoxDecoration(
                color: PassengerPalette.border(context),
                borderRadius: BorderRadius.circular(99)))),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 7, 16, 4),
              child: Row(children: [
                IconButton(
                  onPressed: onBack,
                  icon: Icon(Icons.arrow_back_rounded,
                    color: PassengerPalette.text(context)),
                  tooltip: 'Volver al precio'),
                Expanded(child: Text('Detalles de la solicitud',
                  style: TextStyle(color: PassengerPalette.text(context),
                    fontSize: 19, fontWeight: FontWeight.w900))),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ParcelCollapsedFields(
                    fromName: senderName, fromPhone: senderPhone,
                    toName: recipientName, toPhone: recipientPhone,
                    description: description, photos: photoCount,
                    uploading: photosUploading, onPhotos: onPhotos),
                  const SizedBox(height: 5),
                ],
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(
                18, 10, 18, 10 + MediaQuery.viewPaddingOf(context).bottom),
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF151515)
                    : const Color(0xFFFDFDFD),
                border: Border(top: BorderSide(
                  color: PassengerPalette.border(context)))),
              child: SizedBox(
                height: 52,
                child: FilledButton(
                  key: const ValueKey('parcel-details-continue'),
                  onPressed: creating || quoting || photosUploading ||
                          !fareReady ? null : onCreate,
                  style: _passengerMainButton(),
                  child: creating
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Continuar'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RideServiceChooserPanel extends StatelessWidget {
  // Null en la demostración: sin servicio no se muestran anuncios.
  final ExpressService? service;
  final String? zoneId;
  final String serviceType;
  final bool parcelAvailable;
  final String? parcelKind;
  final ValueChanged<String> onParcelKind;
  final TextEditingController parcelSenderName;
  final TextEditingController parcelSenderPhone;
  final TextEditingController parcelRecipientName;
  final TextEditingController parcelRecipientPhone;
  final TextEditingController parcelDescription;
  final int parcelPhotoCount;
  final bool parcelPhotosUploading;
  final VoidCallback onAddParcelPhotos;
  final ValueChanged<String> onType;
  final List<Map<String, dynamic>> services;
  final Map<String, dynamic> settings;
  final String? zoneName;
  final String currencyCode;
  final String category;
  final String payment;
  final num fare;
  final num minimumFare;
  final bool fareReady;
  final bool fixedPrice;
  final Map<String, double> serviceFares;
  final RidePriceChoice? priceChoice;
  final Map<String, dynamic>? demandQuote;
  final DateTime? scheduledFor;
  final double? routeDistanceKm;
  final int? routeDurationMinutes;
  final bool routing;
  final PickedLocation? pickup;
  final bool quoting;
  final bool creating;
  final VoidCallback onReviewRoute;
  final VoidCallback onRetryFare;
  final ValueChanged<String> onCategory;
  final ValueChanged<num> onFare;
  final VoidCallback onEditFare;
  final VoidCallback onSchedule;
  final VoidCallback onPayment;
  final bool useWalletMixed;
  final ValueChanged<bool>? onUseWalletMixed;
  final String benefitCouponCode;
  final double benefitCouponDiscount;
  final bool benefitCouponAuto;

  /// Falso si el servicio solo tiene precio ofertado: no se muestran cupones.
  final bool couponsAllowed;
  final VoidCallback? onRemoveCoupon;
  final VoidCallback onCoupon;
  final List<Map<String, dynamic>> availableCoupons;
  final ValueChanged<String>? onAddCoupon;
  final VoidCallback onCreate;

  const _RideServiceChooserPanel({
    this.service,
    this.zoneId,
    required this.serviceType,
    required this.parcelAvailable,
    required this.parcelKind,
    required this.onParcelKind,
    required this.parcelSenderName,
    required this.parcelSenderPhone,
    required this.parcelRecipientName,
    required this.parcelRecipientPhone,
    required this.parcelDescription,
    required this.parcelPhotoCount,
    required this.parcelPhotosUploading,
    required this.onAddParcelPhotos,
    required this.onType,
    required this.services,
    required this.settings,
    required this.zoneName,
    required this.currencyCode,
    required this.category,
    required this.payment,
    required this.fare,
    required this.minimumFare,
    required this.fareReady,
    this.fixedPrice = false,
    this.serviceFares = const <String, double>{},
    this.priceChoice,
    this.demandQuote,
    required this.scheduledFor,
    required this.routeDistanceKm,
    required this.routeDurationMinutes,
    required this.routing,
    this.pickup,
    required this.quoting,
    required this.creating,
    required this.onReviewRoute,
    required this.onRetryFare,
    required this.onCategory,
    required this.onFare,
    required this.onEditFare,
    required this.onSchedule,
    required this.onPayment,
    this.useWalletMixed = false,
    this.onUseWalletMixed,
    required this.benefitCouponCode,
    this.benefitCouponDiscount = 0,
    this.benefitCouponAuto = false,
    this.couponsAllowed = true,
    this.onRemoveCoupon,
    required this.onCoupon,
    this.availableCoupons = const [],
    this.onAddCoupon,
    required this.onCreate,
  });

  Map<String, dynamic> get selectedService {
    for (final service in services) {
      if (service['service_key']?.toString() == category) return service;
    }
    return services.isNotEmpty ? services.first : _fallbackRideServices.first;
  }

  String get selectedLabel => serviceType == 'delivery'
      ? 'Envíos'
      : (selectedService['name']?.toString() ?? 'Express');

  bool get selectedAvailable => serviceType == 'delivery'
      ? parcelAvailable
      : selectedService['enabled'] != false;

  IconData get selectedIcon => serviceType == 'delivery'
      ? Icons.inventory_2_outlined
      : _rideServiceIcon(selectedService);

  int get selectedSeats => _rideServiceSeats(selectedService);

  void _changeFare(double delta) {
    if (quoting || !fareReady) return;
    final clp = currencyCode.toUpperCase() == 'CLP';
    final next = (fare.toDouble() + delta)
        .clamp(minimumFare.toDouble(), 9999999.0);
    onFare(clp ? next.ceil() : double.parse(next.toStringAsFixed(2)));
  }

  @override
  Widget build(BuildContext context) {
    if (serviceType != 'delivery') return _buildChooser(context);
    return _ParcelTwoPanels(builder: (details, forward, back) =>
      details
        ? _ParcelDetailsSecondPanel(
            senderName: parcelSenderName, senderPhone: parcelSenderPhone,
            recipientName: parcelRecipientName,
            recipientPhone: parcelRecipientPhone,
            description: parcelDescription,
            photoCount: parcelPhotoCount,
            photosUploading: parcelPhotosUploading,
            creating: creating, quoting: quoting, fareReady: fareReady,
            onPhotos: onAddParcelPhotos,
            onBack: back, onCreate: onCreate)
        : _buildChooser(context, onDetails: forward));
  }

  Widget _buildChooser(BuildContext context, {VoidCallback? onDetails}) {
    final dark = _riderHomeDark(context);
    final surface = dark ? const Color(0xFF121212) : Colors.white;

    if (services.isEmpty && !(serviceType == 'delivery' && parcelAvailable)) {
      return Container(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26000000),
              blurRadius: 28,
              offset: Offset(0, -6),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xFF444444)
                        : PassengerPalette.fieldLine,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(height: 22),
                const CircleAvatar(
                  radius: 30,
                  backgroundColor: Color(0xFFFFF4E5),
                  child: Icon(
                    Icons.location_off_outlined,
                    color: Color(0xFFB54708),
                    size: 30,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Fuera de cobertura',
                  style: TextStyle(
                    color: PassengerPalette.text(context),
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Este punto de origen no pertenece a una zona activa de Express. Cambia el origen para ver los servicios y tarifas disponibles.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: PassengerPalette.muted(context),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: onReviewRoute,
                    icon: const Icon(Icons.edit_location_alt_outlined),
                    label: const Text('Cambiar origen'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return _RouteCard(panel: this, onDetails: onDetails);
  }
}

/// Diálogo para escribir un cupón: amplio, con texto de ayuda completo y sin
/// mencionar formas de pago que aquí no existen.
String _availableCouponLabel(Map<String, dynamic> c, String currency) {
  final value = asDouble(c['value']);
  if (c['discount_type'] == 'percent' && value != null) {
    final text = value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toString();
    return '$text%';
  }
  return _rideMoney(asDouble(c['discount']) ?? value ?? 0, currency);
}

/// Origen del cupón para mostrarlo en la ventana de cupones.
String _couponOriginLabel(Map<String, dynamic> c) {
  switch (c['source']?.toString()) {
    case 'gift':
      return 'REGALO';
    case 'activation':
    case 'loyalty':
      return 'GANADO';
    default:
      return 'CÓDIGO';
  }
}

String _couponExpiryLabel(Map<String, dynamic> c) {
  final raw = c['expires_at']?.toString();
  final date = raw == null ? null : DateTime.tryParse(raw)?.toLocal();
  if (date == null) return '';
  const months = [
    'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
    'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
  ];
  return 'Vence el ${date.day} de ${months[date.month - 1]}';
}

/// Ventana de cupones del pasajero: escribir un código, ver el cupón puesto
/// (con «Quitar») y volver a poner cualquiera de los que tiene.
/// Devuelve el código elegido, '' para quitar el puesto, o null si se cierra.
class _CouponSheet extends StatefulWidget {
  const _CouponSheet({
    required this.appliedCode,
    required this.appliedInfo,
    required this.appliedDiscount,
    required this.available,
    required this.currency,
  });

  final String appliedCode;
  final Map<String, dynamic>? appliedInfo;
  final double appliedDiscount;
  final List<Map<String, dynamic>> available;
  final String currency;

  @override
  State<_CouponSheet> createState() => _CouponSheetState();
}

class _CouponSheetState extends State<_CouponSheet> {
  final TextEditingController _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Widget _couponCard(
    BuildContext context, {
    required Map<String, dynamic>? info,
    required String code,
    required bool applied,
    required String actionLabel,
    required VoidCallback onTap,
  }) {
    final green = PassengerPalette.green;
    final accent = applied ? green : PassengerPalette.blue;
    final label = info == null
        ? code
        : '$code · −${_availableCouponLabel(info, widget.currency)}';
    final origin = info == null ? null : _couponOriginLabel(info);
    final expiry = info == null ? '' : _couponExpiryLabel(info);
    final cashOnly = !applied && info?['cash_only'] == true;
    final detail = applied && widget.appliedDiscount > 0
        ? 'Ahorras ${_rideMoney(widget.appliedDiscount, widget.currency)} en este viaje'
        : (cashOnly
            ? (expiry.isEmpty ? couponCashOnlyNote : '$couponCashOnlyNote · $expiry')
            : expiry);
    return Material(
      color: PassengerPalette.surface(context),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: ValueKey('coupon-sheet-card-$code'),
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: applied ? green : PassengerPalette.border(context), width: 1.2),
          ),
          child: Row(
            children: [
              Icon(
                origin == 'REGALO'
                    ? Icons.card_giftcard_rounded
                    : Icons.local_offer_rounded,
                size: 22,
                color: accent,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            color: PassengerPalette.text(context),
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (origin != null && origin != 'CÓDIGO')
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: .14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              origin,
                              style: TextStyle(
                                color: accent,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: .4,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (detail.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          detail,
                          style: TextStyle(
                              color: PassengerPalette.muted(context), fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                constraints: const BoxConstraints(minHeight: 38),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(19),
                  border: Border.all(
                    color: PassengerPalette.accent(context),
                    width: 1.5,
                  ),
                ),
                child: Text(
                  actionLabel,
                  style: TextStyle(
                    color: PassengerPalette.accent(context),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasApplied = widget.appliedCode.isNotEmpty;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: BoxDecoration(
          color: PassengerPalette.surface(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: PassengerPalette.border(context),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Tus cupones',
                        style: TextStyle(
                          color: PassengerPalette.text(context),
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('coupon-sheet-close'),
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                      color: PassengerPalette.muted(context),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('coupon-sheet-input'),
                        controller: _code,
                        textCapitalization: TextCapitalization.characters,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (v) {
                          final code = v.trim().toUpperCase();
                          if (code.isNotEmpty) Navigator.pop(context, code);
                        },
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Escribe un código',
                          helperText: 'Se aplica a viajes con precio fijo.',
                          helperMaxLines: 2,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 14),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        key: const ValueKey('coupon-sheet-add'),
                        onPressed: _code.text.trim().isEmpty
                            ? null
                            : () => Navigator.pop(
                                context, _code.text.trim().toUpperCase()),
                        style: FilledButton.styleFrom(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        child: const Text('Agregar'),
                      ),
                    ),
                  ],
                ),
                if (hasApplied) ...[
                  const SizedBox(height: 14),
                  _sectionLabel(context, 'Puesto en este viaje'),
                  const SizedBox(height: 6),
                  _couponCard(
                    context,
                    info: widget.appliedInfo,
                    code: widget.appliedCode,
                    applied: true,
                    actionLabel: 'Quitar',
                    onTap: () => Navigator.pop(context, ''),
                  ),
                ],
                if (widget.available.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _sectionLabel(
                      context, hasApplied ? 'Otros cupones tuyos' : 'Tus cupones'),
                  const SizedBox(height: 6),
                  for (final c in widget.available)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _couponCard(
                        context,
                        info: c,
                        code: c['code']?.toString() ?? '',
                        applied: false,
                        actionLabel: c['cash_only'] == true
                            ? 'Efectivo'
                            : (hasApplied ? 'Cambiar' : 'Poner'),
                        onTap: () => Navigator.pop(
                            context, c['code']?.toString() ?? ''),
                      ),
                    ),
                ],
                if (!hasApplied && widget.available.isEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Todavía no tienes cupones guardados. Si te regalaron uno, escribe su código arriba.',
                    style:
                        TextStyle(color: PassengerPalette.muted(context), fontSize: 13),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  'Solo se usa un cupón por viaje. Los de regalo se cargan en una sola cuenta.',
                  style: TextStyle(color: PassengerPalette.muted(context), fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(BuildContext context, String text) {
    return Text(
      text,
      style: TextStyle(
        color: PassengerPalette.muted(context),
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

/// Esqueleto de carga con brillo animado: evita que la tarjeta se vea en blanco.
class _RideShimmer extends StatefulWidget {
  final double? width;
  final double height;
  final double radius;

  const _RideShimmer({this.width, required this.height, this.radius = 10});

  @override
  State<_RideShimmer> createState() => _RideShimmerState();
}

class _RideShimmerState extends State<_RideShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = _riderHomeDark(context);
    final base = dark ? const Color(0xFF262626) : const Color(0xFFF1F5F9);
    final glow = dark ? const Color(0xFF343434) : const Color(0xFFE3E8F0);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          gradient: LinearGradient(
            begin: Alignment(-1.5 + 3 * _c.value, 0),
            end: Alignment(-0.5 + 3 * _c.value, 0),
            colors: [base, glow, base],
          ),
        ),
      ),
    );
  }
}

/// Viaje programado ya aceptado por un conductor: es un aviso, el viaje real
/// se activa 3 minutos antes de la hora.
class _ReservedScheduledRideCard extends StatelessWidget {
  final Map<String, dynamic> ride;
  final Map<String, dynamic>? driver;
  final Map<String, dynamic>? driverProfile;
  final VoidCallback onCancel;

  const _ReservedScheduledRideCard({
    super.key,
    required this.ride,
    required this.driver,
    required this.driverProfile,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final at =
        DateTime.tryParse(ride['scheduled_for']?.toString() ?? '')?.toLocal();
    final name = (driver?['full_name']?.toString().trim().isNotEmpty ?? false)
        ? driver!['full_name'].toString().trim()
        : 'Un conductor';
    final vehicle = driverProfile?['vehicle_summary']?.toString() ?? '';
    final rating = asDouble(driverProfile?['rating']);
    final when = at == null ? 'la hora programada' : _driverScheduleLabel(at);
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: PassengerPalette.greenLight,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: PassengerPalette.greenBorder),
          ),
          // Fondo verde claro fijo: el texto es oscuro también en modo oscuro.
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: PassengerPalette.ink),
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: PassengerPalette.green,
                    child: Icon(Icons.verified_rounded, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '$name aceptó tu viaje programado',
                      key: const ValueKey('passenger-scheduled-reserved-title'),
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              if (vehicle.isNotEmpty || rating != null) ...[
                const SizedBox(height: 8),
                Text(
                  [
                    if (vehicle.isNotEmpty) vehicle,
                    if (rating != null) '★ ${rating.toStringAsFixed(1)}',
                  ].join(' · '),
                  style: const TextStyle(color: PassengerPalette.inkSoft),
                ),
              ],
              const SizedBox(height: 12),
              _driverScheduleBanner(
                'Tu viaje comenzará a las $when',
                'Tu conductor saldrá hacia ti unos minutos antes.',
              ),
              const SizedBox(height: 10),
              Text(
                '${ride['pickup_address'] ?? 'Resolviendo ubicación…'} → ${ride['destination_address'] ?? 'Resolviendo ubicación…'}',
                style: const TextStyle(color: PassengerPalette.inkSoft),
              ),
            ],
          ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton.icon(
            onPressed: onCancel,
            style: OutlinedButton.styleFrom(
              foregroundColor: PassengerPalette.accent(context),
              side: BorderSide(
                color: PassengerPalette.isDark(context)
                    ? PassengerPalette.border(context)
                    : PassengerPalette.fieldLine,
              ),
              shape: const StadiumBorder(),
              textStyle: const TextStyle(fontWeight: FontWeight.w800),
            ),
            icon: const Icon(Icons.close_rounded, size: 19),
            label: Text(ride['service_mode'] == 'parcel'
                ? 'Cancelar envío'
                : 'Cancelar viaje programado'),
          ),
        ),
      ],
    );
  }
}

/// Reserva de un viaje programado: el conductor queda en espera hasta que se activa el viaje.
class _DriverScheduledReservationCard extends StatelessWidget {
  final Map<String, dynamic> reservation;
  final VoidCallback? onRelease;

  const _DriverScheduledReservationCard({
    required this.reservation,
    required this.onRelease,
  });

  @override
  Widget build(BuildContext context) {
    final at = DateTime.tryParse(reservation['scheduled_for']?.toString() ?? '')
        ?.toLocal();
    final when = at == null ? 'la hora programada' : _driverScheduleLabel(at);
    final canRelease = at != null &&
        at.isAfter(DateTime.now().add(const Duration(minutes: 3))) &&
        onRelease != null;
    final fare = asDouble(reservation['proposed_fare']);
    return Container(
      key: const ValueKey('driver-scheduled-reservation'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF7F0),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFB5E1C8)),
      ),
      // Fondo verde claro fijo: el texto es oscuro también en modo oscuro.
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Color(0xFF12372F)),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PROGRAMADO · $when',
            style: const TextStyle(
              color: Color(0xFF0B6B5F),
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Viaje programado aceptado',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 10),
          _driverScheduleBanner(
            'Tu viaje comenzará a las $when',
            'No recibirás otras solicitudes hasta entonces. El viaje se activará 3 minutos antes.',
            key: const ValueKey('driver-scheduled-reservation-line'),
          ),
          const SizedBox(height: 10),
          Text(
            '${reservation['pickup_address'] ?? ''} → ${reservation['destination_address'] ?? ''}',
            style: const TextStyle(color: expressMuted),
          ),
          if (fare != null) ...[
            const SizedBox(height: 6),
            Text(
              'Precio fijo ${fare.toStringAsFixed(2)}',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: null,
              style: FilledButton.styleFrom(
                disabledBackgroundColor: const Color(0xFFCFE6DA),
                disabledForegroundColor: const Color(0xFF4A6B5F),
              ),
              child: const Text('Aún no puedes iniciar el viaje'),
            ),
          ),
          if (canRelease) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const ValueKey('driver-scheduled-release'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0B6B5F),
                  side: const BorderSide(color: Color(0xFF0B6B5F)),
                ),
                onPressed: onRelease,
                icon: const Icon(Icons.undo_rounded),
                label: const Text('Liberar viaje'),
              ),
            ),
          ],
        ],
      ),
      ),
    );
  }
}

class _ScheduledRideCard extends StatelessWidget {
  final Map<String, dynamic> ride;
  final VoidCallback onCancel;

  const _ScheduledRideCard({
    required this.ride,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final scheduled =
        DateTime.tryParse(ride['scheduled_for']?.toString() ?? '')?.toLocal();

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: PassengerPalette.blueLight,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: PassengerPalette.blueBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  CircleAvatar(
                    backgroundColor: PassengerPalette.blue,
                    child: Icon(Icons.event_available_rounded, color: Colors.white),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Viaje programado',
                      style: TextStyle(
                        color: PassengerPalette.ink,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                scheduled == null
                    ? 'Horario programado'
                    : _formatSchedule(scheduled),
                style: const TextStyle(
                  color: PassengerPalette.blue,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 5),
              Text(
          (ride['pickup_address']?.toString() ?? 'Resolviendo ubicación…') +
                    ' → ' +
              (ride['destination_address']?.toString() ??
                  'Resolviendo ubicación…'),
                style: const TextStyle(color: PassengerPalette.inkSoft),
              ),
              const SizedBox(height: 8),
              Text(
                'Los conductores recibirán tu viaje ' +
                    expressScheduledPublishLeadMinutes.toString() +
                    ' minutos antes de la hora programada.',
                style: const TextStyle(color: PassengerPalette.inkSoft),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton.icon(
            onPressed: onCancel,
            style: OutlinedButton.styleFrom(
              foregroundColor: PassengerPalette.accent(context),
              side: BorderSide(
                color: PassengerPalette.isDark(context)
                    ? PassengerPalette.border(context)
                    : PassengerPalette.fieldLine,
              ),
              shape: const StadiumBorder(),
              textStyle: const TextStyle(fontWeight: FontWeight.w800),
            ),
            icon: const Icon(Icons.close_rounded, size: 19),
            label: Text(ride['service_mode'] == 'parcel'
                ? 'Cancelar envío'
                : 'Cancelar viaje programado'),
          ),
        ),
      ],
    );
  }
}

class _RadarPulse extends StatefulWidget {
  const _RadarPulse();

  @override
  State<_RadarPulse> createState() => _RadarPulseState();
}

class _RadarPulseState extends State<_RadarPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller;

  @override
  void initState() {
    super.initState();
    controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 66,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          return Stack(
            alignment: Alignment.center,
            children: [
              for (var i = 0; i < 3; i++)
                Builder(
                  builder: (context) {
                    final progress = (controller.value + i / 3) % 1.0;
                    final opacity =
                        (1.0 - progress).clamp(0.0, 1.0).toDouble();
                    return Transform.scale(
                      scale: .55 + progress * .70,
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: expressBlue.withValues(alpha: opacity * .42),
                            width: 2,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: Color(0xFFEAF2FF),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.radar_rounded,
                  color: expressBlue,
                  size: 22,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SearchFareDialog extends StatefulWidget {
  final num initialFare;
  final String currency;
  final num step;

  const _SearchFareDialog({
    required this.initialFare,
    required this.currency,
    required this.step,
  });

  @override
  State<_SearchFareDialog> createState() => _SearchFareDialogState();
}

class _SearchFareDialogState extends State<_SearchFareDialog> {
  // La oferta confirmada al abrir el panel es el piso: no se puede bajar de ella.
  late num offer = widget.initialFare;
  late final num step = widget.step;
  String? message;

  bool get _canDecrease => offer - step >= widget.initialFare;

  void _change(num delta) {
    final next = offer + delta;
    if (next < widget.initialFare) {
      setState(() => message = 'No puedes bajar de la oferta confirmada.');
      return;
    }
    setState(() {
      offer = next;
      message = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Ajusta tu oferta'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton.filledTonal(
                tooltip: 'Bajar',
                onPressed: _canDecrease ? () => _change(-step) : null,
                icon: const Icon(Icons.remove_rounded),
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _rideMoney(offer, widget.currency),
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Subir',
                onPressed: () => _change(step),
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Cada ajuste es ${_rideMoney(step, widget.currency)}.',
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
          if (message != null) ...[
            const SizedBox(height: 8),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: scheme.error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Volver'),
        ),
        FilledButton(
          onPressed: offer > widget.initialFare
              ? () => Navigator.pop(context, offer)
              : null,
          child: const Text('Buscar 3 min más'),
        ),
      ],
    );
  }
}

class _SearchRoundDecisionDialog extends StatefulWidget {
  final double currentFare;
  final String currency;
  final bool isParcel;

  const _SearchRoundDecisionDialog({
    required this.currentFare,
    required this.currency,
    this.isParcel = false,
  });

  @override
  State<_SearchRoundDecisionDialog> createState() =>
      _SearchRoundDecisionDialogState();
}

class _SearchRoundDecisionDialogState
    extends State<_SearchRoundDecisionDialog> {
  Timer? timer;
  int remaining = 30;
  late final DateTime expiresAt;

  @override
  void initState() {
    super.initState();
    expiresAt = DateTime.now().toUtc().add(const Duration(seconds: 30));
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final next = expiresAt
          .difference(DateTime.now().toUtc())
          .inSeconds
          .clamp(0, 30)
          .toInt();
      if (next <= 0) {
        timer?.cancel();
        Navigator.pop(context, 'cancel');
        return;
      }
      if (next != remaining) {
        setState(() => remaining = next);
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExpressJourneyDialog(
      icon: Icons.radar_rounded,
      title: '¿Seguimos buscando?',
      subtitle: 'Seguimos buscando un conductor para tu '
          '${widget.isParcel ? 'envío' : 'viaje'}. '
          'Puedes ampliar la búsqueda por 3 minutos, mejorar tu oferta '
          'o cancelar.',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              color: const Color(0xFF0B57D0).withValues(alpha: .08),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: const Color(0xFF0B57D0).withValues(alpha: .16),
              ),
            ),
            child: Column(
              children: [
                Text(
                  'TU OFERTA ACTUAL',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .8,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _rideMoney(widget.currentFare, widget.currency),
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(Icons.timer_outlined, color: scheme.onSurfaceVariant, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Se cancelará automáticamente en $remaining s',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: remaining / 30,
              minHeight: 5,
            ),
          ),
        ],
      ),
      actions: [
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, 'continue'),
          icon: const Icon(Icons.search_rounded),
          label: const Text('Seguir buscando 3 min'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => Navigator.pop(context, 'raise'),
          icon: const Icon(Icons.trending_up_rounded),
          label: const Text('Subir mi oferta'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, 'cancel'),
          child: const Text('Cancelar búsqueda'),
        ),
      ],
    );

  }
}


class _PassengerSearchStatusCard extends StatefulWidget {
  final Map<String, dynamic> ride;
  final int viewedCount;
  final List<Map<String, dynamic>> viewers;
  final int nearbyCount;
  final bool autoAcceptNearest;
  final ValueChanged<bool> onAutoAcceptNearest;
  final VoidCallback onCancel;

  const _PassengerSearchStatusCard({
    required this.ride,
    required this.viewedCount,
    required this.viewers,
    required this.nearbyCount,
    required this.autoAcceptNearest,
    required this.onAutoAcceptNearest,
    required this.onCancel,
  });

  @override
  State<_PassengerSearchStatusCard> createState() =>
      _PassengerSearchStatusCardState();
}

class _PassengerSearchStatusCardState
    extends State<_PassengerSearchStatusCard> {
  Timer? timer;
  DateTime now = DateTime.now().toUtc();

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => now = DateTime.now().toUtc());
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final expiresAt =
        DateTime.tryParse(widget.ride['expires_at']?.toString() ?? '')?.toUtc();
    final remaining = expiresAt == null
        ? 0
        : expiresAt.difference(now).inSeconds.clamp(0, 9999);
    const total = 180;
    final elapsed = (total - remaining).clamp(0, total);
    final progress = (remaining / total).clamp(0.0, 1.0).toDouble();

    String title;
    String subtitle;
    // Con cupón el precio es fijo (el conductor solo acepta o rechaza).
    final fixedWithCoupon = widget.ride['pricing_mode']?.toString() == 'fixed' &&
        (widget.ride['benefit_coupon_code']?.toString() ?? '').isNotEmpty;
    if (elapsed < 36) {
      title = fixedWithCoupon ? 'Buscando conductor' : 'Ofreciendo tu tarifa';
      subtitle = widget.nearbyCount > 0
          ? '${widget.nearbyCount} conductores están cerca'
          : 'Esperando que un conductor responda';
    } else if (elapsed < 55) {
      title = 'Esperando respuestas';
      subtitle = 'Tú eliges al conductor que prefieras';
    } else {
      title = 'Buscando más opciones';
      subtitle = 'Ampliando el área de búsqueda';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.viewedCount > 0) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  '${widget.viewedCount} ${widget.viewedCount == 1 ? 'conductor está viendo' : 'conductores están viendo'} tu solicitud',
                  style: TextStyle(
                    color: PassengerPalette.text(context),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _DriverViewerStack(
                viewers: widget.viewers,
                total: widget.viewedCount,
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        Container(
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
          decoration: BoxDecoration(
            color: PassengerPalette.surface(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: PassengerPalette.border(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: PassengerPalette.blue.withValues(alpha: .12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.radar_rounded,
                      color: PassengerPalette.accent(context),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: PassengerPalette.text(context),
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: PassengerPalette.muted(context),
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (remaining > 0)
                    Text(
                      '${(remaining ~/ 60).toString()}:${(remaining % 60).toString().padLeft(2, '0')}',
                      style: TextStyle(
                        color: PassengerPalette.text(context),
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 9),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 3,
                  backgroundColor: PassengerPalette.border(context),
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(PassengerPalette.blue),
                ),
              ),
              if ((asDouble(widget.ride['rain_surcharge']) ?? 0) > 0) ...[
                const SizedBox(height: 8),
                RainSurchargeLine(
                  key: const ValueKey('rain-surcharge-search-line'),
                  compact: true,
                  text: 'Tu oferta incluye adicional por lluvia + ' +
                      _rideMoney(asDouble(widget.ride['rain_surcharge']),
                          widget.ride['currency']),
                ),
              ],
              if (widget.nearbyCount > 0) ...[
                const SizedBox(height: 7),
                Text(
                  '${widget.nearbyCount} ${widget.nearbyCount == 1 ? 'vehículo disponible' : 'vehículos disponibles'} cerca',
                  style: TextStyle(
                    color: PassengerPalette.accent(context),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
          decoration: BoxDecoration(
            color: PassengerPalette.surface(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: PassengerPalette.border(context)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Aceptar automáticamente al más cercano',
                      style: TextStyle(
                        color: PassengerPalette.text(context),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Se elegirá la oferta con menor tiempo de llegada.',
                      style: TextStyle(
                        color: PassengerPalette.muted(context),
                        fontSize: 9.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch.adaptive(
                value: widget.autoAcceptNearest,
                onChanged: widget.onAutoAcceptNearest,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 40,
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: widget.onCancel,
            icon: const Icon(Icons.close_rounded, size: 18),
            label: const Text('Cancelar búsqueda'),
            style: OutlinedButton.styleFrom(
              foregroundColor: PassengerPalette.red,
              side: BorderSide(
                color: PassengerPalette.red.withValues(alpha: .55),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PresentedPassengerOffer {
  final String presentationKey;
  final String offerId;
  final Map<String, dynamic> offer;
  DateTime? visibleUntil;

  _PresentedPassengerOffer({
    required this.presentationKey,
    required this.offerId,
    required this.offer,
  });
}

class _OffersCard extends StatefulWidget {
  final Map<String, dynamic> ride;
  final List<Map<String, dynamic>> offers;
  final int viewedCount;
  final List<Map<String, dynamic>> viewers;
  final int nearbyCount;
  final bool autoAcceptNearest;
  final ValueChanged<bool> onAutoAcceptNearest;
  final ValueChanged<Map<String, dynamic>> onOffer;
  final ValueChanged<Map<String, dynamic>> onDecline;
  final ValueChanged<Map<String, dynamic>> onExpire;
  final VoidCallback onCancel;
  // Interruptor del panel: app_settings.passenger_offer_card_v2_enabled.
  final bool redesign;

  /// Zona del viaje, para el horario de la sombrilla.
  final String? zoneId;

  const _OffersCard({
    super.key,
    this.redesign = false,
    this.zoneId,
    required this.ride,
    required this.offers,
    required this.viewedCount,
    required this.viewers,
    required this.nearbyCount,
    required this.autoAcceptNearest,
    required this.onAutoAcceptNearest,
    required this.onOffer,
    required this.onDecline,
    required this.onExpire,
    required this.onCancel,
  });

  @override
  State<_OffersCard> createState() => _OffersCardState();
}

class _OffersCardState extends State<_OffersCard> {
  static const int _maxVisibleOffers = 3;
  Timer? timer;
  DateTime now = DateTime.now().toUtc();
  final List<_PresentedPassengerOffer> visibleOffers = [];
  final List<_PresentedPassengerOffer> queuedOffers = [];
  final Set<String> seenOfferKeys = <String>{};

  /// Dentro del horario de Moto Plus (6:00 a 18:00 de la zona). El horario lo
  /// decide el servidor; si no responde, la franja no se muestra.
  bool umbrellaHours = false;

  Future<void> _loadUmbrellaHours() async {
    final zoneId = widget.zoneId;
    if (zoneId == null || zoneId.isEmpty) return;
    try {
      final open = await supabase.rpc('moto_comfort_window_open_for_v1',
          params: {'p_zone_id': zoneId}).timeout(const Duration(seconds: 4));
      if (mounted) setState(() => umbrellaHours = open == true);
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadUmbrellaHours());
    _syncOfferQueue();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final tick = DateTime.now().toUtc();
      final expired = visibleOffers
          .where((item) =>
              item.visibleUntil != null &&
              !item.visibleUntil!.isAfter(tick))
          .toList();

      if (expired.isNotEmpty) {
        visibleOffers.removeWhere(expired.contains);
        for (final item in expired) {
          final hasNewerPresentation =
              visibleOffers.any((other) => other.offerId == item.offerId) ||
                  queuedOffers.any((other) => other.offerId == item.offerId);
          if (!hasNewerPresentation) {
            widget.onExpire(item.offer);
          }
        }
        _fillVisibleSlots(tick);
      }

      setState(() => now = tick);
    });
  }

  @override
  void didUpdateWidget(covariant _OffersCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncOfferQueue();
  }

  String _presentationKey(Map<String, dynamic> offer) {
    return (offer['id']?.toString() ?? '') +
        ':' +
        (offer['created_at']?.toString() ?? '') +
        ':' +
        (offer['proposed_fare']?.toString() ?? '');
  }

  void _syncOfferQueue() {
    final activeIds = widget.offers
        .map((offer) => offer['id']?.toString())
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();

    visibleOffers.removeWhere((item) => !activeIds.contains(item.offerId));
    queuedOffers.removeWhere((item) => !activeIds.contains(item.offerId));

    final incoming = List<Map<String, dynamic>>.from(widget.offers)
      ..sort((a, b) {
        final aTime =
            DateTime.tryParse(a['created_at']?.toString() ?? '') ??
                DateTime.fromMillisecondsSinceEpoch(0);
        final bTime =
            DateTime.tryParse(b['created_at']?.toString() ?? '') ??
                DateTime.fromMillisecondsSinceEpoch(0);
        return aTime.compareTo(bTime);
      });

    var added = false;
    for (final offer in incoming) {
      final id = offer['id']?.toString();
      if (id == null || id.isEmpty) continue;
      final key = _presentationKey(offer);
      if (seenOfferKeys.contains(key)) {
        // Realtime can deliver a bare offer before the secure RPC supplies
        // driver_profiles.profile_photo_path. Refresh the existing visible
        // presentation instead of keeping its initial incomplete snapshot.
        for (final item in [...visibleOffers, ...queuedOffers]) {
          if (item.presentationKey == key) {
            final merged = refreshedPassengerOffer(item.offer, offer);
            item.offer
              ..clear()
              ..addAll(merged);
            break;
          }
        }
        continue;
      }

      // Una reoferta del mismo conductor conserva la presentación anterior
      // y entra debajo como una nueva versión. El backend reutiliza el mismo
      // id por conductor, por eso la clave de presentación incluye fecha/monto.
      seenOfferKeys.add(key);
      queuedOffers.add(
        _PresentedPassengerOffer(
          presentationKey: key,
          offerId: id,
          offer: Map<String, dynamic>.from(offer),
        ),
      );
      added = true;
    }

    _fillVisibleSlots(DateTime.now().toUtc());
    if (added) {
      // Pasajero: solo un sonido corto que avisa que entró una oferta.
      startExpressAlertSound(durationSeconds: 2);
    }
  }

  void _fillVisibleSlots(DateTime startedAt) {
    while (visibleOffers.length < _maxVisibleOffers &&
        queuedOffers.isNotEmpty) {
      final item = queuedOffers.removeAt(0);
      final createdAt =
          DateTime.tryParse(item.offer['created_at']?.toString() ?? '')
              ?.toUtc();
      final serverExpiresAt =
          DateTime.tryParse(item.offer['expires_at']?.toString() ?? '')
              ?.toUtc();

      // El servidor define el vencimiento. 30 s es solo el fallback para
      // respuestas antiguas sin expires_at.
      final deadline = serverExpiresAt ??
          (createdAt ?? startedAt).add(const Duration(seconds: 30));

      item.visibleUntil = deadline;
      if (deadline.isAfter(startedAt)) {
        visibleOffers.add(item);
      } else {
        widget.onExpire(item.offer);
      }
    }
  }

  int _remainingSeconds(_PresentedPassengerOffer item) {
    final until = item.visibleUntil;
    if (until == null) return 30;
    return until.difference(now).inSeconds.clamp(0, 30).toInt();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final expiresAt =
        DateTime.tryParse(widget.ride['expires_at']?.toString() ?? '')?.toUtc();
    final remaining = expiresAt == null
        ? 0
        : expiresAt.difference(now).inSeconds.clamp(0, 9999);
    const total = 180;
    final elapsed = (total - remaining).clamp(0, total);
    final progress =
        (remaining / total).clamp(0.0, 1.0).toDouble();

    String title;
    String subtitle;
    // Con cupón el precio es fijo (el conductor solo acepta o rechaza).
    final fixedWithCoupon = widget.ride['pricing_mode']?.toString() == 'fixed' &&
        (widget.ride['benefit_coupon_code']?.toString() ?? '').isNotEmpty;
    if (elapsed < 36) {
      title = fixedWithCoupon ? 'Buscando conductor' : 'Ofreciendo tu tarifa';
      subtitle = widget.nearbyCount > 0
          ? '${widget.nearbyCount} conductores están cerca'
          : 'Esperando que un conductor responda';
    } else if (elapsed < 55) {
      title = 'Esperando respuestas';
      subtitle = 'Tú eliges al conductor que prefieras';
    } else {
      title = 'Buscando más opciones';
      subtitle = 'Ampliando el área de búsqueda';
    }

    if (widget.redesign && visibleOffers.isNotEmpty) {
      // Rediseño: el encabezado queda fijo y solo las ofertas se desplazan.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _OffersHeaderV2(
            count: visibleOffers.length,
            onCancel: widget.onCancel,
          ),
          const SizedBox(height: 12),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                children: [
                  for (final item in visibleOffers) ...[
                    _PassengerDriverOfferCardV2(
                      offer: item.offer,
                      currency: widget.ride['currency']?.toString() ?? 'BOB',
                      remainingSeconds: _remainingSeconds(item),
                      passengerFare: asDouble(widget.ride['proposed_fare']),
                      serviceKey: widget.ride['category']?.toString(),
                      umbrellaHours: umbrellaHours,
                      onAccept: () => widget.onOffer(item.offer),
                      onReject: () => widget.onDecline(item.offer),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ),
        ],
      );
    }

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (visibleOffers.isNotEmpty) ...[
          if (!widget.redesign) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: widget.onCancel,
              icon: const Icon(Icons.close_rounded, size: 22),
              label: const Text('Cancelar solicitud'),
              style: FilledButton.styleFrom(
                backgroundColor: PassengerPalette.red,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Elige a un conductor',
            style: TextStyle(
              color: PassengerPalette.text(context),
              fontSize: 24,
              fontWeight: FontWeight.w900,
              shadows: const [
                Shadow(
                  color: Color(0x99000000),
                  blurRadius: 8,
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              const Icon(
                Icons.verified_user_rounded,
                color: PassengerPalette.blue,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Todos los conductores están verificados',
                  style: TextStyle(
                    color: PassengerPalette.text(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    shadows: const [
                      Shadow(
                        color: Color(0x99000000),
                        blurRadius: 7,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          ],
          const SizedBox(height: 12),
          for (final item in visibleOffers) ...[
            _PassengerDriverOfferCard(
              offer: item.offer,
              currency: widget.ride['currency']?.toString() ?? 'BOB',
              remainingSeconds: _remainingSeconds(item),
              passengerFare: asDouble(widget.ride['proposed_fare']),
              serviceKey: widget.ride['category']?.toString(),
                      umbrellaHours: umbrellaHours,
              onAccept: () => widget.onOffer(item.offer),
              onReject: () => widget.onDecline(item.offer),
            ),
            const SizedBox(height: 10),
          ],
        ] else ...[
        if (widget.viewedCount > 0) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  '${widget.viewedCount} ${widget.viewedCount == 1 ? 'conductor está viendo' : 'conductores están viendo'} tu solicitud',
                  style: TextStyle(
                    color: PassengerPalette.text(context),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _DriverViewerStack(
                viewers: widget.viewers,
                total: widget.viewedCount,
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        Container(
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
          decoration: BoxDecoration(
            color: PassengerPalette.soft(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: PassengerPalette.border(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: PassengerPalette.blue.withValues(alpha: .12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.radar_rounded,
                      color: PassengerPalette.blue,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: PassengerPalette.text(context),
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: PassengerPalette.muted(context),
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (remaining > 0)
                    Text(
                      '${(remaining ~/ 60).toString()}:${(remaining % 60).toString().padLeft(2, '0')}',
                      style: TextStyle(
                        color: PassengerPalette.text(context),
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                ],
              ),
              ...[
                const SizedBox(height: 9),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 3,
                    backgroundColor: PassengerPalette.border(context),
                    valueColor:
                        const AlwaysStoppedAnimation<Color>(PassengerPalette.blue),
                  ),
                ),
              ],
              if (widget.nearbyCount > 0) ...[
                const SizedBox(height: 7),
                Text(
                  '${widget.nearbyCount} ${widget.nearbyCount == 1 ? 'vehículo disponible' : 'vehículos disponibles'} cerca',
                  style: const TextStyle(
                    color: PassengerPalette.blue,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: PassengerPalette.soft(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: PassengerPalette.border(context)),
          ),
          child: SwitchListTile.adaptive(
            dense: true,
            contentPadding: EdgeInsets.zero,
            value: widget.autoAcceptNearest,
            onChanged: widget.onAutoAcceptNearest,
            title: Text(
              'Aceptar automáticamente al más cercano',
              style: TextStyle(
                color: PassengerPalette.text(context),
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            subtitle: Text(
              'Se elegirá la oferta con menor tiempo de llegada.',
              style: TextStyle(
                color: PassengerPalette.muted(context),
                fontSize: 9.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 40,
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: widget.onCancel,
            icon: const Icon(Icons.close_rounded, size: 18),
            label: const Text('Cancelar búsqueda'),
            style: OutlinedButton.styleFrom(
              foregroundColor: PassengerPalette.red,
              side: BorderSide(
                color: PassengerPalette.red.withValues(alpha: .55),
              ),
            ),
          ),
        ),
        ],
      ],
    );
    // Con el rediseño el contenedor no desplaza: sin ofertas visibles, se desplaza aquí.
    return widget.redesign ? SingleChildScrollView(child: content) : content;
  }
}


class _PassengerDriverOfferCard extends StatelessWidget {
  final Map<String, dynamic> offer;
  final String currency;
  final int remainingSeconds;
  final double? passengerFare;
  final String? serviceKey;
  final bool umbrellaHours;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const _PassengerDriverOfferCard({
    required this.offer,
    required this.currency,
    required this.remainingSeconds,
    required this.passengerFare,
    this.serviceKey,
    this.umbrellaHours = false,
    required this.onAccept,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final user = offer['driver_user'] is Map
        ? Map<String, dynamic>.from(offer['driver_user'] as Map)
        : <String, dynamic>{};
    final profile = offer['driver_profiles'] is Map
        ? Map<String, dynamic>.from(offer['driver_profiles'] as Map)
        : <String, dynamic>{};

    final name = user['full_name']?.toString().trim();
    final avatar = user['avatar_url']?.toString().trim();
    final fare = asDouble(offer['proposed_fare']) ?? 0;
    final eta = (offer['eta_minutes'] as num?)?.toInt();
    // Distancia del conductor al pasajero (calculada en el servidor, 1 decimal).
    final driverKm = asDouble(offer['driver_distance_km']);
    final rating = asDouble(profile['rating']);
    final completedTrips =
        (profile['completed_trips'] as num?)?.toInt() ?? 0;
    final vehicle = profile['vehicle_summary']?.toString().trim();
    final matchesPassengerFare =
        passengerFare != null && (fare - passengerFare!).abs() < .01;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
      decoration: BoxDecoration(
        color: PassengerPalette.soft(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: PassengerPalette.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _rideMoney(fare, currency),
                style: TextStyle(
                  color: PassengerPalette.text(context),
                  fontSize: 23,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (eta != null) ...[
                const SizedBox(width: 8),
                Text(
                  '$eta min',
                  style: TextStyle(
                    color: PassengerPalette.text(context),
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
              if (driverKm != null) ...[
                const SizedBox(width: 8),
                Text(
                  'a ${driverKm.toStringAsFixed(1)} km de ti',
                  style: TextStyle(
                    color: PassengerPalette.text(context),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${remainingSeconds.clamp(0, 30)} s',
                    style: const TextStyle(
                      color: PassengerPalette.blue,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  if (matchesPassengerFare)
                    Container(
                      margin: const EdgeInsets.only(top: 3),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: PassengerPalette.blue.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: const Text(
                        'Tu tarifa',
                        style: TextStyle(
                          color: PassengerPalette.blue,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (umbrellaHours && offer['moto_umbrella'] is bool)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: (offer['moto_umbrella'] == true
                          ? const Color(0xFF2E90FA)
                          : const Color(0xFFF5C451))
                      .withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      offer['moto_umbrella'] == true
                          ? Icons.beach_access_rounded
                          : Icons.two_wheeler_rounded,
                      size: 14,
                      color: PassengerPalette.text(context),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      offer['moto_umbrella'] == true
                          ? 'Con sombrilla'
                          : 'Sin sombrilla',
                      style: TextStyle(
                        color: PassengerPalette.text(context),
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 9),
          Row(
            children: [
              _OfferDriverPortrait(
                driverId: offer['driver_id']?.toString(),
                approvedPath: authorizedOfferPortraitPath(offer),
                fallbackUrl: avatar,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name == null || name.isEmpty ? 'Conductor' : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: PassengerPalette.text(context),
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      (rating == null
                              ? '★ 5.0'
                              : '★ ${rating.toStringAsFixed(2)}') +
                          (completedTrips > 0
                              ? ' · $completedTrips viajes'
                              : ''),
                      style: TextStyle(
                        color: PassengerPalette.muted(context),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (vehicle != null && vehicle.isNotEmpty)
                      Text(
                        vehicle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: PassengerPalette.muted(context),
                          fontSize: 10.5,
                        ),
                      ),
                    if (serviceKey == 'motorcycle_comfort')
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.beach_access_rounded,
                                size: 14, color: PassengerPalette.blue),
                            SizedBox(width: 4),
                            Flexible(
                                child: Text(
                              'Moto Plus · con sombrilla',
                              style: TextStyle(
                                color: PassengerPalette.blue,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: remainingSeconds.clamp(0, 30) / 30,
              minHeight: 3,
              backgroundColor: PassengerPalette.border(context),
              valueColor: const AlwaysStoppedAnimation<Color>(PassengerPalette.blue),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onReject,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: PassengerPalette.text(context),
                    minimumSize: const Size(0, 43),
                  ),
                  child: const Text('Rechazar'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: onAccept,
                  style: FilledButton.styleFrom(
                    backgroundColor: PassengerPalette.blue,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 43),
                  ),
                  child: const Text('Aceptar'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Contenedor de las ofertas: con el rediseño no desplaza todo junto (el encabezado
/// queda fijo y la lista de ofertas se desplaza por dentro); sin él, como siempre.
class _OffersScroller extends StatelessWidget {
  final bool redesign;
  final Widget child;

  const _OffersScroller({required this.redesign, required this.child});

  @override
  Widget build(BuildContext context) {
    const padding = EdgeInsets.fromLTRB(16, 12, 16, 28);
    if (!redesign) {
      return SingleChildScrollView(padding: padding, child: child);
    }
    return Padding(padding: padding, child: child);
  }
}

/// Encabezado del rediseño de ofertas (interruptor `passenger_offer_card_v2_enabled`).
class _OffersHeaderV2 extends StatelessWidget {
  final int count;
  final VoidCallback onCancel;

  const _OffersHeaderV2({required this.count, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
      decoration: BoxDecoration(
        color: PassengerPalette.surface(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: PassengerPalette.border(context)),
        boxShadow: const [
          BoxShadow(color: Color(0x26000000), blurRadius: 16, offset: Offset(0, 5)),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  count == 1 ? 'Tienes 1 oferta' : 'Tienes $count ofertas',
                  style: TextStyle(
                    color: PassengerPalette.text(context),
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(Icons.verified_user_rounded,
                        color: PassengerPalette.accent(context), size: 15),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        'Elige a tu conductor · todos verificados',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: PassengerPalette.muted(context),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onCancel,
            style: TextButton.styleFrom(
              foregroundColor: PassengerPalette.red,
              backgroundColor: PassengerPalette.isDark(context)
                  ? PassengerPalette.red.withValues(alpha: .16)
                  : PassengerPalette.redLight,
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta de oferta rediseñada: foto grande, precio protagonista, datos en
/// chips, cuenta regresiva dentro del botón Aceptar.
class _PassengerDriverOfferCardV2 extends StatelessWidget {
  final Map<String, dynamic> offer;
  final String currency;
  final int remainingSeconds;
  final double? passengerFare;
  final String? serviceKey;
  final bool umbrellaHours;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const _PassengerDriverOfferCardV2({
    required this.offer,
    required this.currency,
    required this.remainingSeconds,
    required this.passengerFare,
    this.serviceKey,
    this.umbrellaHours = false,
    required this.onAccept,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final user = offer['driver_user'] is Map
        ? Map<String, dynamic>.from(offer['driver_user'] as Map)
        : <String, dynamic>{};
    final profile = offer['driver_profiles'] is Map
        ? Map<String, dynamic>.from(offer['driver_profiles'] as Map)
        : <String, dynamic>{};
    final name = user['full_name']?.toString().trim();
    final avatar = user['avatar_url']?.toString().trim();
    final fare = asDouble(offer['proposed_fare']) ?? 0;
    final eta = (offer['eta_minutes'] as num?)?.toInt();
    final driverKm = asDouble(offer['driver_distance_km']);
    final rating = asDouble(profile['rating']);
    final completedTrips = (profile['completed_trips'] as num?)?.toInt() ?? 0;
    final vehicle = profile['vehicle_summary']?.toString().trim();
    final matchesPassengerFare =
        passengerFare != null && (fare - passengerFare!).abs() < .01;
    final secs = remainingSeconds.clamp(0, 30);
    final bool? umbrella =
        offer['moto_umbrella'] is bool ? offer['moto_umbrella'] as bool : null;
    final plus = umbrella ?? (serviceKey == 'motorcycle_comfort');
    // Solo dentro del horario de Moto Plus (6:00 a 18:00 de la zona).
    final showMotoTag = umbrellaHours &&
        (umbrella != null || serviceKey == 'motorcycle_comfort');

    Widget chip(IconData icon, String text) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            decoration: BoxDecoration(
              color: PassengerPalette.soft(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 15, color: PassengerPalette.accent(context)),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: PassengerPalette.text(context),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: PassengerPalette.surface(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: PassengerPalette.border(context)),
        boxShadow: const [
          BoxShadow(color: Color(0x26000000), blurRadius: 16, offset: Offset(0, 5)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinearProgressIndicator(
            value: secs / 30,
            minHeight: 4,
            backgroundColor: PassengerPalette.border(context),
            valueColor: AlwaysStoppedAnimation<Color>(
              secs <= 8 ? PassengerPalette.orange : PassengerPalette.blue,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 62,
                      height: 62,
                      child: _OfferDriverPortrait(
                        driverId: offer['driver_id']?.toString(),
                        approvedPath: authorizedOfferPortraitPath(offer),
                        fallbackUrl: avatar,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name == null || name.isEmpty ? 'Conductor' : name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: PassengerPalette.text(context),
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            (rating == null
                                    ? '★ 5.0'
                                    : '★ ${rating.toStringAsFixed(2)}') +
                                (completedTrips > 0
                                    ? ' · $completedTrips viajes'
                                    : ''),
                            style: TextStyle(
                              color: PassengerPalette.muted(context),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (vehicle != null && vehicle.isNotEmpty)
                            Text(
                              vehicle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: PassengerPalette.muted(context),
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * .36,
                      ),
                      child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _rideMoney(fare, currency),
                            style: TextStyle(
                              color: PassengerPalette.accent(context),
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        if (matchesPassengerFare)
                          Container(
                            margin: const EdgeInsets.only(top: 3),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: PassengerPalette.green
                                  .withValues(alpha: .14),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: const Text(
                              'Tu tarifa',
                              style: TextStyle(
                                color: PassengerPalette.green,
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                      ],
                      ),
                    ),
                  ],
                ),
                if (showMotoTag) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: plus
                          ? PassengerPalette.accentSoft(context)
                          : PassengerPalette.soft(context),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          plus
                              ? Icons.beach_access_rounded
                              : Icons.two_wheeler_rounded,
                          size: 15,
                          color: plus ? PassengerPalette.accent(context) : PassengerPalette.text(context),
                        ),
                        const SizedBox(width: 5),
                        Flexible(child: Text(
                          plus ? 'Moto con sombrilla' : 'Moto sin sombrilla',
                          style: TextStyle(
                            color: plus ? PassengerPalette.accent(context) : PassengerPalette.text(context),
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        )),
                      ],
                    ),
                  ),
                ],
                if (eta != null || driverKm != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (eta != null) chip(Icons.schedule_rounded, 'Llega en $eta min'),
                      if (eta != null && driverKm != null) const SizedBox(width: 8),
                      if (driverKm != null)
                        chip(Icons.near_me_rounded,
                            'a ${driverKm.toStringAsFixed(1)} km'),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: OutlinedButton(
                        onPressed: onReject,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PassengerPalette.text(context),
                          minimumSize: const Size(0, 50),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                        ),
                        child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Rechazar'),
                ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: FilledButton(
                        onPressed: onAccept,
                        style: FilledButton.styleFrom(
                          backgroundColor: PassengerPalette.blue,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 50),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                          textStyle: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w900),
                        ),
                        child: Text('Aceptar · $secs s'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverViewerStack extends StatelessWidget {
  final List<Map<String, dynamic>> viewers;
  final int total;

  const _DriverViewerStack({
    required this.viewers,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final visible = viewers.take(4).toList(growable: false);
    if (visible.isEmpty) return const SizedBox.shrink();
    const size = 27.0;
    const overlap = 9.0;
    final extra = total - visible.length;
    final width = size + (visible.length - 1) * (size - overlap) +
        (extra > 0 ? size - overlap : 0);

    return SizedBox(
      width: width,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < visible.length; i++)
            Positioned(
              left: i * (size - overlap),
              child: _DriverViewerAvatar(
                viewer: visible[i],
                size: size,
              ),
            ),
          if (extra > 0)
            Positioned(
              left: visible.length * (size - overlap),
              child: Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: PassengerPalette.soft(context),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: PassengerPalette.surface(context),
                    width: 2,
                  ),
                ),
                child: Text(
                  '+$extra',
                  style: TextStyle(
                    color: PassengerPalette.text(context),
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// Share the same authorized, in-memory portrait with passengers and drivers.
class _PrivateDriverPortrait extends StatelessWidget {
  final String? driverId;
  final String? path;
  final String? fallbackUrl;
  final double radius = 25;
  const _PrivateDriverPortrait({
    this.driverId, required this.path, required this.fallbackUrl,

  });
  @override
  Widget build(BuildContext context) => ExpressDriverPortrait(
    key: ValueKey(driverId ?? path ?? 'no-driver'),
    driverId: driverId, approvedPath: path,
    fallbackUrl: fallbackUrl, radius: radius,
  );
}

class _OfferDriverPortrait extends StatelessWidget {
  final String? driverId;
  final String? approvedPath;
  final String? fallbackUrl;
  final double radius;
  const _OfferDriverPortrait({
    required this.driverId,
    required this.approvedPath,
    required this.fallbackUrl,
    this.radius = 21,
  });
  @override
  Widget build(BuildContext context) => ExpressDriverPortrait(
    key: ValueKey(driverId ?? 'no-driver'),
    driverId: driverId, approvedPath: approvedPath,
    fallbackUrl: fallbackUrl, radius: radius,
  );
}

class _DriverViewerAvatar extends StatelessWidget {
  final Map<String, dynamic> viewer;
  final double size;

  const _DriverViewerAvatar({
    required this.viewer,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    final name = viewer['full_name']?.toString().trim() ?? '';
    final avatar = viewer['avatar_url']?.toString().trim() ?? '';
    final driverId = viewer['driver_id']?.toString().trim() ?? '';
    final rawPath = viewer['profile_photo_path']?.toString().trim() ?? '';
    final portraitPath =
        driverId.isNotEmpty && rawPath.startsWith('$driverId/') ? rawPath : null;
    final initial = name.isEmpty ? '?' : name.substring(0, 1).toUpperCase();

    Widget fallback() => Container(
          color: PassengerPalette.blue,
          alignment: Alignment.center,
          child: Text(
            initial,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w900,
            ),
          ),
        );

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: PassengerPalette.surface(context),
          width: 2,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: ClipOval(
        child: portraitPath != null
            // La misma foto de perfil actual que se ve en sus ofertas.
            ? ExpressDriverPortrait(
                key: ValueKey('viewer-$driverId'),
                driverId: driverId,
                approvedPath: portraitPath,
                fallbackUrl: avatar.isEmpty ? null : avatar,
                radius: (size - 4) / 2,
              )
            : avatar.isEmpty
                ? fallback()
                : Image.network(
                    avatar,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => fallback(),
                  ),
      ),
    );
  }
}

class _ExpiringRideOfferCard extends StatefulWidget {
  final Map<String, dynamic> offer;
  final VoidCallback onChoose;
  final VoidCallback onDecline;

  const _ExpiringRideOfferCard({
    required this.offer,
    required this.onChoose,
    required this.onDecline,
  });

  @override
  State<_ExpiringRideOfferCard> createState() =>
      _ExpiringRideOfferCardState();
}

class _ExpiringRideOfferCardState extends State<_ExpiringRideOfferCard> {
  Timer? timer;
  int remaining = 20;

  @override
  void initState() {
    super.initState();
    _syncRemaining();
    timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _syncRemaining(),
    );
  }

  @override
  void didUpdateWidget(covariant _ExpiringRideOfferCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.offer['expires_at'] != widget.offer['expires_at']) {
      _syncRemaining();
    }
  }

  void _syncRemaining() {
    final expiresAt = DateTime.tryParse(
      widget.offer['expires_at']?.toString() ?? '',
    )?.toUtc();
    final next = expiresAt == null
        ? 30
        : expiresAt.difference(DateTime.now().toUtc()).inSeconds;
    if (!mounted) return;
    setState(() => remaining = next.clamp(0, 30).toInt());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (remaining <= 0) return const SizedBox.shrink();

    final rawDriver = widget.offer['driver_profiles'];
    final driver = rawDriver is Map
        ? Map<String, dynamic>.from(rawDriver)
        : <String, dynamic>{};
    final rawUser = widget.offer['driver_user'];
    final driverUser = rawUser is Map
        ? Map<String, dynamic>.from(rawUser)
        : <String, dynamic>{};

    final name = driverUser['full_name']?.toString().trim();
    final completedTrips =
        (driver['completed_trips'] as num?)?.toInt() ?? 0;
    final eta = widget.offer['eta_minutes']?.toString() ?? '?';

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: PassengerPalette.soft(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: PassengerPalette.border(context)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x16000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _rideMoney(
                        widget.offer['proposed_fare'],
                        widget.offer['currency'],
                      ),
                      style: TextStyle(
                        color: PassengerPalette.text(context),
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        height: 1,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 1),
                      child: Text(
                        '$eta min',
                        style: TextStyle(
                          color: PassengerPalette.muted(context),
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: remaining <= 5
                      ? const Color(0xFFFFE4E6)
                      : PassengerPalette.blue.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  '${remaining}s',
                  style: TextStyle(
                    color: remaining <= 5
                        ? const Color(0xFFBE123C)
                        : PassengerPalette.blue,
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              _OfferDriverPortrait(
                driverId: widget.offer['driver_id']?.toString(),
                approvedPath: authorizedOfferPortraitPath(widget.offer),
                fallbackUrl: driverUser['avatar_url']?.toString(),
                radius: 19,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name?.isNotEmpty == true ? name! : 'Conductor Express',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: PassengerPalette.text(context),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      '★ ' +
                          (driver['rating']?.toString() ?? '5.0') +
                          (completedTrips > 0
                              ? ' · $completedTrips viajes'
                              : ''),
                      style: TextStyle(
                        color: PassengerPalette.muted(context),
                        fontSize: 10.5,
                      ),
                    ),
                    Text(
                      driver['vehicle_summary']?.toString().trim().isNotEmpty ==
                              true
                          ? driver['vehicle_summary'].toString()
                          : 'Vehículo por confirmar',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: PassengerPalette.muted(context),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: OutlinedButton(
                    onPressed: widget.onDecline,
                    child: const Text('Rechazar'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: FilledButton(
                    onPressed: widget.onChoose,
                    style: FilledButton.styleFrom(
                      backgroundColor: PassengerPalette.blue,
                    ),
                    child: const Text('Aceptar'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Aviso de alerta SOS: el servicio queda pausado hasta que el administrador
/// la resuelva. Llamar, chat y compartir siguen disponibles.
class _SosPausedNotice extends StatelessWidget {
  final bool parcel;

  const _SosPausedNotice({required this.parcel});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFECDCA)),
      ),
      child: Text(
        parcel
            ? 'Alerta SOS activa. El envío está pausado mientras el administrador revisa la alerta. Llamar y chat siguen disponibles.'
            : 'Alerta SOS activa. El viaje está pausado mientras el administrador revisa la alerta. Llamar y chat siguen disponibles.',
        style: const TextStyle(
          color: Color(0xFFB42318),
          fontSize: 12,
          fontWeight: FontWeight.w800,
          height: 1.3,
        ),
      ),
    );
  }
}

class _DriverActiveTripCard extends StatefulWidget {
  final Map<String, dynamic> trip;
  final Map<String, dynamic>? passenger;
  final VoidCallback onMap;
  final bool navigating;
  final String? navSummary;
  final VoidCallback? onExitNavigation;
  final VoidCallback onChat;
  final VoidCallback onCall;
  final bool contactVisible;
  final VoidCallback? onEmergency;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final VoidCallback? onCancel;

  /// Pedido de restaurante: la misma tarjeta del taxi con otros datos.
  final String? titleText;
  final String? subtitleText;
  final String? priceText;
  final String? photoUrl;
  final String? pickupText;
  final String? destinationText;
  final List<Widget> extraDetails;
  final bool primaryBusy;

  const _DriverActiveTripCard({
    required this.trip,
    required this.passenger,
    required this.onMap,
    this.navigating = false,
    this.navSummary,
    this.onExitNavigation,
    required this.onChat,
    required this.onCall,
    this.contactVisible = true,
    this.onEmergency,
    this.primaryLabel,
    this.onPrimary,
    this.onCancel,
    this.titleText,
    this.subtitleText,
    this.priceText,
    this.photoUrl,
    this.pickupText,
    this.destinationText,
    this.extraDetails = const [],
    this.primaryBusy = false,
  });

  @override
  State<_DriverActiveTripCard> createState() => _DriverActiveTripCardState();
}

class _DriverActiveTripCardState extends State<_DriverActiveTripCard>
    with SingleTickerProviderStateMixin {
  // 0 = cerrada (compacta), 1 = abierta. Sigue al dedo al arrastrar.
  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  final GlobalKey _detailsKey = GlobalKey();

  double get _detailsHeight {
    final h = (_detailsKey.currentContext?.size?.height) ?? 0;
    return h > 40 ? h : 200;
  }

  void _settle({double velocity = 0}) {
    final target = velocity.abs() > 300
        ? (velocity < 0 ? 1.0 : 0.0)
        : (_open.value > .5 ? 1.0 : 0.0);
    _open.animateTo(target, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final passenger = widget.passenger;
    final ride = trip['ride_requests'] is Map
        ? Map<String, dynamic>.from(trip['ride_requests'] as Map)
        : <String, dynamic>{};
    final passengerName = passenger?['full_name']?.toString().trim();
    final status = trip['status']?.toString() ?? 'driver_assigned';
    final isParcel = _expressIsParcelTrip(trip);
    final sender = ride['parcel_sender_name']?.toString().trim() ?? '';
    final recipient = ride['parcel_recipient_name']?.toString().trim() ?? '';
    final recipientPhone =
        ride['parcel_recipient_phone']?.toString().trim() ?? '';
    final isOrder = widget.titleText != null;
    final pickup = widget.pickupText ??
        _expressDriverRouteLabel(
          ride,
          addressKey: 'pickup_address',
          latitudeKey: 'pickup_latitude',
          longitudeKey: 'pickup_longitude',
          fallback: 'Resolviendo ubicación…',
        );
    final destination = widget.destinationText ??
        _expressDriverRouteLabel(
          ride,
          addressKey: 'destination_address',
          latitudeKey: 'destination_latitude',
          longitudeKey: 'destination_longitude',
          fallback: 'Resolviendo ubicación…',
        );
    final fare = asDouble(trip['final_fare']) ?? asDouble(ride['proposed_fare']);
    final passengerDue = asDouble(trip['passenger_due_amount']);
    final promotionCredit = asDouble(trip['promotion_credit_amount']) ?? 0;
    final walletPaid = asDouble(trip['wallet_paid_amount']) ?? 0;
    final currency =
        ride['currency']?.toString() ?? trip['currency']?.toString() ?? 'BOB';
    final rainExtra = asDouble(ride['rain_surcharge']) ?? 0;
    final dark = _riderHomeDark(context);
    final primaryLabel = widget.primaryLabel;
    final onCancel = widget.onCancel;
    final onEmergency = widget.onEmergency;

    final title = widget.titleText ??
        switch (status) {
      'driver_assigned' || 'driver_arriving' =>
        isParcel ? 'Voy a recoger el paquete' : 'En camino al pasajero',
      'driver_waiting' =>
        isParcel ? 'Esperando al remitente' : 'Esperando al pasajero',
      'in_progress' => isParcel ? 'Paquete en camino' : 'Viaje en curso',
      _ => isParcel ? _parcelTripStatus(status) : _tripStatus(status),
    };
    final subtitle = widget.subtitleText ?? (isParcel
        ? (status == 'in_progress'
            ? 'Destinatario: ${recipient.isEmpty ? 'Por confirmar' : recipient}'
            : 'Remitente: ${sender.isEmpty ? 'Cliente' : sender}')
        : (passengerName == null || passengerName.isEmpty
            ? 'Pasajero del viaje'
            : passengerName));
    final passengerPhotoUrl = isOrder
        ? (widget.photoUrl?.trim() ?? '')
        : isParcel
            ? ''
            : (passenger?['avatar_url']?.toString().trim() ?? '');
    final initial = isOrder
        ? (subtitle.trim().isEmpty
            ? null
            : subtitle.trim().characters.first.toUpperCase())
        : (!isParcel && passengerName != null && passengerName.isNotEmpty)
            ? passengerName.characters.first.toUpperCase()
            : null;

    // La cuarta casilla de la fila: Cancelar antes de abordar, SOS en viaje.
    Widget? fourth;
    if (onCancel != null) {
      fourth = _TripQuickAction(
        icon: Icons.close_rounded,
        label: 'Cancelar',
        danger: true,
        onTap: onCancel,
      );
    } else if (onEmergency != null && status != 'emergency') {
      fourth = _TripQuickAction(
        icon: Icons.warning_amber_rounded,
        label: 'SOS',
        danger: true,
        onTap: onEmergency,
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragUpdate: (d) {
        _open.value =
            (_open.value - d.delta.dy / _detailsHeight).clamp(0.0, 1.0);
      },
      onVerticalDragEnd: (d) => _settle(velocity: d.primaryVelocity ?? 0),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF141414) : Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: _riderBorder(context)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A000000),
              blurRadius: 22,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _TripSheetGrip(
              open: _open,
              onTap: () => _settle(velocity: _open.value > .5 ? 400 : -400),
            ),
            Row(
              children: [
                TripTappablePhoto(
                  onTap: passengerPhotoUrl.isEmpty
                      ? null
                      : () => showTripPhotoViewer(
                            context,
                            title: isOrder ? 'Pedido' : 'Pasajero',
                            icon: Icons.person_rounded,
                            caption: isOrder
                                ? subtitle
                                : (passengerName == null ||
                                        passengerName.isEmpty)
                                    ? 'Pasajero del viaje'
                                    : passengerName,
                            networkUrl: passengerPhotoUrl,
                          ),
                  child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: expressBlue.withValues(alpha: .12),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  clipBehavior: Clip.antiAlias,
                  child: passengerPhotoUrl.isNotEmpty
                      ? Image.network(
                          passengerPhotoUrl,
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Text(
                            initial ?? '',
                            style: const TextStyle(
                              color: expressBlue,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        )
                      : initial != null
                      ? Text(
                          initial,
                          style: const TextStyle(
                            color: expressBlue,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        )
                      : Icon(
                          isParcel
                              ? Icons.inventory_2_outlined
                              : Icons.person_rounded,
                          color: expressBlue,
                        ),
                ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: status == 'emergency'
                              ? const Color(0xFFD92D20)
                              : _riderText(context),
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _riderMuted(context),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (fare != null || widget.priceText != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: expressBlue.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      widget.priceText ??
                          _rideMoney(
                          rainExtra > 0 && (passengerDue ?? fare)! > rainExtra
                              ? (passengerDue ?? fare)! - rainExtra
                              : (passengerDue ?? fare),
                          currency),
                      style: const TextStyle(
                        color: expressBlue,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (rainExtra > 0) ...[
              const SizedBox(height: 8),
              RainSurchargeLine(
                key: const ValueKey('rain-surcharge-driver-trip-line'),
                compact: true,
                text: 'Adicional por lluvia + ' + _rideMoney(rainExtra, currency),
              ),
            ],
            if (_driverScheduledAt(ride) != null) ...[
              const SizedBox(height: 8),
              _driverScheduleBanner(
                'Viaje programado · ${_driverScheduleLabel(_driverScheduledAt(ride)!)}',
                'Llega al punto de recogida unos minutos antes de esa hora.',
                key: const ValueKey('driver-scheduled-trip-line'),
              ),
            ],
            if (status == 'emergency') ...[
              const SizedBox(height: 10),
              _SosPausedNotice(parcel: isParcel),
            ],
            const SizedBox(height: 10),
            if (!widget.navigating)
            Row(
              children: [
                Expanded(
                  child: _TripQuickAction(
                    icon: Icons.navigation_rounded,
                    label: 'Waze',
                    onTap: widget.onMap,
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: _TripQuickAction(
                    icon: Icons.chat_bubble_outline_rounded,
                    label: 'Chat',
                    onTap: widget.onChat,
                  ),
                ),
                const SizedBox(width: 7),
                if (widget.contactVisible)
                  Expanded(
                    child: _TripQuickAction(
                      icon: Icons.phone_outlined,
                      label: 'Llamar',
                      onTap: widget.onCall,
                    ),
                  ),
                if (fourth != null) ...[
                  const SizedBox(width: 7),
                  Expanded(child: fourth),
                ],
              ],
            ),
            if (widget.navigating) ...[
              if (widget.navSummary != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    widget.navSummary!,
                    style: TextStyle(color: _riderMuted(context), fontSize: 13),
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: OutlinedButton(
                        key: DriverTourKeys.exit,
                        onPressed: widget.onExitNavigation,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFD62839),
                          side: const BorderSide(color: Color(0xFFD62839), width: 2),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: const Text(
                          'Salir',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                  if (primaryLabel != null) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: FilledButton(
                          onPressed:
                              widget.primaryBusy ? null : widget.onPrimary,
                          style: FilledButton.styleFrom(
                            backgroundColor: expressBlue,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: Text(
                            primaryLabel,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
            if (status == 'driver_waiting') ...[
              const SizedBox(height: 10),
              if (!isParcel)
                _DriverPickupWaitNotice(
                  waitingSince: trip['driver_waiting_since']?.toString(),
                  passengerOnWayAt: trip['passenger_on_way_at']?.toString(),
                ),
              const SizedBox(height: 8),
              Text(
                isParcel
                    ? 'Cuando recibas el paquete del remitente, confirma la recogida.'
                    : 'Pide al pasajero el PIN de 4 dígitos antes de iniciar el viaje.',
                style: TextStyle(color: _riderMuted(context), fontSize: 11),
              ),
            ],
            if (primaryLabel != null && !widget.navigating) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: widget.primaryBusy ? null : widget.onPrimary,
                  style: FilledButton.styleFrom(
                    backgroundColor: expressBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    primaryLabel,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
            // Detalle: sube y baja con la tarjeta.
            AnimatedBuilder(
              animation: _open,
              builder: (context, child) => ClipRect(
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: _open.value,
                  child: Opacity(opacity: _open.value, child: child),
                ),
              ),
              child: Column(
                key: _detailsKey,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _riderSoftSurface(context),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _riderBorder(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _DriverRouteLine(
                          icon: Icons.trip_origin_rounded,
                          text: pickup,
                        ),
                        const SizedBox(height: 8),
                        _DriverRouteLine(
                          icon: Icons.location_on_rounded,
                          text: destination,
                        ),
                      ],
                    ),
                  ),
                  if (isParcel && status == 'in_progress' && recipientPhone.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 9),
                      child: Text(
                        'Teléfono del destinatario: $recipientPhone',
                        style: TextStyle(
                          color: _riderMuted(context),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  if (!isParcel &&
                      !isOrder &&
                      promotionCredit <= 0 &&
                      _driverWalletNote(
                              ride,
                              passengerDue != null && passengerDue > 0
                                  ? passengerDue + walletPaid
                                  : fare ?? 0,
                              walletPaid: walletPaid) !=
                          null)
                    Padding(
                      padding: const EdgeInsets.only(top: 9),
                      child: _driverWalletBanner(
                        _driverWalletNote(
                            ride,
                            passengerDue != null && passengerDue > 0
                                ? passengerDue + walletPaid
                                : fare ?? 0,
                            walletPaid: walletPaid)!,
                        key: const ValueKey('driver-wallet-full-line'),
                      ),
                    ),
                  ...widget.extraDetails,
                  if ((promotionCredit > 0 || walletPaid > 0) && passengerDue != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 9),
                      child: Text(
                        'Tarifa ${_rideMoney(passengerDue + promotionCredit + walletPaid, currency)} · cobras ${_rideMoney(passengerDue, currency)}'
                        '${promotionCredit > 0 ? ' · ${_rideMoney(promotionCredit, currency)} de cupón acreditados en tu billetera' : ''}'
                        '${walletPaid > 0 ? ' · ${_rideMoney(walletPaid, currency)} ya pagados con su billetera Express (se acreditan en la tuya al terminar)' : ''}',
                        style: TextStyle(
                          color: _riderMuted(context),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Barra superior de las tarjetas de viaje: asa, texto guía y toque para
/// abrir o cerrar. El arrastre lo maneja la tarjeta entera.
class _TripSheetGrip extends StatelessWidget {
  final Animation<double> open;
  final VoidCallback onTap;

  const _TripSheetGrip({required this.open, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: double.infinity,
        height: 34,
        child: Center(
          child: AnimatedBuilder(
            animation: open,
            builder: (_, __) {
              final isOpen = open.value > .5;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _riderBorder(context),
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isOpen
                            ? Icons.keyboard_arrow_down_rounded
                            : Icons.keyboard_arrow_up_rounded,
                        size: 15,
                        color: _riderMuted(context),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        isOpen
                            ? 'Desliza hacia abajo para ocultar'
                            : 'Desliza hacia arriba para ver más',
                        style: TextStyle(
                          color: _riderMuted(context),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _DriverPickupWaitNotice extends StatefulWidget {
  final String? waitingSince;
  final String? passengerOnWayAt;

  const _DriverPickupWaitNotice({
    required this.waitingSince,
    required this.passengerOnWayAt,
  });

  @override
  State<_DriverPickupWaitNotice> createState() =>
      _DriverPickupWaitNoticeState();
}

class _DriverPickupWaitNoticeState
    extends State<_DriverPickupWaitNotice> {
  Timer? timer;
  // Última marca real del servidor: si una actualización llega sin ella, el
  // reloj no vuelve a empezar desde el montaje del widget.
  DateTime? lastKnownStart;

  @override
  void initState() {
    super.initState();
    lastKnownStart = parsePickupWaitStart(widget.waitingSince);
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant _DriverPickupWaitNotice oldWidget) {
    super.didUpdateWidget(oldWidget);
    lastKnownStart =
        parsePickupWaitStart(widget.waitingSince) ?? lastKnownStart;
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  /// Segundos restantes; null mientras el servidor no entregue la marca.
  int? get remainingSeconds => pickupWaitRemainingSeconds(
        start: effectivePickupWaitStart(
          serverStart: parsePickupWaitStart(widget.waitingSince),
          lastKnownStart: lastKnownStart,
        ),
        now: DateTime.now(),
      );

  String? get clock {
    final seconds = remainingSeconds;
    return seconds == null ? null : pickupWaitClock(seconds);
  }

  @override
  Widget build(BuildContext context) {
    final passengerOnWay =
        widget.passengerOnWayAt != null && widget.passengerOnWayAt!.isNotEmpty;
    final expired = remainingSeconds == 0;
    final dark = _riderHomeDark(context);

    final background = dark
        ? passengerOnWay
            ? const Color(0xFF0B2B21)
            : expired
                ? const Color(0xFF351817)
                : const Color(0xFF332713)
        : passengerOnWay
            ? const Color(0xFFEAFBF3)
            : expired
                ? const Color(0xFFFFF1F0)
                : const Color(0xFFFFF8E8);
    final border = dark
        ? passengerOnWay
            ? const Color(0xFF176B52)
            : expired
                ? const Color(0xFF8C3A35)
                : const Color(0xFF805F22)
        : passengerOnWay
            ? const Color(0xFFABEFC6)
            : expired
                ? const Color(0xFFFDA29B)
                : const Color(0xFFFEDC89);
    final accent = dark
        ? passengerOnWay
            ? const Color(0xFF6CE9A6)
            : expired
                ? const Color(0xFFFF8A82)
                : const Color(0xFFFEC84B)
        : passengerOnWay
            ? const Color(0xFF067647)
            : expired
                ? const Color(0xFFB42318)
                : const Color(0xFFB54708);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Icon(
            passengerOnWay
                ? Icons.directions_walk_rounded
                : Icons.timer_outlined,
            color: accent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              passengerOnWay
                  ? 'El pasajero avisó “Ya voy”. Tiempo de abordaje: ${clock ?? 'calculando…'}'
                  : expired
                      ? 'Se cumplió el tiempo de cortesía de 5 minutos.'
                      : clock == null
                          ? 'Calculando el tiempo de abordaje…'
                          : 'Al pasajero le quedan $clock para abordar.',
              style: TextStyle(
                color: _riderText(context),
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverRouteLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const _DriverRouteLine({
    required this.icon,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: expressBlue, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _riderText(context),
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }
}

/// Tarjeta del pasajero mientras el conductor cobra con QR: ocupa toda la
/// tarjeta con el monto a pagar, el conductor y el QR. Se oculta sola al
/// completarse el viaje, porque el estado deja de ser "en curso".
class _PassengerQrPaymentCard extends StatelessWidget {
  const _PassengerQrPaymentCard({
    required this.bytes,
    required this.driverName,
    required this.plate,
    required this.amountText,
    required this.dark,
  });

  final Uint8List bytes;
  final String driverName;
  final String? plate;
  final String amountText;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final surface = dark ? const Color(0xFF141414) : Colors.white;
    final soft = dark ? const Color(0xFF1E1E1E) : PassengerPalette.gray;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: PassengerPalette.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Paga con QR',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: PassengerPalette.text(context),
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            driverName + (plate == null ? '' : ' · $plate'),
            textAlign: TextAlign.center,
            style: TextStyle(color: PassengerPalette.muted(context), fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: PassengerPalette.blue.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: PassengerPalette.blue.withValues(alpha: .20)),
            ),
            child: Row(
              children: [
                const Icon(Icons.payments_outlined, color: PassengerPalette.blue),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Monto a pagar',
                    style: TextStyle(color: PassengerPalette.text(context), fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  amountText,
                  style: const TextStyle(color: PassengerPalette.blue, fontSize: 20, fontWeight: FontWeight.w900),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: soft,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                Text(
                  'QR de pago del conductor',
                  style: TextStyle(
                    color: PassengerPalette.text(context),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Escanea este QR para pagar al conductor.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: PassengerPalette.muted(context), fontSize: 12),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 240,
                  child: Image.memory(bytes, fit: BoxFit.contain),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PassengerActiveTripCard extends StatefulWidget {
  final Map<String, dynamic> trip;
  final Map<String, dynamic>? driver;
  final Map<String, dynamic>? driverProfile;
  final Map<String, dynamic>? vehicle;
  final Map<String, dynamic> adSettings;
  final VoidCallback onMap;
  final VoidCallback onChat;
  final VoidCallback onCall;
  final bool contactVisible;
  final VoidCallback onShare;
  final VoidCallback onEmergency;
  final Future<bool> Function() onPassengerOnWay;
  final VoidCallback? onCancel;

  const _PassengerActiveTripCard({
    required this.trip,
    required this.driver,
    required this.driverProfile,
    required this.vehicle,
    required this.adSettings,
    required this.onMap,
    required this.onChat,
    required this.onCall,
    this.contactVisible = true,
    required this.onShare,
    required this.onEmergency,
    required this.onPassengerOnWay,
    this.onCancel,
  });

  @override
  State<_PassengerActiveTripCard> createState() => _PassengerActiveTripCardState();
}

class _PassengerActiveTripCardState extends State<_PassengerActiveTripCard> {
  Map<String, dynamic>? partnerIdentity;
  Map<String, dynamic> get trip => widget.trip;
  Map<String, dynamic>? get driver => widget.driver;
  Map<String, dynamic>? get driverProfile => widget.driverProfile;
  Map<String, dynamic>? get vehicle => widget.vehicle;

  // QR de pago del conductor. Solo se usa si la imagen realmente carga; si
  // falla o no hay foto, la tarjeta sigue igual y el conductor muestra su QR.
  Uint8List? _qrBytes;
  String? _qrTripId;

  void _syncDriverQr() {
    final id = trip['id']?.toString();
    if (id == null || id.isEmpty || !passengerShouldLoadDriverQr(trip)) {
      _qrTripId = null;
      _qrBytes = null;
      return;
    }
    if (id == _qrTripId) return;
    _qrTripId = id;
    _qrBytes = null;
    loadPassengerDriverPaymentQr(id).then((bytes) {
      if (!mounted || _qrTripId != id || bytes == null) return;
      setState(() => _qrBytes = bytes);
    }).catchError((_) {});
  }

  @override
  void initState() {
    super.initState();
    _loadPartnerIdentity();
    _syncDriverQr();
  }

  @override
  void didUpdateWidget(covariant _PassengerActiveTripCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trip['driver_id'] != widget.trip['driver_id']) {
      partnerIdentity = null;
      _loadPartnerIdentity();
    }
    _syncDriverQr();
  }

  Future<void> _loadPartnerIdentity() async {
    final driverId = widget.trip['driver_id']?.toString();
    if (driverId == null || driverId.isEmpty) return;
    try {
      final raw = await supabase.rpc(
        'driver_partner_public_identity',
        params: {
          'p_trip_id': widget.trip['id'],
          'p_driver_id': driverId,
        },
      );
      if (!mounted || raw is! Map) return;
      setState(() => partnerIdentity = Map<String, dynamic>.from(raw));
    } catch (_) {
      // The trip card remains usable if the driver has no syndicate identity.
    }
  }

  Color _partnerBrandColor() {
    final raw = (partnerIdentity?['brand_color'] ?? '#ED6B1F')
        .toString()
        .replaceFirst('#', '');
    final value = int.tryParse(raw, radix: 16);
    return value == null ? const Color(0xFFED6B1F) : Color(0xFF000000 | value);
  }

  Widget _partnerLogoFallback() => Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: _partnerBrandColor().withValues(alpha: .12),
          borderRadius: BorderRadius.circular(8),
        ),
        alignment: Alignment.center,
        child: Icon(
          Icons.groups_2_rounded,
          size: 18,
          color: _partnerBrandColor(),
        ),
      );

  int? _etaMinutes() {
    final trip = widget.trip;
    final status = trip['status']?.toString();
    if (status == 'driver_waiting') return 0;
    if (status == 'in_progress' || status == 'completed') return null;

    final ride = trip['ride_requests'] is Map
        ? Map<String, dynamic>.from(trip['ride_requests'] as Map)
        : <String, dynamic>{};
    final driverLat = asDouble(driverProfile?['latitude']);
    final driverLng = asDouble(driverProfile?['longitude']);
    final pickupLat = asDouble(ride['pickup_latitude']);
    final pickupLng = asDouble(ride['pickup_longitude']);
    if (driverLat == null ||
        driverLng == null ||
        pickupLat == null ||
        pickupLng == null) {
      return null;
    }

    final km = const Distance().as(
          LengthUnit.Kilometer,
          LatLng(driverLat, driverLng),
          LatLng(pickupLat, pickupLng),
        );
    return (km * 3).ceil().clamp(1, 30).toInt();
  }

  String _vehicleLabel() {
    final parts = <String>[
      if (vehicle?['color']?.toString().trim().isNotEmpty == true)
        vehicle!['color'].toString().trim(),
      if (vehicle?['brand']?.toString().trim().isNotEmpty == true)
        vehicle!['brand'].toString().trim(),
      if (vehicle?['model']?.toString().trim().isNotEmpty == true)
        vehicle!['model'].toString().trim(),
    ];
    if (parts.isNotEmpty) return parts.join(' ');
    final summary = driverProfile?['vehicle_summary']?.toString().trim();
    return summary == null || summary.isEmpty
        ? 'Vehículo por confirmar'
        : summary;
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final driver = widget.driver;
    final driverProfile = widget.driverProfile;
    final vehicle = widget.vehicle;
    final adSettings = widget.adSettings;
    final onMap = widget.onMap;
    final onChat = widget.onChat;
    final onCall = widget.onCall;
    final onShare = widget.onShare;
    final onEmergency = widget.onEmergency;
    final onPassengerOnWay = widget.onPassengerOnWay;
    final onCancel = widget.onCancel;
    final status = trip['status']?.toString() ?? 'driver_assigned';
    final isParcel = _expressIsParcelTrip(trip);
    final name = driver?['full_name']?.toString().trim();
    final avatar = driver?['avatar_url']?.toString().trim();
    final rating = driverProfile?['rating']?.toString() ?? '5.0';
    final completedTrips =
        (driverProfile?['completed_trips'] as num?)?.toInt() ?? 0;
    final plate = vehicle?['plate']?.toString().trim();
    final pin = trip['boarding_pin']?.toString().trim();
    final eta = _etaMinutes();
    final fareRide = trip['ride_requests'] is Map
        ? Map<String, dynamic>.from(trip['ride_requests'] as Map)
        : <String, dynamic>{};
    final fare = asDouble(trip['final_fare']) ??
        asDouble(fareRide['proposed_fare']);
    final passengerDue = asDouble(trip['passenger_due_amount']);
    final promotionCredit = asDouble(trip['promotion_credit_amount']) ?? 0;
    final walletPaid = asDouble(trip['wallet_paid_amount']) ?? 0;
    final currency = fareRide['currency']?.toString() ??
        trip['currency']?.toString() ?? 'BOB';
    final rainExtra = asDouble(fareRide['rain_surcharge']) ?? 0;
    final dark = _riderHomeDark(context);
    final beforeBoarding =
        ['driver_assigned', 'driver_arriving', 'driver_waiting']
            .contains(status);

    // Cobro con QR pedido por el conductor: la tarjeta completa es el QR.
    final qrBytes = _qrBytes;
    final qrMode = qrBytes != null && passengerShouldLoadDriverQr(trip);
    if (qrMode) {
      return _PassengerQrPaymentCard(
        bytes: qrBytes,
        driverName: (name == null || name.isEmpty) ? 'Conductor' : name,
        plate: (plate == null || plate.isEmpty) ? null : plate,
        amountText: _rideMoney(passengerDue ?? fare ?? 0, currency),
        dark: dark,
      );
    }
    String headline;
    String supporting;
    switch (status) {
      case 'driver_arriving':
        headline = 'Conductor en camino';
        supporting = eta == null
            ? 'Sigue su ubicación en tiempo real'
            : 'Llega en aproximadamente $eta min';
        break;
      case 'driver_waiting':
        headline = 'Tu conductor llegó';
        supporting = 'Dirígete al punto de encuentro';
        break;
      case 'in_progress':
        headline = 'Viaje en curso';
        supporting = 'Vas camino a tu destino';
        break;
      case 'emergency':
        headline = 'Alerta de emergencia';
        supporting = 'Servicio pausado mientras se revisa la alerta. Llamar y compartir siguen disponibles.';
        break;
      default:
        headline = 'Conductor asignado';
        supporting = eta == null
            ? 'Preparando el viaje'
            : 'Aproximadamente $eta min para llegar';
    }

    if (isParcel) {
      switch (status) {
        case 'driver_arriving':
          headline = 'Repartidor camino a recoger';
          supporting = eta == null ? 'Preparando la recogida del paquete'
              : 'Llegará a recoger en aproximadamente $eta min';
          break;
        case 'driver_waiting':
          headline = 'Repartidor en la recogida';
          supporting = 'Entrega el paquete al conductor asignado';
          break;
        case 'in_progress':
          headline = 'Paquete en camino';
          supporting = 'Tu envío se dirige al destinatario';
          break;
        default:
          headline = 'Repartidor asignado';
          supporting = 'Preparando la recogida de tu paquete';
      }
    }

    final soft = dark ? const Color(0xFF1E1E1E) : PassengerPalette.gray;
    final vehicleLine = _vehicleLabel() +
        (plate == null || plate.isEmpty ? '' : ' · $plate');
    final showEta = eta != null && status != 'driver_waiting' && !isParcel;
    final compactTitle = showEta ? '$headline · $eta min' : headline;
    final showPin = !isParcel && beforeBoarding && pin != null && pin.isNotEmpty;

    Widget pill(Widget child) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: PassengerPalette.blue.withValues(alpha: .10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: child,
        );

    return ExpressTripCard(
      leading: TripTappablePhoto(
                onTap: () {
                  final driverId = trip['driver_id']?.toString() ?? '';
                  if (driverId.isEmpty) return;
                  showTripPhotoViewer(
                    context,
                    title: isParcel ? 'Repartidor' : 'Conductor',
                    icon: Icons.person_rounded,
                    caption: (name == null || name.isEmpty)
                        ? 'Conductor'
                        : name,
                    resolvePath: () => tripDriverPortraitPath(
                      driverId,
                      driverProfile?['profile_photo_path']?.toString(),
                    ),
                    networkUrl: avatar,
                  );
                },
                child: _PrivateDriverPortrait(
                  driverId: trip['driver_id']?.toString(),
                  path: driverProfile?['profile_photo_path']?.toString(),
                  fallbackUrl: avatar,
                ),
              ),
      title: compactTitle,
      titleColor: status == 'emergency' ? PassengerPalette.red : null,
      subtitle: vehicleLine,
      trailing: [
              if ((trip['driver_id']?.toString() ?? '').isNotEmpty)
                TripVehicleThumb(
                  driverId: trip['driver_id'].toString(),
                  caption: vehicleLine,
                ),
              if (showPin) ...[
                const SizedBox(width: 8),
                pill(
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'PIN',
                        style: TextStyle(
                          color: PassengerPalette.accent(context),
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          letterSpacing: .8,
                        ),
                      ),
                      Text(
                        pin!,
                        style: TextStyle(
                          color: PassengerPalette.accent(context),
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2,
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (fare != null && fare > 0) ...[
                const SizedBox(width: 8),
                pill(
                  Text(
                    _rideMoney(passengerDue ?? fare, currency),
                    style: TextStyle(
                      color: PassengerPalette.accent(context),
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
      ],
      afterHeader: (rainExtra > 0 &&
              !(fare != null && fare > 0 && (showPin || promotionCredit > 0 || walletPaid > 0)))
          ? Padding(
              padding: const EdgeInsets.only(top: 8),
              child: RainSurchargeLine(
                key: const ValueKey('rain-surcharge-passenger-trip-line'),
                compact: true,
                text: 'Incluye adicional por lluvia + ' +
                    _rideMoney(rainExtra, currency),
              ),
            )
          : null,
      actions: [
        ExpressTripQuickAction(icon: Icons.chat_bubble_outline_rounded, label: 'Chat', onTap: onChat),
        if (widget.contactVisible)
          ExpressTripQuickAction(icon: Icons.phone_outlined, label: 'Llamar', onTap: onCall),
        ExpressTripQuickAction(icon: Icons.share_outlined, label: 'Compartir', onTap: onShare),
        ExpressTripQuickAction(icon: Icons.warning_amber_rounded, label: 'SOS', danger: true, onTap: onEmergency),
      ],
      belowActions: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isParcel && status == 'driver_waiting') ...[
            const SizedBox(height: 11),
            _PassengerPickupWaitNotice(
              waitingSince: DateTime.tryParse(
                trip['driver_waiting_since']?.toString() ?? '',
              ),
              alreadyAcknowledged:
                  trip['passenger_on_way_at']?.toString().isNotEmpty == true,
              onAcknowledge: onPassengerOnWay,
            ),
          ],
          if (isParcel && status == 'driver_waiting')
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('Cuando el repartidor reciba el paquete, '
                'comenzará la ruta de entrega.',
                style: TextStyle(color: PassengerPalette.muted(context))),
            ),
        ],
      ),
      details: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!showEta) ...[
            const SizedBox(height: 12),
            Text(
              supporting,
              style: TextStyle(
                color: PassengerPalette.muted(context),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (fare != null && fare > 0 && (showPin || promotionCredit > 0 || walletPaid > 0)) ...[
            const SizedBox(height: 11),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 11,
              ),
              decoration: BoxDecoration(
                color: PassengerPalette.blue.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: PassengerPalette.blue.withValues(alpha: .20)),
              ),
              child: Row(
                children: [
                  Icon(Icons.payments_outlined, color: PassengerPalette.accent(context)),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      promotionCredit > 0 || walletPaid > 0
                          ? 'Pagas al conductor'
                          : 'Tarifa del viaje',
                      style: TextStyle(
                        color: PassengerPalette.text(context),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    _rideMoney(passengerDue ?? fare, currency),
                    style: TextStyle(
                      color: PassengerPalette.accent(context),
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
            if (promotionCredit > 0 || walletPaid > 0)
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Text(
                  'Tarifa ${_rideMoney((passengerDue ?? 0) + promotionCredit + walletPaid, currency)}'
                  '${promotionCredit > 0 ? ' · cupón −${_rideMoney(promotionCredit, currency)}' : ''}'
                  '${walletPaid > 0 ? ' · billetera −${_rideMoney(walletPaid, currency)}' : ''}'
                  ' · pagas ${_rideMoney(passengerDue ?? 0, currency)} al conductor.'
                  '${promotionCredit > 0 ? ' Express cubre el cupón.' : ''}',
                  style: TextStyle(color: PassengerPalette.muted(context), fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            if (rainExtra > 0) ...[
              const SizedBox(height: 8),
              RainSurchargeLine(
                key: const ValueKey('rain-surcharge-passenger-price-line'),
                compact: true,
                text: 'Incluye adicional por lluvia + ' +
                    _rideMoney(rainExtra, currency),
              ),
            ],
          ],
          const SizedBox(height: 13),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: soft,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: PassengerPalette.border(context)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name == null || name.isEmpty ? 'Conductor' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: PassengerPalette.text(context),
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '★ $rating' +
                            (completedTrips > 0
                                ? ' · $completedTrips viajes'
                                : '') +
                            (driverProfile?['driver_level'] == 'elite'
                                ? ' · Élite'
                                : driverProfile?['driver_level'] == 'pro'
                                    ? ' · Pro'
                                    : ''),
                        style: TextStyle(
                          color: PassengerPalette.muted(context),
                          fontSize: 11,
                        ),
                      ),
                      if (trip['ride_requests'] is Map &&
                          (trip['ride_requests'] as Map)['category'] ==
                              'motorcycle_comfort')
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.beach_access_rounded,
                                  size: 14, color: PassengerPalette.accent(context)),
                              SizedBox(width: 4),
                              Flexible(child: Text(
                                'Moto Plus · con sombrilla',
                                style: TextStyle(
                                  color: PassengerPalette.accent(context),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              )),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                if (partnerIdentity?['member_number'] != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    width: 72,
                    height: 64,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    decoration: BoxDecoration(
                      color: _partnerBrandColor(),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'SOCIOS',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            letterSpacing: .45,
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${partnerIdentity!['member_number']}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 27,
                              height: 1.05,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(width: 10),
                _TripWazeTile(onTap: onMap),
              ],
            ),
          ),
          if (partnerIdentity != null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Divider(
                height: 20,
                thickness: 1,
                color: PassengerPalette.border(context),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  if ((partnerIdentity!['logo_url'] ?? '').toString().isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        partnerIdentity!['logo_url'].toString(),
                        width: 30,
                        height: 30,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _partnerLogoFallback(),
                      ),
                    )
                  else
                    _partnerLogoFallback(),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        style: TextStyle(
                          color: PassengerPalette.text(context),
                          fontSize: 12,
                        ),
                        children: [
                          const TextSpan(text: 'Pertenece a '),
                          TextSpan(
                            text: partnerIdentity!['partner_name']?.toString() ??
                                'Sindicato',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (onCancel != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                onPressed: onCancel,
                style: OutlinedButton.styleFrom(
                  foregroundColor: PassengerPalette.red,
                  side: const BorderSide(
                    color: PassengerPalette.red,
                    width: 1.2,
                  ),
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  isParcel ? 'Cancelar envío' : 'Cancelar viaje',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TripWazeTile extends StatelessWidget {
  final VoidCallback onTap;

  const _TripWazeTile({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final wazeColor = PassengerPalette.accent(context);
    return Material(
      color: PassengerPalette.accentSoft(context),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.navigation_rounded, size: 20, color: wazeColor),
              const SizedBox(height: 2),
              Text(
                'Waze',
                style: TextStyle(
                  color: wazeColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TripQuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
  final Color? accent;

  const _TripQuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final color = danger
        ? const Color(0xFFD92D20)
        : (accent ?? _riderText(context));
    return Material(
      color: danger
          ? const Color(0xFFD92D20).withValues(alpha: .08)
          : accent != null
              ? accent!.withValues(alpha: .12)
              : _riderBorder(context).withValues(alpha: .35),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 46,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 19, color: color),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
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

class _PassengerPickupWaitNotice extends StatefulWidget {
  final DateTime? waitingSince;
  final bool alreadyAcknowledged;
  final Future<bool> Function() onAcknowledge;

  const _PassengerPickupWaitNotice({
    required this.waitingSince,
    required this.alreadyAcknowledged,
    required this.onAcknowledge,
  });

  @override
  State<_PassengerPickupWaitNotice> createState() =>
      _PassengerPickupWaitNoticeState();
}

class _PassengerPickupWaitNoticeState
    extends State<_PassengerPickupWaitNotice> {
  Timer? timer;
  late bool acknowledged;
  bool busy = false;
  DateTime now = DateTime.now();
  // Última marca real: una actualización sin ella no reinicia la cuenta.
  DateTime? lastKnownStart;

  @override
  void initState() {
    super.initState();
    acknowledged = widget.alreadyAcknowledged;
    lastKnownStart = widget.waitingSince;
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => now = DateTime.now());
    });
  }

  @override
  void didUpdateWidget(covariant _PassengerPickupWaitNotice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.alreadyAcknowledged) acknowledged = true;
    lastKnownStart = widget.waitingSince ?? lastKnownStart;
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  /// m:ss restante, o null mientras no haya marca del servidor (sin 5:00 falso).
  String? _remainingText() {
    final seconds = pickupWaitRemainingSeconds(
      start: effectivePickupWaitStart(
        serverStart: widget.waitingSince,
        lastKnownStart: lastKnownStart,
      ),
      now: now,
    );
    return seconds == null ? null : pickupWaitClock(seconds);
  }

  Future<void> _acknowledge() async {
    if (busy || acknowledged) return;
    setState(() => busy = true);
    try {
      await widget.onAcknowledge();
      if (!mounted) return;
      setState(() => acknowledged = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Avisamos al conductor que ya vas.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyActionError('No se pudo avisar', error))),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final time = _remainingText();
    final info = Row(
        children: [
          Icon(Icons.timer_outlined, color: PassengerPalette.accent(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  time == null
                      ? 'Calculando tiempo para abordar…'
                      : time == '0:00'
                          ? 'Tiempo de espera cumplido'
                          : 'Tienes $time para abordar',
                  style: TextStyle(
                    color: PassengerPalette.text(context),
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  acknowledged
                      ? 'El conductor ya sabe que vas.'
                      : 'Confirma para avisarle que estás bajando.',
                  style: TextStyle(
                    color: PassengerPalette.muted(context),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    final button = FilledButton(
            onPressed: acknowledged || busy ? null : _acknowledge,
            style: FilledButton.styleFrom(
              backgroundColor: PassengerPalette.blue,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 56),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              textStyle:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            child: busy
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(acknowledged ? 'Avisado' : 'Ya voy'),
          );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: PassengerPalette.blue.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PassengerPalette.blue.withValues(alpha: .22)),
      ),
      // En pantallas angostas o con letra grande el botón baja a otra línea.
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(1);
          if (box.maxWidth < 270 * scale) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [info, const SizedBox(height: 10), button],
            );
          }
          return Row(
            children: [
              Expanded(child: info),
              const SizedBox(width: 8),
              button,
            ],
          );
        },
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _NoticeCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final dark = _riderHomeDark(context);
    final surface = dark ? const Color(0xFF1E1E1E) : const Color(0xFFF8FAFC);
    final border = _riderBorder(context);
    final textColor = _riderText(context);
    final muted = _riderMuted(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: const Color(0xFFEAF2FF),
            child: Icon(icon, color: expressBlue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(color: muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


/// Brújula del mapa del conductor: mismo botón redondo blanco que el de
/// ubicación; la aguja señala el norte y gira con el mapa. Toque: alterna
/// «norte arriba» y «rumbo arriba».
class _DriverCompassButton extends StatelessWidget {
  final ValueListenable<double> rotation;
  final bool headingUp;
  final VoidCallback onPressed;

  const _DriverCompassButton({
    required this.rotation,
    required this.headingUp,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final dark = _riderHomeDark(context);
    return Semantics(
      button: true,
      label: headingUp
          ? 'Brújula: cambiar a norte arriba'
          : 'Brújula: cambiar a rumbo arriba',
      child: Material(
        elevation: 5,
        color: dark ? const Color(0xFF151515) : Colors.white,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: ValueListenableBuilder<double>(
                valueListenable: rotation,
                builder: (context, degrees, _) => Transform.rotate(
                  // El norte del mapa gira igual que el mapa.
                  angle: degrees * math.pi / 180,
                  child: CustomPaint(
                    size: const Size(22, 28),
                    painter: _CompassNeedlePainter(
                      southColor: dark ? Colors.white54 : Colors.black38,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompassNeedlePainter extends CustomPainter {
  final Color southColor;

  const _CompassNeedlePainter({required this.southColor});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final north = dui.Path()
      ..moveTo(cx, 0)
      ..lineTo(size.width, size.height / 2)
      ..lineTo(0, size.height / 2)
      ..close();
    final south = dui.Path()
      ..moveTo(cx, size.height)
      ..lineTo(size.width, size.height / 2)
      ..lineTo(0, size.height / 2)
      ..close();
    canvas.drawPath(south, Paint()..color = southColor);
    canvas.drawPath(north, Paint()..color = const Color(0xFFE5483B));
  }

  @override
  bool shouldRepaint(_CompassNeedlePainter old) =>
      old.southColor != southColor;
}

class _CircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  final bool busy;
  final bool enabled;

  const _CircleButton({
    required this.icon,
    required this.onPressed,
    this.busy = false,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 160),
      opacity: enabled ? 1 : .45,
      child: Material(
        elevation: 5,
        color: _riderHomeDark(context)
            ? const Color(0xFF151515)
            : Colors.white,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: busy || !enabled ? null : onPressed,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    icon,
                    color: _riderHomeDark(context)
                        ? Colors.white
                        : expressDark,
                  ),
          ),
          ),
        ),
      ),
    );
  }
}

/// Etiqueta con el modo de moto del conductor: Confort (azul, con sombrilla) o
/// Económico (dorada). Al tocarla se puede cambiar de modo.
class _MotoModePill extends StatelessWidget {
  final bool comfort;
  final bool blocked;
  final bool suspended;
  final VoidCallback onTap;

  const _MotoModePill({
    required this.comfort,
    required this.onTap,
    this.blocked = false,
    this.suspended = false,
  });

  @override
  Widget build(BuildContext context) {
    final off = blocked || suspended;
    final bg = off
        ? const Color(0xFF475467)
        : comfort
            ? const Color(0xFF2E90FA)
            : const Color(0xFFF5C451);
    final fg = off
        ? Colors.white
        : comfort
            ? Colors.white
            : const Color(0xFF3A2A00);
    final label = blocked
        ? 'Plus inhabilitado'
        : suspended
            ? 'Plus vuelve mañana 6:00'
            : comfort
                ? 'Modo Plus'
                : 'Modo Express';
    return Material(
      elevation: 4,
      color: bg,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                off
                    ? Icons.block_rounded
                    : comfort
                        ? Icons.beach_access_rounded
                        : Icons.two_wheeler_rounded,
                size: 16,
                color: fg,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnlineBadge extends StatelessWidget {
  final bool approved;
  final bool online;
  final bool busy;
  final bool locked;
  final VoidCallback onPressed;

  const _OnlineBadge({
    required this.approved,
    required this.online,
    required this.busy,
    required this.locked,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final active = approved && online && !locked;
    return Material(
      elevation: 5,
      color: active ? const Color(0xFF12B76A) : Colors.white,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: busy || locked ? null : onPressed,
        borderRadius: BorderRadius.circular(99),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy)
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: active ? Colors.white : expressBlue,
                  ),
                )
              else
                Icon(
                  Icons.circle,
                  size: 10,
                  color: active ? Colors.white : const Color(0xFF98A2B3),
                ),
              const SizedBox(width: 6),
              Text(
                !approved
                    ? 'Pendiente'
                    : locked
                        // El conductor sigue conectado durante un servicio; solo
                        // el botón queda bloqueado. No mostrar "Fuera de línea".
                        ? (online ? 'En servicio' : 'Fuera de línea')
                        : busy
                            ? (online ? 'Desconectando…' : 'Activando…')
                            : active
                                ? 'En línea'
                                : 'Fuera de línea',
                style: TextStyle(
                  color: active ? Colors.white : expressDark,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapSearchRadar extends StatefulWidget {
  const _MapSearchRadar();

  @override
  State<_MapSearchRadar> createState() => _MapSearchRadarState();
}

class _MapSearchRadarState extends State<_MapSearchRadar>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller;

  @override
  void initState() {
    super.initState();
    controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    )..repeat();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = _riderHomeDark(context);
    final radarColor = dark ? Colors.white : PassengerPalette.blue;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: const Size.square(224),
              painter: _RadarSweepPainter(
                progress: controller.value,
                color: radarColor,
              ),
            ),
            for (var i = 0; i < 3; i++)
              Builder(
                builder: (context) {
                  final progress = (controller.value + i / 3) % 1.0;
                  final fade =
                      (1.0 - progress).clamp(0.0, 1.0).toDouble();
                  return Transform.scale(
                    scale: .48 + progress * .68,
                    child: Container(
                      width: 204,
                      height: 204,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: radarColor.withValues(alpha: .025 * fade),
                        border: Border.all(
                          color: radarColor.withValues(alpha: .18 * fade),
                          width: 1.4,
                        ),
                      ),
                    ),
                  );
                },
              ),
            Container(
              width: 170,
              height: 170,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: radarColor.withValues(alpha: dark ? .055 : .04),
                border: Border.all(
                  color: radarColor.withValues(alpha: dark ? .11 : .13),
                ),
              ),
            ),
            Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: radarColor.withValues(alpha: dark ? .12 : .08),
                border: Border.all(
                  color: radarColor.withValues(alpha: dark ? .18 : .20),
                ),
              ),
            ),
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: PassengerPalette.blue,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x44000000),
                    blurRadius: 7,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RadarSweepPainter extends CustomPainter {
  final double progress;
  final Color color;

  const _RadarSweepPainter({
    required this.progress,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide * .45;
    final rect = Rect.fromCircle(center: Offset.zero, radius: radius);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(progress * 6.283185307179586);

    final sweep = Paint()
      ..color = color.withValues(alpha: .055)
      ..style = PaintingStyle.fill;
    canvas.drawArc(rect, -1.5707963267948966, .82, true, sweep);

    final line = Paint()
      ..color = color.withValues(alpha: .30)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset.zero, Offset(0, -radius), line);

    canvas.restore();

    final cross = Paint()
      ..color = color.withValues(alpha: .09)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(center.dx - radius, center.dy),
      Offset(center.dx + radius, center.dy),
      cross,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - radius),
      Offset(center.dx, center.dy + radius),
      cross,
    );
  }

  @override
  bool shouldRepaint(covariant _RadarSweepPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}



/// Nivel de demanda para el contador: posición en la barra (0–1), color,
/// título y explicación para el pasajero.
class _DemandLevelInfo {
  final double position;
  final Color color;
  final String title;
  final String detail;

  const _DemandLevelInfo(this.position, this.color, this.title, this.detail);

  static _DemandLevelInfo of(String level) {
    switch (level) {
      case 'low':
        return const _DemandLevelInfo(
          .06,
          Color(0xFF16A34A),
          'Hay conductores de sobra',
          'Hay más conductores que pedidos en tu zona, por eso el precio baja un poco.',
        );
      case 'elevated':
        return const _DemandLevelInfo(
          .34,
          Color(0xFF84A60E),
          'Algo más de pedidos',
          'Hay un poco más de pedidos que conductores en tu zona. El precio sube ligeramente y es temporal.',
        );
      case 'medium':
        return const _DemandLevelInfo(
          .56,
          Color(0xFFD99A00),
          'Precio un poco mayor',
          'Ahora hay más pedidos que conductores disponibles en tu zona. Subimos el precio para que más conductores vengan hacia ti. Es temporal.',
        );
      case 'high':
        return const _DemandLevelInfo(
          .78,
          Color(0xFFEA6A0A),
          'Alta demanda',
          'Hay muchos más pedidos que conductores en tu zona. El precio aumentó para atraer conductores. Este aumento es temporal.',
        );
      case 'critical':
        return const _DemandLevelInfo(
          .95,
          Color(0xFFDC2626),
          'Demanda muy alta',
          'Casi no hay conductores libres para tantos pedidos. El precio está en su punto más alto para traer conductores a tu zona. Es temporal.',
        );
      default:
        return const _DemandLevelInfo(
          .14,
          Color(0xFF16A34A),
          'Precio normal',
          'Hay conductores suficientes para los pedidos de tu zona, por eso el precio es el habitual.',
        );
    }
  }
}

class _DemandBar extends StatelessWidget {
  final double position;
  final Color color;
  final double width;
  final bool scale;

  const _DemandBar({
    required this.position,
    required this.color,
    required this.width,
    this.scale = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: 16,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          return TweenAnimationBuilder<double>(
            tween: Tween<double>(end: position.clamp(0, 1).toDouble()),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) {
              return Stack(
                alignment: Alignment.centerLeft,
                clipBehavior: Clip.none,
                children: [
                  Container(
                    height: 8,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(5),
                      gradient: scale
                          ? const LinearGradient(colors: [
                              Color(0xFF16A34A),
                              Color(0xFF84A60E),
                              Color(0xFFD99A00),
                              Color(0xFFEA6A0A),
                              Color(0xFFDC2626),
                            ])
                          : null,
                      color: scale ? null : const Color(0xFFE5E7EB),
                    ),
                  ),
                  if (!scale)
                    Container(
                      height: 8,
                      width: (w - 8) * value + 8,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  Positioned(
                    left: (w - 16) * value,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.all(color: color, width: 4),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

Future<void> _showDemandExplanation(
    BuildContext context, Map<String, dynamic> quote) {
  final level = quote['demand_level']?.toString() ?? 'normal';
  final info = _DemandLevelInfo.of(level);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: _riderSurface(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) {
      final text = _riderText(sheetContext);
      final muted = _riderMuted(sheetContext);
      return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _DemandBadge(color: info.color, size: 30),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(info.title,
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: text)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(info.detail,
                style: TextStyle(fontSize: 14, height: 1.4, color: text)),
            const SizedBox(height: 18),
            _DemandBar(
              position: info.position,
              color: info.color,
              width: double.infinity,
              scale: true,
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Más conductores',
                    style: TextStyle(fontSize: 11, color: muted)),
                Text('Más pedidos',
                    style: TextStyle(fontSize: 11, color: muted)),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Se actualiza solo. Si prefieres no pagar más, puedes esperar un momento o programar el viaje para más tarde.',
              style: TextStyle(fontSize: 12, height: 1.4, color: muted),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(sheetContext).pop(),
                style: FilledButton.styleFrom(
                  backgroundColor: info.color,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Entendido',
                    style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    );
    },
  );
}

class _RoutePointMapPin extends StatelessWidget {
  final String label;
  final Color background;

  const _RoutePointMapPin({
    required this.label,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: background,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w900,
          fontSize: 17,
        ),
      ),
    );
  }
}

class _MapPin extends StatelessWidget {
  final IconData icon;
  final bool dark;

  const _MapPin({
    required this.icon,
    required this.dark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: dark ? expressDark : expressBlue,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Icon(icon, color: Colors.white),
    );
  }
}

class _PassengerStateData {
  final ExpressService service;
  final Map<String, dynamic>? openRide;
  final Map<String, dynamic>? activeTrip;
  final Map<String, dynamic>? activeDelivery;
  final List<Map<String, dynamic>> offers;
  final List<Map<String, dynamic>> saved;
  final Map<String, dynamic>? counterpart;
  final Map<String, dynamic>? driverProfile;
  final Map<String, dynamic>? driverVehicle;
  final Map<String, dynamic>? pendingRating;
  final int viewedCount;
  final List<Map<String, dynamic>> viewers;
  final List<Map<String, dynamic>> nearbyDrivers;

  const _PassengerStateData({
    required this.service,
    this.openRide,
    this.activeTrip,
    this.activeDelivery,
    this.offers = const [],
    this.saved = const [],
    this.counterpart,
    this.driverProfile,
    this.driverVehicle,
    this.pendingRating,
    this.viewedCount = 0,
    this.viewers = const [],
    this.nearbyDrivers = const [],
  });
}

class _DriverStateData {
  final ExpressService service;
  final Map<String, dynamic> profile;
  final List<Map<String, dynamic>> rides;
  final List<Map<String, dynamic>> deliveries;
  final Map<String, dynamic>? activeTrip;
  final Map<String, dynamic>? activeDelivery;
  final Map<String, dynamic>? counterpart;
  final Map<String, dynamic>? pendingRating;

  const _DriverStateData({
    required this.service,
    required this.profile,
    this.rides = const [],
    this.deliveries = const [],
    this.activeTrip,
    this.activeDelivery,
    this.counterpart,
    this.pendingRating,
  });
}

/// Minutos antes de la hora programada en que el viaje sale a los conductores
/// (ajuste del panel `scheduled_publish_before_minutes`; por defecto 10).
int expressScheduledPublishLeadMinutes = 10;

bool _isScheduledLater(Map<String, dynamic> ride) {
  final scheduled =
      DateTime.tryParse(ride['scheduled_for']?.toString() ?? '')?.toLocal();
  if (scheduled == null) return false;
  return scheduled.isAfter(
    DateTime.now().add(Duration(minutes: expressScheduledPublishLeadMinutes)),
  );
}

String _formatSchedule(DateTime value) {
  final local = value.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return day + '/' + month + '/' + local.year.toString() +
      ' · ' + hour + ':' + minute;
}

bool _expressIsParcelTrip(Map<String, dynamic> trip) {
  final ride = trip['ride_requests'];
  return ride is Map && ride['service_mode'] == 'parcel';
}

String? _driverTripNextLabel(String? status, {bool parcel = false}) {
  switch (status) {
    case 'driver_assigned':
      return parcel ? 'Llegué a recoger' : 'Llegué';
    case 'driver_arriving':
      return parcel ? 'Llegué a recoger' : 'Llegué';
    case 'driver_waiting':
      return parcel ? 'Confirmar recogida' : 'Iniciar viaje';
    case 'in_progress':
      return parcel ? 'Confirmar entrega' : 'Completar viaje';
    default:
      return null;
  }
}

String? _driverDeliveryNextLabel(
  String? status, {
  bool restaurantOrder = false,
}) {
  switch (status) {
    case 'accepted':
      return restaurantOrder ? 'Pedido recogido' : 'Paquete recogido';
    case 'picked_up':
      return 'Salir a entregar';
    case 'in_transit':
      return 'Marcar entregado';
    default:
      return null;
  }
}

String _parcelTripStatus(String? status) {
  switch (status) {
    case 'driver_assigned': return 'Repartidor asignado';
    case 'driver_arriving': return 'Camino a recoger paquete';
    case 'driver_waiting': return 'Esperando entrega del paquete';
    case 'in_progress': return 'Paquete en camino';
    case 'emergency': return 'Alerta en el envío';
    default: return status ?? 'Envío activo';
  }
}

String _tripStatus(String? value) {
  switch (value) {
    case 'driver_assigned':
      return 'Conductor asignado';
    case 'driver_arriving':
      return 'Conductor en camino';
    case 'driver_waiting':
      return 'Conductor esperando';
    case 'in_progress':
      return 'Viaje en curso';
    case 'emergency':
      return 'Alerta de emergencia';
    default:
      return value ?? 'Viaje activo';
  }
}

String _deliveryStatus(String? value, {bool restaurantOrder = false}) {
  switch (value) {
    case 'accepted':
      return 'Repartidor asignado';
    case 'picked_up':
      return restaurantOrder ? 'Pedido recogido' : 'Paquete recogido';
    case 'in_transit':
      return 'En camino';
    default:
      return value ?? (restaurantOrder ? 'Pedido activo' : 'Delivery activo');
  }
}

bool _riderHomeDark(BuildContext context) {
  return Theme.of(context).brightness == Brightness.dark;
}

Widget _expressMapTileLayer(BuildContext context) {
  final dark = _riderHomeDark(context);
  // Sin clave por tema: cambiar de tema no debe desmontar el mapa (las
  // teselas visibles se perderían hasta recargar).
  return ExpressBaseTileLayer(
    tileBuilder: dark ? darkModeTileBuilder : null,
  );
}

Color _riderText(BuildContext context) {
  return _riderHomeDark(context) ? Colors.white : expressDark;
}

Color _riderMuted(BuildContext context) {
  return _riderHomeDark(context)
      ? const Color(0xFF9CA3AF)
      : expressMuted;
}

Color _riderSurface(BuildContext context) {
  return _riderHomeDark(context)
      ? const Color(0xFF141414)
      : Colors.white;
}

Color _riderSoftSurface(BuildContext context) {
  return _riderHomeDark(context)
      ? const Color(0xFF1E1E1E)
      : const Color(0xFFF8FAFC);
}

Color _riderBorder(BuildContext context) {
  return _riderHomeDark(context)
      ? const Color(0xFF303030)
      : const Color(0xFFE4E7EC);
}

String _paymentLabel(String value) {
  switch (value) {
    case 'driver_qr':
      return 'QR del conductor';
    case 'pagorut':
      return 'QR Bolivia';
    case 'mercado_pago':
      return 'Mercado Pago';
    case 'santander':
      return 'Banco Santander';
    case 'mach':
      return 'MACH';
    case 'tenpo':
      return 'Tenpo';
    case 'card':
      return 'Tarjeta';
    case 'wallet':
      return 'Billetera';
    default:
      return 'Efectivo';
  }
}


/// Elección del pasajero entre precio fijo y ofrecer su precio.
class RidePriceChoice {
  /// 'fixed' o 'offer'.
  final String selected;
  final double? fixedAmount;
  final double? offerAmount;
  final ValueChanged<String> onSelect;

  const RidePriceChoice({
    required this.selected,
    required this.fixedAmount,
    required this.offerAmount,
    required this.onSelect,
  });
}

/// Botón «QR de pago» sobre el mapa, encima de la tarjeta, sin fondo.
class _PassengerTripQrFloat extends StatelessWidget {
  final _PassengerStateData data;
  const _PassengerTripQrFloat({required this.data});

  @override
  Widget build(BuildContext context) {
    final trip = data.activeTrip!;
    final id = trip['id']?.toString() ?? '';
    if (id.isEmpty) return const SizedBox.shrink();
    final vehicle = data.driverVehicle;
    final parts = <String>[
      for (final k in ['color', 'brand', 'model'])
        if (vehicle?[k]?.toString().trim().isNotEmpty == true)
          vehicle![k].toString().trim(),
    ];
    final plate = vehicle?['plate']?.toString().trim();
    final line = [
      if (parts.isNotEmpty) parts.join(' '),
      if (plate != null && plate.isNotEmpty) plate,
    ].join(' · ');
    final ride = trip['ride_requests'] is Map
        ? Map<String, dynamic>.from(trip['ride_requests'] as Map)
        : <String, dynamic>{};
    final fare = asDouble(trip['passenger_due_amount']) ??
        asDouble(trip['final_fare']) ??
        asDouble(ride['proposed_fare']);
    final currency =
        ride['currency']?.toString() ?? trip['currency']?.toString() ?? 'BOB';
    return Padding(
      padding: const EdgeInsets.only(right: 18, bottom: 12),
      child: Align(
        alignment: Alignment.centerRight,
        child: TripPaymentQrButton(
          tripId: id,
          driverName: data.counterpart?['full_name']?.toString() ?? '',
          vehicleLine: line,
          amountText: fare == null ? null : _rideMoney(fare, currency),
        ),
      ),
    );
  }
}

/// Viaje en espera visto por el pasajero: la misma tarjeta de un viaje normal
/// con una franja que avisa que su conductor todavía está dejando a otro pasajero.
class _PassengerQueuedTripView extends StatelessWidget {
  final Map<String, dynamic> ride;
  final Map<String, dynamic> queued;
  final VoidCallback onCancel;

  const _PassengerQueuedTripView({
    required this.ride,
    required this.queued,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final eta = (queued['eta_minutes'] as num?)?.toInt();
    final trip = <String, dynamic>{
      'id': ride['id'],
      'status': 'driver_arriving',
      'boarding_pin': null,
      'final_fare': ride['proposed_fare'],
      'ride_requests': {
        ...ride,
        'currency': ride['currency'],
        'proposed_fare': ride['proposed_fare'],
      },
      'queued_wait': true,
    };
    void notYet() {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Disponible cuando tu conductor termine su viaje actual.'),
      ));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const ValueKey('queued-wait-banner'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF0C7),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(children: [
            const Icon(Icons.hourglass_top_rounded,
                size: 18, color: Color(0xFFB54708)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                eta == null
                    ? 'En espera · tu conductor está dejando a otro pasajero'
                    : 'En espera · tu conductor está dejando a otro pasajero · llega en ~$eta min',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF93370D),
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        _PassengerActiveTripCard(
          trip: trip,
          driver: {
            'id': queued['driver_id'],
            'full_name': queued['full_name'],
            'avatar_url': queued['avatar_url'],
          },
          driverProfile: {
            'rating': queued['rating'],
            'completed_trips': queued['completed_trips'],
            'vehicle_summary': queued['vehicle_summary'],
          },
          vehicle: {
            'plate': queued['vehicle_plate'],
            'color': queued['vehicle_color'],
            'brand': queued['vehicle_brand'],
            'model': queued['vehicle_model'],
            'vehicle_type': queued['vehicle_type'],
          },
          adSettings: const {},
          onMap: notYet,
          onChat: notYet,
          onCall: notYet,
          onShare: notYet,
          onEmergency: notYet,
          onPassengerOnWay: () async => false,
          onCancel: onCancel,
        ),
      ],
    );
  }
}



/// Avisa del tamaño de su hijo cada vez que cambia (por ejemplo al achicar la
/// tarjeta del inicio), para volver a encuadrar el mapa.
class _MeasureSize extends StatefulWidget {
  final bool enabled;
  final ValueChanged<Size> onChange;
  final Widget child;
  const _MeasureSize({
    required this.enabled,
    required this.onChange,
    required this.child,
  });

  @override
  State<_MeasureSize> createState() => _MeasureSizeState();
}

class _MeasureSizeState extends State<_MeasureSize> {
  final GlobalKey _key = GlobalKey();

  void _report() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.enabled) return;
      final box = _key.currentContext?.findRenderObject();
      if (box is RenderBox && box.hasSize) widget.onChange(box.size);
    });
  }

  @override
  void initState() {
    super.initState();
    _report();
  }

  @override
  void didUpdateWidget(covariant _MeasureSize oldWidget) {
    super.didUpdateWidget(oldWidget);
    _report();
  }

  @override
  Widget build(BuildContext context) => NotificationListener<
          SizeChangedLayoutNotification>(
        onNotification: (_) {
          _report();
          return false;
        },
        child: SizeChangedLayoutNotifier(
          child: KeyedSubtree(key: _key, child: widget.child),
        ),
      );
}


/// Cuando una tarjeta sobre el mapa cambia de alto, mueve el mapa la mitad de ese
/// cambio para que lo que estaba centrado en la parte visible siga centrado.
void shiftMapForPanelChange(MapController controller, double deltaHeight) {
  try {
    final camera = controller.camera;
    controller.move(camera.center, camera.zoom,
        offset: Offset(0, -deltaHeight / 2));
  } catch (_) {}
}


/// Pago mixto: «Usar mi billetera». El servidor decide el monto; aquí solo se muestra una
/// estimación con el saldo disponible. Se oculta si el interruptor está apagado o no hay saldo.
class _MixedWalletToggle extends StatefulWidget {
  const _MixedWalletToggle({
    super.key,
    required this.service,
    this.zoneId,
    required this.fare,
    required this.currency,
    required this.value,
    required this.onChanged,
  });

  final String? zoneId;
  final ExpressService service;
  final num fare;
  final String currency;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  State<_MixedWalletToggle> createState() => _MixedWalletToggleState();
}

class _MixedWalletToggleState extends State<_MixedWalletToggle> {
  double _apply = 0;
  int _epoch = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant _MixedWalletToggle old) {
    super.didUpdateWidget(old);
    if (old.fare != widget.fare || old.zoneId != widget.zoneId) unawaited(_load());
  }

  Future<void> _load() async {
    final epoch = ++_epoch;
    var apply = 0.0;
    // Un viaje que el cupón deja en 0 no necesita billetera.
    if (widget.fare > 0) try {
      final status = await widget.service.passengerMixedWalletStatus(widget.fare, zoneId: widget.zoneId);
      if (status['enabled'] == true) {
        apply = asDouble(status['apply']) ?? 0;
      }
    } catch (_) {}
    if (!mounted || epoch != _epoch) return;
    setState(() => _apply = apply);
    if (apply <= 0 && widget.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onChanged(false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final apply = _apply.clamp(0, widget.fare < 0 ? 0 : widget.fare).toDouble();
    if (apply <= 0) return const SizedBox.shrink();
    final rest = (widget.fare.toDouble() - apply).clamp(0, double.infinity);
    final accent = PassengerPalette.accent(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 10),
      child: Material(
        color: PassengerPalette.accentSoft(context),
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: SwitchListTile.adaptive(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          activeTrackColor: PassengerPalette.blue,
          secondary: Icon(Icons.account_balance_wallet_rounded, color: accent),
          title: Text(
            'Usar mi billetera · ${_rideMoney(apply, widget.currency)}',
            style: TextStyle(
              color: PassengerPalette.text(context),
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
          subtitle: Text(
            widget.value
                ? 'Pagas ${_rideMoney(apply, widget.currency)} con tu billetera y '
                    '${_rideMoney(rest, widget.currency)} al conductor.'
                : 'Paga una parte con tu saldo y el resto al conductor.',
            style: TextStyle(
                color: PassengerPalette.muted(context), fontSize: 12),
          ),
          value: widget.value,
          onChanged: widget.onChanged,
        ),
      ),
    );
  }
}

/// Con billetera, debajo del precio: cuánto se descuenta de la billetera y cuánto se paga al conductor.
class _WalletPaymentSummary extends StatefulWidget {
  const _WalletPaymentSummary({
    super.key,
    required this.service,
    required this.zoneId,
    required this.fare,
    required this.currency,
  });

  final ExpressService service;
  final String? zoneId;
  final num fare;
  final String currency;

  @override
  State<_WalletPaymentSummary> createState() => _WalletPaymentSummaryState();
}

class _WalletPaymentSummaryState extends State<_WalletPaymentSummary> {
  int _epoch = 0;
  bool _ready = false;
  double _available = 0;
  bool _mixed = false;
  String? _currency;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant _WalletPaymentSummary old) {
    super.didUpdateWidget(old);
    if (old.fare != widget.fare || old.zoneId != widget.zoneId) unawaited(_load());
  }

  Future<void> _load() async {
    final epoch = ++_epoch;
    var ready = false;
    var available = 0.0;
    var mixed = false;
    String? currency;
    try {
      final status = await widget.service
          .passengerWalletBalance(widget.fare, zoneId: widget.zoneId)
          .timeout(const Duration(seconds: 4));
      if (status['enabled'] == true) {
        ready = true;
        available = asDouble(status['available']) ?? 0;
        mixed = status['mixed'] == true;
        currency = status['currency']?.toString();
      }
    } catch (_) {}
    if (!mounted || epoch != _epoch) return;
    setState(() {
      _ready = ready;
      _available = available;
      _mixed = mixed;
      _currency = currency;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const SizedBox.shrink();
    final currency = _currency ?? widget.currency;
    final fare = widget.fare.toDouble();
    final lines = <(String, String)>[];
    var warning = false;
    if (_available >= fare) {
      lines.add(('Total del viaje', _rideMoney(fare, currency)));
      lines.add(('Se descuenta de tu billetera', '- ${_rideMoney(fare, currency)}'));
      lines.add(('Pagas al conductor', _rideMoney(0, currency)));
    } else if (_mixed && _available > 0) {
      lines.add(('Total del viaje', _rideMoney(fare, currency)));
      lines.add(('Se descuenta de tu billetera', '- ${_rideMoney(_available, currency)}'));
      lines.add(('Pagas al conductor', _rideMoney(fare - _available, currency)));
    } else {
      warning = true;
      lines.add(('Saldo insuficiente', 'tienes ${_rideMoney(_available, currency)}'));
    }
    final color = warning ? PassengerPalette.red : PassengerPalette.blue;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.account_balance_wallet_rounded, color: color, size: 18),
            const SizedBox(width: 8),
            Expanded(
              key: const ValueKey('wallet-payment-summary-text'),
              child: Column(
                children: [
                  for (var i = 0; i < lines.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 1.5),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              lines[i].$1,
                              style: TextStyle(
                                color: color,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            lines[i].$2,
                            style: TextStyle(
                              color: color,
                              fontSize: 13,
                              fontWeight: i == lines.length - 1
                                  ? FontWeight.w900
                                  : FontWeight.w700,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Aviso para el conductor cuando el viaje se paga con la billetera del pasajero (total o mixto).
/// Devuelve null si no aplica. [fare] es la tarifa del viaje.
/// Hora de salida de un viaje programado que aún no llega; null si no es programado.
DateTime? _driverScheduledAt(Map<String, dynamic> ride) {
  final at =
      DateTime.tryParse(ride['scheduled_for']?.toString() ?? '')?.toLocal();
  if (at == null || !at.isAfter(DateTime.now())) return null;
  return at;
}

/// «02:45», «mañana 02:45» o «15/12 02:45» según el día de la salida.
String _driverScheduleLabel(DateTime at) {
  final now = DateTime.now();
  final hm = '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(at.year, at.month, at.day);
  final diff = day.difference(today).inDays;
  if (diff <= 0) return hm;
  if (diff == 1) return 'mañana $hm';
  return '${at.day.toString().padLeft(2, '0')}/${at.month.toString().padLeft(2, '0')} $hm';
}

Widget _driverScheduleBanner(String title, String detail, {Key? key}) {
  return Container(
    key: key,
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(
      color: const Color(0xFF0B6B5F).withValues(alpha: .12),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(children: [
      const Icon(Icons.schedule_rounded, size: 20, color: Color(0xFF0B6B5F)),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    color: Color(0xFF0B6B5F),
                    fontWeight: FontWeight.w900,
                    fontSize: 15)),
            Text(detail,
                style: const TextStyle(
                    color: Color(0xFF0B6B5F),
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5)),
          ],
        ),
      ),
    ]),
  );
}

String? _driverWalletNote(Map<String, dynamic> ride, num fare, {num? walletPaid}) {
  final currency = ride['currency'];
  final method = ride['payment_method']?.toString();
  final wallet = walletPaid != null && walletPaid > 0
      ? walletPaid.toDouble()
      : (asDouble(ride['wallet_apply_amount']) ?? 0);
  if (method == 'wallet') {
    return 'Pago con billetera Express: NO cobras al pasajero. '
        'Express te acredita ${_rideMoney(fare, currency)} en tu billetera.';
  }
  if (wallet > 0 && (method == 'cash' || method == 'driver_qr')) {
    final rest = (fare.toDouble() - wallet).clamp(0, double.infinity);
    return 'Pago mixto: el pasajero paga ${_rideMoney(wallet, currency)} con su billetera '
        '(se acreditan en la tuya). Tú cobras ${_rideMoney(rest, currency)} '
        '${method == 'driver_qr' ? 'por QR' : 'en efectivo'}.';
  }
  return null;
}

Widget _driverWalletBanner(String text, {Key? key}) {
  return Container(
    key: key,
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(
      color: const Color(0xFF7A2CF3).withValues(alpha: .12),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(children: [
      const Icon(Icons.account_balance_wallet_rounded,
          size: 18, color: Color(0xFF7A2CF3)),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          text,
          style: const TextStyle(
            color: Color(0xFF5B1DB8),
            fontWeight: FontWeight.w900,
            fontSize: 13,
          ),
        ),
      ),
    ]),
  );
}

// ---------------------------------------------------------------------------
// Pedido de restaurante en la app del conductor: usa la MISMA tarjeta del taxi
// (_DriverActiveTripCard) y la misma oferta (_DriverRequestPopup); solo cambian
// los datos (local, cliente, ganancia, productos y liquidación en efectivo).
// ---------------------------------------------------------------------------
bool _isRestaurantDelivery(Map<String, dynamic>? d) =>
    d != null && d['marketplace_order_id'] != null;

String _restaurantKm(double? km) =>
    km == null ? '—' : km.toStringAsFixed(1).replaceAll('.', ',') + ' km';


/// Fila de detalle de un pedido, con el estilo de las filas del taxi.
class _OrderDetailLine extends StatelessWidget {
  final String label;
  final String value;
  final bool strong;

  const _OrderDetailLine(this.label, this.value, {this.strong = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              color: strong ? _riderText(context) : _riderMuted(context),
              fontSize: 12,
              fontWeight: strong ? FontWeight.w900 : FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          value,
          style: TextStyle(
            color: strong ? expressBlue : _riderText(context),
            fontSize: strong ? 14 : 12,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }
}

/// Pedido de restaurante aceptado, según el paso del conductor.
/// [step]: 1 camino al local · 2 en el local · 3 camino al cliente · 4 entrega.
class _DriverOrderTripCard extends StatefulWidget {
  final ExpressService service;
  final Map<String, dynamic> delivery;
  final Map<String, dynamic>? customer;
  final int step;
  final bool navigating;
  final String? navSummary;
  final VoidCallback? onExitNavigation;
  final VoidCallback onWaze;
  final VoidCallback onChat;
  final VoidCallback onArrivedLocal;
  final VoidCallback onArrivedCustomer;
  final Future<bool> Function() onPickedUp;
  final Future<void> Function() onDelivered;
  final VoidCallback? onCancel;

  const _DriverOrderTripCard({
    super.key,
    required this.service,
    required this.delivery,
    required this.customer,
    required this.step,
    this.navigating = false,
    this.navSummary,
    this.onExitNavigation,
    required this.onWaze,
    required this.onChat,
    required this.onArrivedLocal,
    required this.onArrivedCustomer,
    required this.onPickedUp,
    required this.onDelivered,
    this.onCancel,
  });

  @override
  State<_DriverOrderTripCard> createState() => _DriverOrderTripCardState();
}

class _DriverOrderTripCardState extends State<_DriverOrderTripCard> {
  Map<String, dynamic> _info = const {};
  Map<String, dynamic> _settlement = const {};

  /// «El local libera el pedido» (interruptor por alcance). Vacío = como antes.
  Map<String, dynamic> _release = const {};
  RealtimeChannel? _liveChannel;
  Timer? _poll;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 10), (_) => _load());
    final orderId = widget.delivery['marketplace_order_id']?.toString();
    if (orderId != null && orderId.isNotEmpty) {
      // Aviso en vivo: cuando el local libera, se habilita el botón de recogido.
      _liveChannel = supabase
          .channel('driver-market-order-$orderId-${identityHashCode(this)}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'marketplace_order_live',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'order_id',
              value: orderId,
            ),
            callback: (_) {
              if (mounted) unawaited(_load());
            },
          )
          .subscribe();
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    final channel = _liveChannel;
    if (channel != null) unawaited(supabase.removeChannel(channel));
    super.dispose();
  }

  int _loadGen = 0;

  Future<void> _load() async {
    final gen = ++_loadGen;
    try {
      final id = widget.delivery['id'].toString();
      final info = await widget.service.restaurantOrderInfo([id]);
      final orderId = widget.delivery['marketplace_order_id'].toString();
      final settle =
          await widget.service.marketplaceOrderSettlementView(orderId);
      final release =
          await widget.service.marketplaceOrderReleaseState(orderId);
      // Una respuesta vieja no pisa a una más reciente.
      if (!mounted || gen != _loadGen) return;
      setState(() {
        _info = info[id] ?? _info;
        _settlement = settle;
        _release = release;
      });
    } catch (_) {
      // Se conserva lo último que se mostró; el sondeo reintenta.
    }
  }

  /// Llamar al cliente con la misma llamada del taxi (internet con plan B de
  /// llamada normal); solo cambian los datos: cliente y repartidor del pedido.
  Future<void> _callCustomer() => openDeliveryContact(
        context: context,
        service: widget.service,
        deliveryId: widget.delivery['id']?.toString() ?? '',
        customerId: (widget.delivery['customer_id'] ??
                widget.customer?['id'] ??
                '')
            .toString(),
        courierId: (widget.delivery['courier_id'] ?? widget.service.userId)
            .toString(),
      );

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _settle(String kind) async {
    try {
      await widget.service.marketplaceDriverSettlementCheck(
        orderId: widget.delivery['marketplace_order_id'].toString(),
        kind: kind,
        ok: true,
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.delivery;
    final step = widget.step;
    final currency = _settlement['currency'] ?? d['currency'] ?? 'CLP';
    final name = (_info['merchant_name']?.toString().trim().isNotEmpty ?? false)
        ? _info['merchant_name'].toString().trim()
        : 'Restaurante';
    final collector = _settlement['collector'];
    final cash = collector == 'driver' ||
        (collector == null && d['payment_method']?.toString() == 'cash');
    final merchantPays = collector == 'merchant';
    final payMerchant = _settlement['merchant_receives_from_driver'] ??
        _info['products_amount'];
    final total = _settlement['total'] ?? d['customer_charge_amount'];
    final customerName =
        widget.customer?['full_name']?.toString().trim().isNotEmpty == true
            ? widget.customer!['full_name'].toString().trim()
            : 'Cliente';
    final phone = _info['merchant_phone']?.toString();
    final ready = _info['order_status']?.toString() == 'ready';
    final km = asDouble(d['route_distance_km']);
    final payout = asDouble(_info['driver_payout']) ?? 0;
    final tip = asDouble(_info['driver_tip']) ?? 0;
    final earn = asDouble(d['proposed_fare']) ?? (payout + tip);
    final totalNum = asDouble(total) ?? 0;
    final merchantNum = asDouble(payMerchant) ?? 0;
    final expressDue = cash ? math.max(0.0, totalNum - merchantNum - earn) : 0.0;
    final atLocal = step <= 2;
    // Con el interruptor encendido, el local debe liberar el pedido antes del retiro.
    final waitingRelease =
        _release['applies'] == true && _release['released'] != true;
    final items = _info['items'] is List
        ? (_info['items'] as List).whereType<Map>().toList()
        : <Map>[];

    final title = switch (step) {
      1 => 'Ve al local',
      2 => 'En el local',
      3 => 'Llevando el pedido',
      _ => 'En el destino',
    };
    final primaryLabel = switch (step) {
      1 => 'Llegué al local',
      2 when waitingRelease => 'Esperando al local',
      2 => cash
          ? 'Pedido recogido · pagué ${_rideMoney(payMerchant, currency)}'
          : merchantPays
              ? 'Pedido recogido · el local me pagó'
              : 'Pedido recogido',
      3 => 'Llegué con el cliente',
      _ => cash
          ? 'Entregar pedido · cobré ${_rideMoney(total, currency)}'
          : 'Entregar pedido',
    };
    final VoidCallback? onPrimary = switch (step) {
      1 => widget.onArrivedLocal,
      2 when waitingRelease => null,
      2 => () => _run(() async {
            // Pregunta antes de retirar para no hacerlo por error.
            final sure = await confirmRestaurantOrderStep(context,
                orderLabel: restaurantOrderLabel(d), pickup: true);
            if (!sure || !context.mounted) return;
            final pickedUp = await widget.onPickedUp();
            // La confirmación se registra solo si el retiro funcionó (el
            // servidor puede rechazarlo, p. ej. si el local no liberó).
            if (pickedUp && (cash || merchantPays)) {
              await _settle(cash ? 'paid_merchant' : 'merchant_paid_me');
            }
          }),
      3 => widget.onArrivedCustomer,
      _ => () => _run(() async {
            // Pregunta antes de entregar y después pide el código del cliente.
            final label = restaurantOrderLabel(d);
            final sure = await confirmRestaurantOrderStep(context,
                orderLabel: label, pickup: false);
            if (!sure || !context.mounted) return;
            final delivered = await showMarketDeliveryCodeDialog(
              context,
              orderLabel: label,
              submit: (code) async {
                if (cash) await _settle('collected_customer');
                final result = await widget.service
                    .marketplaceDriverDeliverWithCode(
                  deliveryId: d['id'].toString(),
                  code: code,
                );
                return marketDeliveryCodeMessage(result);
              },
            );
            if (!delivered || !context.mounted) return;
            await widget.onDelivered();
          }),
    };

    final noteStyle = TextStyle(
      color: _riderMuted(context),
      fontSize: 11,
      fontWeight: FontWeight.w700,
    );
    final cashNote = switch (step) {
      2 when waitingRelease =>
        'Esperando que el local libere el pedido. Se habilita solo cuando lo libere.',
      2 when _release['applies'] == true &&
          _release['release_mode'] == 'paid_driver' =>
        'El local ya te pagó el envío. No cobres al cliente.',
      2 when _release['applies'] == true && cash =>
        'Cobra ${_rideMoney(total, currency)} en efectivo al cliente y paga ${_rideMoney(payMerchant, currency)} al local.',
      2 when cash =>
        'Pago en efectivo: al recoger pagas ${_rideMoney(payMerchant, currency)} al local y cobras ${_rideMoney(total, currency)} al cliente.',
      2 when merchantPays =>
        'No cobres al cliente. El local te paga ${_rideMoney(_settlement['merchant_pays_driver'], currency)} por el envío.',
      3 when cash =>
        'Cobra al cliente ${_rideMoney(total, currency)} en efectivo.',
      4 when cash =>
        'Confirma que cobraste ${_rideMoney(total, currency)} antes de entregar.',
      _ => null,
    };

    final extra = <Widget>[
      Padding(
        padding: const EdgeInsets.only(top: 9),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _riderSoftSurface(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _riderBorder(context)),
          ),
          child: Column(
            children: [
              _OrderDetailLine('Pedido', restaurantOrderLabel(d)),
              const SizedBox(height: 6),
              if (atLocal) ...[
                _OrderDetailLine(
                    'Estado del local', ready ? 'Pedido listo' : 'Preparando'),
                const SizedBox(height: 6),
              ],
              for (final i in items) ...[
                _OrderDetailLine('${i['quantity'] ?? 1}× ${i['name'] ?? ''}', ''),
                const SizedBox(height: 6),
              ],
              if (items.isEmpty) ...[
                const _OrderDetailLine('Pedido del local', ''),
                const SizedBox(height: 6),
              ],
              if (_info['products_amount'] != null) ...[
                _OrderDetailLine('Productos',
                    _rideMoney(_info['products_amount'], currency)),
                const SizedBox(height: 6),
              ],
              if (step >= 3 && km != null) ...[
                _OrderDetailLine('Distancia', _restaurantKm(km)),
                const SizedBox(height: 6),
              ],
              if (step >= 3) ...[
                _OrderDetailLine('Total pedido', _rideMoney(total, currency)),
                const SizedBox(height: 6),
                if (cash) ...[
                  _OrderDetailLine('Entregas al local',
                      '− ${_rideMoney(payMerchant, currency)}'),
                  const SizedBox(height: 6),
                  if (expressDue > 0) ...[
                    _OrderDetailLine(
                        'A Express', '− ${_rideMoney(expressDue, currency)}'),
                    const SizedBox(height: 6),
                  ],
                ],
              ],
              _OrderDetailLine('Te quedas (tu pago + propina)',
                  _rideMoney(earn, currency),
                  strong: true),
            ],
          ),
        ),
      ),
      if (cashNote != null)
        Padding(
          padding: const EdgeInsets.only(top: 9),
          child: Text(cashNote, style: noteStyle),
        ),
    ];

    return _DriverActiveTripCard(
      trip: const <String, dynamic>{'status': 'in_progress'},
      passenger: widget.customer,
      onMap: widget.onWaze,
      navigating: widget.navigating,
      navSummary: widget.navSummary,
      onExitNavigation: widget.onExitNavigation,
      onChat: widget.onChat,
      contactVisible: atLocal ? (phone != null && phone.isNotEmpty) : true,
      onCall: atLocal
          ? () => callExpressNumber(context, phone)
          : () => unawaited(_callCustomer()),
      primaryLabel: primaryLabel,
      onPrimary: onPrimary,
      primaryBusy: _busy,
      onCancel: step == 1 ? widget.onCancel : null,
      titleText: title,
      subtitleText: atLocal ? name : customerName,
      priceText: _rideMoney(earn, currency),
      photoUrl: atLocal ? null : widget.customer?['avatar_url']?.toString(),
      pickupText: '${d['pickup_address'] ?? name}',
      destinationText: '${d['dropoff_address'] ?? ''}',
      extraDetails: extra,
    );
  }
}
