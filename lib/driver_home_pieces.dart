import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'design/express_skeleton.dart';
import 'design/passenger_palette.dart';
import 'driver_notice_sheet.dart';
import 'driver_portrait.dart';
import 'driver_tutorials_page.dart';
import 'passenger_service_bar.dart';
import 'services/express_service.dart';
import 'social_links.dart';
import 'view_request.dart';
import 'platform_support.dart';

// Piezas del Inicio del conductor (docs/maquetas/flujo-conductor, pantallas 1).

const List<BoxShadow> driverFloatShadow = [
  BoxShadow(color: Color(0x2E111827), blurRadius: 12, offset: Offset(0, 3)),
];

/// Barra flotante del conductor: Inicio, Historial, Ganancias, Billetera y Perfil.
class DriverTabBar extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelect;
  const DriverTabBar({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  static const List<PassengerTab> tabs = [
    (
      label: 'Inicio',
      icon: Icons.dashboard_outlined,
      activeIcon: Icons.dashboard_rounded,
    ),
    (
      label: 'Historial',
      icon: Icons.history_rounded,
      activeIcon: Icons.history_rounded,
    ),
    (
      label: 'Ganancias',
      icon: Icons.bar_chart_rounded,
      activeIcon: Icons.bar_chart_rounded,
    ),
    (
      label: 'Billetera',
      icon: Icons.account_balance_wallet_outlined,
      activeIcon: Icons.account_balance_wallet_rounded,
    ),
    (
      label: 'Perfil',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) =>
      PassengerTabBar(items: tabs, selected: selected, onSelect: onSelect);
}

/// Pastilla blanca que flota sobre el mapa.
class DriverFloatPill extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final double height;
  final EdgeInsets padding;
  const DriverFloatPill({
    super.key,
    required this.child,
    this.onTap,
    this.color,
    this.height = 44,
    this.padding = const EdgeInsets.symmetric(horizontal: 13),
  });

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(height / 2),
          boxShadow: driverFloatShadow,
        ),
        child: Material(
          color: color ?? PassengerPalette.surface(context),
          borderRadius: BorderRadius.circular(height / 2),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: height),
              child: Padding(
                padding: padding,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [child],
                ),
              ),
            ),
          ),
        ),
      );
}

