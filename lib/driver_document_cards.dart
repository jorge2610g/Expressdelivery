import 'package:flutter/material.dart';

import 'design/passenger_palette.dart';
import 'driver_page_kit.dart';
import 'driver_registration_kit.dart';

/// Estado visible de un documento del conductor.
enum DriverDocState { missing, pending, approved, rejected }

String _s(dynamic v) => v?.toString().trim() ?? '';

/// Estado único de la «Foto de perfil» del carné. Guarda la misma imagen como
/// fotografía facial del expediente (`review_parts.selfie`) y como foto de perfil
/// (`review_parts.profile`). Si cualquiera está rechazada, la fila está
/// rechazada; solo es aprobada si ambas lo están; si no, en revisión. Una parte
/// «profile» que no corresponde a la foto de perfil actual, o que no existe,
/// sigue a la fotografía facial.
DriverDocState driverFaceReviewState({
  required String selfieStatus,
  Object? profilePart,
  String? currentProfilePath,
}) {
  final selfie = selfieStatus.toLowerCase();
  if (selfie == 'missing') return DriverDocState.missing;
  var profile = selfie;
  if (profilePart is Map &&
      _s(currentProfilePath).isNotEmpty &&
      _s(profilePart['path']) == _s(currentProfilePath)) {
    final st = _s(profilePart['status']).toLowerCase();
    if (st == 'approved' || st == 'rejected' || st == 'pending') profile = st;
  }
  if (selfie == 'rejected' || profile == 'rejected') {
    return DriverDocState.rejected;
  }
  if ((selfie == 'approved') && profile == 'approved') {
    return DriverDocState.approved;
  }
  return DriverDocState.pending;
}

/// Foto que se ve en la fila «Foto de perfil» del carné: la recién tomada si aún no
/// se guardó y, si no, la foto de perfil actual. La selfie guardada en el carné puede
/// ser de un registro anterior y solo se usa si no hay foto de perfil.
String? driverFaceShownPath({
  String? selfiePath,
  String? savedSelfiePath,
  String? profilePath,
}) {
  final selfie = _s(selfiePath);
  // La selfie de Socure es solo para comparar: la foto de perfil se revisa aparte.
  final fromSocure = selfie.contains('/socure-');
  if (selfie.isEmpty || (selfie != _s(savedSelfiePath) && !fromSocure)) {
    return selfiePath;
  }
  return _s(profilePath).isEmpty ? selfiePath : profilePath;
}

/// Motivo de rechazo de la foto de perfil unificada (el de la parte rechazada).
String driverFaceRejectionReason({
  required String selfieStatus,
  String selfieReason = '',
  Object? profilePart,
  String? currentProfilePath,
}) {
  if (selfieStatus.toLowerCase() == 'rejected' && selfieReason.isNotEmpty) {
    return selfieReason;
  }
  if (profilePart is Map &&
      _s(currentProfilePath).isNotEmpty &&
      _s(profilePart['path']) == _s(currentProfilePath) &&
      _s(profilePart['status']).toLowerCase() == 'rejected') {
    return _s(profilePart['reason']);
  }
  return selfieReason;
}

String driverDocStateLabel(DriverDocState state) => switch (state) {
      DriverDocState.missing => 'Falta enviar',
      DriverDocState.pending => 'En revisión',
      DriverDocState.approved => 'Aprobado',
      DriverDocState.rejected => 'Rechazado',
    };

/// Estado de un documento que pide la zona según la fila guardada (o ninguna).
DriverDocState driverRequirementState(Map<String, dynamic>? document) {
  if (document == null) return DriverDocState.missing;
  final status = _s(document['status']).toLowerCase();
  return switch (status) {
    'verified' || 'approved' => DriverDocState.approved,
    'rejected' => DriverDocState.rejected,
    '' || 'not_started' => DriverDocState.missing,
    _ => DriverDocState.pending,
  };
}

/// La foto sirve y solo falta escribir bien el número.
bool driverNumberFix(dynamic part) =>
    part is Map && part['fix'] == 'number' && _s(part['status']) == 'rejected';

/// Una foto del formulario de un documento.
class DriverDocumentFormSlot {
  const DriverDocumentFormSlot({
    required this.slot,
    required this.label,
    required this.icon,
    required this.path,
    this.status,
    this.reason,
    this.onAction,
    this.onView,
  });

  final String slot;
  final String label;
  final IconData icon;
  final String? path;

  /// «Aprobado», «En revisión»…; `null` si falta la foto.
  final String? status;

  /// Por qué se rechazó; `null` si no está rechazada.
  final String? reason;
  final VoidCallback? onAction;
  final VoidCallback? onView;
}

/// Etiqueta del número de un documento. En Chile el número de la licencia es el RUT.
String driverDocNumberLabel(String code, String? country) {
  final c = code.toLowerCase();
  if (c == 'driver_license' && country?.toUpperCase() == 'CL') {
    return 'Número de la licencia (RUT)';
  }
  final policy = ['soat', 'soa', 'insurance', 'seguro'].any(c.contains);
  return policy ? 'Número de póliza' : 'Número del documento';
}

