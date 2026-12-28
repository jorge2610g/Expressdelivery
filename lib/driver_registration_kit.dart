import 'package:flutter/material.dart';

import 'design/passenger_palette.dart';
import 'driver_document_preview.dart';
import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';
import 'express_motion.dart';

/// Piezas del registro de conductor (maqueta, capturas 31 a 31g): una pantalla por paso.

/// En qué trabaja el conductor. Agrupa las tarifas: Moto Express y Moto Plus son «Mototaxi».
class DriverServiceOption {
  final List<String> keys;
  final String title;
  final String subtitle;
  final IconData icon;
  final String vehicleType;

  const DriverServiceOption({
    required this.keys,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.vehicleType,
  });

  /// Lo que se registra al elegirla: la primera tarifa del grupo.
  String get key => keys.first;
  bool selectedIn(Set<String> selected) => keys.any(selected.contains);
}

List<DriverServiceOption> driverServiceOptions(List<Map<String, dynamic>> services) {
  final byKey = <String, Map<String, dynamic>>{
    for (final row in services) row['service_key']?.toString() ?? '': row,
  }..remove('');
  String type(String key) =>
      byKey[key]?['vehicle_type']?.toString().trim().toLowerCase() ?? '';
  final moto = ['motorcycle', 'motorcycle_comfort'].where(byKey.containsKey).toList();
  var motoAdded = false;
  final out = <DriverServiceOption>[];
  for (final key in byKey.keys) {
    if (moto.contains(key)) {
      if (motoAdded) continue;
      motoAdded = true;
      out.add(DriverServiceOption(
        keys: moto,
        title: 'Mototaxi',
        subtitle: 'Llevas pasajeros en tu moto',
        icon: Icons.two_wheeler_rounded,
        vehicleType: type(moto.first),
      ));
      continue;
    }
    final name = byKey[key]?['name']?.toString().trim() ?? '';
    final (title, subtitle, icon) = switch (key) {
      'economy' => (
          'Auto',
          'Llevas pasajeros en tu auto',
          Icons.directions_car_rounded
        ),
      'comfort' => (
          'Confort',
          'Autos con mayor comodidad',
          Icons.airline_seat_recline_extra_rounded
        ),
      'delivery' => ('Delivery', 'Llevas pedidos', Icons.delivery_dining_rounded),
      _ => (
          name.isEmpty ? key : name,
          byKey[key]?['description']?.toString().trim() ?? '',
          type(key) == 'motorcycle'
              ? Icons.two_wheeler_rounded
              : Icons.directions_car_rounded
        ),
    };
    out.add(DriverServiceOption(
      keys: [key],
      title: title,
      subtitle: subtitle,
      icon: icon,
      vehicleType: type(key),
    ));
  }
  return out;
}

String driverVehicleTypeLabel(String type) => switch (type) {
      'motorcycle' => 'Moto',
      'car' => 'Automóvil',
      'suv' => 'SUV',
      'van' => 'Van',
      'bicycle' => 'Bicicleta',
      _ => type,
    };

/// Marco de cada paso: flecha, título, «Paso N de M», barra por tramos y un solo botón abajo.
class DriverRegistrationFrame extends StatelessWidget {
  final String title;

  /// Paso actual desde 0; `null` = «Antes de empezar», sin barra.
  final int? index;
  final int total;
  final Widget child;
  final String button;
  final bool busy;
  final VoidCallback? onNext;
  final VoidCallback? onBack;

