/// Métodos de pago que la cotización permite, en el orden en que se muestran.
List<String> marketPaymentMethodsOf(Map<String, dynamic>? quote) => [
  if (quote?['cash_enabled'] != false) 'cash',
  if (quote?['transfer_enabled'] != false) 'transfer',
  if (quote?['mercado_pago_enabled'] == true) 'mercado_pago',
];

/// Mantiene el método elegido si sigue activo; si no, pasa al primero activo.
/// Devuelve vacío cuando el local no tiene ninguno.
String marketPaymentMethodFor(Map<String, dynamic>? quote, String current) {
  final methods = marketPaymentMethodsOf(quote);
  if (methods.contains(current)) return current;
  return methods.isEmpty ? '' : methods.first;
}
