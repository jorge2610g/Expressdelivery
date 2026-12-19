# Política de documentación: Expressdelivery

Regla base: **si cambia el código o la base de datos, cambia la documentación en el mismo PR.**

## Qué archivo se actualiza

| Cuándo | Archivo |
|---|---|
| Siempre que se une un PR | `docs/CHANGELOG.md`: una línea con fecha, número de PR, qué cambia para el usuario y la migración si la hay |
| Cambia lo publicado (web, panel, build, `app_releases`), se aplica una migración, se abre o se cierra un pendiente | `docs/ESTADO_ACTUAL.md`, cambiando también la fecha del título |
| Cambia cómo funciona un módulo | La guía del módulo en `docs/modulos/`. Si el módulo es grande y no tiene guía, se crea una |
| Cambia la forma de trabajar, la arquitectura o una regla | `docs/START_HERE.md` y `AGENTS.md` |
| El propietario da una regla permanente | `CLAUDE.md` |

## Cómo escribir

- En español, en frases cortas.
- Separar lo **comprobado en CI o en la base de datos** de lo **comprobado en un teléfono real**.
- No anotar como hecho algo que no se verificó. Un workflow verde sin artefacto real no es un build publicado.
- Nunca escribir secretos, tokens ni contraseñas.

## Documentos viejos

- No se reescribe la historia. Un documento que deja de ser cierto se mueve a `docs/historico/` y se quita de los índices.
- No mover `docs/ci/` ni `docs/pending_migrations/`, porque los usan el CI y algunas pruebas.

## Antes de dar una tarea por terminada

- [ ] Código, pruebas y CI en verde.
- [ ] `docs/CHANGELOG.md` actualizado.
- [ ] `docs/ESTADO_ACTUAL.md` actualizado, si cambió el estado.
- [ ] La guía del módulo está al día.
- [ ] Los pendientes nuevos están anotados.
