import 'package:flutter/material.dart';

import 'design/express_tokens.dart';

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

/// «¿Cómo quieres usar Express?»: dos tarjetas grandes.
class ModeChooserPage extends StatefulWidget {
  final VoidCallback onPassenger;
  final Future<void> Function() onDriver;
  // 'passenger' o 'driver' cuando se abre desde «Cambiar de modo».
  final String? currentMode;

  const ModeChooserPage({
    super.key,
    this.currentMode,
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
    return Theme(
      data: ExpressTheme.light(),
      child: Scaffold(
        backgroundColor: ExpressColors.ground,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(ExpressSpace.xxl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('¿Cómo quieres usar Express?',
                        textAlign: TextAlign.center,
                        style: ExpressType.title),
                    const SizedBox(height: ExpressSpace.xxl),
                    _ModeCard(
                      key: const ValueKey('mode-passenger'),
                      emoji: '🧍',
                      icon: Icons.local_taxi_rounded,
                      title: 'Pasajero',
                      subtitle:
                          'Pide viajes, envíos y pedidos a domicilio',
                      current: widget.currentMode == 'passenger',
                      color: ExpressColors.blue,
                      ink: ExpressColors.blueInk,
                      onTap: _busy ? null : _passenger,
                    ),
                    const SizedBox(height: ExpressSpace.lg),
                    _ModeCard(
                      key: const ValueKey('mode-driver'),
                      emoji: '🛵',
                      icon: Icons.two_wheeler_rounded,
                      title: 'Conductor',
                      subtitle: 'Regístrate para conducir con Express',
                      current: widget.currentMode == 'driver',
                      color: ExpressColors.mint,
                      ink: ExpressColors.mintInk,
                      onTap: _busy ? null : _driver,
                    ),
                    const SizedBox(height: ExpressSpace.xxl),
                    Text(
                      'Puedes cambiar de modo cuando quieras desde tu perfil',
                      textAlign: TextAlign.center,
                      style: ExpressType.caption,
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
  final String emoji;
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final Color ink;
  final VoidCallback? onTap;
  final bool current;

  const _ModeCard({
    super.key,
    required this.emoji,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.ink,
    required this.onTap,
    this.current = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ExpressColors.card,
      borderRadius: BorderRadius.circular(ExpressRadii.sheet),
      child: InkWell(
        borderRadius: BorderRadius.circular(ExpressRadii.sheet),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(ExpressSpace.xl),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(ExpressRadii.sheet),
            border: Border.all(color: ExpressColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 72,
                height: 72,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: ink,
                  borderRadius: BorderRadius.circular(ExpressRadii.card),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Text(emoji, style: const TextStyle(fontSize: 34)),
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: Icon(icon, size: 18, color: color),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: ExpressSpace.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: ExpressType.heading),
                    if (current)
                      Text('Modo actual',
                          style: ExpressType.caption.copyWith(color: color)),
                    const SizedBox(height: ExpressSpace.xs),
                    Text(subtitle, style: ExpressType.body),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: color),
            ],
          ),
        ),
      ),
    );
  }
}
