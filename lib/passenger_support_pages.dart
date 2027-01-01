import 'parcel_wording.dart';
import 'ride_price_mode.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'design/express_skeleton.dart';
import 'avisos_page.dart'
    show avisoButtons, avisoDate, avisoExpiryNote, openAvisoLink;
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'design/passenger_palette.dart';
import 'friendly_app_error.dart';
import 'money_format.dart';
import 'phone_country_location.dart';
import 'services/express_service.dart';
import 'view_request.dart';
import 'live_rows.dart';

// Pantallas del pasajero para avisos, ayuda y soporte, calificaciones,
// contactos de confianza y privacidad (ESPECIFICACION.md, sección 4.19).
// Reutilizan los datos y las RPC del Centro Express, que para el conductor
// queda como está.

typedef _P = PassengerPalette;

/// Barra superior de la maqueta: 56 px, fondo blanco, flecha, título 20/900.
PreferredSizeWidget _passengerBar(
  BuildContext context,
  String title, {
  List<Widget> actions = const [],
}) {
  return AppBar(
    toolbarHeight: 56,
    backgroundColor: _P.surface(context),
    foregroundColor: _P.text(context),
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    automaticallyImplyLeading: false,
    leadingWidth: 50,
    leading: Padding(
      padding: const EdgeInsets.only(left: 6),
      child: IconButton(
        tooltip: 'Volver',
        onPressed: () => Navigator.maybePop(context),
        icon: const Icon(Icons.arrow_back),
        color: _P.text(context),
      ),
    ),
    titleSpacing: 4,
    title: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w900,
        color: _P.text(context),
      ),
    ),
    actions: [...actions, const SizedBox(width: 6)],
  );
}

BoxDecoration _cardBox(BuildContext context, {double radius = 18}) =>
    BoxDecoration(
      color: _P.surface(context),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: _P.border(context)),
    );

Widget _h2(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.only(top: 8),
  child: Text(
    text,
    style: TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w900,
      color: _P.text(context),
    ),
  ),
);

Widget _roundIcon(BuildContext context, IconData icon) => Container(
  width: 40,
  height: 40,
  decoration: BoxDecoration(
    color: _P.accentSoft(context),
    shape: BoxShape.circle,
  ),
  child: Icon(icon, size: 21, color: _P.accent(context)),
);

/// Botón azul grande (MAIN de la maqueta).
Widget _mainButton(
  BuildContext context, {
  required String label,
  required IconData icon,
  required VoidCallback? onPressed,
}) => SizedBox(
  width: double.infinity,
  child: FilledButton.icon(
    onPressed: onPressed,
    icon: Icon(icon, size: 20),
    label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(52),
      backgroundColor: _P.blue,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
    ),
  ),
);

/// Botón con borde (LINE de la maqueta).
Widget _lineButton(
  BuildContext context, {
  required String label,
  required IconData icon,
  required VoidCallback? onPressed,
}) => SizedBox(
  width: double.infinity,
  child: OutlinedButton.icon(
    onPressed: onPressed,
    icon: Icon(icon, size: 20),
    label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    style: OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(48),
      foregroundColor: _P.accent(context),
      backgroundColor: _P.surface(context),
      side: const BorderSide(color: _P.fieldLine),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
    ),
  ),
);

/// Ventana de la maqueta: blanca, esquinas de 26, título 21/900 y acciones
/// a la derecha.
class _PassengerDialog extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final List<Widget> actions;
  const _PassengerDialog({
    required this.title,
    required this.children,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      backgroundColor: _P.surface(context),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  color: _P.text(context),
                ),
              ),
              const SizedBox(height: 12),
              ...children,
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: actions,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _textAction(BuildContext context, String label, VoidCallback? onTap) =>
    TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        foregroundColor: _P.accent(context),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
      child: Text(label),
    );

Widget _pillAction(
  String label,
  VoidCallback? onTap, {
  Color color = _P.blue,
}) => FilledButton(
  onPressed: onTap,
  style: FilledButton.styleFrom(
    minimumSize: const Size(0, 44),
    padding: const EdgeInsets.symmetric(horizontal: 20),
    backgroundColor: color,
    foregroundColor: Colors.white,
    shape: const StadiumBorder(),
    textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
  ),
  child: Text(label),
);

Widget _fieldBox(
  BuildContext context, {
  required Widget child,
  double? height,
}) => Container(
  height: height,
  padding: const EdgeInsets.symmetric(horizontal: 12),
  decoration: BoxDecoration(
    color: _P.surface(context),
    borderRadius: BorderRadius.circular(14),
    border: Border.all(color: _P.fieldLine),
  ),
  child: child,
);

Widget _errorView(BuildContext context, String message, VoidCallback onRetry) =>
    Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 44, color: _P.text(context)),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: _P.text(context),
              ),
            ),
            const SizedBox(height: 12),
            _pillAction('Reintentar', onRetry),
          ],
        ),
      ),
    );

// ---------------------------------------------------------------------------
// Avisos
// ---------------------------------------------------------------------------

/// Tipos de aviso con los colores de la paleta única: «Importante» en rojo y
/// los demás en azul. «Promoción» y «Cupón» son tipos nuevos.
class _AvisoKind {
  final String key;
  final String label;
  final IconData icon;
  const _AvisoKind(this.key, this.label, this.icon);
}

const List<_AvisoKind> _avisoKinds = [
  _AvisoKind('promo', 'Promoción', Icons.local_offer),
  _AvisoKind('cupon', 'Cupón', Icons.confirmation_number),
  _AvisoKind('aviso', 'Aviso', Icons.campaign),
  _AvisoKind('evento', 'Evento', Icons.celebration),
  _AvisoKind('importante', 'Importante', Icons.priority_high),
  _AvisoKind('novedad', 'Novedad', Icons.auto_awesome),
];

