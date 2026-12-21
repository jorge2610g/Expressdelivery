// Guarda la imagen del QR de pago en el teléfono. En la web el navegador
// descarga el archivo; en Android e iPhone se guarda en la galería de fotos.
export 'trip_qr_image_saver_native.dart'
    if (dart.library.html) 'trip_qr_image_saver_web.dart';
