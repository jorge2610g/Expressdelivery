import 'dart:async';

import 'package:flutter/material.dart';
import 'package:zego_uikit_prebuilt_call/zego_uikit_prebuilt_call.dart';

// ignore: depend_on_referenced_packages
import 'package:zego_uikit/zego_uikit.dart';

// ignore: implementation_imports
import 'package:zego_uikit_prebuilt_call/src/invitation/internal/internal_instance.dart';

import 'call_caller_label.dart';

/// Fases de la pantalla de llamada de voz (las mismas que la web).
enum ExpressCallPagePhase { calling, incoming, active }

/// Pantalla de llamada de Express para Android: copia exacta de la pantalla
/// «Noche» de la web (`web/express_voice_call.js`), con los mismos textos,
/// colores, tamaños y botones.
class ExpressCallPage extends StatelessWidget {
  const ExpressCallPage({
    super.key,
    required this.phase,
    required this.name,
    this.elapsed = '',
    this.status,
    this.muted = false,
    this.speakerOn = false,
    this.lockClock = false,
    this.onCancel,
    this.onDecline,
    this.onAccept,
    this.onMute,
    this.onSpeaker,
    this.onHangUp,
  });

  final ExpressCallPagePhase phase;
  final String name;
  final String elapsed;

  /// Texto de estado de la fase activa («En llamada», «Reconectando…»…); en la
  /// entrante, por qué no se pudo contestar.
  final String? status;
  final bool muted;
  final bool speakerOn;

  /// Sobre el bloqueo (Android): hora y fecha arriba.
  final bool lockClock;
  final VoidCallback? onCancel;
  final VoidCallback? onDecline;
  final VoidCallback? onAccept;
  final VoidCallback? onMute;
  final VoidCallback? onSpeaker;
  final VoidCallback? onHangUp;

  static const _red = Color(0xFFDC2626);
  static const _green = Color(0xFF16A34A);
  static const _muted = Color(0xFF7388B3);

  String get statusText => switch (phase) {
        ExpressCallPagePhase.calling => 'Llamando… esperando que conteste',
        ExpressCallPagePhase.incoming => status ?? 'Te está llamando',
        ExpressCallPagePhase.active => status ?? 'En llamada',
      };

  static const _days = [
    'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo' //
  ];
  static const _months = [
    'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
    'septiembre', 'octubre', 'noviembre', 'diciembre' //
  ];

  static List<Widget> _clock(DateTime now) => [
        Text(
            '${now.hour.toString().padLeft(2, '0')}:'
            '${now.minute.toString().padLeft(2, '0')}',
            style: const TextStyle(
                color: Colors.white, fontSize: 64, height: 1.05)),
        Text(
            '${_days[now.weekday - 1]}, ${now.day} de ${_months[now.month - 1]}',
            style: const TextStyle(color: Color(0xFFCFD6E2), fontSize: 15)),
      ];

  Widget _action({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
    Color? bg,
    bool soft = false,
    bool on = false,
    Key? key,
  }) {
    final size = soft ? 64.0 : 72.0;
    final fill = soft
        ? (on ? Colors.white : Colors.white.withValues(alpha: .14))
        : bg!;
    return InkResponse(
      key: key,
      onTap: onTap,
      child: SizedBox(
        width: 72,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
            child: Icon(icon,
                size: 32,
                color: soft && on ? const Color(0xFF0F1A33) : Colors.white),
          ),
          const SizedBox(height: 10),
          Text(label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = name.trim().isEmpty ? 'Express' : name.trim();
    final initial = shown.substring(0, 1).toUpperCase();
    final compact = MediaQuery.of(context).size.height < 560;
    final avatar = compact ? 84.0 : 132.0;
    final actions = switch (phase) {
      ExpressCallPagePhase.calling => [
          _action(
              key: const ValueKey('call-cancel'),
              icon: Icons.call_end_rounded,
              label: 'Cancelar llamada',
              bg: _red,
              onTap: onCancel),
        ],
      ExpressCallPagePhase.incoming => [
          _action(
              key: const ValueKey('call-decline'),
              icon: Icons.call_end_rounded,
              label: 'Rechazar',
              bg: _red,
              onTap: onDecline),
          _action(
              key: const ValueKey('call-accept'),
              icon: Icons.call_rounded,
              label: 'Contestar',
              bg: _green,
              onTap: onAccept),
        ],
      ExpressCallPagePhase.active => [
          _action(
              key: const ValueKey('call-mute'),
              icon: muted ? Icons.mic_off_rounded : Icons.mic_rounded,
              label: muted ? 'Activar mic.' : 'Silenciar',
              soft: true,
              on: muted,
              onTap: onMute),
          _action(
              key: const ValueKey('call-speaker'),
              icon: Icons.volume_up_rounded,
              label: 'Altavoz',
              soft: true,
              on: speakerOn,
              onTap: onSpeaker),
          _action(
              key: const ValueKey('call-hangup'),
              icon: Icons.call_end_rounded,
              label: 'Colgar',
              bg: _red,
              onTap: onHangUp),
        ],
    };
    return Material(
      color: Colors.transparent,
      child: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0F1A33), Color(0xFF0A1020)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 40),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(mainAxisSize: MainAxisSize.min, children: [
                  if (lockClock && !compact) ...[
                    ..._clock(DateTime.now()),
                    const SizedBox(height: 28),
                  ],
                  const Text('EXPRESS · LLAMADA DE VOZ',
                      style: TextStyle(
                          color: _muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2)),
                ]),
                Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: avatar,
                    height: avatar,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2358E0),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                            color: const Color(0xFF2F6BFF).withValues(alpha: .16),
                            spreadRadius: 10),
                        const BoxShadow(
                            color: Color(0x66000000),
                            blurRadius: 42,
                            offset: Offset(0, 14)),
                      ],
                    ),
                    child: Text(initial,
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: avatar * .42,
                            fontWeight: FontWeight.w700)),
                  ),
                  SizedBox(height: compact ? 14 : 28),
                  Text(shown,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: compact ? 22 : 26,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Text(statusText,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Color(0xFF9FB3DA), fontSize: 17)),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 32,
                    child: Text(
                        phase == ExpressCallPagePhase.active ? elapsed : '',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            letterSpacing: 2,
                            fontFeatures: [FontFeature.tabularFigures()])),
                  ),
                ]),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 40),
                      actions[i],
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Texto de estado según el estado de la sala de ZEGO (igual que la web).
String expressCallStatusFor(String roomReason) {
  final reason = roomReason.toLowerCase();
  if (reason == 'reconnecting' || reason == 'reconnectfailed') {
    return 'Reconectando…';
  }
  if (reason == 'logining') return 'Conectando audio…';
  return 'En llamada';
}

