// Descarga del PDF del recibo. En la web el navegador baja el archivo; en las
// demás plataformas devuelve false para que se use la hoja de compartir.
export 'receipt_file_saver_stub.dart'
    if (dart.library.html) 'receipt_file_saver_web.dart';
