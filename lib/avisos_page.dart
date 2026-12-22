import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/runtime_channel.dart';
import 'design/express_skeleton.dart';
import 'design/passenger_palette.dart';
import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';
import 'services/express_service.dart';

/// Avisos de la empresa: invitaciones, novedades y comunicados que el usuario
/// puede abrir cuando quiera. La notificación push solo avisa; el contenido
/// vive aquí hasta que el aviso caduca.

class AvisoCategory {
  final String label;
  final IconData icon;
  final DriverTone tone;

  const AvisoCategory(this.label, this.icon, this.tone);

  static const _all = <String, AvisoCategory>{
    'aviso': AvisoCategory('Aviso', Icons.campaign_rounded, DriverTone.blue),
    'evento': AvisoCategory('Evento', Icons.celebration_rounded, DriverTone.blue),
    'importante':
        AvisoCategory('Importante', Icons.priority_high_rounded, DriverTone.bad),
    'novedad': AvisoCategory('Novedad', Icons.auto_awesome_rounded, DriverTone.ok),
  };

  static AvisoCategory of(Object? key) =>
      _all[key?.toString()] ?? _all['aviso']!;

  static Map<String, AvisoCategory> get all => _all;
}

String avisoDate(Object? raw) {
  final date = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
  if (date == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(date.day)}/${two(date.month)}/${date.year}';
}

/// Texto de caducidad: «Se elimina el 24/12/2026», o vacío si no caduca.
String avisoExpiryNote(Object? expiresAt) {
  final date = avisoDate(expiresAt);
  return date.isEmpty ? '' : 'Este aviso se elimina automáticamente el $date.';
}

/// Botones válidos del aviso: texto y enlace https.
List<Map<String, String>> avisoButtons(Object? raw) {
  if (raw is! List) return const [];
  final out = <Map<String, String>>[];
  for (final item in raw.whereType<Map>()) {
    final label = item['label']?.toString().trim() ?? '';
    final url = item['url']?.toString().trim() ?? '';
    if (label.isEmpty || !url.startsWith('https://')) continue;
    out.add({'label': label, 'url': url});
  }
  return out.take(3).toList();
}

/// Abre un enlace https de un botón del aviso en el navegador.
Future<void> openAvisoLink(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https') return;
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No se pudo abrir el enlace.')),
    );
  }
}

enum _AvisoFilter { all, unread, aviso, evento, importante, novedad }

/// Lista de avisos con filtros. `openId` abre ese aviso apenas carga
/// (toque en la notificación push).
class AvisosList extends StatefulWidget {
  final ExpressService service;
  final String? openId;
  final VoidCallback? onOpenedRequested;

  const AvisosList({
    super.key,
    required this.service,
    this.openId,
    this.onOpenedRequested,
  });

  @override
  State<AvisosList> createState() => _AvisosListState();
}

class _AvisosListState extends State<AvisosList> {
  late Future<List<Map<String, dynamic>>> future;
  _AvisoFilter filter = _AvisoFilter.all;
  bool openedRequested = false;

  @override
  void initState() {
    super.initState();
    future = widget.service.myAnnouncements();
  }

  void _reload() {
    setState(() {
      future = widget.service.myAnnouncements();
    });
  }

