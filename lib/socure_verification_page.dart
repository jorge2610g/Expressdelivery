import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'design/express_tokens.dart';

/// Verificación de identidad con Socure DocV. Solo se abre cuando el
/// interruptor por alcance `socure_docv_enabled` está encendido.
class SocureVerificationPage extends StatefulWidget {
  const SocureVerificationPage({super.key});

  @override
  State<SocureVerificationPage> createState() => _SocureVerificationPageState();
}

class _SocureVerificationPageState extends State<SocureVerificationPage>
    with WidgetsBindingObserver {
  String? _status;
  bool _loading = true;
  bool _starting = false;
  String? _error;
  String _country = 'BO';

  static const _countries = <(String, String)>[
    ('BO', 'Bolivia'),
    ('CL', 'Chile'),
    ('PE', 'Perú'),
    ('AR', 'Argentina'),
  ];

  SupabaseClient get _supabase => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadStatus();
  }

  Future<void> _loadStatus() async {
    if (mounted) setState(() => _loading = true);
    try {
      final rows = await _supabase
          .from('socure_docv_checks')
          .select('status')
          .order('created_at', ascending: false)
          .limit(1);
      final list = rows as List;
      if (!mounted) return;
      setState(() {
        _status = list.isEmpty
            ? null
            : (list.first as Map)['status']?.toString();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'No pudimos cargar tu estado. Intenta de nuevo.';
      });
    }
  }

  String _messageFor(String? code) {
    switch (code) {
      case 'feature_off':
        return 'La verificación no está disponible para tu cuenta.';
      case 'invalid_country':
        return 'Elige un país válido.';
      case 'too_many':
        return 'Hiciste muchos intentos hoy. Prueba mañana.';
      default:
        return 'No pudimos iniciar la verificación. Intenta de nuevo.';
    }
  }

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _error = null;
    });
    String? failure;
    try {
      final res = await _supabase.functions.invoke(
        'socure-docv-start',
        body: {
          'redirect_url': 'https://expressviajes.online/',
          'document_country': _country,
        },
      );
      final data = res.data;
      final url = data is Map ? data['capture_url']?.toString() : null;
      final uri = url == null ? null : Uri.tryParse(url);
      if (uri == null) {
        failure = _messageFor(data is Map ? data['error']?.toString() : null);
      } else {
        final opened = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        if (!opened) failure = _messageFor(null);
      }
    } on FunctionException catch (e) {
      final d = e.details;
      failure = _messageFor(d is Map ? d['error']?.toString() : null);
    } catch (_) {
      failure = _messageFor(null);
    }
    if (!mounted) return;
    setState(() {
      _starting = false;
      _error = failure;
    });
  }

  ({IconData icon, Color color, String text}) _view() {
    switch (_status) {
      case 'pending':
        return (
          icon: Icons.hourglass_top_rounded,
          color: ExpressColors.blue,
          text:
              'Verificación en curso. Si ya terminaste, puede tardar unos minutos.',
        );
      case 'accepted':
        return (
          icon: Icons.check_circle_rounded,
          color: ExpressColors.mint,
          text: 'Identidad verificada',
        );
      case 'rejected':
        return (
          icon: Icons.cancel_rounded,
          color: ExpressColors.coral,
          text:
              'No pudimos verificar tu identidad. Puedes intentarlo otra vez.',
        );
      case 'review':
        return (
          icon: Icons.pending_actions_rounded,
          color: ExpressColors.blue,
          text: 'Tu verificación quedó en revisión.',
        );
      case 'error':
        return (
          icon: Icons.error_outline_rounded,
          color: ExpressColors.coral,
          text: 'Hubo un problema. Intenta otra vez.',
        );
      default:
        return (
          icon: Icons.badge_outlined,
          color: ExpressColors.blue,
          text:
              'Toma una foto de tu carnet y una selfie. Lo revisa Socure y no guardamos las fotos en Express.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _view();
    final accepted = _status == 'accepted';
    return Scaffold(
      backgroundColor: ExpressColors.surface,
      appBar: AppBar(
        backgroundColor: ExpressColors.surface,
        foregroundColor: ExpressColors.text,
        elevation: 0,
        title: Text('Verificar identidad', style: ExpressType.heading),
      ),
      body: SafeArea(
        child: _loading && _status == null && _error == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(ExpressSpace.xl),
                children: [
                  Container(
                    padding: const EdgeInsets.all(ExpressSpace.lg),
                    decoration: BoxDecoration(
                      color: ExpressColors.raised,
                      borderRadius: BorderRadius.circular(ExpressRadii.card),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(v.icon, color: v.color, size: 28),
                        const SizedBox(width: ExpressSpace.md),
                        Expanded(
                          child: Text(
                            v.text,
                            style: accepted
                                ? ExpressType.bodyStrong
                                : ExpressType.body,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: ExpressSpace.md),
                    Text(
                      _error!,
                      style: ExpressType.body.copyWith(
                        color: ExpressColors.coral,
                      ),
                    ),
                  ],
                  const SizedBox(height: ExpressSpace.xxl),
                  ...[
                    Text('País de tu carnet', style: ExpressType.bodyStrong),
                    const SizedBox(height: ExpressSpace.sm),
                    Wrap(
                      spacing: ExpressSpace.sm,
                      runSpacing: ExpressSpace.sm,
                      children: [
                        for (final c in _countries)
                          ChoiceChip(
                            label: Text(c.$2, style: ExpressType.body),
                            selected: _country == c.$1,
                            backgroundColor: ExpressColors.raised,
                            selectedColor: ExpressColors.raised,
                            onSelected: _starting
                                ? null
                                : (_) => setState(() => _country = c.$1),
                          ),
                      ],
                    ),
                    const SizedBox(height: ExpressSpace.lg),
                  ],
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: ExpressColors.blue,
                        foregroundColor: ExpressColors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            ExpressRadii.control,
                          ),
                        ),
                      ),
                      onPressed: _starting ? null : _start,
                      child: _starting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: ExpressColors.surface,
                              ),
                            )
                          : Text(
                              accepted
                                  ? 'Verificar de nuevo'
                                  : 'Empezar verificación',
                              style: ExpressType.bodyStrong.copyWith(
                                color: ExpressColors.surface,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: ExpressSpace.md),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: ExpressColors.raised,
                        foregroundColor: ExpressColors.text,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            ExpressRadii.control,
                          ),
                        ),
                      ),
                      onPressed: _loading ? null : _loadStatus,
                      child: Text(
                        'Ya terminé, revisar resultado',
                        style: ExpressType.bodyStrong,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
