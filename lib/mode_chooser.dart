import 'package:flutter/material.dart';

import 'design/express_tokens.dart';
import 'design/passenger_palette.dart';

/// La cuenta trae la columna `mode_chosen_at` y está vacía (usuario nuevo).
/// Sin la columna (migración sin aplicar o caché vieja) nunca se muestra.
bool modeChooserCandidate(Map<String, dynamic> account) =>
    account.containsKey('mode_chosen_at') && account['mode_chosen_at'] == null;

/// Regla de cuándo mostrar la pantalla: solo usuarios nuevos sin modo elegido
/// y que no sean ya conductores.
bool shouldShowModeChooser(
  Map<String, dynamic> account, {
  required bool hasDriverProfile,
}) {
  if (!modeChooserCandidate(account)) return false;
  if (hasDriverProfile) return false;
  if (account['active_mode']?.toString() == 'driver') return false;
  return true;
}

/// Texto de la tarjeta Conductor.
String modeChooserDriverText(bool isDriver, String? currentMode) =>
    (isDriver || currentMode == 'driver')
    ? 'Entra a conducir con Express'
    : 'Regístrate para conducir con Express';

/// «¿Cómo quieres usar Express?»: dos tarjetas grandes.
class ModeChooserPage extends StatefulWidget {
  final VoidCallback onPassenger;
  final Future<void> Function() onDriver;
  // 'passenger' o 'driver' cuando se abre desde «Cambiar de modo».
  final String? currentMode;
  // Ya es conductor: el texto dice «Entra a conducir».
  final bool isDriver;

  const ModeChooserPage({
    super.key,
    this.currentMode,
    this.isDriver = false,
    required this.onPassenger,
    required this.onDriver,
  });

  @override
  State<ModeChooserPage> createState() => _ModeChooserPageState();
}

class _ModeChooserPageState extends State<ModeChooserPage> {
  bool _busy = false;

  void _passenger() {
    if (_busy) return;
    setState(() => _busy = true);
    widget.onPassenger();
  }

  Future<void> _driver() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onDriver();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fromProfile = widget.currentMode != null;
    final driverText = modeChooserDriverText(
      widget.isDriver,
      widget.currentMode,
    );
    return Theme(
      data: ExpressTheme.light(),
      child: Scaffold(
        backgroundColor: PassengerPalette.blue,
        body: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          ExpressSpace.xl,
                          ExpressSpace.md,
                          ExpressSpace.xl,
                          56,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (fromProfile)
                                  IconButton(
                                    tooltip: 'Volver',
                                    padding: EdgeInsets.zero,
                                    alignment: Alignment.centerLeft,
                                    constraints: const BoxConstraints(
                                      minWidth: 40,
                                      minHeight: 40,
                                    ),
                                    icon: const Icon(
                                      Icons.arrow_back_rounded,
                                      color: Colors.white,
                                    ),
                                    onPressed: () =>
                                        Navigator.of(context).maybePop(),
                                  ),
                                const Text(
                                  'EXPRESS',
                                  style: TextStyle(
                                    color: PassengerPalette.blueLight,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 2,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: ExpressSpace.md),
                            const Text(
                              '¿Cómo quieres usar Express?',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: ExpressSpace.sm),
                            const Text(
                              'Puedes cambiar de modo cuando quieras desde tu perfil.',
                              style: TextStyle(
                                color: PassengerPalette.blueLight,
                                fontSize: 14,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: Transform.translate(
                        offset: const Offset(0, -32),
                        child: Container(
                          width: double.infinity,
                          decoration: const BoxDecoration(
                            color: PassengerPalette.gray,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(32),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              ExpressSpace.xl,
                              ExpressSpace.xxl,
                              ExpressSpace.xl,
                              64,
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 480,
                                ),
                                child: Column(
                                  children: [
                                    _ModeCard(
                                      key: const ValueKey('mode-passenger'),
                                      asset: 'assets/modo/modo_pasajero.png',
                                      label: 'Pasajero',
                                      subtitle:
                                          'Pide viajes, envíos y pedidos a domicilio',
                                      current:
                                          widget.currentMode == 'passenger',
                                      onTap: _busy ? null : _passenger,
                                    ),
                                    const SizedBox(height: ExpressSpace.lg),
                                    _ModeCard(
                                      key: const ValueKey('mode-driver'),
                                      asset: 'assets/modo/modo_conductor.png',
                                      label: 'Conductor',
                                      subtitle: driverText,
                                      current: widget.currentMode == 'driver',
                                      onTap: _busy ? null : _driver,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final String asset;
  final String label;
  final String subtitle;
  final bool current;
  final VoidCallback? onTap;

  const _ModeCard({
    super.key,
    required this.asset,
    required this.label,
    required this.subtitle,
    required this.current,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      button: true,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: current ? PassengerPalette.blue : Colors.transparent,
            width: 2,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A111827),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(ExpressSpace.md),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Image.asset(
                      asset,
                      width: 140,
                      height: 140,
                      errorBuilder: (_, __, ___) =>
                          const SizedBox(width: 140, height: 140),
                    ),
                  ),
                  const SizedBox(width: ExpressSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (current)
                          Container(
                            margin: const EdgeInsets.only(
                              bottom: ExpressSpace.sm,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: PassengerPalette.blueLight,
                              borderRadius: BorderRadius.circular(
                                ExpressRadii.pill,
                              ),
                            ),
                            child: const Text(
                              'Modo actual',
                              style: TextStyle(
                                color: PassengerPalette.blue,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            color: PassengerPalette.ink,
                            fontSize: 15,
                            height: 1.35,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: PassengerPalette.blue,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