String _fmt(Duration d) {
  final m = d.inMinutes.toString().padLeft(2, '0');
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// Pantalla «en llamada» que se pone encima de la llamada de ZEGO: cronómetro,
/// silenciar, altavoz y colgar, igual que la web.
class ExpressActiveCallOverlay extends StatefulWidget {
  const ExpressActiveCallOverlay({super.key, required this.peerName});

  final String peerName;

  @override
  State<ExpressActiveCallOverlay> createState() =>
      _ExpressActiveCallOverlayState();
}

class _ExpressActiveCallOverlayState extends State<ExpressActiveCallOverlay> {
  final _started = DateTime.now();
  Timer? _tick;
  bool _speaker = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = ZegoUIKitPrebuiltCallController();
    final micNotifier = controller.audioVideo.microphone.localStateNotifier;
    return ValueListenableBuilder<ZegoUIKitRoomState>(
      valueListenable: ZegoUIKit().getRoomStateStream(),
      builder: (context, roomState, _) => ValueListenableBuilder<bool>(
      valueListenable: micNotifier,
      builder: (context, micOn, _) => Positioned.fill(
        child: ExpressCallPage(
          phase: ExpressCallPagePhase.active,
          status: expressCallStatusFor(roomState.reason.name),
          name: callerDisplayName(widget.peerName, fallback: 'Express'),
          elapsed: _fmt(DateTime.now().difference(_started)),
          muted: !micOn,
          speakerOn: _speaker,
          onMute: () => controller.audioVideo.microphone.turnOn(!micOn),
          onSpeaker: () {
            setState(() => _speaker = !_speaker);
            controller.audioVideo.audioOutput.switchToSpeaker(_speaker);
          },
          onHangUp: () => controller.hangUp(context),
        ),
      ),
      ),
    );
  }
}

/// Configuración de las pantallas de «llamando» y «te está llamando».
ZegoCallInvitationUIConfig expressInvitationUIConfig() {
  String peer(ZegoCallingBuilderInfo info, {required bool incoming}) {
    if (incoming) return callerDisplayName(info.inviter.name);
    final callee = info.invitees.isEmpty ? null : info.invitees.first;
    return callerDisplayName(callee?.name, fallback: 'Express');
  }

  // Con la app abierta Zego muestra primero una barra superior y la pantalla
  // completa solo al tocarla. Aquí la barra no se dibuja: se hace el mismo
  // «toque» al instante y entra directo la pantalla de llamada. La barra del
  // sistema (app en segundo plano o cerrada) no pasa por aquí.
  String? handledInvitation;
  Widget skipTopBar(ZegoCallInvitationData data) {
    final id = data.invitationID;
    if (handledInvitation != id) {
      handledInvitation = id;
      Future<void>.delayed(const Duration(milliseconds: 60), () {
        try {
          ZegoCallInvitationInternalInstance()
              .pageManager
              ?.onInvitationTopSheetEmptyClicked();
        } catch (_) {}
      });
    }
    return const SizedBox.shrink();
  }

  return ZegoCallInvitationUIConfig(
    inviter: ZegoCallInvitationInviterUIConfig(
      pageBuilder: (context, info) => ExpressCallPage(
        phase: ExpressCallPagePhase.calling,
        name: peer(info, incoming: false),
        onCancel: () => ZegoUIKitPrebuiltCallInvitationService().cancel(
          callees: [
            for (final user in info.invitees)
              ZegoCallUser(user.id, user.name),
          ],
        ),
      ),
    ),
    invitee: ZegoCallInvitationInviteeUIConfig(
      popUp: ZegoCallInvitationNotifyPopUpUIConfig(
        width: 1,
        height: 1,
        padding: EdgeInsets.zero,
        decoration: const BoxDecoration(),
        builder: skipTopBar,
      ),
      pageBuilder: (context, info) => ExpressCallPage(
        phase: ExpressCallPagePhase.incoming,
        name: peer(info, incoming: true),
        onDecline: () => ZegoUIKitPrebuiltCallInvitationService().reject(),
        onAccept: () => ZegoUIKitPrebuiltCallInvitationService().accept(),
      ),
    ),
  );
}
