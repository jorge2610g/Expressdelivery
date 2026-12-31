import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'design/passenger_palette.dart';
import 'phone_country_location.dart';

/// País disponible para el teléfono. Solo los que tiene Express.
class ExpressProfileCountry {
  final String code;
  final String name;
  final String dial;
  const ExpressProfileCountry(this.code, this.name, this.dial);
}

const List<ExpressProfileCountry> expressProfileCountries = [
  ExpressProfileCountry('BO', 'Bolivia', '+591'),
  ExpressProfileCountry('CL', 'Chile', '+56'),
  ExpressProfileCountry('PA', 'Panamá', '+507'),
];

/// Lo que escribió la persona. La validación y el formato del número los hace
/// quien llama (expressNormalizeWithDial), igual que antes.
class ExpressProfileEdit {
  final String name;
  final String dial;
  final String phone;
  const ExpressProfileEdit({
    required this.name,
    required this.dial,
    required this.phone,
  });
}

String? _supportedDial(String? countryCode) {
  final code = countryCode?.trim().toUpperCase();
  for (final c in expressProfileCountries) {
    if (c.code == code) return c.dial;
  }
  return null;
}

/// Código de marcación inicial: 1) el del número ya guardado, 2) el país de la
/// ubicación, 3) el país del perfil, 4) Bolivia.
String expressResolveProfileDial({
  String? savedPhone,
  String? savedCountry,
  String? locatedCountry,
}) {
  final phone = savedPhone?.trim() ?? '';
  if (phone.startsWith('+')) {
    for (final c in expressProfileCountries) {
      if (phone.startsWith(c.dial)) return c.dial;
    }
  }
  return _supportedDial(locatedCountry) ??
      _supportedDial(savedCountry) ??
      expressProfileCountries.first.dial;
}

/// Igual que [expressResolveProfileDial], detectando el país con la ubicación.
Future<String> expressProfileInitialDial(
  SupabaseClient? client,
  Map<String, dynamic>? user, {
  Future<String?> Function(SupabaseClient? client)? locate,
}) async {
  final savedPhone = user?['phone']?.toString();
  final savedCountry = user?['phone_country_code']?.toString();
  final hasDial =
      (savedPhone?.trim() ?? '').startsWith('+') &&
      expressProfileCountries.any((c) => savedPhone!.trim().startsWith(c.dial));
  String? located;
  if (!hasDial) {
    located = locate != null
        ? await locate(client)
        : (client == null ? null : await expressLocatedPhoneCountry(client));
  }
  return expressResolveProfileDial(
    savedPhone: savedPhone,
    savedCountry: savedCountry,
    locatedCountry: located,
  );
}

/// Texto del teléfono sin el código de país, para mostrarlo en el campo.
String expressProfileLocalPhone(String? saved, String dial) {
  final value = saved?.trim() ?? '';
  return value.startsWith(dial) ? value.substring(dial.length) : value;
}

/// Diálogo «Editar perfil» compartido por pasajero y conductor.
Future<ExpressProfileEdit?> showExpressEditProfileDialog(
  BuildContext context, {
  required String initialName,
  required String initialPhone,
  required String initialDial,
  bool passenger = false,
  ExpressProfileSubmit? onSubmit,
}) {
  return showDialog<ExpressProfileEdit>(
    context: context,
    builder: (_) => ExpressEditProfileDialog(
      initialName: initialName,
      initialPhone: initialPhone,
      initialDial: initialDial,
      passenger: passenger,
      onSubmit: onSubmit,
    ),
  );
}

/// Guarda lo escrito. Devuelve el texto de error (se muestra en rojo dentro de
/// la ventana, sin cerrarla ni perder lo escrito) o `null` si todo quedó bien.
typedef ExpressProfileSubmit = Future<String?> Function(ExpressProfileEdit edit);

class ExpressEditProfileDialog extends StatefulWidget {
  final String initialName;
  final String initialPhone;
  final String initialDial;

  /// Pasajero: paleta única y errores dentro de la ventana (con [onSubmit]).
  /// El conductor sigue con la ventana de siempre.
  final bool passenger;
  final ExpressProfileSubmit? onSubmit;
  const ExpressEditProfileDialog({
    super.key,
    required this.initialName,
    required this.initialPhone,
    required this.initialDial,
    this.passenger = false,
    this.onSubmit,
  });

  @override
  State<ExpressEditProfileDialog> createState() =>
      _ExpressEditProfileDialogState();
}

