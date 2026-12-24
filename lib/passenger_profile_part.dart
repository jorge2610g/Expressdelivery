part of 'express_account_pages.dart';

// Perfil del pasajero (ESPECIFICACION.md, sección 4.13). Mismo contenido y orden
// de hoy con la paleta única; «Mis pedidos de comida y súper» sale porque el
// Historial único ya los incluye y abre su seguimiento. El conductor sigue con
// su Perfil de siempre.

/// «¿Cerrar sesión?» antes de salir desde el Perfil.
Future<bool> confirmPassengerSignOut(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Cerrar sesión?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    ) ??
    false;

class _PassengerProfileBody extends StatelessWidget {
  final ExpressService service;
  final String displayName;
  final String email;
  /// Foto de perfil comprobada del pasajero.
  final String? photoPath;

  /// Cambiar la foto; null si la comprobación está apagada en su zona.
  final VoidCallback? onChangePhoto;
  final String? avatarPath;
  final String? avatarUrl;
  final int completedTrips;
  final String memberYear;

  /// Texto de «Conducir con Express» (o null si no aplica, p. ej. en la web).
  final String? modeTitle;
  final VoidCallback onMode;
  final VoidCallback onEdit;
  final VoidCallback onSavedAddresses;
  final VoidCallback onSafety;
  final VoidCallback onExit;
  final Set<String> activeServices;
  final VoidCallback? onAvisos;
  final VoidCallback? onRatings;
  final VoidCallback? onSupport;
  final VoidCallback? onPrivacy;
  final VoidCallback? onBenefits;
  final void Function(Map<String, dynamic> route, bool reverse)?
      onStartTripFromHistory;
  final Future<PackageInfo> packageInfoFuture;

  const _PassengerProfileBody({
    required this.service,
    required this.displayName,
    required this.email,
    required this.photoPath,
    required this.onChangePhoto,
    required this.avatarPath,
    required this.avatarUrl,
    required this.completedTrips,
    required this.memberYear,
    required this.modeTitle,
    required this.onMode,
    required this.onEdit,
    required this.onSavedAddresses,
    required this.onSafety,
    required this.onExit,
    required this.activeServices,
    required this.onAvisos,
    required this.onRatings,
    required this.onSupport,
    required this.onPrivacy,
    required this.onBenefits,
    required this.onStartTripFromHistory,
    required this.packageInfoFuture,
  });

