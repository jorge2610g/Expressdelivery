import 'package:flutter/material.dart';

import 'design/passenger_palette.dart';
import 'driver_document_cards.dart';
import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';
import 'driver_photo_reupload_banner.dart' show DriverPhotoRequest;

String _s(Object? value) => value?.toString().trim() ?? '';

/// «Licencia…» y «Cédula…» piden «actualízala»; «Carnet…», «actualízalo».
bool _feminine(Map<String, dynamic> notice) =>
    RegExp('^(licencia|cédula|cedula)', caseSensitive: false)
        .hasMatch(_s(notice['label']));

Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

List<Map<String, dynamic>> _list(Object? value) => [
      for (final row in value is List ? value : const [])
        if (row is Map) Map<String, dynamic>.from(row),
    ];

/// El carnet: tiene su propia fila, aparte de lo que pide la zona.
bool isDriverIdentityRequirement(Map<String, dynamic> requirement) {
  // Los documentos guardados traen document_type, no code/label del catálogo.
  final text = [
    requirement['code'],
    requirement['label'],
    requirement['document_type'],
  ].map((v) => _s(v).toLowerCase());
  const tokens = [
    'identity',
    'national_id',
    'id_card',
    'carnet',
    'cedula',
    'cédula',
    'documento de identidad',
  ];
  return text.any((value) => tokens.any(value.contains));
}

/// Estado del carnet y, si hay, qué fotos se rechazaron.
(DriverDocState, List<String>) driverIdentityState({
  required List<Map<String, dynamic>> documents,
  required Map<String, dynamic> reviewParts,
  required String profilePhotoPath,
}) {
  final manual = documents
      .where((row) =>
          isDriverIdentityRequirement(row) &&
          _s(row['verification_method']).toLowerCase() == 'manual')
      .toList();
  if (manual.isEmpty) return (DriverDocState.missing, const []);
  String part(String slot) =>
      _s(_map(reviewParts[slot])['status']).toLowerCase();
  // La foto de perfil y la fotografía facial son la misma foto.
  final face = driverFaceReviewState(
    selfieStatus: part('selfie').isEmpty ? 'pending' : part('selfie'),
    profilePart: reviewParts['profile'],
    currentProfilePath: profilePhotoPath,
  );
  final rejected = [
    if (part('front') == 'rejected')
      driverNumberFix(reviewParts['front']) ? 'número' : 'frente',
    if (part('back') == 'rejected') 'reverso',
    if (face == DriverDocState.rejected) 'foto de perfil',
  ];
  if (rejected.isNotEmpty) return (DriverDocState.rejected, rejected);
  final verified =
      _s(manual.first['status']).toLowerCase() == 'verified' &&
          (reviewParts.isEmpty ||
              (part('front') == 'approved' &&
                  part('back') == 'approved' &&
                  face == DriverDocState.approved));
  return (
    verified ? DriverDocState.approved : DriverDocState.pending,
    const []
  );
}

/// Estado del carnet con los datos de «Vehículo y documentos». Si la foto de
/// perfil se pide aparte (tiene su propia fila), no marca rechazado el carnet.
(DriverDocState, List<String>) driverIdentityStateOf(Map<String, dynamic> data) {
  final parts = _map(_map(data['manual_kyc'])['review_parts']);
  final asked = (data['photo_requests'] as List<DriverPhotoRequest>? ?? const [])
      .any((photo) => photo.kind == 'profile');
  if (asked && _s(_map(parts['selfie'])['status']).toLowerCase() != 'rejected') {
    parts.remove('profile');
  }
  return driverIdentityState(
    documents: _list(_map(data['state'])['documents']),
    reviewParts: parts,
    profilePhotoPath: _s(data['profile_photo_path']),
  );
}

/// Una fila por cada documento que pide la zona, con su nombre real.
/// [documentsByRequirement] usa el id del requisito como llave.
class DriverZoneDocumentRows extends StatelessWidget {
  final List<Map<String, dynamic>> requirements;
  final Map<String, Map<String, dynamic>> documentsByRequirement;
  final List<Map<String, dynamic>> notices;
  final void Function(Map<String, dynamic> requirement) onOpen;
  final List<Widget> before;
  final List<Widget> after;
  const DriverZoneDocumentRows({
    super.key,
    required this.requirements,
    required this.documentsByRequirement,
    required this.onOpen,
    this.notices = const [],
    this.before = const [],
    this.after = const [],
  });

