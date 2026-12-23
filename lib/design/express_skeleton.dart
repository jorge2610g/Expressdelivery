import 'package:flutter/material.dart';

import 'passenger_palette.dart';

/// Forma de la pantalla que se está cargando.
enum ExpressSkeletonKind {
  /// Filas con ícono, dos líneas y un dato a la derecha.
  list,

  /// Tarjetas altas, una debajo de otra.
  cards,

  /// Una tarjeta de resumen y bloques de datos.
  detail,

  /// Campos de un formulario.
  form,

  /// Burbujas de una conversación.
  chat,

  /// Saldo arriba y movimientos abajo.
  wallet,

  /// Foto, nombre y opciones.
  profile,

  /// Inicio del pasajero: buscador, lugares, servicios y mapa.
  home,

  /// Portada de Restaurante o Súper.
  shops,

  /// Menú de un local.
  shop,

  /// Código QR y su detalle.
  qr,

  /// Mapa con una tarjeta abajo.
  map,
}

/// Esqueleto de carga: formas grises con un brillo que pasa, con la forma del
/// contenido que va a aparecer. Reemplaza al círculo que gira cuando se carga
/// una pantalla o una sección. Los botones ocupados siguen con su círculo.
class ExpressSkeleton extends StatelessWidget {
  final ExpressSkeletonKind kind;

  /// Espacio alrededor; por defecto, el de cada pantalla.
  final EdgeInsets? padding;

  /// Dentro de una lista: solo las formas, sin ocupar toda la pantalla.
  final bool inline;

  /// Cuántas filas o tarjetas se dibujan.
  final int? count;

  /// Tamaño de una sola forma ([ExpressSkeleton.box]).
  final Size? size;

  const ExpressSkeleton(
    this.kind, {
    super.key,
    this.padding,
    this.count,
  })  : inline = false,
        size = null;

  const ExpressSkeleton.inline(
    this.kind, {
    super.key,
    this.count,
  })  : inline = true,
        size = null,
        padding = null;

  /// Una sola forma: una imagen o un código que está llegando.
  ExpressSkeleton.box({
    super.key,
    required double width,
    required double height,
  })  : kind = ExpressSkeletonKind.list,
        inline = true,
        count = null,
        size = Size(width, height),
        padding = null;

  /// Brillo y aviso «Cargando» para un esqueleto con forma propia, hecho de
  /// [SkeletonBone].
  static Widget shimmer({required Widget child}) => Semantics(
        label: 'Cargando',
        liveRegion: true,
        child: ExcludeSemantics(child: _SkeletonShimmer(child: child)),
      );

  static Color base(BuildContext context) => PassengerPalette.isDark(context)
      ? const Color(0xFF2A2A2A)
      : PassengerPalette.line;

  static Color glow(BuildContext context) => PassengerPalette.isDark(context)
      ? const Color(0xFF3A3A3A)
      : const Color(0xFFEDEFF3);