  void _push(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final muted = _hubMutedText(context);
    return ColoredBox(
      color: PassengerPalette.surface(context),
      child: ListView(
        padding: EdgeInsets.fromLTRB(18, 14, 18, passengerBarInset(context)),
        children: [
          Row(
            children: [
              const SizedBox(width: 48),
              Expanded(
                child: Text(
                  'Perfil',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w900,
                    color: _hubText(context),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Ayuda',
                onPressed: onSupport ??
                    () => _push(
                          context,
                          ExpressHelpPage(service: service, driver: false),
                        ),
                icon: const Icon(Icons.help_outline_rounded),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Center(
            child: PassengerPortrait(
              path: photoPath,
              onChange: onChangePhoto,
              fallback: _ProfileHubPortrait(
                driverPhotoPath: avatarPath,
                fallbackUrl: avatarUrl,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            displayName,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w900,
              color: _hubText(context),
            ),
          ),
          if (email.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                email,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: muted),
              ),
            ),
          const WhatsAppStatusChip(passenger: true),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _PassengerStat(
                  value: completedTrips.toString(),
                  label: 'Viajes',
                ),
              ),
              Expanded(
                child: _PassengerStat(
                  value: '—',
                  label: 'Calificación',
                  // Al tocarla abre Calificaciones (pantalla nueva).
                  onTap: onRatings,
                ),
              ),
              Expanded(
                child: _PassengerStat(value: memberYear, label: 'Miembro desde'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            'Cuenta',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: _hubText(context),
            ),
          ),
          const SizedBox(height: 8),
          _ProfileMenu(
            items: [
              _ProfileAction(
                icon: Icons.person_outline,
                title: 'Editar perfil',
                onTap: onEdit,
              ),
              _ProfileAction(
                icon: Icons.credit_card_outlined,
                title: 'Métodos de pago',
                onTap: () => _push(
                  context,
                  ExpressPaymentMethodsPage(service: service, driver: false),
                ),
              ),
              _ProfileAction(
                icon: Icons.account_balance_wallet_outlined,
                title: 'Mi billetera',
                onTap: () => _push(
                  context,
                  ExpressWalletPage(service: service, driver: false),
                ),
              ),
              _ProfileAction(
                icon: Icons.location_on_outlined,
                title: 'Lugares guardados',
                onTap: onSavedAddresses,
              ),
              // «Cupones y beneficios» solo estaba en el menú ☰ del inicio, que
              // desaparece: queda aquí, en Cuenta.
              if (onBenefits != null)
                _ProfileAction(
                  icon: Icons.card_giftcard_outlined,
                  title: 'Cupones y beneficios',
                  onTap: onBenefits!,
                ),
              _ProfileAction(
                icon: Icons.history_rounded,
                title: 'Historial',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (historyContext) => ExpressHistoryPage(
                      service: service,
                      driver: false,
                      activeServices: activeServices,
                      onStartTripFromHistory: onStartTripFromHistory == null
                          ? null
                          : (route, reverse) {
                              onStartTripFromHistory!(route, reverse);
                              // Cierra el historial; el detalle se cierra solo.
                              if (historyContext.mounted) {
                                Navigator.pop(historyContext);
                              }
                            },
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'Soporte y seguridad',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: _hubText(context),
            ),
          ),
          const SizedBox(height: 8),
          _ProfileMenu(
            items: [
              _ProfileAction(
                icon: Icons.notifications_none_rounded,
                title: 'Avisos',
                onTap: onAvisos ??
                    () => _push(context, ExpressCenterPage(service: service)),
              ),
              if (onRatings != null)
                _ProfileAction(
                  icon: Icons.star_border_rounded,
                  title: 'Calificaciones',
                  onTap: onRatings!,
                ),
              _ProfileAction(
                icon: Icons.help_outline_rounded,
                title: 'Ayuda y soporte',
                onTap: onSupport ??
                    () => _push(
                          context,
                          ExpressHelpPage(service: service, driver: false),
                        ),
              ),
              _ProfileAction(
                icon: Icons.shield_outlined,
                title: 'Contactos de confianza',
                onTap: onSafety,
              ),
              _ProfileAction(
                icon: Icons.privacy_tip_outlined,
                title: 'Privacidad y datos',
                onTap: onPrivacy ??
                    () => _push(
                        context, ExpressPrivacyDataPage(service: service)),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _ProfileMenu(
            items: [
              if (modeTitle != null)
                _ProfileAction(
                  icon: Icons.swap_horiz_rounded,
                  title: modeTitle!,
                  onTap: onMode,
                ),
              _ProfileAction(
                icon: Icons.logout_rounded,
                title: 'Cerrar sesión',
                danger: true,
                onTap: () async {
                  if (await confirmPassengerSignOut(context)) onExit();
                },
              ),
            ],
          ),
          const SizedBox(height: 18),
          // Redes sociales de Express: también solo estaban en el menú ☰.
          const Center(child: ExpressSocialLinksRow(audience: 'passenger')),
          FutureBuilder<PackageInfo>(
            future: packageInfoFuture,
            builder: (context, snapshot) {
              final info = snapshot.data;
              // «Preview» solo en cuentas de prueba.
              final suffix = ExpressRuntimeChannel.previewMode ? ' · Preview' : '';
              final label = info == null
                  ? 'Versión…$suffix'
                  : 'Versión ${info.version} (${info.buildNumber})$suffix';
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PassengerStat extends StatelessWidget {
  final String value;
  final String label;
  final VoidCallback? onTap;

  const _PassengerStat({required this.value, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            color: _hubText(context),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10, color: _hubMutedText(context)),
        ),
      ],
    );
    if (onTap == null) return content;
    return Semantics(
      button: true,
      label: 'Ver mis calificaciones',
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: content,
        ),
      ),
    );
  }
}
