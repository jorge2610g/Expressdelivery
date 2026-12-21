import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'design/express_tokens.dart';

/// Resultado de la hoja «Cuándo»: `when == null` significa «Ahora».
class PassengerScheduleChoice {
  final DateTime? when;
  const PassengerScheduleChoice(this.when);
}

/// Anticipación mínima para programar un viaje.
const Duration kMinScheduleLead = Duration(minutes: 15);

/// ¿La fecha elegida cumple la anticipación mínima?
bool scheduleLeadIsValid(DateTime selected, DateTime now) =>
    !selected.isBefore(now.add(kMinScheduleLead));

/// Hoja única «Cuándo»: Ahora o Programar con fecha y hora en la misma hoja
/// (antes eran tres pasos: hoja, selector de fecha y selector de hora).
Future<PassengerScheduleChoice?> showPassengerScheduleSheet(
  BuildContext context, {
  DateTime? current,
}) {
  return showModalBottomSheet<PassengerScheduleChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => PassengerScheduleSheet(current: current),
  );
}

class PassengerScheduleSheet extends StatefulWidget {
  final DateTime? current;
  final DateTime Function() clock;

  const PassengerScheduleSheet({
    super.key,
    this.current,
    this.clock = DateTime.now,
  });

  @override
  State<PassengerScheduleSheet> createState() => _PassengerScheduleSheetState();
}

class _PassengerScheduleSheetState extends State<PassengerScheduleSheet> {
  late bool later = widget.current != null;
  late final DateTime opened = _minute(widget.clock());
  late DateTime selected = _initial();

  static DateTime _minute(DateTime v) =>
      DateTime(v.year, v.month, v.day, v.hour, v.minute);

  DateTime _initial() {
    final wanted =
        widget.current ?? opened.add(const Duration(hours: 1));
    return wanted.isBefore(opened) ? opened.add(const Duration(hours: 1)) : wanted;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final valid = scheduleLeadIsValid(selected, widget.clock());
    Widget choice(String key, String label, IconData icon, bool on,
        VoidCallback onTap) {
      return Expanded(
        child: Material(
          color: on ? ExpressColors.blue : ExpressColors.control,
          borderRadius: BorderRadius.circular(ExpressRadii.button),
          child: InkWell(
            key: ValueKey(key),
            borderRadius: BorderRadius.circular(ExpressRadii.button),
            onTap: onTap,
            child: SizedBox(
              height: ExpressSpace.touch,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon,
                      size: 18,
                      color: on ? Colors.white : ExpressColors.text),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      color: on ? Colors.white : ExpressColors.text,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cuándo',
              style: TextStyle(
                color: scheme.onSurface,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                choice('schedule-now', 'Ahora', Icons.flash_on_rounded, !later,
                    () => setState(() => later = false)),
                const SizedBox(width: 8),
                choice('schedule-later', 'Programar', Icons.event_outlined,
                    later, () => setState(() => later = true)),
              ],
            ),
            if (later) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 180,
                child: CupertinoTheme(
                  data: CupertinoThemeData(
                    brightness: Theme.of(context).brightness,
                    textTheme: CupertinoTextThemeData(
                      dateTimePickerTextStyle: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  child: CupertinoDatePicker(
                    key: const ValueKey('schedule-picker'),
                    mode: CupertinoDatePickerMode.dateAndTime,
                    use24hFormat: true,
                    initialDateTime: selected,
                    minimumDate: opened,
                    maximumDate: opened.add(const Duration(days: 90)),
                    onDateTimeChanged: (value) =>
                        setState(() => selected = value),
                  ),
                ),
              ),
              if (!valid)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    'Programa el viaje con al menos 15 minutos de anticipación.',
                    key: ValueKey('schedule-lead-error'),
                    style: TextStyle(
                      color: ExpressColors.danger,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                key: const ValueKey('schedule-done'),
                onPressed: later && !valid
                    ? null
                    : () => Navigator.pop(
                          context,
                          PassengerScheduleChoice(later ? selected : null),
                        ),
                style: FilledButton.styleFrom(
                  backgroundColor: ExpressColors.blue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(ExpressRadii.button),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Listo'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
