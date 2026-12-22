import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'benefits_service.dart';
import 'challenge_join_message.dart';
import 'design/express_skeleton.dart';
import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';

String _s(Object? value) => value?.toString().trim() ?? '';

Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

List<Map<String, dynamic>> _list(Object? value) => [
      for (final row in value is List ? value : const [])
        if (row is Map) Map<String, dynamic>.from(row),
    ];

num _num(Object? value) => value is num ? value : num.tryParse(_s(value)) ?? 0;

/// Solo programas para conductores (respaldo del filtro del servidor).
bool _forDrivers(Map<String, dynamic> item) =>
    const {'', 'all', 'drivers'}.contains(_s(_map(item['config'])['audience']));

const _months = [
  '', 'ene', 'feb', 'mar', 'abr', 'may', 'jun', //
  'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
];

/// Lo que el panel configuró de un reto, listo para mostrar.
class DriverChallenge {
  final Map<String, dynamic> raw;
  final Map<String, dynamic> config;
  final Map<String, dynamic> _state;
  DriverChallenge(this.raw)
      : config = _map(raw['config']),
        _state = _map(raw['challenge']);

  String get id => _s(raw['id']);
  String get name => _s(raw['name']).isEmpty ? 'Reto de viajes' : _s(raw['name']);
  bool get exclusive => config['exclusive'] == true;
  bool get enrolled => _state['enrolled'] == true;
  int get goal =>
      _num(_state['goal'] ?? config['trip_goal'] ?? config['trip_threshold'])
          .toInt();
  int get done => enrolled ? _num(_state['completed_trips']).toInt() : 0;
  bool get completed => enrolled && goal > 0 && done >= goal;
  double get progress => goal <= 0 ? 0 : (done / goal).clamp(0.0, 1.0);

  String get reward => config['reward_type'] == 'commission_free'
      ? '${config['commission_free_trips'] ?? config['value'] ?? 0} viajes '
          'sin comisión'
      : 'Bono ${driverMoney(config['value'], raw['currency'])}';

  String get period => switch (_s(config['period'])) {
        'daily' => 'Diario',
        'weekly' => 'Semanal',
        'monthly' => 'Mensual',
        _ => 'Personalizado',
      };

  static String _day(Object? value) {
    final date = DateTime.tryParse(_s(value))?.toLocal();
    return date == null
        ? ''
        : '${date.day.toString().padLeft(2, '0')} ${_months[date.month]}';
  }

  /// «21 dic – 27 dic», o vacío si el reto no tiene fechas.
  String get dates {
    final from = _day(raw['starts_at']), to = _day(raw['ends_at']);
    if (from.isEmpty && to.isEmpty) return '';
    if (to.isEmpty) return 'Desde el $from · sin fecha de fin';
    return from.isEmpty ? 'Hasta el $to' : '$from – $to';
  }

  String get description => _s(raw['description']).isNotEmpty
      ? _s(raw['description'])
      : 'Completa $goal viajes y gana: $reward.';
}

enum _Tab { available, mine, history }

/// «Retos» del conductor: tocar uno explica la meta, el premio y cómo
/// inscribirse.
class DriverChallengesPage extends StatefulWidget {
  final BenefitsService? service;
  const DriverChallengesPage({super.key, this.service});

  @override
  State<DriverChallengesPage> createState() => _DriverChallengesPageState();
}

class _DriverChallengesPageState extends State<DriverChallengesPage> {
  late final BenefitsService _service = widget.service ?? BenefitsService();
  late Future<Map<String, dynamic>> _future =
      _service.overview(role: 'driver');
  _Tab _tab = _Tab.available;

  void _reload() => setState(() {
        _future = _service.overview(role: 'driver');
      });

