#!/usr/bin/env bash
# Corre las pruebas de las reglas propias (.semgrep/ole-rules.yml contra .semgrep/tests/).
# `semgrep --test` exige que la regla y sus casos estén en la misma carpeta con el mismo nombre;
# con la regla y los casos en carpetas distintas falla (IndexError en semgrep 1.187). Por eso se
# copian a una carpeta temporal.
# Uso: bash tools/ci/test-semgrep-rules.sh      (usa semgrep local o, si no está, Docker)
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cp "$ROOT/.semgrep/ole-rules.yml" "$ROOT"/.semgrep/tests/* "$TMP/"
if command -v semgrep >/dev/null 2>&1; then
  semgrep --test --metrics off "$TMP"
else
  SRC="$TMP"
  # En Git Bash (Windows) Docker necesita la ruta de Windows.
  if command -v cygpath >/dev/null 2>&1; then SRC="$(cygpath -w "$TMP")"; fi
  MSYS_NO_PATHCONV=1 docker run --rm -v "$SRC:/src" -w /src \
    semgrep/semgrep:1.187.0@sha256:0c8dfa7aa1ca8c50233ec9110e8cd88d139dedd603d56507493f74c6f4b3e062 \
    semgrep --test --metrics off /src
fi
