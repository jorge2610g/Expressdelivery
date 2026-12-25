import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'design/express_skeleton.dart';
import 'design/passenger_palette.dart';
import 'express_delivery_v2_page.dart';
import 'local_store_login.dart';
import 'services/express_service.dart';

/// Web propia de un local: la misma compra de la app (menú, carrito, pago y
/// seguimiento) mostrando solo ese local. El menú se ve sin sesión; para pedir
/// hay que entrar con la cuenta de Express.
class LocalStorePage extends StatefulWidget {
  const LocalStorePage({
    super.key,
    required this.slug,
    required this.userId,
    required this.authPage,
    required this.gate,
    required this.onSignOut,
    this.beforeCart,
    this.initialCart = '',
    this.service,
    this.loadStore,
  });

  final String slug;

  /// Null = sin sesión.
  final String? userId;

  /// Ingreso de siempre (Google, correo o cuenta nueva).
  final WidgetBuilder authPage;

  /// Valida la cuenta y su entorno antes de mostrar el local.
  final Widget Function(Widget child) gate;
  final Future<void> Function() onSignOut;

  /// Lo que la app pide antes de comprar (teléfono de contacto).
  final Future<bool> Function(BuildContext context)? beforeCart;

  /// Carrito guardado antes de salir a iniciar sesión con Google.
  final String initialCart;

  /// Solo para pruebas.
  final ExpressService? service;
  final Future<Map<String, dynamic>?> Function(String slug)? loadStore;

  @override
  State<LocalStorePage> createState() => _LocalStorePageState();
}

class _LocalStorePageState extends State<LocalStorePage> {
  late final ExpressService _service = widget.service ?? ExpressService();
  final _cart = SharedMarketCart();
  bool _signingIn = false;

  @override
  void initState() {
    super.initState();
    _cart.items.addAll(deliveryCartFromJson(widget.initialCart));
    // También sin sesión: tras una vuelta de Google fallida, recargar se queda aquí.
    showLocalStorePath(widget.slug);
  }

  @override
  void didUpdateWidget(covariant LocalStorePage old) {
    super.didUpdateWidget(old);
    if (old.userId == widget.userId) return;
    _signingIn = false;
    _cart.addressId = null;
    if (widget.userId != null) showLocalStorePath(widget.slug);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    });
  }

  @override
  void dispose() {
    _cart.dispose();
    super.dispose();
  }

  void _signIn() {
    rememberLocalStoreLogin(
      widget.slug,
      jsonEncode(_cart.items.map((item) => item.toJson()).toList()),
    );
    setState(() => _signingIn = true);
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = widget.userId != null;
    if (!signedIn && _signingIn) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, __) => setState(() => _signingIn = false),
        child: Stack(
          children: [
            Positioned.fill(child: widget.authPage(context)),
            Positioned(
              left: 8,
              top: MediaQuery.paddingOf(context).top + 8,
              child: Material(
                type: MaterialType.transparency,
                child: IconButton.filledTonal(
                  tooltip: 'Volver al menú',
                  onPressed: () => setState(() => _signingIn = false),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              ),
            ),
          ],
        ),
      );
    }
    final store = _LocalStoreLoader(
      key: ValueKey('store-${widget.userId}'),
      slug: widget.slug,
      service: _service,
      cart: _cart,
      signedIn: signedIn,
      onSignIn: _signIn,
      onSignOut: widget.onSignOut,
      beforeCart: widget.beforeCart,
      load: widget.loadStore ?? _service.marketplaceStoreBySlug,
    );
    return signedIn ? widget.gate(store) : store;
  }
}

class _LocalStoreLoader extends StatefulWidget {
  const _LocalStoreLoader({
    super.key,
    required this.slug,
    required this.service,
    required this.cart,
    required this.signedIn,
    required this.onSignIn,
    required this.onSignOut,
    required this.beforeCart,
    required this.load,
  });

  final String slug;
  final ExpressService service;
  final SharedMarketCart cart;
  final bool signedIn;
  final VoidCallback onSignIn;
  final Future<void> Function() onSignOut;
  final Future<bool> Function(BuildContext context)? beforeCart;
  final Future<Map<String, dynamic>?> Function(String slug) load;

  @override
  State<_LocalStoreLoader> createState() => _LocalStoreLoaderState();
}

class _LocalStoreLoaderState extends State<_LocalStoreLoader> {
  Map<String, dynamic>? _store;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final store = await widget.load(widget.slug);
      if (!mounted) return;
      setState(() {
        _store = store;
        _loading = _failed = false;
      });
    } catch (_) {
      // Con el menú a la vista, un corte de red no lo quita.
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = _store == null;
        });
      }
    }
  }

  void _retry() {
    setState(() => _loading = true);
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    if (store != null) {
      final name = store['name']?.toString() ?? 'Express';
      return Title(
        title: '$name · Express',
        color: PassengerPalette.blue,
        child: ExpressDeliveryV2Page(
          service: widget.service,
          sharedCart: widget.cart,
          onlyStore: OnlyStore(
            merchant: store,
            signedIn: widget.signedIn,
            onSignIn: widget.onSignIn,
            onSignOut: widget.onSignOut,
            beforeCart: widget.beforeCart,
            onChanged: () => unawaited(_load()),
          ),
        ),
      );
    }
    if (_loading) {
      return const Scaffold(body: ExpressSkeleton(ExpressSkeletonKind.shop));
    }
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _failed ? Icons.wifi_off_rounded : Icons.storefront_outlined,
                size: 56,
                color: PassengerPalette.muted(context),
              ),
              const SizedBox(height: 14),
              Text(
                _failed
                    ? 'No pudimos abrir el menú'
                    : 'Este local no está disponible por ahora',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(onPressed: _retry, child: const Text('Reintentar')),
              if (!_failed) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: widget.signedIn
                      ? () => unawaited(widget.onSignOut())
                      : widget.onSignIn,
                  child: Text(
                    widget.signedIn ? 'Cambiar de cuenta' : 'Iniciar sesión',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
