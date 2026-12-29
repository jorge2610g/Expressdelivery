select t.ok(t.modulos() = '', 'antes: el inicio de Iquique sale vacío');
select t.ok(t.panel_ve('parcel'), 'antes: el panel dice que Envíos está activo');
select t.ok(t.pide('parcel', 'motorcycle') = 'Este servicio todavía no está disponible', 'antes: el servidor rechaza el envío');