  Future<void> _open(DriverChallenge reto, String? blockedBy) async {
    final joined = await showDriverSheet<bool>(
      context,
      builder: (_) => [
        _ChallengeInfo(
          reto: reto,
          blockedBy: blockedBy,
          join: () => _service.joinDriverChallenge(reto.id),
        ),
      ],
    );
    if (joined != true || !mounted) return;
    _tab = _Tab.mine;
    _reload();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      duration: Duration(seconds: 7),
      content: Text('Te inscribiste en el reto. $kChallengeFixedPriceNote'),
    ));
  }

  @override
  Widget build(BuildContext context) => DriverFuturePage<Map<String, dynamic>>(
        title: 'Retos',
        future: _future,
        onReload: _reload,
        skeleton: ExpressSkeletonKind.cards,
        errorTitle: 'No se pudieron cargar tus retos',
        builder: (context, data) => [
          DriverSegments<_Tab>(
            options: const [
              (_Tab.available, 'Disponibles'),
              (_Tab.mine, 'Mis retos'),
              (_Tab.history, 'Historial'),
            ],
            value: _tab,
            onChanged: (tab) => setState(() => _tab = tab),
          ),
          ..._content(data),
        ],
      );

  List<Widget> _content(Map<String, dynamic> data) {
    final raw = [
      for (final item in _list(data['items']))
        if (item['type'] == 'driver_challenge' && _forDrivers(item)) item,
    ];
    final all = [for (final item in raw) DriverChallenge(item)];
    switch (_tab) {
      case _Tab.available:
        final rows = all.where((r) => !r.enrolled).toList();
        if (rows.isEmpty) {
          return [_none('No hay retos disponibles en este momento')];
        }
        return [
          const DriverText(
              'Toca un reto para ver la meta, el premio y cómo inscribirte.'),
          for (final reto in rows)
            _card(reto, blockedBy: challengeBlockedBy(reto.raw, raw)),
        ];
      case _Tab.mine:
        final rows = all.where((r) => r.enrolled && !r.completed).toList();
        if (rows.isEmpty) {
          return [_none('Todavía no te has inscrito en un reto')];
        }
        return [
          for (final reto in rows) ...[
            _card(reto, chip: 'Inscrito'),
            DriverProgressCard([
              DriverProgress(
                icon: Icons.flag_rounded,
                label: '${reto.done} de ${reto.goal} viajes',
                value: '${(reto.progress * 100).round()} %',
                progress: reto.progress,
              ),
            ]),
            DriverText('Faltan ${reto.goal - reto.done} viajes para completar.'),
          ],
          const DriverText(kChallengeFixedPriceNote),
        ];
      case _Tab.history:
        final rows = all.where((r) => r.completed).toList();
        final paid = [
          for (final row in _list(data['history']))
            if (_isChallenge(row)) row,
        ];
        if (rows.isEmpty && paid.isEmpty) {
          return [_none('Todavía no hay retos completados')];
        }
        return [
          for (final reto in rows) _card(reto, chip: 'Completado'),
          if (rows.isEmpty)
            DriverSheetCard(children: [
              for (final row in paid) _movement(row, data['currency']),
            ])
          else
            const DriverText(
                'La recompensa se procesa según las reglas del reto.'),
        ];
    }
  }

  Widget _none(String title) => DriverBadgeMessage(
        icon: Icons.emoji_events_rounded,
        tone: DriverTone.wait,
        title: title,
        text: 'Aquí verás la meta y el premio de cada reto.',
      );

  Widget _card(DriverChallenge reto, {String? chip, String? blockedBy}) =>
      DriverSheetCard(children: [
        DriverRow(
          key: ValueKey('reto-${reto.id}'),
          icon: Icons.emoji_events_rounded,
          tone: reto.completed ? DriverTone.ok : DriverTone.wait,
          title: reto.name,
          subtitle: '${reto.goal} viajes · ${reto.reward}',
          subtitle2: [reto.period, reto.dates]
              .where((e) => e.isNotEmpty)
              .join(' · '),
          chip: chip,
          chipTone: DriverTone.ok,
          chevron: true,
          onTap: () => _open(reto, blockedBy),
        ),
      ]);
}

class _ChallengeInfo extends StatefulWidget {
  final DriverChallenge reto;
  final String? blockedBy;
  final Future<void> Function() join;
  const _ChallengeInfo({
    required this.reto,
    required this.blockedBy,
    required this.join,
  });

  @override
  State<_ChallengeInfo> createState() => _ChallengeInfoState();
}

class _ChallengeInfoState extends State<_ChallengeInfo> {
  bool _busy = false;
  String? _error;

