import 'package:flutter/material.dart';

import 'design/passenger_palette.dart';
import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';
import 'edit_profile_dialog.dart';

/// Hoja «Editar perfil» del conductor: un solo campo de teléfono con el país
/// pegado. Devuelve lo escrito al guardar; los errores se ven dentro.
class DriverEditProfileForm extends StatefulWidget {
  final String initialName;
  final String initialPhone;
  final String initialDial;
  final ExpressProfileSubmit onSubmit;
  const DriverEditProfileForm({
    super.key,
    required this.initialName,
    required this.initialPhone,
    required this.initialDial,
    required this.onSubmit,
  });

  @override
  State<DriverEditProfileForm> createState() => _DriverEditProfileFormState();
}

class _DriverEditProfileFormState extends State<DriverEditProfileForm> {
  late final _name = TextEditingController(text: widget.initialName);
  late final _phone = TextEditingController(text: widget.initialPhone);
  late ExpressProfileCountry _country = expressProfileCountries.firstWhere(
    (c) => c.dial == widget.initialDial,
    orElse: () => expressProfileCountries.first,
  );
  bool _open = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _clear([String _ = '']) {
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _save() async {
    if (_saving) return;
    final edit = ExpressProfileEdit(
        name: _name.text, dial: _country.dial, phone: _phone.text);
    setState(() {
      _saving = true;
      _error = null;
    });
    String? error;
    try {
      error = await widget.onSubmit(edit);
    } catch (_) {
      error = 'No se pudo guardar tu perfil.';
    }
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, edit);
      return;
    }
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final accent = PassengerPalette.accent(context);
    final line = PassengerPalette.isDark(context)
        ? PassengerPalette.border(context)
        : PassengerPalette.fieldLine;
    const gap = SizedBox(height: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DriverSheetTitle('Editar perfil'),
        DriverField(
          key: const ValueKey('driver-edit-name'),
          controller: _name,
          label: 'Nombre completo',
          capitalization: TextCapitalization.words,
          onChanged: _clear,
        ),
        gap,
        DecoratedBox(
          decoration: BoxDecoration(
            color: PassengerPalette.surface(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: line),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  button: true,
                  label: 'Código de país ${_country.name}',
                  child: Material(
                    color: PassengerPalette.accentSoft(context),
                    borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(17)),
                    child: InkWell(
                      key: const ValueKey('driver-edit-country'),
                      borderRadius: const BorderRadius.horizontal(
                          left: Radius.circular(17)),
                      onTap: () => setState(() => _open = !_open),
                      child: Padding(
                        padding: const EdgeInsets.only(left: 13, right: 9),
                        child: Row(
                          children: [
                            ExpressCountryFlag(_country.code,
                                width: 24, height: 17),
                            const SizedBox(width: 7),
                            Text(
                              _country.dial,
                              style: TextStyle(
                                color: accent,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Icon(
                              _open
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                              size: 20,
                              color: accent,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: TextField(
                    key: const ValueKey('driver-edit-phone'),
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    onChanged: _clear,
                    style: TextStyle(
                      color: PassengerPalette.text(context),
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                    ),
                    decoration: driverFieldDecoration(
                            context, 'Número de teléfono')
                        .copyWith(
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_open) ...[
          const SizedBox(height: 6),
          DriverSheetCard(children: [
            for (final c in expressProfileCountries)
              InkWell(
                key: ValueKey('driver-edit-country-${c.code}'),
                onTap: () => setState(() {
                  _country = c;
                  _open = false;
                  _error = null;
                }),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  color: c.dial == _country.dial
                      ? PassengerPalette.accentSoft(context)
                      : null,
                  child: Row(
                    children: [
                      ExpressCountryFlag(c.code, width: 26, height: 18),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(c.name,
                            style: TextStyle(
                              color: PassengerPalette.text(context),
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            )),
                      ),
                      Text(c.dial,
                          style: TextStyle(
                            color: PassengerPalette.muted(context),
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          )),
                    ],
                  ),
                ),
              ),
          ]),
        ],
        gap,
        const DriverText(
          'El nombre debe ser el de tu carnet. Un número nuevo se confirma con '
          'un código por WhatsApp.',
        ),
        if (_error != null) ...[
          gap,
          DriverBanner(
            tone: DriverTone.bad,
            icon: Icons.error_outline_rounded,
            title: _error!,
          ),
        ],
        const SizedBox(height: 14),
        DriverSheetButton(
          label: _saving ? 'Guardando…' : 'Guardar',
          onPressed: _saving ? null : _save,
        ),
        const SizedBox(height: 10),
        DriverSheetButton(
          label: 'Cancelar',
          outlined: true,
          onPressed: _saving ? null : () => Navigator.pop(context),
        ),
      ],
    );
  }
}
