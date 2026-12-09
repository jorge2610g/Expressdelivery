import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

enum ExpressCallStyle { night, light, brand }

enum ExpressCallPhase { calling, incoming, active }

/// Pantalla de llamada propia de Express (maqueta jugable en Flutter).
class ExpressCallScreen extends StatelessWidget {
  const ExpressCallScreen({
    super.key,
    required this.style,
    required this.phase,
    required this.name,
    this.tripLabel = 'Envío en curso · Iquique',
    this.elapsed = '00:42',
    this.onHangUp,
    this.onAccept,
    this.onMute,
    this.onSpeaker,
    this.muted = false,
    this.speaker = false,
  });

  final ExpressCallStyle style;
  final ExpressCallPhase phase;
  final String name;
  final String tripLabel;
  final String elapsed;
  final VoidCallback? onHangUp;
  final VoidCallback? onAccept;
  final VoidCallback? onMute;
  final VoidCallback? onSpeaker;
  final bool muted;
  final bool speaker;

  String get _status => switch (phase) {
        ExpressCallPhase.calling => 'Llamando…',
        ExpressCallPhase.incoming => 'Te está llamando',
        ExpressCallPhase.active => 'En llamada',
      };

  String get _hint => switch (phase) {
        ExpressCallPhase.calling => 'Esperando que conteste',
        ExpressCallPhase.incoming => 'Llamada de voz por internet',
        ExpressCallPhase.active => elapsed,
      };

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: switch (style) {
        ExpressCallStyle.night => _night(),
        ExpressCallStyle.light => _light(),
        ExpressCallStyle.brand => _brand(context),
      },
    );
  }

  Widget _avatar(double size, Color bg, Color fg, {List<BoxShadow>? glow}) {
    final initial = name.trim().isEmpty ? 'E' : name.trim()[0].toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle, boxShadow: glow),
      child: Text(initial,
          style: TextStyle(
              fontSize: size * .42, fontWeight: FontWeight.w700, color: fg)),
    );
  }

  Widget _round(IconData icon, Color bg, double size,
      {Color fg = Colors.white, VoidCallback? onTap, String? label, Color? labelColor}) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Material(
        color: bg,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
              width: size, height: size, child: Icon(icon, color: fg, size: size * .45)),
        ),
      ),
      if (label != null) ...[
        const SizedBox(height: 8),
        Text(label, style: TextStyle(fontSize: 13, color: labelColor ?? fg)),
      ],
    ]);
  }

  Widget _night() {
    const accent = Color(0xFF2F6BFF);
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0F1A33), Color(0xFF0A1020)]),
      ),
      child: SafeArea(
        child: Column(children: [
          const Spacer(flex: 3),
          _avatar(132, const Color(0xFF2358E0), Colors.white, glow: [
            BoxShadow(color: accent.withValues(alpha: .20), spreadRadius: 12),
            BoxShadow(color: accent.withValues(alpha: .08), spreadRadius: 28),
          ]),
          const SizedBox(height: 44),
          Text(name,
              style: const TextStyle(
                  color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(_status,
              style: const TextStyle(color: Color(0xFF9FB3DA), fontSize: 17)),
          const SizedBox(height: 4),
          Text(_hint,
              style: TextStyle(
                  color: phase == ExpressCallPhase.active
                      ? Colors.white
                      : const Color(0xFF7388B3),
                  fontSize: phase == ExpressCallPhase.active ? 26 : 14,
                  letterSpacing: phase == ExpressCallPhase.active ? 2 : 0,
                  fontFeatures: const [FontFeature.tabularFigures()])),
          const Spacer(flex: 4),
          Padding(
            padding: const EdgeInsets.only(bottom: 36),
            child: switch (phase) {
              ExpressCallPhase.calling => _round(Icons.call_end_rounded,
                  const Color(0xFFDC2626), 72, onTap: onHangUp),
              ExpressCallPhase.incoming => Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _round(Icons.call_end_rounded, const Color(0xFFDC2626), 72,
                        onTap: onHangUp),
                    _round(Icons.call_rounded, const Color(0xFF16A34A), 72,
                        onTap: onAccept),
                  ]),
              ExpressCallPhase.active => Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _round(muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                        Colors.white.withValues(alpha: .14), 58, onTap: onMute),
                    _round(Icons.call_end_rounded, const Color(0xFFDC2626), 72,
                        onTap: onHangUp),
                    _round(Icons.volume_up_rounded,
                        speaker ? accent : Colors.white.withValues(alpha: .14), 58,
                        onTap: onSpeaker),
                  ]),
            },
          ),
        ]),
      ),
    );
  }

  Widget _light() {
    const ink = Color(0xFF0E1A2E);
    const blue = Color(0xFF1F4FD8);
    Widget bar(List<Widget> kids) => Container(
          margin: const EdgeInsets.only(bottom: 34),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(60),
              border: Border.all(color: const Color(0xFFE3E8F2)),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x1F142A5A), blurRadius: 24, offset: Offset(0, 8))
              ]),
          child: Row(mainAxisSize: MainAxisSize.min, children: kids),
        );
    const gap = SizedBox(width: 20);
    return Container(
      color: const Color(0xFFF6F7FB),
      child: SafeArea(
        child: Column(children: [
          const Spacer(flex: 3),
          _avatar(116, const Color(0xFFDFE7FF), blue),
          const SizedBox(height: 28),
          Text(name,
              style: const TextStyle(
                  color: ink, fontSize: 25, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(_status, style: const TextStyle(color: Color(0xFF5B6980), fontSize: 17)),
          const SizedBox(height: 14),
          if (phase == ExpressCallPhase.active)
            Text(elapsed,
                style: const TextStyle(
                    color: blue,
                    fontSize: 26,
                    fontFeatures: [FontFeature.tabularFigures()]))
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(40),
                  border: Border.all(color: const Color(0xFFDBE1EC))),
              child: Text(_hint,
                  style: const TextStyle(color: Color(0xFF5B6980), fontSize: 13)),
            ),
          const Spacer(flex: 4),
          switch (phase) {
            ExpressCallPhase.calling =>
              bar([_round(Icons.call_end_rounded, const Color(0xFFDC2626), 64, onTap: onHangUp)]),
            ExpressCallPhase.incoming => bar([
                _round(Icons.call_end_rounded, const Color(0xFFDC2626), 64, onTap: onHangUp),
                const SizedBox(width: 40),
                _round(Icons.call_rounded, const Color(0xFF16A34A), 64, onTap: onAccept),
              ]),
            ExpressCallPhase.active => bar([
                _round(muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                    const Color(0xFFEEF1F8), 52,
                    fg: const Color(0xFF33415C), onTap: onMute),
                gap,
                _round(Icons.call_end_rounded, const Color(0xFFDC2626), 64, onTap: onHangUp),
                gap,
                _round(Icons.volume_up_rounded,
                    speaker ? blue : const Color(0xFFEEF1F8), 52,
                    fg: speaker ? Colors.white : const Color(0xFF33415C),
                    onTap: onSpeaker),
              ]),
          },
        ]),
      ),
    );
  }

  Widget _brand(BuildContext context_) {
    const ink = Color(0xFF0E1A2E);
    Widget pill(String text, Color bg, {Color fg = Colors.white, VoidCallback? onTap}) =>
        Expanded(
          child: Material(
            color: bg,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 17),
                child: Center(
                    child: Text(text,
                        style: TextStyle(
                            color: fg, fontSize: 16, fontWeight: FontWeight.w600))),
              ),
            ),
          ),
        );
    final actions = switch (phase) {
      ExpressCallPhase.calling => [pill('Cancelar llamada', const Color(0xFFDC2626), onTap: onHangUp)],
      ExpressCallPhase.incoming => [
          pill('Rechazar', const Color(0xFFDC2626), onTap: onHangUp),
          const SizedBox(width: 12),
          pill('Contestar', const Color(0xFF17A34A), onTap: onAccept),
        ],
      ExpressCallPhase.active => [
          pill(muted ? 'Activar mic.' : 'Silenciar', const Color(0xFFEEF1F8),
              fg: const Color(0xFF33415C), onTap: onMute),
          const SizedBox(width: 10),
          pill('Altavoz', speaker ? const Color(0xFF1F4FD8) : const Color(0xFFEEF1F8),
              fg: speaker ? Colors.white : const Color(0xFF33415C), onTap: onSpeaker),
          const SizedBox(width: 10),
          pill('Colgar', const Color(0xFFDC2626), onTap: onHangUp),
        ],
    };
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1F4FD8), Color(0xFF0D2A7A)]),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(children: [
          const SizedBox(height: 22),
          Text('EXPRESS · LLAMADA DE VOZ',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: .85),
                  fontSize: 12,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w600)),
          const Spacer(flex: 2),
          _avatar(104, Colors.white, const Color(0xFF1F4FD8)),
          const SizedBox(height: 22),
          Text(name,
              style: const TextStyle(
                  color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(_status,
              style: TextStyle(color: Colors.white.withValues(alpha: .85), fontSize: 17)),
          if (phase == ExpressCallPhase.active) ...[
            const SizedBox(height: 4),
            Text(elapsed,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontFeatures: [FontFeature.tabularFigures()])),
          ],
          const Spacer(flex: 3),
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
                20, 18, 20, 22 + MediaQuery.of(context_).padding.bottom),
            decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                const Icon(Icons.local_shipping_outlined,
                    size: 18, color: Color(0xFF5B6980)),
                const SizedBox(width: 8),
                Text(tripLabel,
                    style: const TextStyle(color: ink, fontSize: 14)),
              ]),
              const SizedBox(height: 16),
              Row(children: actions),
            ]),
          ),
        ]),
      ),
    );
  }
}
