import 'package:flutter/material.dart';

import 'design/express_tokens.dart';
/// Ilustraciones propias (datos ficticios y silueta, nunca una persona real) de los
/// dos formatos del carnet de Bolivia. Solo para que el conductor reconozca el suyo.
enum IdentityCardArt { newFront, oldFront, oldBack }

class IdentityCardExample extends StatelessWidget {
  const IdentityCardExample(this.art, {super.key, this.width = 150});
  final IdentityCardArt art;
  final double width;

  static const _ink = ExpressColors.text;
  static const _soft = ExpressColors.textFaint;

  Widget _bar(double w, {double h = 4, Color c = _soft}) => Container(
        width: w,
        height: h,
        margin: const EdgeInsets.only(bottom: 3),
        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
      );

  Widget _label(String t, {double size = 5.5, FontWeight w = FontWeight.w700}) =>
      Text(t, style: TextStyle(fontSize: size, color: _ink, fontWeight: w, height: 1.15));

  Widget _silhouette() => Container(
        width: width * .28,
        height: width * .34,
        decoration: BoxDecoration(
          color: ExpressColors.border,
          borderRadius: BorderRadius.circular(3),
        ),
        child: Icon(Icons.person, size: width * .25, color: ExpressColors.textSoft),
      );

  Widget _finger() => Container(
        width: width * .16,
        height: width * .2,
        decoration: BoxDecoration(
          border: Border.all(color: _soft),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Icon(Icons.fingerprint, size: width * .13, color: _soft),
      );

  Widget _body() {
    switch (art) {
      case IdentityCardArt.newFront:
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Column(children: [_silhouette(), const SizedBox(height: 3), _finger()]),
          SizedBox(width: width * .05),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _label('ESTADO PLURINACIONAL DE BOLIVIA', size: 4.5),
              const SizedBox(height: 3),
              _label('Serie / Sección', size: 4.5, w: FontWeight.w400),
              _label('Apellidos'), _label('Apellido Apellido', w: FontWeight.w400),
              _label('Nombres'), _label('Nombre Nombre', w: FontWeight.w400),
              _label('N° 1234567'),
              Align(alignment: Alignment.centerRight, child: _bar(width * .22, h: 6, c: _soft)),
            ]),
          ),
        ]);
      case IdentityCardArt.oldFront:
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _silhouette(),
          SizedBox(width: width * .05),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _label('CÉDULA DE IDENTIDAD', size: 4.8),
              const SizedBox(height: 4),
              _label('No. 1234567'),
              _label('Válida hasta', w: FontWeight.w400),
              _label('01 ENE 2030'),
              const Spacer(),
              _bar(width * .45, h: 7, c: _ink),
            ]),
          ),
          _finger(),
        ]);
      case IdentityCardArt.oldBack:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _label('Nacido el', w: FontWeight.w400), _bar(width * .5),
          _label('En', w: FontWeight.w400), _bar(width * .4),
          _label('Estado civil', w: FontWeight.w400), _bar(width * .35),
          _label('Profesión', w: FontWeight.w400), _bar(width * .45),
          _label('Domicilio', w: FontWeight.w400), _bar(width * .55),
        ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final old = art != IdentityCardArt.newFront;
    return Container(
      key: Key('identity-card-example-${art.name}'),
      width: width,
      height: width * .72,
      padding: EdgeInsets.all(width * .05),
      decoration: BoxDecoration(
        color: old ? ExpressColors.blue : ExpressColors.tile,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ExpressColors.textFaint),
      ),
      child: _body(),
    );
  }
}
