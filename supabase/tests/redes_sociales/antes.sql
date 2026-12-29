-- Como está hoy en Producción: seis enlaces generales.
update app_social_links set url = 'https://general/' || audience || '/' || network;
create table lo_de_hoy as select app_social_links_public_v1() as j;