  Future<void> _join() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.join();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyChallengeJoinError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final reto = widget.reto;
    final blocked = widget.blockedBy;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DriverBadgeMessage(
          icon: Icons.emoji_events_rounded,
          tone: DriverTone.wait,
          title: reto.name,
          text: reto.description,
        ),
        const SizedBox(height: 8),
        DriverValues([
          ('Meta', '${reto.goal} viajes', DriverValue.normal),
          ('Período', reto.period, DriverValue.normal),
          if (reto.dates.isNotEmpty) ('Fechas', reto.dates, DriverValue.normal),
          ('Premio', reto.reward, DriverValue.total),
        ]),
        const SizedBox(height: 12),
        if (blocked != null)
          DriverBanner(
            tone: DriverTone.wait,
            icon: Icons.lock_rounded,
            title: 'Ya estás inscrito en otro reto',
            text: 'Estás inscrito en «$blocked». Los retos exclusivos no se '
                'combinan.',
          )
        else
          DriverBanner(
            tone: DriverTone.blue,
            icon: Icons.info_rounded,
            title: 'Solo cuentan los viajes con precio fijo',
            text: 'Los viajes normales no cuentan.'
                '${reto.exclusive ? ' Es un reto exclusivo: no se combina con '
                    'otros.' : ''}',
          ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          DriverBanner(
            tone: DriverTone.bad,
            icon: Icons.error_outline_rounded,
            title: 'No se pudo inscribir',
            text: _error,
          ),
        ],
        const SizedBox(height: 14),
        if (!reto.enrolled) ...[
          DriverSheetButton(
            label: _busy ? 'Inscribiendo…' : 'Inscribirme',
            onPressed: _busy || blocked != null ? null : _join,
          ),
          const SizedBox(height: 10),
        ],
        DriverSheetButton(
          label: reto.enrolled ? 'Cerrar' : 'Ahora no',
          outlined: true,
          onPressed: _busy ? null : () => Navigator.pop(context, false),
        ),
      ],
    );
  }
}

bool _isChallenge(Map<String, dynamic> row) {
  final type = _s(row['benefit_type']).toLowerCase();
  return type.contains('challenge') || type.contains('reto');
}

/// Un beneficio ya registrado, con su nombre en español.
Widget _movement(Map<String, dynamic> row, Object? currency) {
  final type = _s(row['benefit_type']).toLowerCase();
  final date = DateTime.tryParse(_s(row['created_at']))?.toLocal();
  final (state, tone) = switch (_s(row['state'])) {
    'approved' => ('', DriverTone.ok),
    'reversed' => ('Anulado', DriverTone.bad),
    _ => ('En revisión', DriverTone.wait),
  };
  final reversed = tone == DriverTone.bad;
  return DriverRow(
    icon: Icons.redeem_rounded,
    title: _isChallenge(row)
        ? 'Reto completado'
        : type.contains('referral')
            ? 'Referido completado'
            : type.contains('coupon')
                ? 'Cupón de un viaje'
                : 'Beneficio Express',
    subtitle: date == null
        ? null
        : '${date.day.toString().padLeft(2, '0')}/'
            '${date.month.toString().padLeft(2, '0')}/${date.year}',
    value: '${reversed ? '' : '+ '}'
        '${driverMoney(row['amount'], row['currency_code'] ?? currency ?? 'BOB')}',
    valueGreen: tone == DriverTone.ok,
    chip: state.isEmpty ? null : state,
    chipTone: tone,
  );
}

/// «Referidos» del conductor: su código, quién lo invitó y lo ganado.
class DriverReferralsPage extends StatefulWidget {
  final BenefitsService? service;
  const DriverReferralsPage({super.key, this.service});

  @override
  State<DriverReferralsPage> createState() => _DriverReferralsPageState();
}

class _DriverReferralsPageState extends State<DriverReferralsPage> {
  late final BenefitsService _service = widget.service ?? BenefitsService();
  late Future<(Map<String, dynamic>, Map<String, dynamic>)> _future = _load();
  final _code = TextEditingController();
  bool _saving = false;
  bool _failed = false;

  Future<(Map<String, dynamic>, Map<String, dynamic>)> _load() =>
      (_service.driverReferralStatus(), _service.overview(role: 'driver')).wait;

