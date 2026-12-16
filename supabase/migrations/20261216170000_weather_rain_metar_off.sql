-- APAGADO por orden del propietario (2026-12-16): el reporte del aeropuerto (METAR SLTR) marcaba «está lloviendo»
-- con llovizna en el aeropuerto mientras en la ciudad solo estaba nublado.
-- * Se detiene la consulta cada 5 minutos al aeropuerto.
-- * El estado queda en «no llueve»: la app no muestra el aviso y el recargo por lluvia (además apagado por su interruptor) no se aplica.
-- * Se conservan weather_metar_tick_v1, weather_metar_classify_v1 y weather_rain_log para reusarlos con una fuente por zonas.
select cron.unschedule(jobid) from cron.job where jobname = 'weather-metar-trinidad';

update public.weather_status
   set raining_now = false,
       rain_soon = false,
       precipitation_mm = 0,
       pending_request_id = null,
       source = 'apagado',
       checked_at = now()
 where id = true;