  Future<void> _open(Map<String, dynamic> aviso) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AvisoDetailPage(service: widget.service, aviso: aviso),
      ),
    );
    if (mounted) _reload();
  }

  void _maybeOpenRequested(List<Map<String, dynamic>> rows) {
    final id = widget.openId;
    if (id == null || id.isEmpty || openedRequested) return;
    openedRequested = true;
    widget.onOpenedRequested?.call();
    final match = rows.where((row) => row['id']?.toString() == id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (match.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Este aviso ya no está disponible.')),
        );
        return;
      }
      _open(match.first);
    });
  }

  bool _matches(Map<String, dynamic> row) {
    switch (filter) {
      case _AvisoFilter.all:
        return true;
      case _AvisoFilter.unread:
        return row['is_read'] != true;
      case _AvisoFilter.aviso:
        return row['category'] == 'aviso';
      case _AvisoFilter.evento:
        return row['category'] == 'evento';
      case _AvisoFilter.importante:
        return row['category'] == 'importante';
      case _AvisoFilter.novedad:
        return row['category'] == 'novedad';
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const ExpressSkeleton(ExpressSkeletonKind.list);
        }
        if (snapshot.hasError) {
          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              DriverBanner(
                tone: DriverTone.bad,
                icon: Icons.cloud_off_rounded,
                title: 'No se pudieron cargar los avisos',
                text: ExpressRuntimeChannel.userSafeError(
                  snapshot.error,
                  fallback: 'Revisa tu conexión e inténtalo de nuevo.',
                ),
                action: 'Reintentar',
                onAction: _reload,
              ),
            ],
          );
        }
        final all = snapshot.data ?? const <Map<String, dynamic>>[];
        _maybeOpenRequested(all);
        final rows = all.where(_matches).toList();
        final chips = <(_AvisoFilter, String)>[
          (_AvisoFilter.all, 'Todos'),
          (_AvisoFilter.unread, 'Sin leer'),
          (_AvisoFilter.aviso, 'Avisos'),
          (_AvisoFilter.evento, 'Eventos'),
          (_AvisoFilter.importante, 'Importantes'),
          (_AvisoFilter.novedad, 'Novedades'),
        ];

        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
            children: [
              if (all.isNotEmpty)
                DriverFormTheme(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final chip in chips)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(chip.$2),
                              showCheckmark: false,
                              selected: filter == chip.$1,
                              onSelected: (_) =>
                                  setState(() => filter = chip.$1),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              if (rows.isEmpty)
                DriverBadgeMessage(
                  icon: Icons.campaign_rounded,
                  title: all.isEmpty
                      ? 'No tienes avisos'
                      : 'No hay avisos en este filtro',
                  text: 'Aquí verás eventos, novedades y comunicados de Express.',
                )
              else ...[
                DriverSheetCard(children: [
                  for (final row in rows)
                    _AvisoRow(aviso: row, onTap: () => _open(row)),
                ]),
                const SizedBox(height: 12),
                const DriverText('Los avisos se eliminan solos cuando llega la '
                    'fecha indicada en cada uno.'),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _AvisoRow extends StatelessWidget {
  final Map<String, dynamic> aviso;
  final VoidCallback onTap;

  const _AvisoRow({required this.aviso, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final category = AvisoCategory.of(aviso['category']);
    final buttons = avisoButtons(aviso['buttons']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DriverRow(
          icon: category.icon,
          tone: category.tone,
          title: aviso['title']?.toString() ?? 'Aviso',
          subtitle: '${category.label} · ${avisoDate(aviso['publish_at'])}',
          chip: aviso['is_read'] != true ? 'Sin leer' : null,
          chipTone: DriverTone.blue,
          chevron: true,
          onTap: onTap,
        ),
        if (buttons.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(72, 0, 12, 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final b in buttons)
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      backgroundColor: PassengerPalette.accentSoft(context),
                      foregroundColor: PassengerPalette.accent(context),
                    ),
                    onPressed: () => openAvisoLink(context, b['url']!),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: Text(b['label']!),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class AvisoDetailPage extends StatefulWidget {
  final ExpressService service;
  final Map<String, dynamic> aviso;

  const AvisoDetailPage({
    super.key,
    required this.service,
    required this.aviso,
  });

  @override
  State<AvisoDetailPage> createState() => _AvisoDetailPageState();
}

class _AvisoDetailPageState extends State<AvisoDetailPage> {
  @override
  void initState() {
    super.initState();
    if (widget.aviso['is_read'] != true) {
      widget.service
          .markAnnouncementRead(widget.aviso['id'].toString())
          .catchError((Object _) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final aviso = widget.aviso;
    final category = AvisoCategory.of(aviso['category']);
    final image = aviso['image_url']?.toString() ?? '';
    final body = aviso['body']?.toString() ?? '';
    final date = avisoDate(aviso['publish_at']);
    final expiry = avisoExpiryNote(aviso['expires_at']);
    return DriverPage(
      title: 'Aviso',
      tabBar: false,
      children: [
        DriverBanner(
          tone: category.tone,
          icon: category.icon,
          title: category.label,
          text: date.isEmpty ? null : date,
        ),
        if (image.isNotEmpty)
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Image.network(
              image,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
        DriverBadgeMessage(
          icon: Icons.campaign_rounded,
          tone: category.tone,
          title: aviso['title']?.toString() ?? 'Aviso',
          text: '',
        ),
        if (body.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: SelectableText(
              body,
              // Un texto largo centrado se lee mal.
              textAlign: body.length > 180 ? TextAlign.start : TextAlign.center,
              style: TextStyle(
                color: PassengerPalette.text(context),
                fontSize: 15.5,
                height: 1.45,
              ),
            ),
          ),
        for (final b in avisoButtons(aviso['buttons']))
          DriverSheetButton(
            label: b['label']!,
            onPressed: () => openAvisoLink(context, b['url']!),
          ),
        if (expiry.isNotEmpty) DriverText(expiry),
      ],
    );
  }
}
