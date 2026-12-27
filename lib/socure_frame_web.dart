// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';

int _viewCounter = 0;

/// La página de Socure dentro de Express. `onDone`: el conductor terminó (`web/socure-listo.html`).
Widget? socureFrame(Uri url, VoidCallback onDone) => _SocureFrame(url: url, onDone: onDone);

class _SocureFrame extends StatefulWidget {
  final Uri url;
  final VoidCallback onDone;

  const _SocureFrame({required this.url, required this.onDone});

  @override
  State<_SocureFrame> createState() => _SocureFrameState();
}

class _SocureFrameState extends State<_SocureFrame> {
  final String _viewType = 'express-socure-${_viewCounter++}';
  late final html.IFrameElement _frame;
  StreamSubscription<html.MessageEvent>? _messages;

  @override
  void initState() {
    super.initState();
    _frame = html.IFrameElement()
      ..allow = 'camera; microphone; geolocation; fullscreen'
      ..title = 'Verificar identidad'
      ..src = widget.url.toString()
      ..style.border = '0'
      ..style.width = '100%'
      ..style.height = '100%';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) => _frame);
    _messages = html.window.onMessage.listen((event) {
      if (event.origin == html.window.location.origin && event.data == 'socure-listo') {
        widget.onDone();
      }
    });
  }

  @override
  void dispose() {
    _messages?.cancel();
    _frame.src = 'about:blank'; // apaga la cámara
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: _viewType);
}
