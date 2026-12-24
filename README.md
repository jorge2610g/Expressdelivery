# Express (Expressdelivery)

App y web de Express para **Taxi, Envíos y pedidos de restaurante (Market)** en Trinidad (Bolivia) e Iquique (Chile).

- **Android:** `com.express.usuario1`, entrypoint `lib/mobile_main.dart`.
- **Web de pasajeros y conductores:** `https://expressviajes.online/` (`lib/web_main.dart`). La versión publicada se ve en `/version.json`.
- **Portal de comercios:** `https://expressviajes.online/restaurantes/`. Su app Android está en `jorge2610g/Express_Restaurante`.
- **Panel:** `https://admin.expressviajes.online/` y app Android «Express Admin», en `jorge2610g/Adminexpress`.
- **Backend:** Supabase `zgpijrznvaskgcmauwxx`.
- Prueba y Producción las decide la cuenta, no la app ni la URL.

## Para empezar

1. [`CLAUDE.md`](CLAUDE.md): reglas permanentes del propietario.
2. [`docs/START_HERE.md`](docs/START_HERE.md): arquitectura, mapa del código y cómo se trabaja.
3. [`docs/ESTADO_ACTUAL.md`](docs/ESTADO_ACTUAL.md): qué está publicado, qué está en curso y qué falta.
4. [`docs/CHANGELOG.md`](docs/CHANGELOG.md): últimos cambios.
5. [`docs/maquetas/LEEME.md`](docs/maquetas/LEEME.md): las cuatro maquetas, que son la guía de las pantallas.

## Comandos

```bash
flutter pub get
flutter analyze
flutter test
flutter run -t lib/mobile_main.dart     # Android
flutter build web -t lib/web_main.dart  # Web; la publica deploy-web.yml al unir en main
```

La web se despliega sola al unir en `main`. El APK solo se genera por orden del propietario («genera APK») con el workflow oficial.
