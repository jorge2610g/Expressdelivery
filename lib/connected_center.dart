import 'design/express_skeleton.dart';
import 'view_request.dart';
import 'package:flutter/material.dart';

import 'friendly_app_error.dart';
import 'avisos_page.dart';
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'services/express_service.dart';
import 'money_format.dart';

bool _centerDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

Color _centerSoftSurface(BuildContext context) =>
    _centerDark(context)
        ? const Color(0xFF22252B)
        : const Color(0xFFF4F8FF);

Color _centerMuted(BuildContext context) =>
    _centerDark(context)
        ? const Color(0xFFB7BDC8)
        : const Color(0xFF667085);

Color _centerBorder(BuildContext context) =>
    _centerDark(context)
        ? const Color(0xFF343840)
        : const Color(0xFFE4E7EC);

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

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Centro Express'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.campaign_outlined), text: 'Avisos'),
              Tab(icon: Icon(Icons.chat_bubble_outline_rounded), text: 'Chat'),
              Tab(icon: Icon(Icons.star_outline_rounded), text: 'Calificaciones'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            AvisosList(service: widget.service, openId: widget.openAvisoId),
            _ChatsTab(service: widget.service, revision: refresh),
            _RatingsTab(service: widget.service, revision: refresh, onChanged: () => setState(() => refresh++)),
          ],
        ),
      ),
    );
  }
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
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _centerDark(context)
                ? const Color(0xFF17243A)
                : const Color(0xFFF4F8FF),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _centerDark(context)
                  ? const Color(0xFF284A7F)
                  : const Color(0xFFCFE0FF),
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: _centerDark(context)
                    ? const Color(0xFF17315E)
                    : const Color(0xFFEAF2FF),
                child: const Icon(
                  Icons.support_agent_rounded,
                  color: Color(0xFF0B57D0),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Soporte Express',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Este chat es únicamente entre tú y el equipo de soporte. Los chats de viajes no aparecen aquí.',
                      style: TextStyle(
                        color: _centerMuted(context),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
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
                  .order('created_at', ascending: true);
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
                    child: Text(
                      'Cuéntanos qué necesitas y el equipo de Express responderá por aquí.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF667085)),
                    ),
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
                  return Align(
                    alignment:
                        mine ? Alignment.centerRight : Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: mine
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      children: [
                        if (!mine)
                          const Padding(
                            padding: EdgeInsets.only(left: 4, bottom: 3),
                            child: Text(
                              'Soporte Express',
                              style: TextStyle(
                                color: Color(0xFF667085),
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        Container(
                          constraints: const BoxConstraints(maxWidth: 320),
                          margin: const EdgeInsets.only(bottom: 9),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: mine
                                ? Theme.of(context)
                                    .colorScheme
                                    .primaryContainer
                                : Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(row['body']?.toString() ?? ''),
                        ),
                      ],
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
                    decoration: const InputDecoration(
                      hintText: 'Escribe a soporte...',
                      counterText: '',
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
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
                    .order('created_at', ascending: true);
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
    int score = 5;
    final comment = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setLocalState) => AlertDialog(
          title: const Text('Calificar servicio'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (index) {
                  final value = index + 1;
                  return IconButton(
                    onPressed: () => setLocalState(() => score = value),
                    icon: Icon(value <= score ? Icons.star_rounded : Icons.star_outline_rounded),
                  );
                }),
              ),
              const Text(
                'Tu calificación es privada: la otra persona no verá quién la envió y no recibirá un push.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF667085), fontSize: 12),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: comment,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Comentario privado opcional',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                try {
                  await service.submitRating(
                    tripId: tripId,
                    deliveryId: deliveryId,
                    toUserId: toUserId,
                    score: score,
                    comment: comment.text.trim().isEmpty ? null : comment.text.trim(),
                  );
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (e) {
                  if (!dialogContext.mounted) return;
                  ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(friendlyActionError('No se pudo guardar la calificación', e))));
                }
              },
              child: const Text('Enviar'),
            ),
          ],
        ),
      ),
    );
    comment.dispose();
    if (saved == true) onChanged();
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
          return Center(
            child: Text(
              ExpressRuntimeChannel.userSafeError(
                snapshot.error,
                fallback: 'No se pudieron cargar las calificaciones.',
              ),
              textAlign: TextAlign.center,
            ),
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

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: _centerSoftSurface(context),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _centerBorder(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.lock_outline_rounded, size: 18),
                      SizedBox(width: 7),
                      Text(
                        'Resumen privado de tus calificaciones',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        color: Color(0xFFF4B400),
                        size: 34,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        ratingCount == 0 ? '—' : average.toStringAsFixed(2),
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              range,
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              ratingCount == 1
                                  ? '1 calificación recibida'
                                  : '$ratingCount calificaciones recibidas',
                              style: TextStyle(
                                color: _centerMuted(context),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'No mostramos quién te calificó ni enviamos notificaciones al recibir una calificación.',
                    style: TextStyle(
                      color: _centerMuted(context),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Calificar servicios completados',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            if (completedTrips.isEmpty && completedDeliveries.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 22),
                child: Text(
                  'No tienes servicios pendientes por calificar.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF667085)),
                ),
              ),
            ...completedTrips.map((trip) {
              final id = trip['id'].toString();
              final passenger = trip['passenger_id'].toString();
              final driver = trip['driver_id'].toString();
              final counterpart = service.userId == passenger ? driver : passenger;
              final rated = _ratedTrip(data, id);
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.local_taxi_rounded)),
                  title: const Text('Viaje completado'),
                  subtitle: Text(expressMoney(trip['final_fare'], expressTripCurrency(trip))),
                  trailing: rated
                      ? const Chip(label: Text('Calificado'))
                      : FilledButton(onPressed: () => _rate(context, tripId: id, toUserId: counterpart), child: const Text('Calificar')),
                ),
              );
            }),
            ...completedDeliveries.map((delivery) {
              final id = delivery['id'].toString();
              final customer = delivery['customer_id'].toString();
              final courier = delivery['courier_id']?.toString();
              if (courier == null) return const SizedBox.shrink();
              final counterpart = service.userId == customer ? courier : customer;
              final rated = _ratedDelivery(data, id);
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.local_shipping_rounded)),
                  title: const Text('Delivery completado'),
                  subtitle: Text(expressMoney(delivery['proposed_fare'], delivery['currency'])),
                  trailing: rated
                      ? const Chip(label: Text('Calificado'))
                      : FilledButton(onPressed: () => _rate(context, deliveryId: id, toUserId: counterpart), child: const Text('Calificar')),
                ),
              );
            }),
          ],
        );
      },
    );
  }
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
