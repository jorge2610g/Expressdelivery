# Saca de una migración la definición completa de una función, para probar la real.
import re, sys
texto = open(sys.argv[1], encoding='utf-8').read()
inicio = re.search(r'create (?:or replace )?function public\.%s\s*\(' % sys.argv[2], texto, re.I).start()
marca = re.search(r'\bas\s+(\$[a-z_]*\$)', texto[inicio:], re.I)
fin = texto.index(marca.group(1), inicio + marca.end()) + len(marca.group(1))
print(texto[inicio:fin] + ';')
