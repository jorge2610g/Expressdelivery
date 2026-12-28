-- Una sola foto del conductor: la de perfil es también la del reconocimiento facial.
-- El panel ya no muestra aparte la «selfie» del carné. Al aprobar la foto de perfil queda
-- aprobada también esa copia (si no, el carné no terminaría nunca de aprobarse), y se
-- revisa siempre la foto de perfil actual del conductor.
do $do$
declare
  f text := pg_get_functiondef('public.admin_driver_kyc_bolivia_manual_review_part(uuid,text,text,text,integer,text)'::regprocedure);
  pairs text[][] := array[
    [$a$ v_path:=v_entry->>'path';
$a$, $b$ v_path:=v_entry->>'path';
 if v_slot='profile' then
   -- La foto actual, aunque el carné todavía no haya registrado el cambio.
   select coalesce(nullif(trim(p.profile_photo_path),''),v_path) into v_path
   from public.driver_profiles p where p.id=v_doc.driver_id;
   if v_path is distinct from v_entry->>'path' then v_previous:='pending'; end if;
   v_with_selfie:=v_status='approved'
     and nullif(v_doc.review_parts#>>'{selfie,path}','') is not null
     and coalesce(v_doc.review_parts#>>'{selfie,status}','pending')<>'approved';
 end if;
$b$],
    [$a$ if v_previous=v_status then
$a$, $b$ if v_previous=v_status and not v_with_selfie then
$b$],
    [$a$   review_parts=jsonb_set(review_parts,array[v_slot],
$a$, $b$   review_parts=jsonb_set(case when v_with_selfie then
       jsonb_set(review_parts,'{selfie}',(review_parts->'selfie')||jsonb_build_object(
         'status','approved','reason',null,'reviewed_at',now(),'reviewed_by',auth.uid(),
         'version',coalesce((review_parts#>>'{selfie,version}')::integer,0)+1))
       else review_parts end,array[v_slot],
$b$],
    [$a$ v_previous text; v_reason text$a$, $b$ v_with_selfie boolean:=false; v_previous text; v_reason text$b$]
  ];
begin
  for i in 1..array_length(pairs,1) loop
    if (length(f)-length(replace(f,pairs[i][1],'')))/length(pairs[i][1])<>1 then
      raise exception 'No se encontró el fragmento %',i;
    end if;
    f:=replace(f,pairs[i][1],pairs[i][2]);
  end loop;
  execute f;
end $do$;