_AvisoKind _kindOf(Object? raw) {
  final key = switch (raw?.toString()) {
    'promocion' => 'promo',
    'cupones' => 'cupon',
    final other => other,
  };
  return _avisoKinds.firstWhere(
    (k) => k.key == key,
    orElse: () => _avisoKinds[2],
  );
}

bool _isHot(Map<String, dynamic> aviso) =>
    _kindOf(aviso['category']).key == 'importante';

class _AvisoTag extends StatelessWidget {
  final Map<String, dynamic> aviso;
  const _AvisoTag(this.aviso);

  @override
  Widget build(BuildContext context) {
    final hot = _isHot(aviso);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: hot ? _P.redLight : _P.accentSoft(context),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        _kindOf(aviso['category']).label,
        style: TextStyle(
          color: hot ? _P.red : _P.accent(context),
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _AvisoFilterOption {
  final String key;
  final String name;
  final IconData icon;
  const _AvisoFilterOption(this.key, this.name, this.icon);
}

const List<_AvisoFilterOption> _avisoFilters = [
  _AvisoFilterOption('all', 'Todos', Icons.notifications),
  _AvisoFilterOption('unread', 'Sin leer', Icons.mark_email_unread),
  _AvisoFilterOption('promo', 'Promociones', Icons.local_offer),
  _AvisoFilterOption('cupon', 'Cupones', Icons.confirmation_number),
  _AvisoFilterOption('aviso', 'Avisos', Icons.campaign),
  _AvisoFilterOption('evento', 'Eventos', Icons.celebration),
  _AvisoFilterOption('importante', 'Importantes', Icons.priority_high),
  _AvisoFilterOption('novedad', 'Novedades', Icons.auto_awesome),
];

/// Avisos: solo lo que envía Express (promociones, cupones, eventos,
/// novedades y comunicados), del más nuevo al más viejo.
class PassengerAvisosPage extends StatefulWidget {
  final ExpressService service;

  /// Abre ese aviso apenas carga (toque en la notificación del teléfono).
  final String? openAvisoId;

  const PassengerAvisosPage({
    super.key,
    required this.service,
    this.openAvisoId,
  });

  @override
  State<PassengerAvisosPage> createState() => _PassengerAvisosPageState();
}

class _PassengerAvisosPageState extends State<PassengerAvisosPage> {
  late Future<List<Map<String, dynamic>>> _future = widget.service
      .myAnnouncements();
  String _filter = 'all';
  bool _openedRequested = false;

  void _reload() {
    setState(() {
      _future = widget.service.myAnnouncements();
    });
  }

  Future<void> _open(Map<String, dynamic> aviso) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            PassengerAvisoPage(service: widget.service, aviso: aviso),
      ),
    );
    if (mounted) _reload();
  }

  void _maybeOpenRequested(List<Map<String, dynamic>> rows) {
    final id = widget.openAvisoId;
    if (id == null || id.isEmpty || _openedRequested) return;
    _openedRequested = true;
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
    if (_filter == 'all') return true;
    if (_filter == 'unread') return row['is_read'] != true;
    return _kindOf(row['category']).key == _filter;
  }