  const DriverRegistrationFrame({
    super.key,
    required this.title,
    this.index,
    this.total = 0,
    required this.child,
    required this.button,
    this.busy = false,
    required this.onNext,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final dark = PassengerPalette.isDark(context);
    final surface = PassengerPalette.surface(context);
    final text = PassengerPalette.text(context);
    final at = index;
    return DriverFormTheme(
      child: Scaffold(
        backgroundColor: dark ? const Color(0xFF0B0B0B) : PassengerPalette.gray,
        appBar: AppBar(
          backgroundColor: surface,
          surfaceTintColor: surface,
          foregroundColor: text,
          elevation: 0,
          scrolledUnderElevation: 0,
          toolbarHeight: 56,
          titleSpacing: 0,
          leading: IconButton(
            tooltip: 'Volver',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: Text(title,
              style: TextStyle(
                  color: text, fontSize: 17, fontWeight: FontWeight.w800)),
          actions: [
            if (at != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(right: 20),
                  child: Text('Paso ${at + 1} de $total',
                      style: TextStyle(
                          color: PassengerPalette.muted(context),
                          fontSize: 13,
                          fontWeight: FontWeight.w700)),
                ),
              ),
          ],
          bottom: at == null
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(19),
                  child: ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                      child: Row(children: [
                        for (var i = 0; i < total; i++) ...[
                          if (i > 0) const SizedBox(width: 5),
                          Expanded(
                            child: AnimatedContainer(
                              duration: ExpressMotion.fast,
                              height: 5,
                              decoration: BoxDecoration(
                                color: i <= at
                                    ? PassengerPalette.accent(context)
                                    : PassengerPalette.border(context),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                        ],
                      ]),
                    ),
                  ),
                ),
        ),
        // Fuera del cuerpo: así los avisos salen encima del botón y no lo tapan.
        bottomNavigationBar: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: Material(
            color: surface,
            elevation: 8,
            shadowColor: const Color(0x33111827),
            child: SafeArea(
              top: false,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (busy) const LinearProgressIndicator(minHeight: 3),
                        if (busy) const SizedBox(height: 8),
                        DriverSheetButton(
                          label: button,
                          onPressed: busy ? null : onNext,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              // Cada paso empieza arriba.
              key: ValueKey('driver-registration-$title'),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: SizedBox(width: double.infinity, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Título grande del paso y su explicación.
class DriverStepTitle extends StatelessWidget {
  final String title;
  final String text;
  const DriverStepTitle(this.title, this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(title,
                  style: TextStyle(
                      color: PassengerPalette.text(context),
                      fontSize: 26,
                      height: 1.15,
                      fontWeight: FontWeight.w900)),
            ),
            const SizedBox(height: 8),
            Text(text,
                style: TextStyle(
                    color: PassengerPalette.muted(context),
                    fontSize: 15,
                    height: 1.4)),
          ],
        ),
      );
}

/// Título de un bloque dentro del paso.
class DriverStepHeading extends StatelessWidget {
  final String title;
  final String? text;

  /// A la derecha del título: el estado de un documento.
  final Widget? trailing;
  const DriverStepHeading(this.title, {super.key, this.text, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(title,
                    style: TextStyle(
                        color: PassengerPalette.text(context),
                        fontSize: 16,
                        fontWeight: FontWeight.w800)),
              ),
              if (trailing != null) ...[const SizedBox(width: 10), trailing!],
            ]),
            if (text != null) ...[
              const SizedBox(height: 4),
              Text(text!,
                  style: TextStyle(
                      color: PassengerPalette.muted(context),
                      fontSize: 13,
                      height: 1.4)),
            ],
          ],
        ),
      );
}

/// «Antes de empezar»: qué tener a mano.
class DriverRegistrationIntro extends StatelessWidget {
  const DriverRegistrationIntro({super.key});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 150,
            decoration: BoxDecoration(
              color: PassengerPalette.accentSoft(context),
              borderRadius: BorderRadius.circular(28),
            ),
            clipBehavior: Clip.antiAlias,
            child: ExcludeSemantics(
              // La moto está a la derecha dentro del dibujo: se corre para centrarla.
              child: OverflowBox(
                minWidth: 0,
                minHeight: 0,
                maxWidth: 300,
                maxHeight: 161,
                child: Transform.translate(
                  offset: const Offset(-52, -21),
                  child: Image.asset('assets/categorias/cat_rmoto.webp',
                      width: 300),
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          const DriverStepTitle('Conduce con Express',
              'Ten esto a mano antes de empezar. Tu avance se guarda solo.'),
          const DriverSheetCard(children: [
            DriverRow(
              icon: Icons.badge_rounded,
              title: 'Tu carnet de identidad',
              subtitle: 'Frente, reverso y tu foto de perfil',
            ),
            DriverRow(
              icon: Icons.two_wheeler_rounded,
              title: 'Tu vehículo',
              subtitle: 'Marca, modelo, placa y al menos una foto',
            ),
            DriverRow(
              icon: Icons.description_rounded,
              title: 'Documentos de tu ciudad',
              subtitle: 'En Chile, también la licencia de conducir',
            ),
          ]),
        ],
      );
}

/// Pantalla final.
class DriverRegistrationDone extends StatelessWidget {
  final VoidCallback onClose;
  const DriverRegistrationDone({super.key, required this.onClose});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: PassengerPalette.surface(context),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(children: [
                  const DriverBadgeMessage(
                    icon: Icons.check_circle_rounded,
                    tone: DriverTone.ok,
                    title: 'Registro enviado',
                    text:
                        'Tu solicitud quedó en revisión. Puedes consultar el estado y corregir documentos desde esta página o desde Express.',
                  ),
                  const SizedBox(height: 18),
                  DriverSheetButton(label: 'Entendido', onPressed: onClose),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// Servicio para elegir.
class DriverOptionCard extends StatelessWidget {
  final DriverServiceOption option;
  final bool selected;
  final VoidCallback? onTap;
  const DriverOptionCard({
    super.key,
    required this.option,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = PassengerPalette.accent(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected
            ? PassengerPalette.accentSoft(context)
            : PassengerPalette.surface(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: selected ? accent : PassengerPalette.border(context),
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(children: [
              Icon(option.icon, size: 28, color: accent),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(option.title,
                        style: TextStyle(
                            color: PassengerPalette.text(context),
                            fontSize: 16,
                            fontWeight: FontWeight.w700)),
                    if (option.subtitle.isNotEmpty)
                      Text(option.subtitle,
                          style: TextStyle(
                              color: PassengerPalette.muted(context),
                              fontSize: 13,
                              height: 1.35)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? accent : PassengerPalette.muted(context),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

const String driverFacePhotoText = 'Es una sola foto: con ella verificamos que '
    'eres tú y es la que ven los pasajeros.';

/// Foto por tomar o ya tomada (frente, reverso, perfil).
class DriverPhotoTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final String? path;

  /// «En revisión», «Aprobado» o «Rechazado»; `null` = recién tomada o falta.
  final String? status;

  /// Por qué hay que tomarla otra vez.
  final String? problem;
  final VoidCallback? onTap;

  /// Ver la foto grande. Si no se puede cambiar, también se abre al tocar la pieza.
  final VoidCallback? onView;

  /// La foto de perfil va sola y se muestra más grande.
  final double photoSize;
  final DriverDocumentUrlResolver? resolver;

  const DriverPhotoTile({
    super.key,
    required this.label,
    required this.icon,
    required this.path,
    this.status,
    this.problem,
    required this.onTap,
    this.onView,
    this.photoSize = 66,
    this.resolver,
  });

  Widget _link(String text, VoidCallback onPressed, Color color) => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: color,
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
        child: Text(text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
      );

  @override
  Widget build(BuildContext context) {
    final waiting = status == 'En revisión';
    final has = path != null && path!.isNotEmpty;
    final bad = problem != null && problem!.isNotEmpty;
    final accent = PassengerPalette.accent(context);
    final (badBg, badFg) = driverToneColors(context, DriverTone.bad);
    return Semantics(
      button: true,
      child: Material(
        color: bad
            ? badBg
            : has
                ? PassengerPalette.accentSoft(context)
                : PassengerPalette.surface(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
              color: bad
                  ? badFg.withValues(alpha: .5)
                  : PassengerPalette.isDark(context)
                      ? PassengerPalette.border(context)
                      : PassengerPalette.blueBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap ?? onView,
          child: Stack(children: [
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 150),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (has)
                    DriverDocumentThumbnail(
                        path: path, emptyIcon: icon, size: photoSize, resolver: resolver)
                  else
                    CircleAvatar(
                      radius: 24,
                      backgroundColor:
                          bad ? Colors.transparent : PassengerPalette.accentSoft(context),
                      child: Icon(icon, size: 25, color: bad ? badFg : accent),
                    ),
                  const SizedBox(height: 7),
                  Text(label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: PassengerPalette.text(context),
                          fontSize: 14,
                          fontWeight: FontWeight.w700)),
                  if (bad) ...[
                    const SizedBox(height: 4),
                    Text(problem!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: badFg, fontSize: 13, height: 1.35)),
                  ],
                  if (status != null) ...[
                    const SizedBox(height: 4),
                    Text(status!,
                        style: TextStyle(
                            color: PassengerPalette.muted(context), fontSize: 13)),
                  ],
                  if (onView != null)
                    Wrap(
                      alignment: WrapAlignment.center,
                      children: [
                        _link('Ver', onView!, accent),
                        if (onTap != null)
                          _link(bad ? 'Tomar otra foto' : 'Cambiar', onTap!, accent),
                      ],
                    )
                  else if (onTap != null) ...[
                    const SizedBox(height: 4),
                    Text(
                        bad
                            ? 'Tomar otra foto'
                            : has
                                ? 'Cambiar'
                                : 'Tomar foto',
                        style: TextStyle(
                            color: accent,
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                  ],
                ],
              ),
            ),
            if (has && !bad)
              Positioned(
                right: 8,
                top: 8,
                child: CircleAvatar(
                  radius: 12,
                  backgroundColor:
                      waiting ? const Color(0xFFB54708) : PassengerPalette.green,
                  child: Icon(waiting ? Icons.schedule_rounded : Icons.check_rounded,
                      size: 16, color: Colors.white),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Dos piezas lado a lado; con letra grande, una debajo de la otra.
class DriverPair extends StatelessWidget {
  final Widget first;
  final Widget? second;
  const DriverPair(this.first, this.second, {super.key});

  @override
  Widget build(BuildContext context) {
    final other = second;
    if (other == null) return first;
    if (MediaQuery.textScalerOf(context).scale(10) > 14) {
      return Column(children: [first, const SizedBox(height: 10), other]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: first),
        const SizedBox(width: 10),
        Expanded(child: other),
      ],
    );
  }
}

const Map<String, Color> driverVehicleColors = {
  'Negro': Color(0xFF111827),
  'Blanco': Color(0xFFFFFFFF),
  'Gris': Color(0xFF9CA3AF),
  'Rojo': Color(0xFFD92D20),
  'Azul': Color(0xFF0B57D0),
  'Verde': Color(0xFF16A34A),
  'Amarillo': Color(0xFFF5C542),
};

/// Color del vehículo: muestras y «Otro» para escribirlo.
class DriverColorPicker extends StatefulWidget {
  final TextEditingController controller;
  final VoidCallback onChanged;
  const DriverColorPicker({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  @override
  State<DriverColorPicker> createState() => _DriverColorPickerState();
}

class _DriverColorPickerState extends State<DriverColorPicker> {
  String? get _named {
    final value = widget.controller.text.trim().toLowerCase();
    for (final name in driverVehicleColors.keys) {
      if (name.toLowerCase() == value) return name;
    }
    return null;
  }

  late bool _other = widget.controller.text.trim().isNotEmpty && _named == null;

  void _pick(String name) {
    setState(() {
      widget.controller.text = !_other && _named == name ? '' : name;
      _other = false;
    });
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final named = _other ? null : _named;
    final accent = PassengerPalette.accent(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final entry in driverVehicleColors.entries)
              Semantics(
                button: true,
                selected: named == entry.key,
                label: entry.key,
                child: InkResponse(
                  key: ValueKey('driver-color-${entry.key}'),
                  onTap: () => _pick(entry.key),
                  radius: 24,
                  child: SizedBox(
                    width: 46,
                    height: 48,
                    child: Center(
                      child: Container(
                        width: 40,
                        height: 40,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: named == entry.key
                                  ? accent
                                  : Colors.transparent,
                              width: 2),
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: entry.value,
                            border: Border.all(color: const Color(0xFF9CA3AF)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ChoiceChip(
              label: const Text('Otro'),
              selected: _other,
              onSelected: (value) {
                setState(() {
                  _other = value;
                  widget.controller.clear();
                });
                widget.onChanged();
              },
            ),
          ],
        ),
        if (_other)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: DriverField(
              controller: widget.controller,
              label: '¿Qué color?',
              capitalization: TextCapitalization.sentences,
              onChanged: (_) => widget.onChanged(),
            ),
          )
        else if (named != null)
          Text(named,
              style: TextStyle(
                  color: PassengerPalette.muted(context), fontSize: 13)),
      ],
    );
  }
}

/// Bloque de «Revisa antes de enviar», con «Editar».
class DriverReviewBlock extends StatelessWidget {
  final IconData icon;
  final String title;
  final List<(String, String)> rows;
  final VoidCallback? onEdit;
  const DriverReviewBlock({
    super.key,
    required this.icon,
    required this.title,
    required this.rows,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final text = PassengerPalette.text(context);
    final accent = PassengerPalette.accent(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: PassengerPalette.surface(context),
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 8, 12),
          child: Column(children: [
            Row(children: [
              Icon(icon, size: 22, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title,
                    style: TextStyle(
                        color: text, fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              TextButton(
                key: ValueKey('driver-review-edit-$title'),
                onPressed: onEdit,
                style: TextButton.styleFrom(
                    foregroundColor: accent, minimumSize: const Size(48, 48)),
                child: Text('Editar',
                    semanticsLabel: 'Editar $title',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ]),
            for (final (label, value) in rows)
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 3, 8, 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Text(label,
                          style: TextStyle(
                              color: PassengerPalette.muted(context),
                              fontSize: 14)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 5,
                      child: Text(value.isEmpty ? '—' : value,
                          style: TextStyle(
                              color: text,
                              fontSize: 14,
                              fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
