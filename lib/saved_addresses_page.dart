import 'package:flutter/material.dart';

import 'design/express_skeleton.dart';
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'design/passenger_palette.dart';
import 'friendly_app_error.dart';
import 'location_picker.dart';
import 'services/express_service.dart';

typedef _P = PassengerPalette;

/// Lugares guardados (antes «Mis direcciones»). Con [selectable] cada lugar se
/// puede tocar para usarlo como destino: la pantalla devuelve esa fila al
/// cerrarse. Sin [selectable], «Ir a este lugar» y tocar un lugar llaman a
/// [onGo] (si viene) con la fila.
class SavedAddressesPage extends StatefulWidget {
  final ExpressService service;
  final bool selectable;

  /// «Ir a este lugar»: lleva a «Tu ruta y pedir» con ese destino.
  final void Function(Map<String, dynamic> place)? onGo;

  const SavedAddressesPage({
    super.key,
    required this.service,
    this.selectable = false,
    this.onGo,
  });
  @override
  State<SavedAddressesPage> createState() => SavedAddressesPageState();
}

class SavedAddressesPageState extends State<SavedAddressesPage> {
  late Future<List<Map<String, dynamic>>> _future = widget.service
      .savedAddresses();

  void _reload() => setState(() {
    _future = widget.service.savedAddresses();
  });

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  static String _key(Object? label) =>
      label?.toString().trim().toLowerCase() ?? '';

  bool get _canGo => widget.selectable || widget.onGo != null;

