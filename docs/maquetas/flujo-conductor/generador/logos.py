"""Logo del local en la solicitud, la ventana flotante y el pedido en curso. Los dibujos son de ejemplo:
en la app sale el logo que el local subió en Express Aliados (marketplace_merchants.image_url). Sin logo, sus iniciales."""
import base64, json
def _svg(b): return 'url(data:image/svg+xml;base64,' + base64.b64encode(('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">' + b + '</svg>').encode()).decode() + ') center/cover'
LOGOS = {
    'La Caleta': _svg('<rect width="48" height="48" fill="#0E4D64"/><path d="M9 23c6-9 17-10 24-1l6-5v12l-6-5c-7 9-18 8-24-1z" fill="#FFF"/><circle cx="17" cy="21.500" r="1.800" fill="#0E4D64"/><path d="M12 36.500q4-3.500 8 0t8 0 8 0" fill="none" stroke="#FFB454" stroke-width="3" stroke-linecap="round"/>'),
    'Súper Norte': _svg('<rect width="48" height="48" fill="#C62828"/><path d="M10 13h5l4 17h14l4-11H17" fill="none" stroke="#FFF" stroke-width="3.500" stroke-linecap="round" stroke-linejoin="round"/><circle cx="21" cy="36" r="2.700" fill="#FFD54F"/><circle cx="31" cy="36" r="2.700" fill="#FFD54F"/>')}
HTML = '<span role="img" aria-label="Logo del local" style="{{j.logoSt}}">{{j.logoIni}}</span>'
JS = '\n    const LOGOS = ' + json.dumps(LOGOS, ensure_ascii=False) + r""";
    const logoIni = (n) => LOGOS[n] ? '' : n.split(' ').map((w) => w[0]).join('').slice(0, 2);
    const logoSt = (n) => 'width:48px;height:48px;flex:none;box-sizing:border-box;border-radius:24px;border:1px solid #E5E7EB;display:flex;align-items:center;justify-content:center;font-size:15px;font-weight:900;color:#0B3E91;background:' + (LOGOS[n] || '#E6EEFC');"""
