-- Rollback de 20261226110000_fotos_de_envio. Se ejecuta antes que el de 20261226100000.
-- Las fotos subidas quedan en `parcel-evidence` y sus rutas en `shipment_photos`.
drop policy if exists parcel_evidence_shipment_read on storage.objects;
drop function if exists public.shared_shipment_proof_path_v1(text);
drop function if exists public.shipment_photo_readable_v1(text);
drop function if exists public.my_shipment_delivery_photo_v1(uuid);
drop function if exists public.admin_shipment_photos_v1(text, uuid);
drop function if exists public.shipment_photo_admin_ok_internal(text, uuid);
drop function if exists public.driver_shipment_photo_v1(uuid, text, text, text);
