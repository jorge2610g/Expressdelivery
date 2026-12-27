---
name: mapa-codigo
description: Mapa del código de Express. Usar antes de cambiar o explicar algo de la app, para saber en qué archivo está, quién lo usa, qué tablas toca y qué se puede dañar, sin leer archivos enteros. También cuando pidan ver, actualizar o abrir el mapa.
---

# Mapa del código

Desde la raíz del repositorio:

| Para | Comando |
|---|---|
| Encontrar dónde está algo (en español o inglés) | `python3 scripts/mapa_codigo/mapa.py buscar billetera` |
| Ver qué usa y quién lo usa | `python3 scripts/mapa_codigo/mapa.py ver express_service.dart` |
| Saber qué puede afectar un cambio y qué pruebas lo nombran | `python3 scripts/mapa_codigo/mapa.py impacto marketplace_orders` |
| Crear la página interactiva | `python3 scripts/mapa_codigo/mapa.py html` |
| Guardar las tablas en el repositorio | `python3 scripts/mapa_codigo/mapa.py actualizar` |

`--todo` muestra las listas completas.

Tras una migración nueva no hace falta `actualizar`: las tablas se recalculan solas en `.mapa-codigo/`. Guardarlas de vez en cuando, no en cada PR, para que dos ramas no choquen en `base_datos.json`.

## Cómo usarlo

1. `buscar` lo que pide el propietario y elegir el archivo.
2. `impacto` de lo que se va a cambiar.
3. Abrir solo la parte necesaria, con una búsqueda dentro del archivo. No leer entero `lib/video_style_home.dart`.
4. Confirmar en el código. El mapa es una guía, no una prueba.

## Límites

- No sigue una función SQL que llama a otra, ni los disparadores. Si aparece «Funciones SQL sin tablas conocidas», buscarla en `supabase/migrations/`.
- No detecta nombres de función armados con variables ni las llamadas del panel o de Express Aliados, que están en otros repositorios.
- No usar `graphify affected` ni `graphify path` con archivos Dart: pierden la mayoría de las conexiones. Tampoco ejecutar `graphify install`.
