/// Filas de una lista en vivo sin repetidas.
///
/// Al abrir la lista, la carga inicial y el aviso en vivo pueden traer la misma
/// fila, y `stream()` de Supabase agrega la segunda sin comprobar el `id`. Por
/// eso un mensaje recién enviado se veía dos veces aunque se guardó una.
/// Se queda la versión más reciente en el lugar de la primera.
List<Map<String, dynamic>> uniqueLiveRows(List<Map<String, dynamic>> rows) => {
      for (final row in rows) row['id']: row,
    }.values.toList();