  @override
  Widget build(BuildContext context) {
    final size = this.size;
    final Widget body = size != null
        ? SkeletonBone(width: size.width, height: size.height, radius: 14)
        : Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _shapes(context),
    );
    return shimmer(
      child: inline
          ? body
          : SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              padding: padding ?? const EdgeInsets.all(16),
              child: body,
            ),
    );
  }

  List<Widget> _shapes(BuildContext context) {
    switch (kind) {
      case ExpressSkeletonKind.list:
        return [_rows(context, count ?? 7)];
      case ExpressSkeletonKind.cards:
        return [
          for (var i = 0; i < (count ?? 4); i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _card(context),
          ],
        ];
      case ExpressSkeletonKind.detail:
        return [
          _card(context),
          const SizedBox(height: 18),
          const _Line(width: 130, height: 14),
          const SizedBox(height: 10),
          _rows(context, count ?? 4),
          const SizedBox(height: 16),
          const SkeletonBone(height: 52, radius: 26),
        ];
      case ExpressSkeletonKind.form:
        return [
          const _Line(width: 190, height: 18),
          const SizedBox(height: 18),
          for (var i = 0; i < (count ?? 5); i++) ...[
            const _Line(width: 96, height: 11),
            const SizedBox(height: 8),
            const SkeletonBone(height: 50, radius: 14),
            const SizedBox(height: 16),
          ],
        ];
      case ExpressSkeletonKind.chat:
        return const [
          _Bubble(width: 210, height: 44),
          _Bubble(width: 150, height: 44, mine: true),
          _Bubble(width: 240, height: 62),
          _Bubble(width: 190, height: 44, mine: true),
          _Bubble(width: 120, height: 44),
        ];
      case ExpressSkeletonKind.wallet:
        return [
          const SkeletonBone(height: 150, radius: 24),
          const SizedBox(height: 18),
          const _Line(width: 130, height: 14),
          const SizedBox(height: 10),
          _rows(context, count ?? 5),
        ];
      case ExpressSkeletonKind.profile:
        return [
          const SizedBox(height: 44),
          const Center(child: SkeletonBone(width: 96, height: 96, radius: 48)),
          const SizedBox(height: 14),
          const Center(child: _Line(width: 150, height: 18)),
          const SizedBox(height: 10),
          const Center(child: _Line(width: 190, height: 12)),
          const SizedBox(height: 26),
          _rows(context, count ?? 6),
        ];
      case ExpressSkeletonKind.home:
        return [
          const SizedBox(height: 8),
          const Align(
            alignment: Alignment.centerLeft,
            child: _Line(width: 120, height: 24),
          ),
          const SizedBox(height: 18),
          const SkeletonBone(height: 58, radius: 29),
          const SizedBox(height: 6),
          for (var i = 0; i < 3; i++) const _RowShape(trailing: false),
          const SizedBox(height: 10),
          const _Line(width: 96, height: 16),
          const SizedBox(height: 12),
          for (var i = 0; i < 2; i++) ...[
            const Row(
              children: [
                Expanded(child: SkeletonBone(height: 92, radius: 18)),
                SizedBox(width: 10),
                Expanded(child: SkeletonBone(height: 92, radius: 18)),
              ],
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 6),
          const SkeletonBone(height: 170, radius: 18),
        ];
      case ExpressSkeletonKind.shops:
        return [
          const SkeletonBone(height: 50, radius: 16),
          const SizedBox(height: 14),
          const SkeletonBone(height: 120, radius: 18),
          const SizedBox(height: 16),
          const _CategoryDots(),
          const SizedBox(height: 18),
          const _Line(width: 180, height: 16),
          const SizedBox(height: 12),
          for (var i = 0; i < (count ?? 2); i++) ...[
            const SkeletonBone(height: 130, radius: 18),
            const SizedBox(height: 10),
            const _Line(width: 150, height: 14),
            const SizedBox(height: 8),
            const _Line(width: 210, height: 11),
            const SizedBox(height: 18),
          ],
        ];
      case ExpressSkeletonKind.shop:
        return [
          const SkeletonBone(height: 170, radius: 18),
          const SizedBox(height: 14),
          const _Line(width: 180, height: 20),
          const SizedBox(height: 10),
          const _Line(width: 230, height: 12),
          const SizedBox(height: 20),
          _rows(context, count ?? 5, big: true),
        ];
      case ExpressSkeletonKind.qr:
        return [
          const Center(child: _Line(width: 150, height: 14)),
          const SizedBox(height: 12),
          const Center(child: _Line(width: 110, height: 26)),
          const SizedBox(height: 20),
          const Center(
            child: SkeletonBone(width: 240, height: 240, radius: 18),
          ),
          const SizedBox(height: 20),
          const SkeletonBone(height: 52, radius: 26),
        ];
      case ExpressSkeletonKind.map:
        return [
          const SkeletonBone(height: 320, radius: 18),
          const SizedBox(height: 14),
          _rows(context, count ?? 3),
        ];
    }
  }

  static Widget _box(BuildContext context, Widget child) => DecoratedBox(
        decoration: BoxDecoration(
          color: PassengerPalette.surface(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: PassengerPalette.border(context)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: child,
        ),
      );

  static Widget _rows(BuildContext context, int n, {bool big = false}) => _box(
        context,
        Column(
          children: [
            for (var i = 0; i < n; i++) ...[
              if (i > 0)
                Divider(height: 1, color: PassengerPalette.border(context)),
              _RowShape(big: big),
            ],
          ],
        ),
      );

  static Widget _card(BuildContext context) => _box(
        context,
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Line(width: 150, height: 15),
              SizedBox(height: 12),
              _Line(width: 230, height: 11),
              SizedBox(height: 8),
              _Line(width: 180, height: 11),
              SizedBox(height: 14),
              SkeletonBone(height: 36, radius: 12),
            ],
          ),
        ),
      );
}

