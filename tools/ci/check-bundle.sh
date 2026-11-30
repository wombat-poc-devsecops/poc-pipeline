#!/usr/bin/env bash
# Revisa la salida del build del frontend: lo que el navegador descarga es público.
#   1. Source maps publicados (*.map y comentarios sourceMappingURL): exponen el código fuente.
#   2. Secretos en el bundle, con gitleaks sobre los archivos (no sobre el historial).
#   3. Claves de API embebidas: asignaciones tipo apiKey / x-api-key con un valor largo, que
#      gitleaks no reconoce cuando la clave es un UUID propio.
# Cubre los hallazgos G7 (clave en el bundle) y G8 (source maps públicos) del pentest del 26-nov.
#
# Uso:  tools/ci/check-bundle.sh [carpeta ...]
#       Sin argumentos busca dist, build, out, .next/static y public/build.
#       GITLEAKS_BIN apunta al binario de gitleaks (si no está, se saltea el punto 2 y se avisa).
# Salida: markdown por stdout (para $GITHUB_STEP_SUMMARY). Código 0 siempre que haya podido
# revisar, aunque encuentre algo: el control es informativo. Código 1 si no encontró qué revisar
# habiendo carpetas pedidas, o si una herramienta falló.

set -uo pipefail

GITLEAKS_BIN="${GITLEAKS_BIN:-gitleaks}"
if [ "$#" -gt 0 ]; then
  DIRS=("$@")
  explicit=1
else
  DIRS=(dist build out .next/static public/build)
  explicit=0
fi

found=()
for d in "${DIRS[@]}"; do
  [ -d "$d" ] && found+=("$d")
done

echo "### Bundle del frontend (claves y source maps)"
if [ "${#found[@]}" -eq 0 ]; then
  echo "No se encontró la salida del build (${DIRS[*]})."
  [ "$explicit" -eq 1 ] && exit 1
  exit 0
fi
echo "Carpetas revisadas: \`${found[*]}\`"
echo ""

hits=0

# 1. Source maps
maps=$(find "${found[@]}" -type f -name '*.map' 2>/dev/null | head -n 50)
refs=$(grep -rlE --include='*.js' --include='*.mjs' --include='*.css' 'sourceMappingURL=' "${found[@]}" 2>/dev/null | head -n 50)
if [ -n "$maps" ] || [ -n "$refs" ]; then
  hits=$((hits + 1))
  echo "**Source maps publicados.** Exponen el código fuente completo. Apagarlos en el build de producción (por ejemplo \`productionBrowserSourceMaps: false\` en Next.js, \`build.sourcemap: false\` en Vite) o subirlos sólo al servicio de errores."
  [ -n "$maps" ] && { echo ""; echo "Archivos .map:"; printf '%s\n' "$maps" | sed 's/^/- `/; s/$/`/'; }
  [ -n "$refs" ] && { echo ""; echo "Archivos con sourceMappingURL:"; printf '%s\n' "$refs" | sed 's/^/- `/; s/$/`/'; }
  echo ""
fi

# 2. Secretos con gitleaks (modo directorio)
if command -v "$GITLEAKS_BIN" >/dev/null 2>&1; then
  report="$(mktemp)"
  for d in "${found[@]}"; do
    "$GITLEAKS_BIN" dir "$d" --redact --no-banner --exit-code 0 \
      --report-format json --report-path "$report.part" >/dev/null 2>&1
    grc=$?
    if [ "$grc" -ne 0 ]; then
      echo "gitleaks falló sobre \`$d\` (código $grc). Esto NO significa 'sin secretos'."
      exit 1
    fi
    jq -s 'add' "$report" "$report.part" 2>/dev/null > "$report.new" || cp "$report.part" "$report.new"
    mv "$report.new" "$report"
  done
  n=$(jq 'length' "$report" 2>/dev/null || echo 0)
  if [ "$n" != "0" ]; then
    hits=$((hits + 1))
    echo "**Secretos en el bundle ($n, redactados).** Todo lo que está en el bundle es público: rotar y sacar del build."
    jq -r '.[] | "- `\(.RuleID)` en `\(.File)`"' "$report" | sort -u | head -n 50
    echo ""
  fi
  rm -f "$report" "$report.part"
else
  echo "gitleaks no está disponible: se saltea la búsqueda de secretos conocidos."
  echo ""
fi

# 3. Claves de API embebidas (heurística: nombre de clave + valor de 20 caracteres o más)
keys=$(grep -rnoEIi --include='*.js' --include='*.mjs' --include='*.html' --include='*.json' \
  '(api[_-]?key|apikey|x-api-key|client[_-]?secret|access[_-]?token)["'"'"']?[[:space:]]*[:=][[:space:]]*["'"'"'][A-Za-z0-9_\-]{20,}["'"'"']' \
  "${found[@]}" 2>/dev/null | head -n 50)
if [ -n "$keys" ]; then
  hits=$((hits + 1))
  echo "**Claves de API embebidas.** Si es una clave pública de frontend, confirmar que no da escritura ni datos de otros clientes (AGENTS.md, sección 2). Si no es pública, rotarla."
  # Se muestra archivo y nombre de la clave, nunca el valor.
  printf '%s\n' "$keys" | sed -E 's/^([^:]+):([0-9]+):([A-Za-z_-]+).*/- `\1`:\2 (`\3`)/' | sort -u
  echo ""
fi

if [ "$hits" -eq 0 ]; then
  echo "Sin source maps, secretos ni claves embebidas en el bundle."
fi
exit 0
