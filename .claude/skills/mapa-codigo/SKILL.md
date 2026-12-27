---
name: mapa-codigo
description: Mapa del código de Express, del panel (Adminexpress) y de Express Aliados. Usar antes de cambiar o explicar algo del código, para saber en qué archivo está, quién lo usa, qué tablas toca y qué se puede dañar, sin leer archivos enteros. También cuando pidan ver, actualizar o abrir el mapa.
---

# Mapa del código

Desde la raíz del repositorio:

| Para | Comando |
|---|---|
| Encontrar dónde está algo (en español o inglés) | `python3 scripts/mapa_codigo/mapa.py buscar billetera` |
| Ver qué usa y quién lo usa | `python3 scripts/mapa_codigo/mapa.py ver express_service.dart` |
| Saber qué puede afectar un cambio y qué pruebas lo nombran | `python3 scripts/mapa_codigo/mapa.py impacto marketplace_orders` |
| Crear la página interactiva | `python3 scripts/mapa_codigo/mapa.py html` |
| Saber si las tablas guardadas están al día | `python3 scripts/mapa_codigo/mapa.py revisar` |
| Guardar las tablas en el repositorio | `python3 scripts/mapa_codigo/mapa.py actualizar` |

`--todo` muestra las listas completas.

**`--todos` une los tres repositorios** (Expressdelivery, Adminexpress y Express_Restaurante), que comparten base de datos. Usarlo al cambiar una tabla, una función SQL o una Edge Function: `impacto marketplace_orders --todos` dice también qué pantallas del panel y de Aliados dependen de ella. Descarga una copia de solo lectura en `.mapa-codigo/repos/` y la renueva cada hora; no editar ahí.

## Mantenerlo al día en cada cambio

Orden del propietario (2026-12-27): cada cosa que se agrega, mejora o quita, sea de pasajero, conductor, restaurante o admin, queda reflejada en el mapa en el mismo PR.

1. **Antes de consultar:** `git fetch origin main` y trabajar sobre lo último. El mapa lee los archivos que tienes delante; una copia vieja da un mapa viejo.
2. **Pantallas, servicios y Edge Functions:** no hay que anotar nada, se leen en cada consulta. Al terminar, `buscar` lo que agregaste: debe salir. Si quitaste algo, no debe salir.
3. **Si agregaste o cambiaste una migración:** `actualizar` e incluir `base_datos.json` en el PR. `revisar` debe decir que está al día. Si dos ramas chocan en ese archivo, no unirlo a mano: traer `main` y volver a ejecutar `actualizar`.
4. **Si la migración es de Expressdelivery**, Adminexpress y Express_Restaurante guardan su propia copia y `revisar` no lo nota allí. Ejecutar `actualizar` en los dos después de unir. Mientras tanto, consultar con `--todos`.
5. **Si una función nueva no sale con el nombre que usa el propietario,** agregar esa palabra a `ALIAS` en `mapa.py`; si cae en una zona equivocada, corregir `AREAS`. Copiar `mapa.py` a los otros dos repositorios.
6. **Actualizar el resumen del estado** del repositorio si cambió lo publicado o lo pendiente.

## Cómo usarlo

1. `buscar` lo que pide el propietario y elegir el archivo.
2. `impacto` de lo que se va a cambiar.
3. Abrir solo la parte necesaria, con una búsqueda dentro del archivo. No leer enteros los archivos grandes, como `lib/video_style_home.dart`.
4. Confirmar en el código. El mapa es una guía, no una prueba.

## Límites

- No sigue una función SQL que llama a otra, ni los disparadores. Si aparece «Funciones SQL sin tablas conocidas», buscarla en `supabase/migrations/`.
- Una función o tabla borrada con `drop` puede seguir saliendo si el código todavía la nombra. Confirmarlo en `supabase/migrations/`.
- Que algo no salga no prueba que no exista: buscarlo también con `grep`.
- No detecta nombres de función armados con variables. Sin `--todos` solo ve su propio repositorio.
- En Adminexpress y Express_Restaurante, las tablas de las funciones que viven en Expressdelivery salen de `base_datos.json`. Si parecen atrasadas, usar `--todos` o `actualizar`.
- Las pantallas de Express Aliados se cambian en Expressdelivery y se traen con `tool/sincronizar_portal.py`.
- Los archivos de `scripts/mapa_codigo/` (menos `base_datos.json`), esta skill y `.claude/hooks/session-start.sh` son iguales en los tres repositorios: se cambian en Expressdelivery y se copian.
- No usar `graphify affected` ni `graphify path` con archivos Dart: pierden la mayoría de las conexiones. Tampoco ejecutar `graphify install`.