  /// Pide el punto en el mapa (el mismo selector de siempre).
  Future<PickedLocation?> _pick({
    String title = 'Guardar lugar',
    Map<String, dynamic>? current,
  }) {
    return Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          title: title,
          initialLabel: current?['address']?.toString(),
          initialLatitude: (current?['latitude'] as num?)?.toDouble(),
          initialLongitude: (current?['longitude'] as num?)?.toDouble(),
        ),
      ),
    );
  }

  Future<void> _save(String label, PickedLocation picked) async {
    try {
      await widget.service.addSavedAddress(
        label: label,
        address: picked.label,
        latitude: picked.latitude,
        longitude: picked.longitude,
      );
      _toast('Lugar guardado.');
      if (mounted) _reload();
    } catch (e) {
      _toast(friendlyActionError('No se pudo guardar', e));
    }
  }

  /// «Agregar lugar»: mapa y después el nombre. Con [fixedLabel] (Casa o
  /// Trabajo) no se pide el nombre.
  Future<void> add({String? fixedLabel}) async {
    final picked = await _pick();
    if (picked == null || !mounted) return;
    if (fixedLabel != null) {
      await _save(fixedLabel, picked);
      return;
    }
    final label = await _askName(
      title: 'Nombre del lugar',
      address: picked.label,
    );
    if (label == null || label.isEmpty || !mounted) return;
    await _save(label, picked);
  }

  Future<String?> _askName({
    required String title,
    required String address,
    String initial = '',
  }) async {
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _PlaceDialog(
        title: title,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            style: _textButtonStyle(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            style: _pillStyle(_P.blue),
            child: const Text('Guardar'),
          ),
        ],
        children: [
          TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            style: TextStyle(fontSize: 14, color: _P.text(dialogContext)),
            decoration: InputDecoration(
              hintText: 'Ej. Casa, Trabajo',
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 15,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _P.fieldLine),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: _P.accent(dialogContext),
                  width: 1.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            address,
            style: TextStyle(fontSize: 13, color: _P.muted(dialogContext)),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  /// Devuelve la dirección elegida a la pantalla de inicio para cotizar, o la
  /// entrega a [onGo].
  void choose(Map<String, dynamic> row) {
    final lat = row['latitude'];
    final lng = row['longitude'];
    if (lat == null || lng == null) {
      _toast(
        'Esta dirección no tiene ubicación en el mapa. Elimínala y vuelve a guardarla.',
      );
      return;
    }
    if (widget.selectable) {
      Navigator.pop(context, row);
    } else {
      widget.onGo?.call(row);
    }
  }

  Future<void> _rename(Map<String, dynamic> row) async {
    final label = await _askName(
      title: 'Cambiar nombre',
      address: row['address']?.toString() ?? '',
      initial: row['label']?.toString() ?? '',
    );
    if (label == null || label.isEmpty || !mounted) return;
    await _update(row, {'label': label});
  }

  Future<void> _relocate(Map<String, dynamic> row) async {
    final picked = await _pick(title: 'Cambiar ubicación', current: row);
    if (picked == null || !mounted) return;
    await _update(row, {
      'address': picked.label,
      'latitude': picked.latitude,
      'longitude': picked.longitude,
    });
  }

  /// Cambia nombre o ubicación de un lugar propio (la política de
  /// `saved_addresses` permite actualizar solo las filas de la cuenta).
  Future<void> _update(
    Map<String, dynamic> row,
    Map<String, Object?> values,
  ) async {
    try {
      await supabase
          .from('saved_addresses')
          .update(values)
          .eq('id', row['id'].toString())
          .eq('user_id', widget.service.userId);
      _toast('Lugar guardado.');
      if (mounted) _reload();
    } catch (e) {
      _toast(friendlyActionError('No se pudo guardar', e));
    }
  }

  Future<void> remove(Map<String, dynamic> row) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _PlaceDialog(
        title: 'Eliminar lugar',
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: _textButtonStyle(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: _pillStyle(_P.red),
            child: const Text('Eliminar'),
          ),
        ],
        children: [
          Text(
            '¿Eliminar ${row['label'] ?? 'este lugar'}?',
            style: TextStyle(fontSize: 14, color: _P.muted(dialogContext)),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await widget.service.deleteSavedAddress(row['id'].toString());
      _toast('Lugar eliminado.');
      if (mounted) _reload();
    } catch (e) {
      _toast(friendlyActionError('No se pudo eliminar', e));
    }
  }

  Future<void> _options(Map<String, dynamic> row, {required bool fixed}) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _P.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) {
        Widget option(String key, IconData icon, String name, {Color? color}) {
          final c = color ?? _P.text(sheetContext);
          return InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Navigator.pop(sheetContext, key),
            child: Container(
              constraints: const BoxConstraints(minHeight: 54),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Icon(icon, size: 24, color: c),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      name,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: c,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return SafeArea(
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
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    row['label']?.toString() ?? '',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: _P.text(sheetContext),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
                  child: Text(
                    row['address']?.toString() ?? '',
                    style: TextStyle(
                      fontSize: 13,
                      color: _P.muted(sheetContext),
                    ),
                  ),
                ),
                if (_canGo) option('go', Icons.near_me, 'Ir a este lugar'),
                if (!fixed) option('rename', Icons.edit, 'Cambiar nombre'),
                option('relocate', Icons.map, 'Cambiar ubicación'),
                option('delete', Icons.delete, 'Eliminar', color: _P.red),
              ],
            ),
          ),
        );
      },
    );
    if (action == null || !mounted) return;
    switch (action) {
      case 'go':
        choose(row);
      case 'rename':
        await _rename(row);
      case 'relocate':
        await _relocate(row);
      case 'delete':
        await remove(row);
    }
  }

  Widget _placeRow(
    Map<String, dynamic>? row, {
    required IconData icon,
    required String fallbackLabel,
    required bool first,
    required bool fixed,
  }) {
    final has = row != null;
    final label = has ? (row['label']?.toString() ?? '') : fallbackLabel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!first) Divider(height: 1, thickness: 1, color: _P.border(context)),
        Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                label: has ? 'Ir a $label' : 'Agregar $label',
                child: InkWell(
                  onTap: has
                      ? (_canGo ? () => choose(row) : null)
                      : () => add(fixedLabel: fixed ? fallbackLabel : null),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 64),
                    padding: const EdgeInsets.only(left: 14),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: _P.accentSoft(context),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            icon,
                            size: 22,
                            color: _P.accent(context),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: _P.text(context),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                has
                                    ? (row['address']?.toString() ?? '')
                                    : 'Agregar',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: has
                                      ? FontWeight.w400
                                      : FontWeight.w700,
                                  color: has
                                      ? _P.muted(context)
                                      : _P.accent(context),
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
            if (has)
              IconButton(
                tooltip: 'Opciones de $label',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => _options(row, fixed: fixed),
                icon: Icon(Icons.more_vert, size: 24, color: _P.muted(context)),
              )
            else
              SizedBox(
                width: 48,
                child: Icon(Icons.add, size: 24, color: _P.accent(context)),
              ),
          ],
        ),
      ],
    );
  }

  Widget _group(List<Widget> rows) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: _P.surface(context),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _P.border(context)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _P.soft(context),
      appBar: AppBar(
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
          ),
        ),
        titleSpacing: 4,
        title: Text(
          widget.selectable ? 'Elige tu destino' : 'Lugares guardados',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
            color: _P.text(context),
          ),
        ),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const ExpressSkeleton(ExpressSkeletonKind.list);
          }
          if (snapshot.hasError) {
            // Un error de carga ya no se ve como una lista vacía.
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 44,
                      color: _P.text(context),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      ExpressRuntimeChannel.userSafeError(
                        snapshot.error,
                        fallback: 'No se pudieron cargar tus lugares.',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _P.text(context),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _reload,
                      style: _pillStyle(_P.blue),
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            );
          }
          final rows = snapshot.data ?? const <Map<String, dynamic>>[];
          Map<String, dynamic>? home;
          Map<String, dynamic>? work;
          for (final row in rows) {
            final k = _key(row['label']);
            if (k == 'casa') home ??= row;
            if (k == 'trabajo') work ??= row;
          }
          final others = rows
              .where((r) => !identical(r, home) && !identical(r, work))
              .toList();
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                  children: [
                    _group([
                      _placeRow(
                        home,
                        icon: Icons.home,
                        fallbackLabel: 'Casa',
                        first: true,
                        fixed: true,
                      ),
                      _placeRow(
                        work,
                        icon: Icons.work,
                        fallbackLabel: 'Trabajo',
                        first: false,
                        fixed: true,
                      ),
                    ]),
                    Padding(
                      padding: const EdgeInsets.only(top: 18, bottom: 10),
                      child: Text(
                        'Otros lugares',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: _P.text(context),
                        ),
                      ),
                    ),
                    if (others.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: _P.surface(context),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: _P.border(context)),
                        ),
                        child: Text(
                          'Todavía no tienes otros lugares guardados.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            color: _P.muted(context),
                          ),
                        ),
                      )
                    else
                      _group([
                        for (var i = 0; i < others.length; i++)
                          _placeRow(
                            others[i],
                            icon: Icons.location_on,
                            fallbackLabel: '',
                            first: i == 0,
                            fixed: false,
                          ),
                      ]),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => add(),
                      icon: const Icon(Icons.add_location_alt, size: 20),
                      label: const Text(
                        'Agregar lugar',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        backgroundColor: _P.blue,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

ButtonStyle _textButtonStyle(BuildContext context) => TextButton.styleFrom(
  minimumSize: const Size(0, 44),
  padding: const EdgeInsets.symmetric(horizontal: 14),
  foregroundColor: _P.accent(context),
  textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
);

ButtonStyle _pillStyle(Color color) => FilledButton.styleFrom(
  minimumSize: const Size(0, 44),
  padding: const EdgeInsets.symmetric(horizontal: 20),
  backgroundColor: color,
  foregroundColor: Colors.white,
  shape: const StadiumBorder(),
  textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
);

class _PlaceDialog extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final List<Widget> actions;
  const _PlaceDialog({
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
    );
  }
}