class _ExpressEditProfileDialogState extends State<ExpressEditProfileDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initialName,
  );
  late final TextEditingController _phone = TextEditingController(
    text: widget.initialPhone,
  );
  late String _dial =
      expressProfileCountries.any((c) => c.dial == widget.initialDial)
      ? widget.initialDial
      : expressProfileCountries.first.dial;
  bool _open = false;
  bool _saving = false;
  String? _error;

  ExpressProfileEdit get _edit =>
      ExpressProfileEdit(name: _name.text, dial: _dial, phone: _phone.text);

  Future<void> _submit() async {
    final submit = widget.onSubmit;
    if (submit == null) {
      Navigator.pop(context, _edit);
      return;
    }
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await submit(_edit);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, _edit);
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  ExpressProfileCountry get _country =>
      expressProfileCountries.firstWhere((c) => c.dial == _dial);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final pax = widget.passenger;
    final border = pax
        ? (dark ? PassengerPalette.border(context) : PassengerPalette.fieldLine)
        : dark ? scheme.outline : const Color(0xFFC4C7CF);
    final label = pax
        ? PassengerPalette.muted(context)
        : dark ? scheme.onSurfaceVariant : const Color(0xFF5B5F68);
    final text = pax
        ? PassengerPalette.text(context)
        : dark ? scheme.onSurface : const Color(0xFF1B1B1F);
    final accent = pax
        ? PassengerPalette.accent(context)
        : dark ? scheme.primary : const Color(0xFF0B57D0);
    final accentBg = pax
        ? PassengerPalette.accentSoft(context)
        : dark
        ? scheme.primary.withValues(alpha: .16)
        : const Color(0xFFEEF3FC);
    final onAccent = pax
        ? Colors.white
        : dark ? scheme.onPrimary : Colors.white;
    final fieldStyle = TextStyle(fontSize: 17, color: text);
    final labelStyle = TextStyle(fontSize: 12, color: label);

    InputDecoration bare() => const InputDecoration.collapsed(hintText: null);

    Widget flag(String code, {double w = 24, double h = 17}) =>
        ExpressCountryFlag(code, width: w, height: h);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      backgroundColor: pax
          ? PassengerPalette.surface(context)
          : dark ? null : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Editar perfil',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w500,
                  color: text,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                constraints: const BoxConstraints(minHeight: 60),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: border),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Nombre completo', style: labelStyle),
                    const SizedBox(height: 2),
                    TextField(
                      key: const ValueKey('edit-profile-name'),
                      controller: _name,
                      onChanged: (_) => _clearError(),
                      textCapitalization: TextCapitalization.words,
                      style: fieldStyle,
                      decoration: bare(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                constraints: const BoxConstraints(minHeight: 60),
                decoration: BoxDecoration(
                  border: Border.all(color: border),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        button: true,
                        label: 'Código de país',
                        child: InkWell(
                          key: const ValueKey('edit-phone-country'),
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(13),
                          ),
                          onTap: () => setState(() => _open = !_open),
                          child: Ink(
                            padding: const EdgeInsets.only(left: 14, right: 12),
                            decoration: BoxDecoration(
                              color: accentBg,
                              borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(13),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                flag(_country.code),
                                const SizedBox(width: 8),
                                Text(
                                  _country.dial,
                                  key: const ValueKey('edit-phone-dial'),
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w500,
                                    color: accent,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  _open
                                      ? Icons.keyboard_arrow_up_rounded
                                      : Icons.keyboard_arrow_down_rounded,
                                  size: 18,
                                  color: accent,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Número de teléfono', style: labelStyle),
                              const SizedBox(height: 2),
                              TextField(
                                key: const ValueKey('edit-profile-phone'),
                                controller: _phone,
                                onChanged: (_) => _clearError(),
                                keyboardType: TextInputType.phone,
                                style: fieldStyle,
                                decoration: bare(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_open) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 236,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color:
                          dark ? scheme.surfaceContainerHigh : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final c in expressProfileCountries)
                          InkWell(
                            key: ValueKey('edit-phone-country-${c.code}'),
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => setState(() {
                              _dial = c.dial;
                              _open = false;
                            }),
                            child: Container(
                              height: 52,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              decoration: BoxDecoration(
                                color: c.dial == _dial
                                    ? accentBg
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  flag(c.code, w: 26, h: 18),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      c.name,
                                      style: TextStyle(
                                        fontSize: 16,
                                        color: text,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    c.dial,
                                    style: TextStyle(
                                      fontSize: 16,
                                      color: label,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  key: const ValueKey('edit-profile-error'),
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    color: PassengerPalette.red,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        onPressed: _saving ? null : () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: accent,
                          side: BorderSide(color: border),
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        child: const Text('Cancelar'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: FilledButton(
                        onPressed: _saving ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: onAccent,
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        child: const Text('Guardar'),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ExpressCountryFlag extends StatelessWidget {
  final String code;
  final double width;
  final double height;
  const ExpressCountryFlag(this.code,
      {super.key, required this.width, required this.height});

  @override
  Widget build(BuildContext context) {
    Widget stripe(int c) => SizedBox(
      width: width,
      height: height / 3,
      child: ColoredBox(color: Color(c)),
    );
    final Widget body = code == 'CL'
        ? Stack(
            children: [
              const Positioned.fill(child: ColoredBox(color: Colors.white)),
              Positioned(
                left: 0,
                top: 0,
                width: width * .42,
                height: height / 2,
                child: const ColoredBox(color: Color(0xFF0039A6)),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: height / 2,
                child: const ColoredBox(color: Color(0xFFD52B1E)),
              ),
            ],
          )
        : code == 'PA'
        ? Column(
            children: [
              for (final row in const [
                [(0xFFFFFFFF, 0xFF005293), (0xFFD21034, null)],
                [(0xFF005293, null), (0xFFFFFFFF, 0xFFD21034)],
              ])
                Row(
                  children: [
                    for (final (field, star) in row)
                      Container(
                        width: width / 2,
                        height: height / 2,
                        color: Color(field),
                        alignment: Alignment.center,
                        child: star == null
                            ? null
                            : Icon(Icons.star,
                                size: height * .42, color: Color(star)),
                      ),
                  ],
                ),
            ],
          )
        : Column(
            children: [
              stripe(0xFFD52B1E),
              stripe(0xFFF9E300),
              stripe(0xFF007934),
            ],
          );
    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(borderRadius: BorderRadius.circular(3), child: body),
    );
  }
}