  static IconData _icon(String text) {
    final t = text.toLowerCase();
    if (t.contains('licen')) return Icons.assignment_ind_rounded;
    if (t.contains('soa') || t.contains('segur') || t.contains('insurance')) {
      return Icons.health_and_safety_rounded;
    }
    return Icons.description_rounded;
  }

  Widget _row(Map<String, dynamic> requirement) {
    final id = _s(requirement['id']);
    final doc = documentsByRequirement[id];
    final state = driverRequirementState(doc);
    final label = _s(requirement['label']);
    final notice =
        notices.where((n) => _s(n['requirement_id']) == id).firstOrNull;
    final expires = DateTime.tryParse(
        _s(notice?['expires_at'] ?? doc?['expires_at']))?.toLocal();
    // expires_at es el inicio del día siguiente al último día válido.
    final last = expires?.subtract(const Duration(microseconds: 1));
    final date = last == null
        ? ''
        : '${'${last.day}'.padLeft(2, '0')}/'
            '${'${last.month}'.padLeft(2, '0')}/${last.year}';
    final front = _map(doc?['review_parts'])['front'];
    final number = driverNumberFix(front);
    final reason =
        _s(number ? (front as Map)['reason'] : doc?['rejection_reason']);
    final expired = notice?['expired'] == true;
    final (chip, tone) = switch (state) {
      DriverDocState.missing => ('Subir', DriverTone.blue),
      DriverDocState.rejected => (
          number ? 'Corregir' : 'Subir de nuevo',
          DriverTone.bad
        ),
      DriverDocState.pending => ('En revisión', DriverTone.wait),
      DriverDocState.approved => expired
          ? ('Vencido', DriverTone.bad)
          : notice != null
              ? ('Por vencer', DriverTone.wait)
              : ('Aprobado', DriverTone.ok),
    };
    final description = _s(requirement['description']);
    final text = state == DriverDocState.rejected && reason.isNotEmpty
        ? (number ? reason : 'Rechazado: $reason')
        : state == DriverDocState.missing || date.isEmpty
            ? description
            : expired
                ? 'Venció el $date'
                : 'Vence el $date';
    return DriverRow(
      key: ValueKey('zone-doc-$id'),
      icon: _icon('${requirement['code']} $label'),
      title: label.isEmpty ? 'Documento' : label,
      subtitle: text.isEmpty ? null : text,
      chip: chip,
      chipTone: tone,
      chevron: true,
      onTap: () => onOpen(requirement),
    );
  }

  @override
  Widget build(BuildContext context) => DriverSheetCard(
        children: [...before, for (final r in requirements) _row(r), ...after],
      );
}

/// Algo que el conductor tiene que corregir: qué es, el motivo y el botón que lleva a hacerlo.
class DriverFixCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String status;
  final String reason;
  final String action;
  final VoidCallback? onTap;
  const DriverFixCard({
    super.key,
    required this.icon,
    required this.title,
    required this.status,
    required this.reason,
    required this.action,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = driverToneColors(context, DriverTone.bad);
    final text = PassengerPalette.text(context);
    return DriverSheetCard(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                CircleAvatar(
                  radius: 21,
                  backgroundColor: bg,
                  child: Icon(icon, size: 22, color: fg),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: TextStyle(
                              color: text,
                              fontSize: 16,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(status,
                          style: TextStyle(
                              color: fg,
                              fontSize: 13,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ]),
              if (reason.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  decoration: BoxDecoration(
                    color: driverToneColors(context, DriverTone.off).$1,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(reason,
                      style: TextStyle(color: text, fontSize: 14, height: 1.4)),
                ),
              ],
              const SizedBox(height: 12),
              DriverSheetButton(label: action, onPressed: onTap),
            ],
          ),
        ),
      ],
    );
  }
}

/// «Frente y reverso» y el motivo; si cada parte tiene el suyo, una línea por parte.
String _identityReason(Map<String, dynamic> parts, List<String> rejected) {
  String reason(String part) => _s(_map(switch (part) {
        'frente' || 'número' => parts['front'],
        'reverso' => parts['back'],
        _ => _s(_map(parts['selfie'])['status']).toLowerCase() == 'rejected'
            ? parts['selfie']
            : parts['profile'],
      })['reason']);
  final all = {for (final part in rejected) reason(part)}..remove('');
  if (all.length < 2) return all.isEmpty ? '' : all.first;
  return [
    for (final part in rejected)
      if (reason(part).isNotEmpty)
        '${part[0].toUpperCase()}${part.substring(1)}: ${reason(part)}',
  ].join('\n');
}

