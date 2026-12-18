# Piloto WhatsApp nativo en Express (Iquique)
 
Meta puede derivar solo el emisor de Prueba 6085 a `whatsapp-chat-direct` en Express. El webhook valida la firma de Meta y únicamente procesa al pasajero autorizado y eventos recientes del número de Prueba. Firma la entrega interna hacia `whatsapp-chat-preview`, dentro del mismo proyecto. Los dos pines, tarifa fija, confirmación y consulta se resuelven allí. No se usa Yummy PRO ni se cambia la lógica del 7880 o del OTP.

## Antes de activar
- El despliegue está apagado. Comprobar primero el uso real de los eventos del 6085 en el webhook anterior. Meta deriva eventos de estado además de texto: si alguna verificación depende de ellos, debe validarse su reemplazo en Express antes de cambiar el destino.
- En Secrets de Express, preparar `EXPRESS_WA_DIRECT_META_APP_SECRET`, `EXPRESS_WA_DIRECT_VERIFY_TOKEN`, `EXPRESS_WA_DIRECT_ACCESS_TOKEN`. Dedicados al piloto. Nunca remitirlos por chat, logs o repositorio.
- Para la ventana de prueba, usar `EXPRESS_WA_DIRECT_UNTIL` en milisegundos Unix (una hora como máximo) y activar explícitamente `EXPRESS_WA_CHAT_ENABLED` y `EXPRESS_WA_DIRECT_ENABLED`. Requiere los secretos piloto de teléfono permitido, API de rutas y firma interna.
- Verificar antes/depués la configuración por teléfono en Meta; no alterar la aplicación completa ni la cuenta de WhatsApp. Programar revertir el override antes del fin de ventana. Desactivar los dos interruptores después de restaurar el destino anterior.
- Probar únicamente con pasajero y conductor de Prueba: «Hola», botón, 2 pines, precio fijo en CLP, confirmar una vez y comprobar que el conductor de Prueba recibe un único viaje. El bot solo responde si el pasajero escribe.