class _CategoryDots extends StatelessWidget {
  const _CategoryDots();

  @override
  Widget build(BuildContext context) => const Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          SkeletonBone(width: 58, height: 58, radius: 29),
          SkeletonBone(width: 58, height: 58, radius: 29),
          SkeletonBone(width: 58, height: 58, radius: 29),
          SkeletonBone(width: 58, height: 58, radius: 29),
        ],
      );
}

class _RowShape extends StatelessWidget {
  final bool trailing;
  final bool big;
  const _RowShape({this.trailing = true, this.big = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            SkeletonBone(
              width: big ? 72 : 42,
              height: big ? 72 : 42,
              radius: 12,
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Line(width: 120, height: 13),
                  SizedBox(height: 8),
                  _Line(width: 170, height: 11),
                ],
              ),
            ),
            if (trailing) ...[
              const SizedBox(width: 12),
              const SkeletonBone(width: 48, height: 13, radius: 6),
            ],
          ],
        ),
      );
}

class _Bubble extends StatelessWidget {
  final double width;
  final double height;
  final bool mine;
  const _Bubble({required this.width, required this.height, this.mine = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: SkeletonBone(width: width, height: height, radius: 16),
        ),
      );
}

/// Línea de texto: nunca pasa del ancho disponible.
class _Line extends StatelessWidget {
  final double width;
  final double height;
  const _Line({required this.width, required this.height});

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: 1,
        heightFactor: 1,
        child: SkeletonBone(width: width, height: height, radius: 6),
      );
}

/// Una forma gris del esqueleto. Fuera de un [ExpressSkeleton] se ve quieta.
class SkeletonBone extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;
  const SkeletonBone({
    super.key,
    this.width,
    required this.height,
    this.radius = 12,
  });

  @override
  Widget build(BuildContext context) {
    final base = ExpressSkeleton.base(context);
    final glow = ExpressSkeleton.glow(context);
    final animation =
        context.dependOnInheritedWidgetOfExactType<_ShimmerScope>()?.animation;
    Widget shape(double? t) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            color: t == null ? base : null,
            gradient: t == null
                ? null
                : LinearGradient(
                    begin: Alignment(-3 + 4 * t, 0),
                    end: Alignment(-1 + 4 * t, 0),
                    colors: [base, glow, base],
                  ),
          ),
        );
    if (animation == null) return shape(null);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) => shape(animation.value),
    );
  }
}

class _ShimmerScope extends InheritedWidget {
  final Animation<double>? animation;
  const _ShimmerScope({required this.animation, required super.child});

  @override
  bool updateShouldNotify(_ShimmerScope old) => old.animation != animation;
}

class _SkeletonShimmer extends StatefulWidget {
  final Widget child;
  const _SkeletonShimmer({required this.child});

  @override
  State<_SkeletonShimmer> createState() => _SkeletonShimmerState();
}

class _SkeletonShimmerState extends State<_SkeletonShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Con «reducir movimiento», las formas quedan quietas.
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_still) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: _ShimmerScope(
          animation: _still ? null : _controller,
          child: widget.child,
        ),
      );
}