  Future<void> _pickFilter() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _P.surface(context),
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: _P.fieldLine,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Text(
                  '¿Qué avisos quieres ver?',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: _P.text(sheetContext),
                  ),
                ),
              ),
              for (final option in _avisoFilters)
                _FilterRow(
                  option: option,
                  selected: option.key == _filter,
                  onTap: () => Navigator.pop(sheetContext, option.key),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _filter = picked);
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filter != 'all';
    return Scaffold(
      backgroundColor: _P.soft(context),
      appBar: _passengerBar(
        context,
        'Avisos',
        actions: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: filtered ? _P.accentSoft(context) : Colors.transparent,
              shape: BoxShape.circle,
            ),
            child: IconButton(
              tooltip: 'Elegir qué avisos ver',
              onPressed: _pickFilter,
              padding: EdgeInsets.zero,
              icon: Icon(
                Icons.tune,
                size: 24,
                color: filtered ? _P.accent(context) : _P.text(context),
              ),
            ),
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const ExpressSkeleton(ExpressSkeletonKind.list);
          }
          if (snapshot.hasError) {
            return _errorView(
              context,
              ExpressRuntimeChannel.userSafeError(
                snapshot.error,
                fallback: 'No se pudieron cargar los avisos.',
              ),
              _reload,
            );
          }
          final all = snapshot.data ?? const <Map<String, dynamic>>[];
          _maybeOpenRequested(all);
          final rows = all.where(_matches).toList();
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                if (filtered)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _FilterPill(
                        name: _avisoFilters
                            .firstWhere((f) => f.key == _filter)
                            .name,
                        onClear: () => setState(() => _filter = 'all'),
                      ),
                    ),
                  ),
                if (rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 80, 20, 24),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.campaign,
                          size: 56,
                          color: _P.disabledInk,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          all.isEmpty
                              ? 'No tienes avisos'
                              : 'No hay avisos en este filtro',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: _P.text(context),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Aquí verás promociones, cupones, eventos y novedades de Express.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            color: _P.muted(context),
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  for (final row in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _PassengerAvisoCard(
                        aviso: row,
                        onTap: () => _open(row),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Los avisos se eliminan solos cuando llega la fecha indicada en cada uno.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: _P.muted(context),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String name;
  final VoidCallback onClear;
  const _FilterPill({required this.name, required this.onClear});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Quitar filtro',
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onClear,
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.fromLTRB(14, 0, 8, 0),
          decoration: BoxDecoration(
            color: _P.accentSoft(context),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  name,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _P.accent(context),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.close, size: 18, color: _P.accent(context)),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterRow extends StatelessWidget {
  final _AvisoFilterOption option;
  final bool selected;
  final VoidCallback onTap;
  const _FilterRow({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? _P.accent(context) : _P.text(context);
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? _P.accentSoft(context) : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Icon(option.icon, size: 24, color: color),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  option.name,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              if (selected) Icon(Icons.check, size: 24, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

class _PassengerAvisoCard extends StatelessWidget {
  final Map<String, dynamic> aviso;
  final VoidCallback onTap;
  const _PassengerAvisoCard({required this.aviso, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hot = _isHot(aviso);
    final unread = aviso['is_read'] != true;
    final kind = _kindOf(aviso['category']);
    final image = aviso['image_url']?.toString() ?? '';
    final tint = hot ? _P.red : _P.accent(context);
    final tile = Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: hot ? _P.redLight : _P.accentSoft(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(kind.icon, size: 28, color: tint),
    );
    return Material(
      color: _P.surface(context),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: unread
                  ? (hot ? _P.red : _P.blueBorder)
                  : _P.border(context),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: image.isEmpty
                      ? tile
                      : Image.network(
                          image,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => tile,
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(child: _AvisoTag(aviso)),
                        const SizedBox(width: 8),
                        Text(
                          avisoDate(aviso['publish_at']),
                          style: TextStyle(
                            fontSize: 11,
                            color: _P.muted(context),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            aviso['title']?.toString() ?? 'Aviso',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              height: 1.25,
                              fontWeight: unread
                                  ? FontWeight.w900
                                  : FontWeight.w700,
                              color: _P.text(context),
                            ),
                          ),
                        ),
                        if (unread)
                          Semantics(
                            label: 'Sin leer',
                            child: Container(
                              width: 9,
                              height: 9,
                              margin: const EdgeInsets.only(left: 6),
                              decoration: BoxDecoration(
                                color: tint,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      aviso['body']?.toString() ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: _P.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Aviso abierto: imagen si tiene, tipo, fecha, título, texto completo, hasta
/// 3 botones con enlace y la fecha en que se elimina.
class PassengerAvisoPage extends StatefulWidget {
  final ExpressService service;
  final Map<String, dynamic> aviso;
  const PassengerAvisoPage({
    super.key,
    required this.service,
    required this.aviso,
  });

  @override
  State<PassengerAvisoPage> createState() => _PassengerAvisoPageState();
}

class _PassengerAvisoPageState extends State<PassengerAvisoPage> {
  @override
  void initState() {
    super.initState();
    // Tocar un aviso lo marca como leído.
    if (widget.aviso['is_read'] != true) {
      widget.service
          .markAnnouncementRead(widget.aviso['id'].toString())
          .catchError((Object _) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final aviso = widget.aviso;
    final kind = _kindOf(aviso['category']);
    final hot = _isHot(aviso);
    final image = aviso['image_url']?.toString() ?? '';
    final expiry = avisoExpiryNote(aviso['expires_at']);
    final buttons = avisoButtons(aviso['buttons']);
    final placeholder = Container(
      height: 150,
      width: double.infinity,
      decoration: BoxDecoration(
        color: hot ? _P.redLight : _P.accentSoft(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(
        kind.icon,
        size: 60,
        color: hot ? _P.red : _P.accent(context),
      ),
    );
    return Scaffold(
      backgroundColor: _P.surface(context),
      appBar: _passengerBar(context, kind.label),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          if (image.isEmpty)
            placeholder
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.network(
                image,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => placeholder,
              ),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              _AvisoTag(aviso),
              const SizedBox(width: 10),
              Text(
                avisoDate(aviso['publish_at']),
                style: TextStyle(fontSize: 12, color: _P.muted(context)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            aviso['title']?.toString() ?? 'Aviso',
            style: TextStyle(
              fontSize: 22,
              height: 1.2,
              fontWeight: FontWeight.w900,
              color: _P.text(context),
            ),
          ),
          const SizedBox(height: 10),
          SelectableText(
            aviso['body']?.toString() ?? '',
            style: TextStyle(
              fontSize: 15,
              height: 1.45,
              color: _P.text(context),
            ),
          ),
          for (final b in buttons)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _mainButton(
                context,
                label: b['label'] ?? 'Abrir',
                icon: Icons.open_in_new,
                onPressed: () => openAvisoLink(context, b['url'] ?? ''),
              ),
            ),
          if (expiry.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _P.soft(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.schedule, size: 18, color: _P.muted(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      expiry,
                      style: TextStyle(fontSize: 12, color: _P.muted(context)),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Campana de 44 px con contador rojo de avisos sin leer. Se refresca al
/// volver de Avisos. Si [onTap] es nulo abre [PassengerAvisosPage].
class PassengerBellButton extends StatefulWidget {
  final ExpressService service;
  final VoidCallback? onTap;
  const PassengerBellButton({super.key, required this.service, this.onTap});

  @override
  State<PassengerBellButton> createState() => _PassengerBellButtonState();
}

class _PassengerBellButtonState extends State<PassengerBellButton> {
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(PassengerBellButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.service, widget.service)) _refresh();
  }

  Future<void> _refresh() async {
    try {
      final count = await widget.service.unreadAnnouncementsCount();
      if (mounted) setState(() => _unread = count);
    } catch (_) {
      // Sin contador no se muestra el punto rojo; la campana sigue abierta.
    }
  }

  Future<void> _open() async {
    final custom = widget.onTap;
    if (custom != null) {
      custom();
    } else {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PassengerAvisosPage(service: widget.service),
        ),
      );
    }
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: _unread > 0 ? 'Avisos, $_unread sin leer' : 'Avisos',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _open,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: _P.soft(context),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.notifications,
                    size: 24,
                    color: _P.text(context),
                  ),
                ),
              ),
              if (_unread > 0)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 18,
                      minHeight: 18,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _P.red,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      _unread > 99 ? '99+' : '$_unread',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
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

// ---------------------------------------------------------------------------
// Ayuda y soporte y chat
// ---------------------------------------------------------------------------

const List<(String, String)> _passengerFaq = [
  (
    '¿Cómo pido un viaje?',
    'Selecciona origen y destino, confirma la recogida, elige la categoría y la tarifa. Express buscará conductores cercanos.',
  ),
  (
    '¿Cómo sé dónde está el conductor?',
    'Cuando el conductor esté asignado, el mapa muestra su ubicación y la ruta hacia la recogida. Durante el viaje muestra conductor → destino.',
  ),
  (
    '¿Qué pasa cuando el conductor llega?',
    'Recibirás una notificación y un contador de 5 minutos. Toca “Ya voy” para avisarle al conductor que estás bajando.',
  ),
  (
    '¿Para qué sirve el PIN?',
    'El PIN confirma que abordaste el vehículo correcto. Compártelo con el conductor únicamente cuando estés listo para iniciar el viaje.',
  ),
  (
    '¿Qué métodos de pago acepta Express?',
    'La aplicación muestra únicamente los métodos de pago disponibles para tu viaje y tu zona.',
  ),
  (
    '¿Dónde veo mis viajes anteriores?',
    'Abre Perfil → Historial o la pestaña Historial. Puedes abrir cada viaje para revisar ruta, tarifa, pago y estado.',
  ),
];

const List<(String, String)> _passengerLegal = [
  (
    'Términos y condiciones',
    'El uso de Express implica respetar las reglas de seguridad, pagos, cancelaciones y conducta de la plataforma. Para verificar tu identidad se te puede pedir tu carnet boliviano y una selfie, y comparar tu rostro con el carnet. Cuando llueve puede sumarse un adicional por lluvia que ves antes de confirmar. La versión legal publicada por Express es la que prevalece.',
  ),
  (
    'Privacidad',
    'Express utiliza datos de cuenta, ubicación y servicio únicamente para operar viajes, seguridad, soporte y funciones de la plataforma según sus políticas aplicables. Si se activa la verificación de identidad, tratamos la foto de tu carnet y tu selfie (dato biométrico) solo para ese fin. Datos del tiempo: MET Norway (CC BY 4.0).',
  ),
];

/// «Ayuda y soporte»: contacto arriba, preguntas frecuentes y Legal.
class PassengerSupportPage extends StatefulWidget {
  final ExpressService service;
  const PassengerSupportPage({super.key, required this.service});

  @override
  State<PassengerSupportPage> createState() => _PassengerSupportPageState();
}

class _PassengerSupportPageState extends State<PassengerSupportPage> {
  int _open = -1;

  void _showLegal(String title, String body) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => _PassengerDialog(
        title: title,
        actions: [_pillAction('Cerrar', () => Navigator.pop(dialogContext))],
        children: [
          Text(
            body,
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: _P.muted(dialogContext),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rowButton({
    required bool first,
    required VoidCallback onTap,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!first) Divider(height: 1, thickness: 1, color: _P.border(context)),
        InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: child,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _P.soft(context),
      appBar: _passengerBar(context, 'Ayuda y soporte'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _cardBox(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _roundIcon(context, Icons.support_agent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '¿Necesitas ayuda?',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: _P.text(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Cuéntanos qué necesitas y el equipo de Express responderá por el chat.',
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.45,
                              color: _P.muted(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _mainButton(
                  context,
                  label: 'Contactar soporte',
                  icon: Icons.chat_bubble_outline,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          PassengerSupportChatPage(service: widget.service),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _h2(context, 'Preguntas frecuentes'),
          const SizedBox(height: 10),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: _cardBox(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < _passengerFaq.length; i++)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _rowButton(
                        first: i == 0,
                        onTap: () =>
                            setState(() => _open = _open == i ? -1 : i),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _passengerFaq[i].$1,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: _P.text(context),
                                ),
                              ),
                            ),
                            Icon(
                              _open == i
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                              size: 24,
                              color: _P.muted(context),
                            ),
                          ],
                        ),
                      ),
                      if (_open == i)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: Text(
                            _passengerFaq[i].$2,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.45,
                              color: _P.muted(context),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _h2(context, 'Legal'),
          const SizedBox(height: 10),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: _cardBox(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < _passengerLegal.length; i++)
                  _rowButton(
                    first: i == 0,
                    onTap: () => _showLegal(
                      _passengerLegal[i].$1,
                      _passengerLegal[i].$2,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _passengerLegal[i].$1,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: _P.text(context),
                            ),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          size: 24,
                          color: _P.muted(context),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Chat con soporte (tabla `support_messages`), solo entre la persona y el
/// equipo de Express.
class PassengerSupportChatPage extends StatefulWidget {
  final ExpressService service;
  const PassengerSupportChatPage({super.key, required this.service});

  @override
  State<PassengerSupportChatPage> createState() =>
      _PassengerSupportChatPageState();
}

class _PassengerSupportChatPageState extends State<PassengerSupportChatPage> {
  final _controller = TextEditingController();
  int _sentRevision = 0;
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.service.sendSupportMessage(text);
      if (!mounted) return;
      _controller.clear();
      // Una recarga después de enviar aunque Realtime no esté disponible.
      _sentRevision++;
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(friendlyActionError('No se pudo enviar a soporte', e)),
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.service.userId;
    return Scaffold(
      backgroundColor: _P.soft(context),
      appBar: _passengerBar(context, 'Soporte Express'),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _P.accentSoft(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _P.blueBorder),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _P.surface(context),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.support_agent,
                    size: 22,
                    color: _P.accent(context),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Este chat es únicamente entre tú y el equipo de soporte. Los chats de viajes no aparecen aquí.',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: _P.text(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ViewRequest<List<Map<String, dynamic>>>(
              key: ValueKey((account, widget.service.runtimeChannel)),
              revision: _sentRevision,
              open: () => supabase
                  .from('support_messages')
                  .stream(primaryKey: ['id'])
                  .eq('user_id', account)
                  .order('created_at', ascending: true)
                  .map(uniqueLiveRows),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const ExpressSkeleton(ExpressSkeletonKind.chat);
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        ExpressRuntimeChannel.userSafeError(
                          snapshot.error,
                          fallback: 'No se pudo abrir el chat de soporte.',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          color: _P.muted(context),
                        ),
                      ),
                    ),
                  );
                }
                final rows = snapshot.data ?? const <Map<String, dynamic>>[];
                if (rows.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Text(
                        'Cuéntanos qué necesitas y el equipo de Express responderá por aquí.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.45,
                          color: _P.muted(context),
                        ),
                      ),
                    ),
                  );
                }
                // Como WhatsApp: los mensajes empiezan arriba y van bajando.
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
                      return _ChatBubble(
                        text: row['body']?.toString() ?? '',
                        mine: mine,
                      );
                    },
                  ),
                );
              },
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: _P.surface(context),
              border: Border(top: BorderSide(color: _P.border(context))),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        maxLength: 2000,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        style: TextStyle(fontSize: 14, color: _P.text(context)),
                        decoration: InputDecoration(
                          hintText: 'Escribe a soporte...',
                          counterText: '',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          filled: true,
                          fillColor: _P.surface(context),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: const BorderSide(color: _P.fieldLine),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide(
                              color: _P.accent(context),
                              width: 1.5,
                            ),
                          ),
                        ),
                        onSubmitted: (_) => _send(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: IconButton.filled(
                        tooltip: 'Enviar',
                        onPressed: _sending ? null : _send,
                        style: IconButton.styleFrom(
                          backgroundColor: _P.blue,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.zero,
                        ),
                        icon: _sending
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.send, size: 22),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final String text;
  final bool mine;
  const _ChatBubble({required this.text, required this.mine});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.82,
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: Column(
            crossAxisAlignment: mine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              if (!mine)
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 3),
                  child: Text(
                    'Soporte Express',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _P.muted(context),
                    ),
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: mine ? _P.blue : _P.surface(context),
                  borderRadius: BorderRadius.circular(16),
                  border: mine ? null : Border.all(color: _P.border(context)),
                ),
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.4,
                    color: mine ? Colors.white : _P.text(context),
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

// ---------------------------------------------------------------------------
// Calificaciones
// ---------------------------------------------------------------------------

/// Rango según la nota promedio.
String passengerRatingRange(int count, double average) {
  if (count == 0) return 'Sin rango todavía';
  if (average >= 4.8) return 'Excelente';
  if (average >= 4.5) return 'Muy buena';
  if (average >= 4.0) return 'Buena';
  if (average >= 3.0) return 'En desarrollo';
  return 'Necesita mejorar';
}

class _RateItem {
  final String id;
  final bool delivery;
  final String counterpart;
  final String title;
  final String sub;
  final IconData icon;
  final DateTime sortDate;
  final bool done;
  const _RateItem({
    required this.id,
    required this.delivery,
    required this.counterpart,
    required this.title,
    required this.sub,
    required this.icon,
    required this.sortDate,
    required this.done,
  });
}

class _RatingsData {
  final List<_RateItem> items;
  final Map<String, dynamic> summary;
  const _RatingsData(this.items, this.summary);
}

String _shortDate(DateTime? date) {
  if (date == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(date.day)}/${two(date.month)}';
}

/// Calificaciones: resumen privado, «Por calificar» y «Ya calificados».
class PassengerRatingsPage extends StatefulWidget {
  final ExpressService service;

  /// Servicios activos de la zona; los envíos solo salen si `delivery` lo está.
  final Set<String> activeServices;
  const PassengerRatingsPage({
    super.key,
    required this.service,
    this.activeServices = const {'ride'},
  });

  @override
  State<PassengerRatingsPage> createState() => _PassengerRatingsPageState();
}

class _PassengerRatingsPageState extends State<PassengerRatingsPage> {
  static const int _pageSize = 10;
  late Future<_RatingsData> _future = _load();
  int _doneShown = _pageSize;
  int _todoShown = _pageSize;

  Future<_RatingsData> _load() async {
    final service = widget.service;
    final trips = await service.myTrips();
    final parcels = widget.activeServices.contains('delivery');
    final deliveries =
        parcels ? await service.myDeliveries() : const <Map<String, dynamic>>[];
    final ratings = List<Map<String, dynamic>>.from(
      await supabase
          .from('ratings')
          .select('trip_id,delivery_id,from_user_id')
          .eq('from_user_id', service.userId),
    );
    final summary = await service.myRatingSummary();
    final items = <_RateItem>[];
    for (final trip in trips) {
      if (trip['status'] != 'completed') continue;
      final id = trip['id'].toString();
      final passenger = trip['passenger_id'].toString();
      final driver = trip['driver_id'].toString();
      final route = trip['ride_requests'] is Map
          ? Map<String, dynamic>.from(trip['ride_requests'] as Map)
          : const <String, dynamic>{};
      if (!parcels && route['service_mode'] == 'parcel') continue;
      final date = DateTime.tryParse(
        (trip['completed_at'] ?? trip['created_at'])?.toString() ?? '',
      )?.toLocal();
      final destination = route['destination_address']?.toString().trim() ?? '';
      final vehicle = '${trip['vehicle_type'] ?? route['vehicle_type'] ?? ''}'
          .toLowerCase();
      items.add(
        _RateItem(
          id: id,
          delivery: false,
          counterpart: service.userId == passenger ? driver : passenger,
          title: 'Viaje completado',
          sub: [
            if (destination.isNotEmpty) destination,
            if (date != null) _shortDate(date),
            if (!rideIsAgreed(route))
              expressMoney(trip['final_fare'], expressTripCurrency(trip)),
          ].join(' · '),
          icon: vehicle.contains('car') || vehicle.contains('auto')
              ? Icons.directions_car
              : Icons.two_wheeler,
          sortDate: date ?? DateTime.fromMillisecondsSinceEpoch(0),
          done: ratings.any((r) => r['trip_id']?.toString() == id),
        ),
      );
    }
    for (final delivery in deliveries) {
      if (delivery['status'] != 'delivered') continue;
      final courier = delivery['courier_id']?.toString();
      if (courier == null) continue;
      final id = delivery['id'].toString();
      final customer = delivery['customer_id'].toString();
      final date = DateTime.tryParse(
        (delivery['completed_at'] ?? delivery['created_at'])?.toString() ?? '',
      )?.toLocal();
      final destination = delivery['dropoff_address']?.toString().trim() ?? '';
      items.add(
        _RateItem(
          id: id,
          delivery: true,
          counterpart: service.userId == customer ? courier : customer,
          title: '${parcelNounCap(currency: delivery['currency'])} completado',
          sub: [
            if (destination.isNotEmpty) destination,
            if (date != null) _shortDate(date),
            expressMoney(delivery['proposed_fare'], delivery['currency']),
          ].join(' · '),
          icon: Icons.local_shipping,
          sortDate: date ?? DateTime.fromMillisecondsSinceEpoch(0),
          done: ratings.any((r) => r['delivery_id']?.toString() == id),
        ),
      );
    }
    items.sort((a, b) => b.sortDate.compareTo(a.sortDate));
    return _RatingsData(items, summary);
  }

  void _reload() {
    setState(() {
      _future = _load();
      _doneShown = _pageSize;
      _todoShown = _pageSize;
    });
  }

  Future<void> _rate(_RateItem item) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => PassengerRateDialog(
        service: widget.service,
        tripId: item.delivery ? null : item.id,
        deliveryId: item.delivery ? item.id : null,
        toUserId: item.counterpart,
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gracias por tu calificación.')),
      );
      _reload();
    }
  }

  Widget _row(BuildContext context, _RateItem item, {required bool first}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!first) Divider(height: 1, thickness: 1, color: _P.border(context)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _P.accentSoft(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(item.icon, size: 21, color: _P.accent(context)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: _P.text(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.sub,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: _P.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (item.done)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _P.soft(context),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    'Calificado',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _P.muted(context),
                    ),
                  ),
                )
              else
                Semantics(
                  label: 'Calificar ${item.title}',
                  button: true,
                  child: FilledButton(
                    onPressed: () => _rate(item),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      backgroundColor: _P.blue,
                      foregroundColor: Colors.white,
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    child: const Text('Calificar'),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _group(BuildContext context, List<_RateItem> items) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: _cardBox(context),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < items.length; i++)
          _row(context, items[i], first: i == 0),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _P.soft(context),
      appBar: _passengerBar(context, 'Calificaciones'),
      body: FutureBuilder<_RatingsData>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const ExpressSkeleton(ExpressSkeletonKind.cards);
          }
          if (snapshot.hasError) {
            return _errorView(
              context,
              ExpressRuntimeChannel.userSafeError(
                snapshot.error,
                fallback: 'No se pudieron cargar las calificaciones.',
              ),
              _reload,
            );
          }
          final data = snapshot.data!;
          final count = (data.summary['count'] as num?)?.toInt() ?? 0;
          final average = (data.summary['average'] as num?)?.toDouble() ?? 0;
          final todo = data.items.where((i) => !i.done).toList();
          final done = data.items.where((i) => i.done).toList();
          return NotificationListener<ScrollNotification>(
            onNotification: (n) {
              // Cargar de 10 en 10, como el Historial.
              if (n.metrics.extentAfter < 200 &&
                  (_doneShown < done.length || _todoShown < todo.length)) {
                setState(() {
                  _doneShown += _pageSize;
                  _todoShown += _pageSize;
                });
              }
              return false;
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: _cardBox(context),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.lock, size: 18, color: _P.text(context)),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              'Resumen privado de tus calificaciones',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                color: _P.text(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Icon(Icons.star, size: 36, color: _P.star),
                          const SizedBox(width: 8),
                          Text(
                            count == 0 ? '—' : average.toStringAsFixed(2),
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w900,
                              color: _P.text(context),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  passengerRatingRange(count, average),
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                    color: _P.text(context),
                                  ),
                                ),
                                Text(
                                  count == 1
                                      ? '1 calificación recibida'
                                      : '$count calificaciones recibidas',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: _P.muted(context),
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
                          fontSize: 12,
                          height: 1.4,
                          color: _P.muted(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _h2(context, 'Por calificar'),
                const SizedBox(height: 10),
                if (todo.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: _cardBox(context),
                    child: Text(
                      'No tienes servicios pendientes por calificar.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: _P.muted(context),
                      ),
                    ),
                  )
                else
                  _group(context, todo.take(_todoShown).toList()),
                if (done.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _h2(context, 'Ya calificados'),
                  const SizedBox(height: 10),
                  _group(context, done.take(_doneShown).toList()),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Ventana «Califica al conductor / repartidor»: 5 estrellas ya marcadas y
/// comentario privado opcional. Guarda con `submitRating`.
class PassengerRateDialog extends StatefulWidget {
  final ExpressService service;
  final String? tripId;
  final String? deliveryId;
  final String toUserId;
  const PassengerRateDialog({
    super.key,
    required this.service,
    this.tripId,
    this.deliveryId,
    required this.toUserId,
  });

  @override
  State<PassengerRateDialog> createState() => _PassengerRateDialogState();
}

class _PassengerRateDialogState extends State<PassengerRateDialog> {
  final _comment = TextEditingController();
  int _score = 5;
  bool _sending = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final text = _comment.text.trim();
      await widget.service.submitRating(
        tripId: widget.tripId,
        deliveryId: widget.deliveryId,
        toUserId: widget.toUserId,
        score: _score,
        comment: text.isEmpty ? null : text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyActionError('No se pudo guardar la calificación', e),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return _PassengerDialog(
      title: widget.deliveryId != null
          ? 'Califica al repartidor'
          : 'Califica al conductor',
      actions: [
        _textAction(
          context,
          'Después',
          _sending ? null : () => Navigator.pop(context, false),
        ),
        _pillAction('Enviar', _sending ? null : _submit),
      ],
      children: [
        Text(
          'Tu calificación es privada: la otra persona no verá quién la envió y no recibirá una notificación.',
          style: TextStyle(
            fontSize: 13,
            height: 1.45,
            color: _P.muted(context),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var n = 1; n <= 5; n++)
              Flexible(
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: IconButton(
                    tooltip: n == 1 ? '1 estrella' : '$n estrellas',
                    padding: EdgeInsets.zero,
                    onPressed: () => setState(() => _score = n),
                    icon: Icon(
                      n <= _score ? Icons.star : Icons.star_border,
                      size: 36,
                      color: _P.star,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _comment,
          minLines: 3,
          maxLines: 3,
          style: TextStyle(fontSize: 14, color: _P.text(context)),
          decoration: InputDecoration(
            hintText: 'Comentario privado opcional',
            contentPadding: const EdgeInsets.all(12),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _P.fieldLine),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: _P.accent(context), width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Contactos de confianza
// ---------------------------------------------------------------------------

/// Contactos de confianza: lista, vacío y «Agregar contacto». El SOS sigue
/// solo dentro del viaje.
class PassengerContactsPage extends StatefulWidget {
  final ExpressService service;
  const PassengerContactsPage({super.key, required this.service});

  @override
  State<PassengerContactsPage> createState() => _PassengerContactsPageState();
}

class _PassengerContactsPageState extends State<PassengerContactsPage> {
  late Future<List<Map<String, dynamic>>> _future = widget.service
      .trustedContacts();

  void _reload() => setState(() {
    _future = widget.service.trustedContacts();
  });

  /// Agregar, o cambiar [contact].
  Future<void> _add([Map<String, dynamic>? contact]) async {
    // El contacto suele estar en el mismo país que el usuario.
    Map<String, dynamic>? me;
    try {
      me = await widget.service.myUser();
    } catch (_) {}
    if (!mounted) return;
    final dial = await expressUserDialCode(
      Supabase.instance.client,
      me,
      const <Map<String, dynamic>>[],
    );
    if (!mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ContactDialog(
        service: widget.service,
        dial: dial,
        contact: contact,
      ),
    );
    if (saved == true && mounted) _reload();
  }

  Future<void> _delete(Map<String, dynamic> contact) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => _PassengerDialog(
        title: '¿Borrar contacto?',
        actions: [
          _textAction(dialog, 'Cancelar', () => Navigator.pop(dialog, false)),
          _pillAction(
            'Borrar',
            () => Navigator.pop(dialog, true),
            color: PassengerPalette.red,
          ),
        ],
        children: [
          Text(
            '${contact['name']} dejará de ser un contacto de confianza.',
            style: TextStyle(fontSize: 14, color: _P.text(dialog)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await widget.service.deleteTrustedContact(contact['id'].toString());
      if (mounted) _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyActionError('No se pudo borrar', e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _P.soft(context),
      appBar: _passengerBar(context, 'Contactos de confianza'),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          final loading = snapshot.connectionState == ConnectionState.waiting;
          final rows = snapshot.data ?? const <Map<String, dynamic>>[];
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            children: [
              if (loading)
                const ExpressSkeleton.inline(ExpressSkeletonKind.list, count: 3)
              else if (rows.isEmpty)
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: _cardBox(context),
                  child: Text(
                    'Todavía no tienes contactos guardados.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: _P.muted(context)),
                  ),
                )
              else
                Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: _cardBox(context),
                  child: Column(
                    children: [
                      for (var i = 0; i < rows.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            thickness: 1,
                            color: _P.border(context),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              _roundIcon(context, Icons.contact_phone),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      rows[i]['name'].toString(),
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: _P.text(context),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      rows[i]['phone'].toString(),
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: _P.muted(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Cambiar contacto',
                                icon: Icon(
                                  Icons.edit_outlined,
                                  color: _P.accent(context),
                                ),
                                onPressed: () => _add(rows[i]),
                              ),
                              IconButton(
                                tooltip: 'Borrar contacto',
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: PassengerPalette.red,
                                ),
                                onPressed: () => _delete(rows[i]),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              _lineButton(
                context,
                label: 'Agregar contacto',
                icon: Icons.person_add_alt,
                onPressed: () => _add(),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ContactDialog extends StatefulWidget {
  final ExpressService service;
  final String dial;

  /// El contacto que se cambia; null al agregar.
  final Map<String, dynamic>? contact;
  const _ContactDialog({
    required this.service,
    required this.dial,
    this.contact,
  });

  @override
  State<_ContactDialog> createState() => _ContactDialogState();
}

class _ContactDialogState extends State<_ContactDialog> {
  late final _name = TextEditingController(
    text: widget.contact?['name']?.toString(),
  );
  late final _phone = TextEditingController(text: _localPhone());
  bool _saving = false;

  String _localPhone() {
    final phone = widget.contact?['phone']?.toString() ?? '';
    return phone.startsWith(widget.dial)
        ? phone.substring(widget.dial.length).trim()
        : phone;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _phone.text.trim().isEmpty || _saving) {
      return;
    }
    setState(() => _saving = true);
    try {
      final name = _name.text.trim();
      final phone = expressNormalizeWithDial(widget.dial, _phone.text);
      final id = widget.contact?['id']?.toString();
      if (id == null) {
        await widget.service.addTrustedContact(name: name, phone: phone);
      } else {
        await widget.service.updateTrustedContact(
          id: id,
          name: name,
          phone: phone,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyActionError('No se pudo guardar', e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 14, color: _P.text(context));
    return _PassengerDialog(
      title: 'Contacto de confianza',
      actions: [
        _textAction(context, 'Cancelar', () => Navigator.pop(context, false)),
        _pillAction('Guardar', _saving ? null : _save),
      ],
      children: [
        _fieldBox(
          context,
          height: 50,
          child: TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            style: style,
            decoration: const InputDecoration.collapsed(hintText: 'Nombre'),
          ),
        ),
        const SizedBox(height: 12),
        _fieldBox(
          context,
          height: 50,
          child: Row(
            children: [
              Text(
                widget.dial,
                style: style.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  style: style,
                  decoration: const InputDecoration.collapsed(
                    hintText: 'Teléfono',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Privacidad y datos
// ---------------------------------------------------------------------------

/// Privacidad y datos: mismos textos, enlaces, correo y las dos
/// confirmaciones para eliminar la cuenta (escribir ELIMINAR).
class PassengerPrivacyPage extends StatefulWidget {
  final ExpressService service;
  const PassengerPrivacyPage({super.key, required this.service});

  @override
  State<PassengerPrivacyPage> createState() => _PassengerPrivacyPageState();
}

class _PassengerPrivacyPageState extends State<PassengerPrivacyPage> {
  static final Uri _privacyUri = Uri.parse(
    'https://expressviajes.online/privacidad/',
  );
  static final Uri _deleteUri = Uri.parse(
    'https://expressviajes.online/eliminar-cuenta/',
  );
  bool _deleting = false;

  Future<void> _open(Uri uri) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir el enlace.')),
      );
    }
  }

  Future<void> _deleteAccount() async {
    if (_deleting) return;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _PassengerDialog(
        title: 'Eliminar cuenta permanentemente',
        actions: [
          _textAction(
            dialogContext,
            'Cancelar',
            () => Navigator.pop(dialogContext, false),
          ),
          _pillAction(
            'Continuar',
            () => Navigator.pop(dialogContext, true),
            color: _P.red,
          ),
        ],
        children: [
          Text(
            'Esta acción elimina tu cuenta de Express y los datos personales '
            'asociados, incluyendo perfil, direcciones guardadas, tokens de '
            'notificación, soporte, calificaciones y actividad vinculada a tu '
            'cuenta. No se puede deshacer.',
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: _P.muted(dialogContext),
            ),
          ),
        ],
      ),
    );
    if (proceed != true || !mounted) return;

    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _PassengerDialog(
        title: 'Confirmación final',
        actions: [
          _textAction(
            dialogContext,
            'Cancelar',
            () => Navigator.pop(dialogContext, false),
          ),
          _pillAction(
            'Eliminar definitivamente',
            () => Navigator.pop(
              dialogContext,
              controller.text.trim().toUpperCase() == 'ELIMINAR',
            ),
            color: _P.red,
          ),
        ],
        children: [
          Text(
            'Escribe ELIMINAR para confirmar que deseas borrar tu cuenta.',
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: _P.muted(dialogContext),
            ),
          ),
          const SizedBox(height: 12),
          _fieldBox(
            dialogContext,
            height: 50,
            child: TextField(
              controller: controller,
              textCapitalization: TextCapitalization.characters,
              style: TextStyle(fontSize: 14, color: _P.text(dialogContext)),
              decoration: const InputDecoration.collapsed(
                hintText: 'Escribe ELIMINAR',
              ),
            ),
          ),
        ],
      ),
    );
    controller.dispose();

    if (confirmed != true || !mounted) {
      if (confirmed == false && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'La confirmación no coincide. No se eliminó la cuenta.',
            ),
          ),
        );
      }
      return;
    }

    setState(() => _deleting = true);
    try {
      await widget.service.deleteMyAccount();
      try {
        await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
      } catch (_) {}
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tu cuenta y datos asociados fueron eliminados.'),
        ),
      );
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo eliminar la cuenta. Intenta nuevamente o contacta a soporte.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = TextStyle(
      fontSize: 14,
      height: 1.45,
      color: _P.muted(context),
    );
    final title = TextStyle(
      fontSize: 17,
      fontWeight: FontWeight.w900,
      color: _P.text(context),
    );
    return Scaffold(
      backgroundColor: _P.soft(context),
      appBar: _passengerBar(context, 'Privacidad y datos'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _cardBox(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Tus datos en Express', style: title),
                const SizedBox(height: 10),
                Text(
                  'Express utiliza datos de cuenta, ubicación y servicio para '
                  'operar viajes, seguridad, soporte, notificaciones y las '
                  'funciones que solicitas. Puedes consultar la política '
                  'completa en cualquier momento.',
                  style: body,
                ),
                const SizedBox(height: 10),
                _lineButton(
                  context,
                  label: 'Ver política de privacidad',
                  icon: Icons.open_in_new,
                  onPressed: () => _open(_privacyUri),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _cardBox(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Eliminación de cuenta', style: title),
                const SizedBox(height: 10),
                Text(
                  'Puedes eliminar tu cuenta directamente desde esta pantalla. '
                  'También existe una página pública con instrucciones para '
                  'solicitar la eliminación fuera de la aplicación.',
                  style: body,
                ),
                const SizedBox(height: 10),
                _lineButton(
                  context,
                  label: 'Ver página de eliminación',
                  icon: Icons.language,
                  onPressed: () => _open(_deleteUri),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _deleting ? null : _deleteAccount,
                    icon: _deleting
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.delete_forever, size: 20),
                    label: Text(
                      _deleting ? 'Eliminando…' : 'Eliminar mi cuenta',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      backgroundColor: _P.red,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _cardBox(context),
            child: Row(
              children: [
                Icon(Icons.mail_outline, size: 22, color: _P.accent(context)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Consultas de privacidad: soporte@expressviajes.online',
                    style: body.copyWith(fontSize: 13.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