/// Tono de la etiqueta de estado de un documento.
DriverTone driverDocStateTone(DriverDocState state) => switch (state) {
      DriverDocState.missing => DriverTone.off,
      DriverDocState.pending => DriverTone.wait,
      DriverDocState.approved => DriverTone.ok,
      DriverDocState.rejected => DriverTone.bad,
    };

/// Formulario único de un documento, con las mismas piezas del registro: título y
/// estado, número, fotos y vencimiento. Lo usan la cédula/carné, la licencia, el
/// SOA y los demás. La foto de perfil va aparte, abajo y más grande.
class DriverDocumentForm extends StatelessWidget {
  const DriverDocumentForm({
    super.key,
    required this.title,
    required this.description,
    required this.required,
    required this.state,
    required this.slots,
    this.numberController,
    this.numberLabel = 'Número del documento',
    this.numberReadOnly = false,
    this.numberError,
    this.onNumberChanged,
    this.showExpiry = false,
    this.expiry,
    this.expiryRequired = true,
    this.onPickExpiry,
    this.docReason,
    this.faceSlot,
    this.extra = const <Widget>[],
  });

  final String title;
  final String description;
  final bool required;
  final DriverDocState state;
  final List<DriverDocumentFormSlot> slots;
  final TextEditingController? numberController;
  final String numberLabel;
  final bool numberReadOnly;

  /// El número no coincide con el documento: se corrige aquí, sin otra foto.
  final String? numberError;
  final ValueChanged<String>? onNumberChanged;
  final bool showExpiry;
  final DateTime? expiry;
  final bool expiryRequired;
  final VoidCallback? onPickExpiry;
  final String? docReason;

  /// La parte que es la foto de perfil del conductor.
  final String? faceSlot;
  final List<Widget> extra;

  Widget _tile(DriverDocumentFormSlot s, {double photoSize = 66}) => DriverPhotoTile(
        key: ValueKey('driver-photo-${s.slot}'),
        label: s.label,
        icon: s.icon,
        path: s.path,
        status: s.status,
        problem: s.reason,
        photoSize: photoSize,
        onTap: s.onAction,
        onView: s.onView,
      );

  @override
  Widget build(BuildContext context) {
    final accent = PassengerPalette.accent(context);
    InputDecoration field(String label, IconData icon) =>
        driverFieldDecoration(context, label)
            .copyWith(prefixIcon: Icon(icon, color: accent), errorMaxLines: 4);
    final now = DateTime.now();
    final date = expiry;
    final days = date == null
        ? null
        : DateTime(date.year, date.month, date.day)
            .difference(DateTime(now.year, now.month, now.day))
            .inDays;
    final sides = [for (final s in slots) if (s.slot != faceSlot) s];
    final face = slots.where((s) => s.slot == faceSlot).firstOrNull;
    // Con un motivo que leer y poco ancho, una foto debajo de la otra.
    final stacked = MediaQuery.sizeOf(context).width < 360 &&
        sides.any((s) => (s.reason ?? '').isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DriverStepHeading(
          required ? title : '$title (opcional)',
          text: description.isEmpty ? null : description,
          trailing:
              DriverChip(driverDocStateLabel(state), tone: driverDocStateTone(state)),
        ),
        if (docReason != null && docReason!.isNotEmpty) ...[
          DriverBanner(
            tone: DriverTone.bad,
            icon: Icons.error_outline_rounded,
            title: 'Hay que corregirlo',
            text: docReason,
          ),
          const SizedBox(height: 12),
        ],
        if (numberController != null) ...[
          TextField(
            key: const Key('document-number-field'),
            controller: numberController,
            readOnly: numberReadOnly,
            onChanged: numberReadOnly ? null : onNumberChanged,
            decoration: field(numberLabel, Icons.badge_rounded).copyWith(
              errorText: numberError,
              suffixIcon: numberReadOnly
                  ? Icon(Icons.lock_outline_rounded,
                      size: 20,
                      color: PassengerPalette.muted(context),
                      semanticLabel: 'Aprobado, solo lectura')
                  : null,
            ),
          ),
          const SizedBox(height: 10),
        ],
        for (var i = 0; i < sides.length; i += stacked ? 1 : 2) ...[
          DriverPair(_tile(sides[i]),
              !stacked && i + 1 < sides.length ? _tile(sides[i + 1]) : null),
          const SizedBox(height: 10),
        ],
        if (showExpiry)
          InkWell(
            key: const Key('document-expiry-button'),
            borderRadius: BorderRadius.circular(18),
            onTap: onPickExpiry,
            child: InputDecorator(
              decoration: field(
                      expiryRequired ? 'Vencimiento' : 'Vencimiento (opcional)',
                      Icons.event_rounded)
                  .copyWith(
                errorText: days != null && days < 0 ? 'Está vencido' : null,
                helperText: days != null && days >= 0 && days <= 30
                    ? 'Vence en $days días'
                    : null,
              ),
              child: Text(date == null
                  ? 'Elige la fecha'
                  : '${date.day.toString().padLeft(2, '0')}/'
                      '${date.month.toString().padLeft(2, '0')}/${date.year}'),
            ),
          ),
        ...extra,
        if (face != null) ...[
          const DriverStepHeading('Tu foto de perfil', text: driverFacePhotoText),
          _tile(face, photoSize: 112),
        ],
      ],
    );
  }
}
