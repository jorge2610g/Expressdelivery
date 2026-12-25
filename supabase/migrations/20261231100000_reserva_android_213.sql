-- La 212 quedó compilada y firmada, pero Google Play rechazó su subida
-- (declaración de micrófono pendiente) y el contador no avanzó. Su número ya
-- está en una APK entregada: no se reutiliza. Se reserva la 213; Producción no cambia.
DO $$
BEGIN
  PERFORM 1 FROM public.app_release_gate
   WHERE platform = 'android' AND next_production_build_number = 212
     AND production_store_build_number < 212
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'El contador Android cambió: se esperaba 212';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.build_jobs
     WHERE platform = 'android' AND artifact_type = 'single-app-candidate-apk+aab'
       AND build_number = 212 AND status = 'failed'
       AND commit_sha = '7b165aadc4021899f2d1992b6dd14382c38e3a4f'
  ) THEN
    RAISE EXCEPTION 'La 212 no figura como subida fallida';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.build_jobs
     WHERE platform = 'android' AND artifact_type = 'single-app-candidate-apk+aab'
       AND (status IN ('queued', 'building') OR build_number >= 213)
  ) THEN
    RAISE EXCEPTION 'Hay otra candidata Android en curso o la 213 ya existe';
  END IF;

  UPDATE public.app_release_gate
     SET next_production_build_number = 213, updated_at = now()
   WHERE platform = 'android' AND next_production_build_number = 212;
END
$$;
