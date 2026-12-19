# Propuestas de migración de octubre (no aplicar sin revisar)

Esta carpeta guarda propuestas de SQL y entornos de prueba local de mediados de octubre de 2026. **No es una cola de migraciones pendientes.**

- Las pruebas `test/passenger_search_fare_rule_contract_test.dart` y `test/renew_search_flow_contract_test.dart` leen archivos de aquí. Por eso la carpeta no se mueve.
- Antes de usar una propuesta, comprobar en `supabase/migrations/` y en el registro de Supabase si ya se aplicó otra versión. Cualquier cambio real se hace como migración nueva en `supabase/migrations/`.
