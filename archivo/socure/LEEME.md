# Socure (guardado, fuera de uso)

Verificación de identidad con Socure, quitada de la app el 2026-12-21 (#1019) y guardada aquí por si se vuelve a necesitar.

- `functions/`: las Edge Functions `socure-docv-start` y `socure-docv-webhook` (antes en `supabase/functions/`).
- `socure_docv_contract_test.dart`: el test que las revisaba (antes en `test/`; aquí no se ejecuta).
- `migracion_referencia_...sql`: copia solo de lectura. La migración original sigue en `supabase/migrations/` porque ya está aplicada y no se puede mover ni editar.
- La pantalla de la app está en el historial: `git show 321731f:lib/socure_verification_page.dart`.

Para volver a usarlo: devolver `functions/` a `supabase/functions/`, el test a `test/` y recuperar la pantalla desde el historial.
