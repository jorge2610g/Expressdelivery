import 'dart:io';
import 'package:flutter/material.dart';
import 'mapbox_native_basemap_native.dart';
import 'passenger_home_view.dart';

const _token = String.fromEnvironment('MAPBOX_PUBLIC_TOKEN');
String _variant() {
  final f = File('${Directory.systemTemp.path}/repro.txt');
  return f.existsSync() ? f.readAsStringSync().trim() : 'a';
}

/// Como la app: la portada llega después y el buscador queda fijo.
final _shown = ValueNotifier<bool>(false);

void main() => runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    home: _Repro(_variant())));

class _Repro extends StatelessWidget {
  const _Repro(this.v);
  final String v;
  Widget get _map => ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: 178,
          child: Stack(children: [
            const Positioned.fill(
                child: ExpressMapboxNativeBasemap(
                    token: _token, dark: false, latitude: -20.2133, longitude: -70.1524, zoom: 14.4)),
            Positioned(right: 10, top: 10, child: _Blink(child: _pill('En vivo'))),
            Positioned(left: 10, bottom: 10, child: _pill('10 motos cerca')),
          ]),
        ),
      );
  Widget _pill(String t) => Material(
      color: Colors.white, elevation: 3, borderRadius: BorderRadius.circular(20),
      child: Padding(padding: const EdgeInsets.all(8), child: Text(t)));
  Widget get _bar => Positioned(
      left: 18, right: 18, bottom: 24,
      child: Material(
          elevation: 8, color: Colors.white, borderRadius: BorderRadius.circular(32),
          child: const SizedBox(height: 64, child: Center(child: Text('BARRA')))));

  @override
  Widget build(BuildContext context) {
    if (v == 'a' || v == 'p' || v == 'h') {
      if (v != 'a') Future<void>.delayed(const Duration(seconds: 15), () => _shown.value = true);
      return Scaffold(
          body: Stack(children: [
        Positioned.fill(
            child: PassengerHomeView(
          onSearch: () {}, onWhen: () {}, onNoDestination: () {},
          bell: const Icon(Icons.notifications),
          places: [
            for (var i = 0; i < 3; i++)
              PassengerHomePlace(icon: Icons.home, name: 'Lugar $i', address: 'Direccion', onTap: () {}),
          ],
          services: v == 'a' ? const ['ride', 'parcel'] : const ['ride', 'parcel', 'restaurants'],
          sectionsShown: _shown,
          sections: v == 'a' ? null : Container(height: 900, color: Colors.green.shade100, child: const Text('PORTADA')),
          onService: (_) {},
          artBuilder: (_) => Container(height: 90, color: Colors.blue),
          coverage: _map,
        )),
        if (v == 'h') const Positioned.fill(child: Offstage(child: ExpressMapboxNativeBasemap(token: _token, dark: false, latitude: -20.2133, longitude: -70.1524, zoom: 14.4))),
        _bar,
      ]));
    }
    final head = Container(height: 120, color: Colors.amber, child: const Center(child: Text('CABECERA')));
    return Scaffold(
        body: Stack(children: [
      CustomScrollView(
        paintOrder: v == 'd' ? SliverPaintOrder.lastIsTop : SliverPaintOrder.firstIsTop,
        slivers: [
          SliverToBoxAdapter(child: v == 'e' ? RepaintBoundary(child: head) : head),
          SliverToBoxAdapter(child: Column(children: [const SizedBox(height: 450, child: Center(child: Text('CONTENIDO'))), _map, const SizedBox(height: 300)])),
        ],
      ),
      _bar,
    ]));
  }
}

class _Blink extends StatefulWidget {
  const _Blink({required this.child});
  final Widget child;
  @override
  State<_Blink> createState() => _BlinkState();
}

class _BlinkState extends State<_Blink> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 800), lowerBound: .25)
    ..repeat(reverse: true);
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: c, child: widget.child);
}