/// Tarjeta de una línea sobre la barra: «Solicitudes»,
/// «Califica al pasajero» o «Aprobación pendiente».
class DriverHomeCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final int count;
  final Color? iconColor;
  final Color? iconBackground;
  const DriverHomeCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.count = 0,
    this.iconColor,
    this.iconBackground,
  });

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          boxShadow: driverFloatShadow,
        ),
        child: Material(
          color: PassengerPalette.surface(context),
          borderRadius: BorderRadius.circular(30),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 14, 9),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color:
                          iconBackground ?? PassengerPalette.accentSoft(context),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      size: 24,
                      color: iconColor ?? PassengerPalette.accent(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: PassengerPalette.text(context),
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: PassengerPalette.muted(context),
                            fontSize: 13,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (count > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      height: 32,
                      constraints: const BoxConstraints(minWidth: 32),
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: PassengerPalette.blue,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        '$count',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                  if (onTap != null) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 24,
                      color: PassengerPalette.muted(context),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
}

/// Mientras se carga el Inicio: la misma barra de una fila que aparece después
/// («Buscando viajes», «Solicitudes»), con su tamaño y en su lugar, para que la
/// tarjeta y los botones del mapa no salten al llegar los datos.
class DriverHomeCardSkeleton extends StatelessWidget {
  const DriverHomeCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Container(
        // 62 con letra normal; con letra grande crece igual que la barra real.
        height: 20 +
            math.max(
              42,
              MediaQuery.textScalerOf(context).scale(16) * 1.43 +
                  2 +
                  MediaQuery.textScalerOf(context).scale(13) * 1.3,
            ),
        padding: const EdgeInsets.fromLTRB(10, 9, 20, 11),
        decoration: BoxDecoration(
          color: PassengerPalette.surface(context),
          borderRadius: BorderRadius.circular(30),
          boxShadow: driverFloatShadow,
        ),
        child: ExpressSkeleton.shimmer(
          child: const Row(
            children: [
              SkeletonBone(width: 42, height: 42, radius: 21),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBone(width: 128, height: 13, radius: 6),
                    SizedBox(height: 8),
                    SkeletonBone(width: 150, height: 11, radius: 6),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

/// El Inicio del conductor antes de saber quién es: el fondo del mapa, los
/// botones de arriba y las dos barras de abajo, cada cosa donde va a quedar.
class DriverHomeSkeleton extends StatelessWidget {
  const DriverHomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBody: true,
        backgroundColor: PassengerPalette.isDark(context)
            ? const Color(0xFF2A2A2A)
            : const Color(0xFFE9EDF3),
        body: Builder(
          builder: (context) => Stack(
            children: [
              const Positioned(
                top: 8,
                left: 12,
                right: 12,
                child: SafeArea(
                  bottom: false,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _PillSkeleton(width: 48, height: 48),
                      _PillSkeleton(width: 96, height: 44),
                      _PillSkeleton(width: 104, height: 44),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: passengerBarInset(context) - 4,
                child: const DriverHomeCardSkeleton(),
              ),
            ],
          ),
        ),
        bottomNavigationBar: ExcludeSemantics(
          child: IgnorePointer(
            child: DriverTabBar(selected: 0, onSelect: (_) {}),
          ),
        ),
      );
}

class _PillSkeleton extends StatelessWidget {
  final double width;
  final double height;
  const _PillSkeleton({required this.width, required this.height});

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: PassengerPalette.surface(context),
          borderRadius: BorderRadius.circular(height / 2),
          boxShadow: driverFloatShadow,
        ),
      );
}

/// «Buscando viajes» en movimiento: un radar que gira y suelta ondas, los puntos
/// aparecen uno a uno y una rayita recorre el borde de abajo. Si el teléfono
/// pide reducir el movimiento, queda quieta.
class DriverSearchingCard extends StatefulWidget {
  final VoidCallback? onTap;
  const DriverSearchingCard({super.key, this.onTap});

  @override
  State<DriverSearchingCard> createState() => _DriverSearchingCardState();
}

class _DriverSearchingCardState extends State<DriverSearchingCard>
    with SingleTickerProviderStateMixin {
  // Un solo reloj para todo: en 18 s caben exactas las vueltas de cada parte
  // (radar 2 s, puntos y rayita 1,8 s), así que nunca se nota un salto.
  static const _seconds = 18.0;
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 18),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  double _phase(double seconds) => (_clock.value * _seconds / seconds) % 1;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final accent = PassengerPalette.accent(context);
    final soft = PassengerPalette.accentSoft(context);
    final titleStyle = TextStyle(
      color: PassengerPalette.text(context),
      fontSize: 16,
      fontWeight: FontWeight.w900,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        boxShadow: driverFloatShadow,
      ),
      child: Material(
        color: PassengerPalette.surface(context),
        borderRadius: BorderRadius.circular(30),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 14, 11),
                child: Row(
                  children: [
                    RepaintBoundary(
                      child: AnimatedBuilder(
                        animation: _clock,
                        builder: (_, __) => CustomPaint(
                          size: const Size.square(42),
                          painter: _RadarPainter(
                            still ? 0 : _phase(2),
                            accent,
                            soft,
                            wave: !still,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            label: 'Buscando viajes',
                            excludeSemantics: true,
                            child: AnimatedBuilder(
                              animation: _clock,
                              builder: (_, __) {
                                // Los tres ocupan siempre su lugar: el texto
                                // no se mueve. Se apagan juntos al final.
                                final t = still ? .5 : _phase(1.8);
                                final dots = still
                                    ? 3
                                    : t < .15 || t > .95
                                    ? 0
                                    : t < .35
                                    ? 1
                                    : t < .55
                                    ? 2
                                    : 3;
                                return Text.rich(
                                  TextSpan(
                                    text: 'Buscando viajes',
                                    children: [
                                      TextSpan(text: '.' * dots),
                                      TextSpan(
                                        text: '.' * (3 - dots),
                                        style: const TextStyle(
                                          color: Colors.transparent,
                                        ),
                                      ),
                                    ],
                                  ),
                                  style: titleStyle,
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Ver solicitudes activas',
                            style: TextStyle(
                              color: PassengerPalette.muted(context),
                              fontSize: 13,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.onTap != null) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 24,
                        color: PassengerPalette.muted(context),
                      ),
                    ],
                  ],
                ),
              ),
              Positioned(
                left: 28,
                right: 28,
                bottom: 0,
                height: 3,
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _clock,
                    builder: (_, __) => CustomPaint(
                      painter: _SearchLinePainter(
                        still ? null : _phase(1.8),
                        accent,
                        soft,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  final double t;
  final Color accent;
  final Color soft;
  final bool wave;
  const _RadarPainter(this.t, this.accent, this.soft, {required this.wave});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    if (wave && t < .8) {
      final w = Curves.easeOut.transform(t / .8);
      canvas.drawCircle(
        center,
        radius * (1 + .4 * w),
        Paint()..color = accent.withValues(alpha: .22 * (1 - w)),
      );
    }
    canvas.drawCircle(center, radius, Paint()..color = soft);
    canvas.drawCircle(
      center,
      12,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = accent.withValues(alpha: .3),
    );
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(t * 2 * math.pi - math.pi / 2);
    final disc = Rect.fromCircle(center: Offset.zero, radius: radius);
    canvas.drawCircle(
      Offset.zero,
      radius,
      Paint()
        ..shader = SweepGradient(
          colors: [
            accent.withValues(alpha: 0),
            accent.withValues(alpha: 0),
            accent.withValues(alpha: .6),
          ],
          stops: const [0, .58, 1],
        ).createShader(disc),
    );
    canvas.restore();
    canvas.drawCircle(center, 4, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(_RadarPainter old) =>
      old.t != t || old.accent != accent || old.soft != soft;
}

class _SearchLinePainter extends CustomPainter {
  /// `null`: solo el fondo, sin la rayita.
  final double? t;
  final Color accent;
  final Color soft;
  const _SearchLinePainter(this.t, this.accent, this.soft);

  @override
  void paint(Canvas canvas, Size size) {
    final track = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(2),
    );
    canvas.drawRRect(track, Paint()..color = soft);
    final phase = t;
    if (phase == null) return;
    canvas.clipRRect(track);
    final width = size.width * .38;
    final left =
        -width + (size.width + width) * Curves.easeInOut.transform(phase);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left, 0, width, size.height),
        const Radius.circular(2),
      ),
      Paint()..color = accent,
    );
  }

  @override
  bool shouldRepaint(_SearchLinePainter old) =>
      old.t != t || old.accent != accent || old.soft != soft;
}

/// «Ponerme en línea».
class DriverGoOnlineButton extends StatelessWidget {
  final bool busy;
  final VoidCallback onPressed;
  const DriverGoOnlineButton({
    super.key,
    required this.busy,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => FilledButton(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          shape: const StadiumBorder(),
          backgroundColor: PassengerPalette.blue,
          disabledBackgroundColor: PassengerPalette.blue,
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white,
          elevation: 5,
          shadowColor: PassengerPalette.blue,
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        onPressed: busy ? null : onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (busy)
              const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2.2, color: Colors.white),
              )
            else
              const Icon(Icons.power_settings_new_rounded, size: 22),
            const SizedBox(width: 9),
            Flexible(child: Text(busy ? 'Activando…' : 'Ponerme en línea')),
          ],
        ),
      );
}

/// Foto del conductor; sin foto, sus iniciales.
class DriverMenuPortrait extends StatelessWidget {
  final String? photoPath;
  final String? avatarUrl;
  final String name;
  const DriverMenuPortrait({
    super.key,
    required this.photoPath,
    required this.avatarUrl,
    required this.name,
  });

  static String initials(String name) {
    final words =
        name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    return words.take(2).map((w) => w.characters.first.toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = photoPath?.trim().isNotEmpty == true ||
        avatarUrl?.trim().isNotEmpty == true;
    if (hasPhoto) {
      return ExpressDriverPortrait(
        approvedPath: photoPath,
        fallbackUrl: avatarUrl,
        radius: 26,
      );
    }
    final letters = initials(name);
    return CircleAvatar(
      radius: 26,
      backgroundColor: PassengerPalette.blue,
      child: letters.isEmpty
          ? const Icon(Icons.person_rounded, color: Colors.white, size: 28)
          : Text(
              letters,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w900,
              ),
            ),
    );
  }
}

/// Opciones del menú del conductor; cada una cierra la hoja y se abre.
class DriverMenuActions {
  final VoidCallback onChallenges;
  final VoidCallback onReferrals;
  final VoidCallback onTutorials;
  final VoidCallback onEarnings;
  final VoidCallback onCenter;
  final VoidCallback onPermissions;
  final VoidCallback onFloatingWindow;
  final VoidCallback onSwitchMode;

  /// Los retos solo valen en precio fijo.
  final bool showChallenges;
  const DriverMenuActions({
    this.showChallenges = true,
    required this.onChallenges,
    required this.onReferrals,
    required this.onTutorials,
    required this.onEarnings,
    required this.onCenter,
    required this.onPermissions,
    required this.onFloatingWindow,
    required this.onSwitchMode,
  });
}

/// Contenido del menú (maqueta 1f): lo más usado en cuadros y lo demás en lista.
class DriverMenu extends StatefulWidget {
  final ExpressService service;
  final String? photoPath;
  final DriverMenuActions actions;
  const DriverMenu({
    super.key,
    required this.service,
    required this.photoPath,
    required this.actions,
  });

  @override
  State<DriverMenu> createState() => _DriverMenuState();
}

class _DriverMenuState extends State<DriverMenu> {
  late final Future<Map<String, dynamic>?> _user = widget.service.myUser();

  @override
  void initState() {
    super.initState();
    unawaited(DriverTutorialsBadge.refresh(widget.service));
  }

  void _open(VoidCallback action) {
    Navigator.pop(context);
    action();
  }

  @override
  Widget build(BuildContext context) {
    final actions = widget.actions;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const SizedBox(width: 4),
            FutureBuilder<Map<String, dynamic>?>(
              future: _user,
              builder: (context, snapshot) => DriverMenuPortrait(
                photoPath: widget.photoPath,
                avatarUrl: snapshot.data?['avatar_url']?.toString(),
                name: snapshot.data?['full_name']?.toString() ?? '',
              ),
            ),
            const SizedBox(width: 13),
            const Expanded(
              child: DriverTwoLines(
                title: 'Modo Conductor',
                subtitle: 'Viajes',
                titleSize: 20,
              ),
            ),
            IconButton.filled(
              tooltip: 'Cerrar',
              style: IconButton.styleFrom(
                fixedSize: const Size.square(48),
                backgroundColor: PassengerPalette.surface(context),
                foregroundColor: PassengerPalette.text(context),
              ),
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ListenableBuilder(
          listenable: Listenable.merge(
              [DriverTutorialsBadge.total, DriverTutorialsBadge.newCount]),
          builder: (context, _) {
            final fresh = DriverTutorialsBadge.newCount.value;
            final tiles = [
              if (actions.showChallenges)
                _MenuTile(
                  icon: Icons.flag_rounded,
                  title: 'Retos',
                  subtitle: 'Inscríbete y revisa tu progreso',
                  onTap: () => _open(actions.onChallenges),
                ),
              _MenuTile(
                icon: Icons.people_alt_rounded,
                title: 'Referidos',
                subtitle: 'Invita a otro conductor',
                onTap: () => _open(actions.onReferrals),
              ),
              if (DriverTutorialsBadge.total.value > 0)
                _MenuTile(
                  key: const ValueKey('driver-tutorials-menu'),
                  icon: Icons.school_rounded,
                  title: 'Tutoriales',
                  subtitle: 'Videos para aprender a usar Express',
                  badge: fresh == 0
                      ? null
                      : fresh == 1
                          ? '1 nuevo'
                          : '${fresh > 99 ? '99+' : fresh} nuevos',
                  onTap: () => _open(actions.onTutorials),
                ),
              _MenuTile(
                icon: Icons.bar_chart_rounded,
                title: 'Ganancias',
                subtitle: 'Tu detalle por día, semana y mes',
                onTap: () => _open(actions.onEarnings),
              ),
            ];
            return Column(
              children: [
                for (var i = 0; i < tiles.length; i += 2) ...[
                  if (i > 0) const SizedBox(height: 10),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: tiles[i]),
                        if (i + 1 < tiles.length) ...[
                          const SizedBox(width: 10),
                          Expanded(child: tiles[i + 1]),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        DriverSheetCard(
          children: [
            DriverCenterMenuRow(
              service: widget.service,
              onTap: () => _open(actions.onCenter),
            ),
            _MenuRow(
              icon: Icons.checklist_rtl_rounded,
              title: 'Permisos y servicios',
              subtitle: 'Qué está activo y qué falta activar',
              onTap: () => _open(actions.onPermissions),
            ),
            // Siempre visible: es el único lugar para activar la burbuja y las
            // ofertas flotantes.
            // En iPhone no existe.
            if (!expressIsIOS)
              _MenuRow(
                icon: Icons.layers_rounded,
                title: 'Ventana flotante',
                subtitle: 'Burbuja fuera de la app',
                onTap: () => _open(actions.onFloatingWindow),
              ),
          ],
        ),
        const SizedBox(height: 12),
        DriverSheetButton(
          label: 'Cambiar de modo',
          icon: Icons.swap_horiz_rounded,
          outlined: true,
          onPressed: () => _open(actions.onSwitchMode),
        ),
        const SizedBox(height: 8),
        const Center(
          child: ExpressSocialLinksRow(audience: 'driver', label: 'Síguenos'),
        ),
      ],
    );
  }
}

/// «Centro Express» con su contador de avisos sin leer.
class DriverCenterMenuRow extends StatelessWidget {
  final ExpressService service;
  final VoidCallback onTap;
  const DriverCenterMenuRow({
    super.key,
    required this.service,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => ViewRequest<int>(
        key: ValueKey((service.userId, service.runtimeChannel)),
        open: () => service.unreadAnnouncementsCount().asStream(),
        builder: (context, snapshot) => _MenuRow(
          icon: Icons.notifications_rounded,
          title: 'Centro Express',
          subtitle: 'Avisos, chat y calificaciones',
          unread: snapshot.data ?? 0,
          onTap: onTap,
        ),
      );
}

class _MenuTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? badge;
  final VoidCallback onTap;
  const _MenuTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badge,
  });

  @override
  Widget build(BuildContext context) => Material(
        color: PassengerPalette.surface(context),
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 124),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DriverIconBox(icon, size: 44),
                      const SizedBox(width: 6),
                      if (badge != null)
                        Expanded(
                          child: Align(
                            alignment: Alignment.topRight,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: _RedBadge(badge!),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DriverTwoLines(
                      title: title, subtitle: subtitle, titleSize: 16.5),
                ],
              ),
            ),
          ),
        ),
      );
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final int unread;
  final VoidCallback onTap;
  const _MenuRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.unread = 0,
  });

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
            child: Row(
              children: [
                DriverIconBox(icon),
                const SizedBox(width: 13),
                Expanded(
                    child: DriverTwoLines(title: title, subtitle: subtitle)),
                if (unread > 0) ...[
                  const SizedBox(width: 8),
                  _RedBadge(unread > 99 ? '99+' : '$unread'),
                ],
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded,
                    color: PassengerPalette.muted(context)),
              ],
            ),
          ),
        ),
      );
}

class _RedBadge extends StatelessWidget {
  final String text;
  const _RedBadge(this.text);

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: PassengerPalette.red,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
}
