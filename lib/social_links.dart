import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/supabase_client.dart';

import 'design/passenger_palette.dart';

/// Enlaces de redes sociales de Express (TikTok, Facebook, Instagram).
///
/// Los enlaces se editan desde Adminexpress, generales, por país o por ciudad.
/// La RPC pública `app_social_links_public_v1` ya los devuelve resueltos para la
/// ciudad de la cuenta. Se piden cada vez que se abre el menú, porque la ciudad
/// o la cuenta pueden haber cambiado; mientras llegan se ven los últimos de esa
/// cuenta. Si la carga falla o un enlace está vacío, no se muestra ese botón; si
/// no hay ninguno, no se muestra nada y el menú sigue igual.
class ExpressSocialLinksRow extends StatefulWidget {
  const ExpressSocialLinksRow({super.key, required this.audience, this.label});

  /// 'passenger' o 'driver'.
  final String audience;

  /// Texto antes de los iconos; solo se ve si hay alguna red.
  final String? label;

  @override
  State<ExpressSocialLinksRow> createState() => _ExpressSocialLinksRowState();
}

class _ExpressSocialLinksRowState extends State<ExpressSocialLinksRow> {
  late final Future<SocialLinks> _links = _cache.refresh();

  String get audience => widget.audience;
  String? get label => widget.label;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<SocialLinks>(
      future: _links,
      initialData: _cache.last,
      builder: (context, snapshot) {
        final links = snapshot.data?[audience] ?? const <String, String>{};
        final buttons = <Widget>[
          for (final network in _networks)
            if (links[network.key] != null)
              _SocialButton(network: network, url: links[network.key]!),
        ];
        if (buttons.isEmpty) return const SizedBox.shrink();
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (label != null) ...[
              Text(
                label!,
                style: TextStyle(
                  color: PassengerPalette.muted(context),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
            ],
            ...buttons,
          ],
        );
      },
    );
  }
}

class _SocialNetwork {
  const _SocialNetwork({
    required this.key,
    required this.label,
    required this.asset,
  });

  final String key;
  final String label;
  final String asset;
}

const List<_SocialNetwork> _networks = [
  _SocialNetwork(
    key: 'tiktok',
    label: 'TikTok de Express',
    asset: 'assets/social/tiktok.png',
  ),
  _SocialNetwork(
    key: 'facebook',
    label: 'Facebook de Express',
    asset: 'assets/social/facebook.png',
  ),
  _SocialNetwork(
    key: 'instagram',
    label: 'Instagram de Express',
    asset: 'assets/social/instagram.png',
  ),
];

/// Enlaces por público ('passenger' o 'driver') y red.
typedef SocialLinks = Map<String, Map<String, String>>;

final _cache = SocialLinksCache(
  account: _currentAccount,
  fetch: () => supabase
      .rpc('app_social_links_public_v1')
      .timeout(const Duration(seconds: 8)),
);

String? _currentAccount() {
  try {
    return supabase.auth.currentUser?.id;
  } catch (_) {
    return null;
  }
}

/// Guarda los últimos enlaces de la cuenta abierta. Los de otra cuenta no se
/// muestran: puede ser de otra ciudad.
class SocialLinksCache {
  SocialLinksCache({required this.account, required this.fetch});

  final String? Function() account;
  final Future<dynamic> Function() fetch;

  String? _owner;
  SocialLinks? _saved;

  SocialLinks? get last => _owner == account() ? _saved : null;

  /// Pide los enlaces. Si falla, deja los últimos que se vieron.
  Future<SocialLinks> refresh() async {
    final owner = account();
    try {
      final links = parseSocialLinks(await fetch());
      if (owner == account()) {
        _owner = owner;
        _saved = links;
      }
    } catch (_) {
      // El menú sigue igual sin conexión.
    }
    return last ?? const {};
  }
}

SocialLinks parseSocialLinks(dynamic raw) {
  final result = <String, Map<String, String>>{};
  if (raw is! Map) return result;
  for (final audience in const ['passenger', 'driver']) {
    final block = raw[audience];
    if (block is! Map) continue;
    final links = <String, String>{};
    block.forEach((key, value) {
      final url = value is String ? value.trim() : '';
      if (url.startsWith('https://')) {
        links[key.toString()] = url;
      }
    });
    result[audience] = links;
  }
  return result;
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({required this.network, required this.url});

  final _SocialNetwork network;
  final String url;

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('No se pudo abrir el enlace')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: network.label,
      child: Tooltip(
        message: network.label,
        child: SizedBox(
          width: 40,
          height: 40,
          child: InkResponse(
            onTap: () => _open(context),
            radius: 20,
            customBorder: const CircleBorder(),
            child: Center(
              child: ClipOval(
                child: Image.asset(
                  network.asset,
                  width: 34,
                  height: 34,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
