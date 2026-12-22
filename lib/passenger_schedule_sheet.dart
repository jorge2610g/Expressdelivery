import 'package:flutter/material.dart';

import 'design/passenger_palette.dart';

/// Anticipación mínima y máxima de un viaje programado (las de siempre).
const Duration passengerScheduleMinLead = Duration(minutes: 15);
const Duration passengerScheduleMaxLead = Duration(days: 90);

/// Próximas medias horas que cumplen la anticipación mínima.
List<DateTime> passengerScheduleSlots(DateTime now, {int count = 3}) {
  final earliest = now.add(passengerScheduleMinLead);
  var slot = DateTime(
    earliest.year,
    earliest.month,
    earliest.day,
    earliest.hour,
    earliest.minute < 30 ? 30 : 60,
  );
  final out = <DateTime>[];
  while (out.length < count) {
    out.add(slot);
    slot = DateTime(
        slot.year, slot.month, slot.day, slot.hour, slot.minute + 30);
  }
  return out;
}

String _two(int value) => value.toString().padLeft(2, '0');

/// «Hoy 18:00», «Mañana 07:30» o «23/12 07:30».
String passengerScheduleShortLabel(DateTime? when, {DateTime? now}) {
  if (when == null) return 'Ahora';
  final today = now ?? DateTime.now();
  final days = DateTime.utc(when.year, when.month, when.day)
      .difference(DateTime.utc(today.year, today.month, today.day))
      .inDays;
  final time = '${_two(when.hour)}:${_two(when.minute)}';
  return switch (days) {
    0 => 'Hoy $time',
    1 => 'Mañana $time',
    _ => '${_two(when.day)}/${_two(when.month)} $time',
  };
}

/// «21/12/2026 · 19:30».
String passengerScheduleFullLabel(DateTime? when) => when == null
    ? 'Ahora'
    : '${_two(when.day)}/${_two(when.month)}/${when.year} · '
        '${_two(when.hour)}:${_two(when.minute)}';

/// Lo elegido en la hoja; null al cerrarla sin elegir.
class PassengerScheduleChoice {
  /// null = «Ahora».
  final DateTime? when;
  const PassengerScheduleChoice(this.when);
}

Future<PassengerScheduleChoice?> _pickOtherTime(
  BuildContext context,
  DateTime? selected,
) async {
  final now = DateTime.now();
  final initial = selected ?? now.add(const Duration(hours: 1));
  final date = await showDatePicker(
    context: context,
    firstDate: now,
    lastDate: now.add(passengerScheduleMaxLead),
    initialDate: initial.isBefore(now) ? now : initial,
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial),
  );
  if (time == null || !context.mounted) return null;
  final when =
      DateTime(date.year, date.month, date.day, time.hour, time.minute);
  if (when.isBefore(DateTime.now().add(passengerScheduleMinLead))) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text(
          'Programa el viaje con al menos 15 minutos de anticipación.'),
    ));
    return null;
  }
  return PassengerScheduleChoice(when);
}

/// Hoja de cuándo. [fromRoute] = la de «Tu ruta» («Ahora» / «Programar
/// viaje»); si no, la del inicio («¿Cuándo lo necesitas?»).
Future<PassengerScheduleChoice?> showPassengerScheduleSheet(
  BuildContext context, {
  required DateTime? selected,
  bool fromRoute = false,
}) async {
  final result = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    barrierColor: const Color(0x59111827),
    backgroundColor: PassengerPalette.surface(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _ScheduleSheet(selected: selected, fromRoute: fromRoute),
  );
  if (result is PassengerScheduleChoice) return result;
  if (result == null || !context.mounted) return null;
  return _pickOtherTime(context, selected);
}

class _ScheduleSheet extends StatefulWidget {
  final DateTime? selected;
  final bool fromRoute;
  const _ScheduleSheet({required this.selected, required this.fromRoute});

  @override
  State<_ScheduleSheet> createState() => _ScheduleSheetState();
}

class _ScheduleSheetState extends State<_ScheduleSheet> {
  late bool _program = widget.fromRoute && widget.selected != null;
  late final DateTime _now = DateTime.now();

  void _choose(DateTime? when) =>
      Navigator.pop(context, PassengerScheduleChoice(when));

  Widget _option(String label, bool on, VoidCallback onTap) => Semantics(
        selected: on,
        button: true,
        child: Material(
          color: on
              ? PassengerPalette.accentSoft(context)
              : PassengerPalette.surface(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              width: 2,
              color: on
                  ? PassengerPalette.accent(context)
                  : PassengerPalette.border(context),
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: PassengerPalette.text(context),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _row(IconData icon, String label, bool on, VoidCallback onTap) =>
      InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            children: [
              Icon(icon, color: PassengerPalette.accent(context), size: 24),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: PassengerPalette.text(context),
                  ),
                ),
              ),
              if (on)
                Icon(Icons.check_circle_rounded,
                    color: PassengerPalette.accent(context), size: 22),
            ],
          ),
        ),
      );

  Widget _slot(String label, bool on, VoidCallback onTap) => OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(46),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          foregroundColor: PassengerPalette.text(context),
          backgroundColor: on ? PassengerPalette.accentSoft(context) : null,
          side: BorderSide(
            color: on
                ? PassengerPalette.accent(context)
                : PassengerPalette.isDark(context)
                    ? PassengerPalette.border(context)
                    : PassengerPalette.fieldLine,
          ),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle:
              const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      );

  Widget _homeOptions() {
    final slots = passengerScheduleSlots(_now);
    final selected = widget.selected;
    final other = selected != null && !slots.contains(selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '¿Cuándo lo necesitas?',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: PassengerPalette.text(context),
          ),
        ),
        const SizedBox(height: 12),
        _option('Ahora', selected == null, () => _choose(null)),
        for (final slot in slots) ...[
          const SizedBox(height: 12),
          _option(passengerScheduleShortLabel(slot, now: _now),
              slot == selected, () => _choose(slot)),
        ],
        const SizedBox(height: 12),
        _option(
          other
              ? passengerScheduleShortLabel(selected, now: _now)
              : 'Otra fecha u hora',
          other,
          () => Navigator.pop(context, 'other'),
        ),
      ],
    );
  }

  Widget _routeOptions() {
    final slots = passengerScheduleSlots(_now, count: 5);
    final cells = [
      for (final slot in slots)
        _slot(passengerScheduleShortLabel(slot, now: _now),
            slot == widget.selected, () => _choose(slot)),
      _slot('Otra fecha u hora', false, () => Navigator.pop(context, 'other')),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _row(Icons.flash_on_rounded, 'Ahora', widget.selected == null,
            () => _choose(null)),
        _row(Icons.event_rounded, 'Programar viaje', widget.selected != null,
            () => setState(() => _program = true)),
        if (_program) ...[
          const SizedBox(height: 6),
          Text(
            'Programa el viaje con al menos 15 minutos de anticipación.',
            style: TextStyle(
                fontSize: 13, color: PassengerPalette.muted(context)),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < cells.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: cells[i]),
                const SizedBox(width: 8),
                Expanded(child: cells[i + 1]),
              ],
            ),
          ],
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                button: true,
                label: 'Cerrar horarios',
                child: InkWell(
                  onTap: () => Navigator.pop(context),
                  child: SizedBox(
                    width: double.infinity,
                    height: 34,
                    child: Center(
                      child: Container(
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(
                          color: PassengerPalette.isDark(context)
                              ? PassengerPalette.border(context)
                              : PassengerPalette.fieldLine,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              widget.fromRoute ? _routeOptions() : _homeOptions(),
            ],
          ),
        ),
      );
}
