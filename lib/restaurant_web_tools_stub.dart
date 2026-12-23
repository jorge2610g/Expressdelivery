/// Aviso sonoro corto.
void restaurantBeep() {}

/// Descarga un texto como archivo.
void restaurantDownloadText(String filename, String text,
    {String mime = 'text/csv;charset=utf-8'}) {}

/// ¿Se puede descargar un archivo desde aquí?
const bool restaurantCanDownload = false;

void restaurantDownloadBytes(String filename, List<int> bytes, String mime) {}

/// Imprime un documento HTML (comanda).
void restaurantPrintHtml(String html) {}

/// Quita los parámetros de la dirección (por ejemplo el código de acceso temporal).
void restaurantCleanUrl() {}

void restaurantReturnToAdmin(String adminUrl) {}