  void _reload() => setState(() {
        _future = _load();
      });

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  Future<void> _copy(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) _snack('Código copiado.');
  }

  Future<void> _apply() async {
    if (_saving || _code.text.trim().isEmpty) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await _service.applyDriverReferralCode(_code.text);
      if (!mounted) return;
      _code.clear();
      _saving = false;
      _reload();
      _snack('Código de referido registrado. Tu recompensa se activará según '
          'las condiciones del programa.');
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      DriverFuturePage<(Map<String, dynamic>, Map<String, dynamic>)>(
        title: 'Referidos',
        future: _future,
        onReload: _reload,
        errorTitle: 'No se pudieron cargar los referidos',
        builder: (context, data) => _content(data.$1, data.$2),
      );

  List<Widget> _content(
      Map<String, dynamic> referral, Map<String, dynamic> overview) {
    final active = referral['program_active'] == true;
    final eligible = referral['eligible'] != false;
    final code = _s(referral['code']);
    final history = _list(overview['history']);
    final others = [
      for (final item in _list(overview['items']))
        if (!const {'referral', 'driver_challenge'}.contains(item['type']) &&
            _forDrivers(item))
          item,
    ];
    return [
      DriverBadgeMessage(
        icon: Icons.group_rounded,
        title: active ? 'Invita a otro conductor' : 'No hay referidos por ahora',
        text: !eligible
            ? 'Necesitas un perfil de conductor con una zona activa para '
                'participar.'
            : !active
                ? 'Cuando haya un programa en tu zona, tu código aparecerá '
                    'aquí.'
                : referral['program_type'] == 'referral'
                    ? 'Recibe la recompensa configurada cuando tu referido '
                        'complete ${referral['min_paid_trips'] ?? 1} viajes '
                        'pagados.'
                    : referral['commission_basis'] == 'company_trip'
                        ? 'Recibe ${referral['percent'] ?? 0} % de la comisión '
                            'de Express por cada viaje pagado de tu referido.'
                        : 'Recibe la comisión configurada cuando tu referido '
                            'pague un plan.',
      ),
      if (active && code.isNotEmpty) ...[
        DriverValues([
          ('Tu código', code, DriverValue.normal),
          (
            'Conductores referidos',
            '${referral['referrals'] ?? 0}',
            DriverValue.normal
          ),
          (
            'Acreditado',
            driverMoney(referral['credited_total'], referral['currency'] ?? 'BOB'),
            DriverValue.total
          ),
        ]),
        DriverSheetButton(label: 'Copiar código', onPressed: () => _copy(code)),
      ],
      if (active && eligible) ...[
        const DriverHeading('¿Te invitó otro conductor?'),
        if (referral['has_referrer'] == true)
          const DriverText('Ya tienes un conductor invitador registrado.')
        else ...[
          DriverField(
            controller: _code,
            label: 'Código del conductor que te invitó',
            capitalization: TextCapitalization.characters,
          ),
          if (_failed)
            const DriverBanner(
              tone: DriverTone.bad,
              icon: Icons.error_outline_rounded,
              title: 'No se pudo registrar el código',
              text: 'Verifica que sea válido y que el programa esté activo en '
                  'tu zona.',
            ),
          DriverSheetButton(
            label: _saving ? 'Registrando…' : 'Registrar invitador',
            outlined: true,
            onPressed: _saving ? null : _apply,
          ),
        ],
      ],
      if (others.isNotEmpty) ...[
        const DriverHeading('Otros beneficios'),
        DriverSheetCard(children: [for (final item in others) _other(item)]),
      ],
      if (active || history.isNotEmpty) ...[
        const DriverHeading('Historial de beneficios'),
        if (history.isEmpty)
          const DriverText('Todavía no hay movimientos de beneficios.')
        else
          DriverSheetCard(children: [
            for (final row in history) _movement(row, overview['currency']),
          ]),
      ],
    ];
  }

  Widget _other(Map<String, dynamic> item) {
    final config = _map(item['config']);
    final value = config['value'];
    final code = _s(config['code']);
    final description = _s(item['description']);
    return DriverRow(
      icon: Icons.redeem_rounded,
      title: _s(item['name']).isEmpty ? 'Beneficio Express' : _s(item['name']),
      subtitle: value == null
          ? (description.isEmpty ? null : description)
          : [
              config['discount_type'] == 'percent'
                  ? '$value % de descuento'
                  : driverMoney(value, item['currency']),
              if (description.isNotEmpty) description,
            ].join(' · '),
      chip: code.isEmpty ? null : code,
      chipTone: DriverTone.blue,
      onTap: code.isEmpty ? null : () => _copy(code),
    );
  }
}
