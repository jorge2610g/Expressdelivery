import 'package:flutter/material.dart';

import 'driver_document_preview.dart';

import 'design/express_tokens.dart';
/// Estado visible de un documento del conductor.
enum DriverDocState { missing, pending, approved, rejected }

const Color _kApproved = ExpressColors.text;
const Color _kRejected = ExpressColors.danger;
const Color _kPending = ExpressColors.text;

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

Color driverDocStateColor(DriverDocState state, [Color? missing]) =>
    switch (state) {
      DriverDocState.missing => missing ?? ExpressColors.textSoft,
      DriverDocState.pending => _kPending,
      DriverDocState.approved => _kApproved,
      DriverDocState.rejected => _kRejected,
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

/// Acción de la tarjeta: Subir si falta, Subir de nuevo si se rechazó, Ver si ya
/// está enviado.
String driverDocActionLabel(DriverDocState state) => switch (state) {
      DriverDocState.missing => 'Subir',
      DriverDocState.rejected => 'Subir de nuevo',
      _ => 'Ver',
    };

/// Tarjeta de la lista «Vehículo y documentos».
class DriverSummaryCard extends StatelessWidget {
  const DriverSummaryCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.status,
    required this.statusColor,
    required this.actionLabel,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String status;
  final Color statusColor;
  final String actionLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 10, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: statusColor.withValues(alpha: .12),
              foregroundColor: statusColor,
              child: Icon(icon),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        height: 1.3,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.circle, size: 8, color: statusColor),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          status,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            TextButton(onPressed: onTap, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}

/// Una tarjeta por cada documento que pide la zona, con su nombre real.
/// [documentsByRequirement] usa el id del requisito como llave.
class DriverZoneDocumentCards extends StatelessWidget {
  const DriverZoneDocumentCards({
    super.key,
    required this.requirements,
    required this.documentsByRequirement,
    required this.onOpen,
  });

  final List<Map<String, dynamic>> requirements;
  final Map<String, Map<String, dynamic>> documentsByRequirement;
  final void Function(Map<String, dynamic> requirement) onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final requirement in requirements)
          Builder(builder: (context) {
            final doc = documentsByRequirement[_s(requirement['id'])];
            final state = driverRequirementState(doc);
            return DriverSummaryCard(
              key: ValueKey('zone-doc-${_s(requirement['id'])}'),
              icon: Icons.description_outlined,
              title: _s(requirement['label']).isEmpty
                  ? 'Documento'
                  : _s(requirement['label']),
              subtitle: _s(requirement['description']),
              status: driverDocStateLabel(state),
              statusColor: driverDocStateColor(state),
              actionLabel: driverDocActionLabel(state),
              onTap: () => onOpen(requirement),
            );
          }),
      ],
    );
  }
}

/// Fila de foto del formulario de un documento.
class DriverDocumentFormSlot {
  const DriverDocumentFormSlot({
    required this.slot,
    required this.label,
    required this.icon,
    required this.path,
    required this.statusLabel,
    required this.statusColor,
    required this.actionLabel,
    required this.primaryAction,
    this.reason,
    this.onAction,
    this.onView,
  });

  final String slot;
  final String label;
  final IconData icon;
  final String? path;
  final String statusLabel;
  final Color statusColor;
  final String actionLabel;
  final bool primaryAction;
  final String? reason;
  final VoidCallback? onAction;
  final VoidCallback? onView;
}

/// Formulario único de un documento: título, estado, número, vencimiento y
/// filas de fotos. Lo usan la cédula/carné, la licencia, el SOA y los demás.
class DriverDocumentForm extends StatelessWidget {
  const DriverDocumentForm({
    super.key,
    required this.title,
    required this.description,
    required this.required,
    required this.statusLabel,
    required this.statusColor,
    required this.icon,
    required this.slots,
    this.numberController,
    this.numberLabel = 'Número del documento',
    this.numberReadOnly = false,
    this.onNumberChanged,
    this.showExpiry = false,
    this.expiry,
    this.onPickExpiry,
    this.docReason,
    this.lockedNote,
    this.extra = const <Widget>[],
    this.borderColor,
    this.fillColor,
  });

  final String title;
  final String description;
  final bool required;
  final String statusLabel;
  final Color statusColor;
  final IconData icon;
  final List<DriverDocumentFormSlot> slots;
  final TextEditingController? numberController;
  final String numberLabel;
  final bool numberReadOnly;
  final ValueChanged<String>? onNumberChanged;
  final bool showExpiry;
  final DateTime? expiry;
  final VoidCallback? onPickExpiry;
  final String? docReason;
  final String? lockedNote;
  final List<Widget> extra;
  final Color? borderColor;
  final Color? fillColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final days = expiry == null
        ? null
        : DateTime(expiry!.year, expiry!.month, expiry!.day)
            .difference(DateTime(now.year, now.month, now.day))
            .inDays;
    final warning = days == null
        ? scheme.primary
        : days < 0
            ? _kRejected
            : days <= 30
                ? _kPending
                : _kApproved;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
            color: borderColor ??
                Theme.of(context).dividerColor.withValues(alpha: .55)),
        color: fillColor ?? scheme.surface,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: statusColor.withValues(alpha: .12),
                child: Icon(icon, color: statusColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (description.isNotEmpty)
                      Text(description,
                          style: TextStyle(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
              if (required) const Chip(label: Text('Obligatorio')),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.circle, size: 8, color: statusColor),
              const SizedBox(width: 6),
              Text(statusLabel,
                  style: TextStyle(
                      color: statusColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w700)),
            ],
          ),
          if (docReason != null && docReason!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('Motivo: $docReason',
                  style: TextStyle(
                      color: scheme.onErrorContainer,
                      fontSize: 12,
                      fontWeight: FontWeight.w700)),
            ),
          ],
          if (lockedNote != null) ...[
            const SizedBox(height: 8),
            Text(lockedNote!,
                style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.w700)),
          ],
          if (numberController != null) ...[
            const SizedBox(height: 12),
            TextField(
              key: const Key('document-number-field'),
              controller: numberController,
              readOnly: numberReadOnly,
              onChanged: numberReadOnly ? null : onNumberChanged,
              decoration: InputDecoration(
                labelText: numberLabel,
                helperText: numberReadOnly ? 'Aprobado · solo lectura' : null,
              ),
            ),
          ],
          ...extra,
          if (showExpiry) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('document-expiry-button'),
              onPressed: onPickExpiry,
              icon: Icon(days != null && days < 0
                  ? Icons.error_rounded
                  : Icons.event_available_outlined),
              label: Text(expiry == null
                  ? 'Seleccionar vencimiento'
                  : days! < 0
                      ? 'Vencido: ${expiry!.day}/${expiry!.month}/${expiry!.year}'
                      : days <= 30
                          ? 'Vence en $days días · ${expiry!.day}/${expiry!.month}/${expiry!.year}'
                          : 'Vence: ${expiry!.day}/${expiry!.month}/${expiry!.year}'),
              style: OutlinedButton.styleFrom(foregroundColor: warning),
            ),
          ],
          const SizedBox(height: 10),
          for (final s in slots)
            DriverDocumentSlotRow(
              key: ValueKey('slot-row-${s.slot}'),
              label: s.label,
              path: s.path,
              emptyIcon: s.icon,
              statusLabel: s.statusLabel,
              statusColor: s.statusColor,
              reason: s.reason,
              actionLabel: s.actionLabel,
              primaryAction: s.primaryAction,
              onAction: s.onAction,
              onView: s.onView,
            ),
        ],
      ),
    );
  }
}