/// Contenido de «Vehículo y documentos» con los datos ya cargados.
List<Widget> driverDocumentsContent(
  Map<String, dynamic> data, {
  required void Function(String section, {int step, String? requirementId})
      onOpen,
  void Function(DriverPhotoRequest photo)? onPhoto,
}) {
  final state = _map(data['state']);
  final profile = _map(state['profile']);
  final vehicle = _map(state['vehicle']);
  final documents = _list(state['documents']);
  final requirements =
      _list(_map(data['catalog'])['document_requirements']);
  final notices = _list(data['expiry_notices']);
  final (identity, rejected) = driverIdentityStateOf(data);

  // Fotos pedidas otra vez que no salen en ninguna otra fila (perfil y vehículo).
  final photos = [
    for (final photo in data['photo_requests'] as List<DriverPhotoRequest>? ??
        const <DriverPhotoRequest>[])
      if (photo.kind == 'vehicle' ||
          (photo.kind == 'profile' && !rejected.contains('foto de perfil')))
        photo,
  ];
  final brand = _s(vehicle['brand']);
  final model = _s(vehicle['model']);
  final plate = _s(vehicle['plate']);
  final hasVehicle =
      brand.isNotEmpty || model.isNotEmpty || plate.isNotEmpty;
  final vehicleComplete =
      brand.isNotEmpty && model.isNotEmpty && plate.isNotEmpty;
  final vehicleText = hasVehicle
      ? [
          [brand, model].where((e) => e.isNotEmpty).join(' '),
          if (plate.isNotEmpty) 'Placa $plate',
          _s(vehicle['color']),
          _s(vehicle['year']),
        ].where((e) => e.isNotEmpty).join(' · ')
      : 'No tenemos datos de tu vehículo.';
  final moto =
      const {'motorcycle', 'moto'}.contains(_s(vehicle['vehicle_type']));
  final country = _s(profile['country_code']).toUpperCase();
  final zone = [
    _s(profile['city']),
    switch (country) { 'CL' => 'Chile', 'BO' => 'Bolivia', 'PA' => 'Panamá', _ => country },
  ].where((e) => e.isNotEmpty).join(' · ');

  final zoneRequirements = [
    for (final r in requirements)
      if (!isDriverIdentityRequirement(r)) r,
  ];
  final byRequirement = {
    for (final row in documents)
      if (_s(row['requirement_id']).isNotEmpty) _s(row['requirement_id']): row,
  };
  bool bad(Map<String, dynamic> r) =>
      driverRequirementState(byRequirement[_s(r['id'])]) == DriverDocState.rejected;
  final numberOnly = rejected.length == 1 && rejected.first == 'número';
  final fixes = <Widget>[
    for (final photo in photos)
      DriverFixCard(
        key: ValueKey('photo-request-${photo.kind}'),
        icon: photo.kind == 'profile'
            ? Icons.face_rounded
            : Icons.two_wheeler_rounded,
        title: photo.label,
        status: 'Rechazado',
        reason: photo.reason.isEmpty ? 'Necesitamos otra foto.' : photo.reason,
        action: 'Tomar otra foto',
        onTap: () => onPhoto?.call(photo),
      ),
    if (identity == DriverDocState.rejected)
      DriverFixCard(
        key: const ValueKey('identity-card'),
        icon: Icons.badge_rounded,
        title: 'Documento de identidad',
        status: 'Rechazado: ${rejected.join(', ')}',
        reason: numberOnly
            ? 'El número no coincide con el del carnet. Escríbelo de nuevo.'
            : _identityReason(
                _map(_map(data['manual_kyc'])['review_parts']), rejected),
        action: numberOnly ? 'Corregir el número' : 'Corregir',
        onTap: () => onOpen('identity', step: 1),
      ),
    for (final r in zoneRequirements)
      if (bad(r))
        () {
          final doc = byRequirement[_s(r['id'])]!;
          final front = _map(doc['review_parts'])['front'];
          final number = driverNumberFix(front);
          return DriverFixCard(
            key: ValueKey('zone-doc-${_s(r['id'])}'),
            icon: DriverZoneDocumentRows._icon('${r['code']} ${r['label']}'),
            title: _s(r['label']).isEmpty ? 'Documento' : _s(r['label']),
            status: number ? 'Rechazado: número' : 'Rechazado',
            reason: _s(number ? (front as Map)['reason'] : doc['rejection_reason']),
            action: number ? 'Corregir el número' : 'Subir de nuevo',
            onTap: () => onOpen('documents', step: 3, requirementId: _s(r['id'])),
          );
        }(),
  ];
  final allApproved = fixes.isEmpty &&
      notices.isEmpty &&
      vehicleComplete &&
      identity == DriverDocState.approved &&
      _s(profile['approval_status']).toLowerCase() == 'approved' &&
      zoneRequirements.every((r) =>
          r['required'] == false ||
          driverRequirementState(byRequirement[_s(r['id'])]) ==
              DriverDocState.approved);

  return [
    if (fixes.isNotEmpty)
      DriverBanner(
        tone: DriverTone.bad,
        icon: Icons.error_rounded,
        title: fixes.length == 1
            ? 'Tienes 1 cosa por corregir'
            : 'Tienes ${fixes.length} cosas por corregir',
        text: 'Corrige solo eso. Lo que ya está aprobado no se vuelve a subir.',
      ),
    for (final notice in notices)
      notice['expired'] == true
          ? DriverBanner(
              tone: DriverTone.bad,
              icon: Icons.error_outline_rounded,
              title: 'Documento vencido',
              text: '${_s(notice['label'])}: ${_feminine(notice) ? 'actualízala' : 'actualízalo'} para volver a recibir '
                  'viajes.',
            )
          : DriverBanner(
              tone: DriverTone.wait,
              icon: Icons.event_busy_rounded,
              title: 'Tu documento se vencerá pronto',
              text: '${_s(notice['label'])}: faltan ${notice['days_left']} '
                  'días. Puedes ${_feminine(notice) ? 'renovarla' : 'renovarlo'} en esta pantalla.',
            ),
    if (fixes.isEmpty &&
        _s(profile['approval_status']).toLowerCase() == 'pending' &&
        _s(profile['onboarding_completed_at']).isNotEmpty)
      const DriverBanner(
        tone: DriverTone.blue,
        icon: Icons.hourglass_top_rounded,
        title: 'Tus documentos siguen en revisión',
        text: 'Puedes consultar el estado de cada documento aquí. Express te '
            'avisará si alguno necesita corrección.',
      ),
    if (allApproved)
      const DriverBanner(
        tone: DriverTone.ok,
        icon: Icons.verified_rounded,
        title: 'Todo está aprobado',
        text: 'No tienes que hacer nada.',
      ),
    if (fixes.isNotEmpty) ...[const DriverHeading('Por corregir'), ...fixes],
    const DriverHeading('Tus datos'),
    DriverZoneDocumentRows(
      requirements: [for (final r in zoneRequirements) if (!bad(r)) r],
      documentsByRequirement: byRequirement,
      notices: notices,
      onOpen: (r) =>
          onOpen('documents', step: 3, requirementId: _s(r['id'])),
      before: [
        if (identity != DriverDocState.rejected)
          DriverRow(
            key: const ValueKey('identity-card'),
            icon: Icons.badge_rounded,
            title: 'Documento de identidad',
            subtitle: photos.any((photo) => photo.kind == 'profile')
                ? 'Frente y reverso'
                : 'Frente, reverso y foto de perfil',
            chip: switch (identity) {
              DriverDocState.missing => 'Subir',
              DriverDocState.approved => 'Aprobado',
              _ => 'En revisión',
            },
            chipTone: switch (identity) {
              DriverDocState.missing => DriverTone.blue,
              DriverDocState.approved => DriverTone.ok,
              _ => DriverTone.wait,
            },
            chevron: true,
            onTap: () => onOpen('identity', step: 1),
          ),
        DriverRow(
          key: const ValueKey('vehicle-card'),
          icon: moto ? Icons.two_wheeler_rounded : Icons.directions_car_rounded,
          title: 'Datos del vehículo',
          subtitle: vehicleText,
          chip: vehicleComplete
              ? 'Registrado'
              : hasVehicle
                  ? 'Completar'
                  : 'Rellenar',
          chipTone: vehicleComplete ? DriverTone.ok : DriverTone.blue,
          chevron: true,
          onTap: () => onOpen('vehicle', step: 2),
        ),
      ],
      after: [
        DriverRow(
          key: const ValueKey('zone-card'),
          icon: Icons.public_rounded,
          title: 'País y zona',
          subtitle: zone.isEmpty
              ? 'Selecciona el país y la zona donde trabajarás.'
              : '$zone. Cambiarla requiere revisión.',
          chevron: true,
          onTap: () => onOpen('location'),
        ),
      ],
    ),
  ];
}
