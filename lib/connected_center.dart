import 'ride_price_mode.dart';
import 'design/express_skeleton.dart';
import 'view_request.dart';
import 'package:flutter/material.dart';

import 'friendly_app_error.dart';
import 'avisos_page.dart';
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'design/passenger_palette.dart';
import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';
import 'driver_service_sheets.dart';
import 'services/express_service.dart';
import 'money_format.dart';
import 'live_rows.dart';

class ExpressCenterPage extends StatefulWidget {
  final ExpressService service;

  /// Abre ese aviso apenas carga (toque en una notificación push con aviso).
  final String? openAvisoId;

  const ExpressCenterPage({super.key, required this.service, this.openAvisoId});

  @override
  State<ExpressCenterPage> createState() => _ExpressCenterPageState();
}

class _ExpressCenterPageState extends State<ExpressCenterPage> {
  int refresh = 0;
  int tab = 0;

  @override
  Widget build(BuildContext context) => DriverPage(
        title: 'Centro Express',
        tabBar: false,
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: DriverSegments<int>(
                options: const [
                  (0, 'Avisos'),
                  (1, 'Chat'),
                  (2, 'Calificaciones'),
                ],
                value: tab,
                onChanged: (value) => setState(() => tab = value),
              ),
            ),
            Expanded(
              child: switch (tab) {
                1 => _ChatsTab(service: widget.service, revision: refresh),
                2 => _RatingsTab(
                    service: widget.service,
                    revision: refresh,
                    onChanged: () => setState(() => refresh++),
                  ),
                // El aviso pedido se abre una sola vez, no al volver a la pestaña.
                _ => AvisosList(
                    service: widget.service,
                    openId: _opened ? null : widget.openAvisoId,
                    onOpenedRequested: () => _opened = true,
                  ),
              },
            ),
          ],
        ),
      );

  bool _opened = false;
}

/// Burbuja de un mensaje de chat.
class _Bubble extends StatelessWidget {
  final String text;
  final bool mine;
  const _Bubble({required this.text, required this.mine});

  @override
  Widget build(BuildContext context) => Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 310),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: mine ? PassengerPalette.blue : PassengerPalette.surface(context),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            text,
            style: TextStyle(
              color: mine ? Colors.white : PassengerPalette.text(context),
              fontSize: 15,
              height: 1.35,
            ),
          ),
        ),
      );
}

class _ChatsTab extends StatefulWidget {
  final ExpressService service;
  final int revision;
  const _ChatsTab({required this.service, required this.revision});

  @override
  State<_ChatsTab> createState() => _ChatsTabState();
}

class _ChatsTabState extends State<_ChatsTab> {
  final controller = TextEditingController();
  int sentRevision = 0;
  bool sending = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = controller.text.trim();
    if (text.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      await widget.service.sendSupportMessage(text);
      if (!mounted) return;
      controller.clear();
      // Keep one post-send reload even when Realtime is unavailable.
      sentRevision++;
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyActionError('No se pudo enviar a soporte', e))),
      );
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.service.userId;
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: DriverBanner(
            tone: DriverTone.blue,
            icon: Icons.support_agent_rounded,
            title: 'Soporte Express',
            text: 'Este chat es únicamente entre tú y el equipo de soporte. Los '
                'chats de viajes no aparecen aquí.',
          ),
        ),
        Expanded(
          child: ViewRequest<List<Map<String, dynamic>>>(
            key: ValueKey((account, widget.service.runtimeChannel)),
            revision: (widget.revision, sentRevision),
            open: () {
              return supabase
                  .from('support_messages')
                  .stream(primaryKey: ['id'])
                  .eq('user_id', account)
                  .order('created_at', ascending: true)
                  .map(uniqueLiveRows);
            },
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const ExpressSkeleton(ExpressSkeletonKind.list);
              }
              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    ExpressRuntimeChannel.userSafeError(
                      snapshot.error,
                      fallback: 'No se pudo abrir el chat de soporte.',
                    ),
                    textAlign: TextAlign.center,
                  ),
                );
              }
              final rows = snapshot.data ?? const <Map<String, dynamic>>[];
              if (rows.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: DriverText(
                        'Cuéntanos qué necesitas y el equipo de Express responderá por aquí.'),
                  ),
                );
              }

              // Como WhatsApp: los mensajes empiezan arriba y van bajando; al llenarse la
              // pantalla la lista sigue al último mensaje (reverse + shrinkWrap arriba).
              return Align(
                alignment: Alignment.topCenter,
                child: ListView.builder(
                reverse: true,
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final row = rows[rows.length - 1 - index];
                  final mine = row['sender_role']?.toString() == 'user';
                  return _Bubble(
                      text: row['body']?.toString() ?? '', mine: mine);
                },
                ),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    maxLength: 2000,
                    minLines: 1,
                    maxLines: 4,
                    decoration: driverFieldDecoration(
                      context,
                      'Escribe a soporte…',
                    ).copyWith(counterText: ''),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Enviar',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(52, 52),
                    backgroundColor: PassengerPalette.blue,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: sending ? null : _send,
                  icon: sending
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}


