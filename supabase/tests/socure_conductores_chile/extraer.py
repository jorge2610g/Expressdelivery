# Saca de una migración una definición completa (función o bloque) para probar la real.
import re, sys
texto = open(sys.argv[1], encoding='utf-8').read()
if sys.argv[2] == '--bloque':  # bloque «do $mig$ … $mig$» que contiene el texto pedido
    for m in re.finditer(r'do \$mig\$.*?\$mig\$;', texto, re.S):
        if sys.argv[3] in m.group(0):
            print(m.group(0))
            sys.exit(0)
    sys.exit('bloque no encontrado')
inicio = re.search(r'create (?:or replace )?function public\.%s\s*\(' % sys.argv[2], texto, re.I).start()
marca = re.search(r'\bas\s+(\$[a-z_]*\$)', texto[inicio:], re.I)
fin = texto.index(marca.group(1), inicio + marca.end()) + len(marca.group(1))
print(texto[inicio:fin] + ';')
