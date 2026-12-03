#!/bin/sh
# Genera el PDF del reporte a partir de reporte.html.
# Pone los datos personales de ../.env (o los de ejemplo de ../.env.example) en las marcas {{DATO}},
# inserta los archivos marcados con <!--incluir RUTA--> (el código fuente) y lo imprime con Chrome.
#   ./generar.sh
cd "$(dirname "$0")" || exit 1
ENV=../.env; [ -f "$ENV" ] || ENV=../.env.example
. "$ENV"
SALIDA="../$ARCHIVO_PDF"

python3 - "$ENV" <<'EOF' || exit 1
import html, re, sys
datos = dict(l.strip().split('=', 1) for l in open(sys.argv[1], encoding='utf-8') if '=' in l and not l.startswith('#'))
t = open('reporte.html', encoding='utf-8').read()
t = re.sub(r'\{\{(\w+)\}\}', lambda m: html.escape(datos[m.group(1)].strip('"')), t)   # un dato que falte detiene todo
t = re.sub(r'<!--incluir (\S+)-->', lambda m: html.escape(open(m.group(1), encoding='utf-8').read().rstrip()), t)
open('.reporte-armado.html', 'w', encoding='utf-8').write(t)
EOF

"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless --disable-gpu --no-pdf-header-footer \
  --print-to-pdf="$SALIDA" "file://$PWD/.reporte-armado.html" 2> /dev/null
rm -f .reporte-armado.html
ls -l "$SALIDA"