class ServiceChatPage extends StatefulWidget {
  final ExpressService service;
  final String title;
  final String? tripId;
  final String? deliveryId;
  const ServiceChatPage({
    super.key,
    required this.service,
    required this.title,
    this.tripId,
    this.deliveryId,
  });

  @override
  State<ServiceChatPage> createState() => _ServiceChatPageState();
}

class _ServiceChatPageState extends State<ServiceChatPage> {
  final controller = TextEditingController();
  int refresh = 0;
  bool sending = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = controller.text.trim();
    if (text.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      await widget.service.sendMessage(
        tripId: widget.tripId,
        deliveryId: widget.deliveryId,
        body: text,
      );
      controller.clear();
      if (mounted) setState(() => refresh++);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyActionError('No se pudo enviar', e))));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filterColumn = widget.tripId != null ? 'trip_id' : 'delivery_id';
    final filterValue = widget.tripId ?? widget.deliveryId!;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Column(
        children: [
          Expanded(
            child: ViewRequest<List<Map<String, dynamic>>>(
              key: ValueKey((widget.service.userId, widget.service.runtimeChannel,
                  filterColumn, filterValue)),
              revision: refresh,
              open: () {
                return supabase
                    .from('service_messages')
                    .stream(primaryKey: ['id'])
                    .eq(filterColumn, filterValue)
                    .order('created_at', ascending: true)
                    .map(uniqueLiveRows);
              },
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                  return const ExpressSkeleton(ExpressSkeletonKind.chat);
                }
                final rows = snapshot.data ?? [];
                if (rows.isEmpty) return const Center(child: Text('Todavía no hay mensajes.'));
                // Como WhatsApp: los mensajes empiezan arriba y van bajando; al llenarse la
                // pantalla la lista sigue al último mensaje (reverse + shrinkWrap arriba).
                return Align(
                  alignment: Alignment.topCenter,
                  child: ListView.builder(
                  reverse: true,
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final row = rows[rows.length - 1 - index];
                    final mine = row['sender_id'] == widget.service.userId;
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 320),
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: mine
                              ? Theme.of(context).colorScheme.primaryContainer
                              : Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(row['body']?.toString() ?? ''),
                      ),
                    );
                  },
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      maxLength: 2000,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(hintText: 'Escribe un mensaje...', counterText: ''),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: sending ? null : _send,
                    icon: sending
                        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RatingsTab extends StatelessWidget {
  final ExpressService service;
  final int revision;
  final VoidCallback onChanged;
  const _RatingsTab({required this.service, required this.revision, required this.onChanged});

  Future<_RatingBundle> _load() async {
    final trips = await service.myTrips();
    final deliveries = await service.myDeliveries();
    final ratings = await supabase
        .from('ratings')
        .select('trip_id,delivery_id,from_user_id')
        .eq('from_user_id', service.userId);
    final summary = await service.myRatingSummary();
    return _RatingBundle(
      trips,
      deliveries,
      List<Map<String, dynamic>>.from(ratings),
      summary,
    );
  }

  bool _ratedTrip(_RatingBundle data, String id) => data.ratings.any((r) => r['trip_id']?.toString() == id);
  bool _ratedDelivery(_RatingBundle data, String id) => data.ratings.any((r) => r['delivery_id']?.toString() == id);

  Future<void> _rate(
    BuildContext context, {
    String? tripId,
    String? deliveryId,
    required String toUserId,
  }) async {
    final saved = await showDriverRatingSheet(
      context,
      title: 'Calificar servicio',
      submit: (score, comment) async {
        try {
          await service.submitRating(
            tripId: tripId,
            deliveryId: deliveryId,
            toUserId: toUserId,
            score: score,
            comment: comment,
          );
          return null;
        } catch (e) {
          return friendlyActionError('No se pudo guardar la calificación', e);
        }
      },
    );
    if (saved) onChanged();
  }

  @override
  Widget build(BuildContext context) {
    return ViewRequest<_RatingBundle>(
      key: ValueKey((service.userId, service.runtimeChannel)),
      revision: revision,
      open: () => _load().asStream(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const ExpressSkeleton(ExpressSkeletonKind.list);
        }
        if (snapshot.hasError) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
            children: [
              DriverBanner(
                tone: DriverTone.bad,
                icon: Icons.cloud_off_rounded,
                title: 'No se pudieron cargar las calificaciones',
                text: ExpressRuntimeChannel.userSafeError(
                  snapshot.error,
                  fallback: 'Revisa tu conexión e inténtalo de nuevo.',
                ),
                action: 'Reintentar',
                onAction: onChanged,
              ),
            ],
          );
        }
        final data = snapshot.data!;
        final completedTrips = data.trips.where((t) => t['status'] == 'completed').toList();
        final completedDeliveries = data.deliveries.where((d) => d['status'] == 'delivered').toList();
        final summary = data.summary;
        final ratingCount = (summary['count'] as num?)?.toInt() ?? 0;
        final average = (summary['average'] as num?)?.toDouble() ?? 0;
        final range = ratingCount == 0
            ? 'Sin rango todavía'
            : average >= 4.8
                ? 'Excelente'
                : average >= 4.5
                    ? 'Muy buena'
                    : average >= 4.0
                        ? 'Buena'
                        : average >= 3.0
                            ? 'En desarrollo'
                            : 'Necesita mejorar';

        final rows = <Widget>[
          for (final trip in completedTrips)
            _row(
              context,
              icon: Icons.local_taxi_rounded,
              title: 'Viaje completado',
              // Un viaje sin destino no tiene monto.
              amount: tripIsAgreed(trip)
                  ? ''
                  : driverMoney(trip['final_fare'], expressTripCurrency(trip)),
              rated: _ratedTrip(data, trip['id'].toString()),
              onRate: () => _rate(
                context,
                tripId: trip['id'].toString(),
                toUserId: _other(trip['passenger_id'], trip['driver_id']),
              ),
            ),
          for (final delivery in completedDeliveries)
            if (delivery['courier_id'] != null)
              _row(
                context,
                icon: Icons.inventory_2_rounded,
                title: 'Envío completado',
                amount:
                    driverMoney(delivery['proposed_fare'], delivery['currency']),
                rated: _ratedDelivery(data, delivery['id'].toString()),
                onRate: () => _rate(
                  context,
                  deliveryId: delivery['id'].toString(),
                  toUserId:
                      _other(delivery['customer_id'], delivery['courier_id']),
                ),
              ),
        ];

        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
          children: [
            DriverBadgeMessage(
              icon: Icons.star_rounded,
              tone: DriverTone.wait,
              title: ratingCount == 0
                  ? range
                  : '${average.toStringAsFixed(2)} · $range',
              text: '${ratingCount == 1 ? '1 calificación recibida' : '$ratingCount calificaciones recibidas'}. '
                  'No mostramos quién te calificó ni enviamos notificaciones al '
                  'recibir una.',
            ),
            const SizedBox(height: 12),
            const DriverHeading('Calificar servicios completados'),
            const SizedBox(height: 12),
            if (rows.isEmpty)
              const DriverText('No tienes servicios pendientes por calificar.')
            else ...[
              DriverSheetCard(children: rows),
              const SizedBox(height: 12),
              const DriverText('Tu calificación es privada: la otra persona no '
                  'verá quién la envió.'),
            ],
          ],
        );
      },
    );
  }

  /// La otra persona del servicio.
  String _other(Object? client, Object? driver) =>
      service.userId == client.toString() ? driver.toString() : client.toString();

  Widget _row(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String amount,
    required bool rated,
    required VoidCallback onRate,
  }) =>
      DriverRow(
        icon: icon,
        title: title,
        subtitle: amount,
        chip: rated ? 'Calificado' : 'Calificar',
        chipTone: rated ? DriverTone.ok : DriverTone.blue,
        chevron: !rated,
        onTap: rated ? null : onRate,
      );
}

class _RatingBundle {
  final List<Map<String, dynamic>> trips;
  final List<Map<String, dynamic>> deliveries;
  final List<Map<String, dynamic>> ratings;
  final Map<String, dynamic> summary;

  _RatingBundle(
    this.trips,
    this.deliveries,
    this.ratings,
    this.summary,
  );
}
