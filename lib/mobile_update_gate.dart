import 'dart:async';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/supabase_client.dart';

import 'design/express_tokens.dart';
class AndroidReleaseUpdateGate extends StatefulWidget {
  final Widget child;

  const AndroidReleaseUpdateGate({
    super.key,
    required this.child,
  });

  @override
  State<AndroidReleaseUpdateGate> createState() =>
      _AndroidReleaseUpdateGateState();
}

class _AndroidReleaseUpdateGateState extends State<AndroidReleaseUpdateGate> {
  Timer? timer;
  Map<String, dynamic>? release;
  int currentBuild = 0;
  bool hidden = false;
  int? dismissedBuild;
  bool checking = false;

  @override
  void initState() {
    super.initState();
    _check();
    timer = Timer.periodic(
      const Duration(minutes: 15),
      (_) => _check(),
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    if (checking) return;
    checking = true;
    try {
      final info = await PackageInfo.fromPlatform();
      final build = int.tryParse(info.buildNumber) ?? 0;
      final raw = await supabase.rpc(
        'latest_app_release',
        params: {'p_platform': 'android'},
      );

      Map<String, dynamic>? next;
      if (raw is Map) {
        final map = Map<String, dynamic>.from(raw);
        final remote = (map['build_number'] as num?)?.toInt() ??
            int.tryParse(map['build_number']?.toString() ?? '') ??
            0;
        if (remote > build) next = map;
      }

      if (!mounted) return;
      setState(() {
        currentBuild = build;
        release = next;
        if (next == null ||
            (next['build_number'] as num?)?.toInt() != dismissedBuild) {
          hidden = false;
        }
      });
    } catch (_) {
      // La app sigue funcionando si no se puede consultar una actualización.
    } finally {
      checking = false;
    }
  }

  Future<void> _open(String? value) async {
    if (value == null || value.trim().isEmpty) return;
    final uri = Uri.tryParse(value.trim());
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final data = release;
    if (data == null || hidden) return widget.child;

    final mandatory = data['mandatory'] == true;
    final version = data['version_name']?.toString() ?? 'Nueva versión';
    final build = data['build_number']?.toString() ?? '';
    final notes = data['changelog']?.toString().trim() ?? '';
    // Official Google Play URI for the single Production package.
    // Old app_releases rows might not have stored play_store_url, so
    // Production still has a safe store destination without APK sideloads.
    final storedPlay = data['play_store_url']?.toString().trim() ?? '';
    final play = storedPlay.startsWith(
        'https://play.google.com/store/apps/details?id=com.express.usuario1')
        ? storedPlay
        : 'https://play.google.com/store/apps/details?id=com.express.usuario1';

    final card = Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 460),
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: ExpressColors.blue,
          borderRadius: BorderRadius.circular(22),
          boxShadow: const [
            BoxShadow(
              color: ExpressOverlay.blackA1F,
              blurRadius: 28,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                CircleAvatar(
                  backgroundColor: ExpressColors.blue,
                  child: Icon(
                    Icons.system_update_alt_rounded,
                    color: Colors.white,
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Actualización disponible',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Express v$version · build $build',
              style: const TextStyle(
                color: ExpressColors.tile,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                notes,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: ExpressColors.border,
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Tu build actual es $currentBuild.',
              style: const TextStyle(
                color: ExpressColors.textFaint,
                fontSize: 10,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                // Official Play installations update through the store.
                // Do not offer direct APK download for this package.
                if (play.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () => _open(play),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.shop_2_outlined),
                    label: const Text('Play Store'),
                  ),
                if (!mandatory)
                  TextButton(
                    onPressed: () => setState(() {
                      dismissedBuild = int.tryParse(build);
                      hidden = true;
                    }),
                    style: TextButton.styleFrom(
                      foregroundColor: ExpressColors.border,
                    ),
                    child: const Text('Más tarde'),
                  ),
              ],
            ),
            if (mandatory) ...[
              const SizedBox(height: 8),
              const Text(
                'Esta actualización es obligatoria para continuar.',
                style: TextStyle(
                  color: ExpressColors.danger,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );

    if (mandatory) {
      return Stack(
        children: [
          Positioned.fill(child: widget.child),
          const Positioned.fill(
            child: ModalBarrier(
              dismissible: false,
              color: ExpressOverlay.blackA99,
            ),
          ),
          Positioned.fill(
            child: SafeArea(
              child: Center(child: SingleChildScrollView(child: card)),
            ),
          ),
        ],
      );
    }

    return Stack(
      children: [
        Positioned.fill(child: widget.child),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: SafeArea(
            bottom: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: card,
            ),
          ),
        ),
      ],
    );
  }
}
