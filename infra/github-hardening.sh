#!/usr/bin/env bash
# Endurecimiento de GitHub con la API oficial (gh api), REPO POR REPO.
#
# Por cada repo de REPOS:
#   1. Revisa sus workflows antes de tocar nada:
#        - actions sin fijar por SHA completo (se romperían al exigir SHA);
#        - workflows sin bloque `permissions:` (se quedarían sin escritura al pasar el token
#          por defecto a solo lectura).
#   2. Exige actions fijadas por SHA en ese repo, sólo si no hay ninguna sin fijar.
#   3. Pasa el GITHUB_TOKEN por defecto a solo lectura, sólo si todos los workflows declaran
#      `permissions:`. Sin aprobación de PRs desde Actions.
#   4. Crea o actualiza el ruleset "proteccion-main" (.github/rulesets/main-proteccion.json):
#      PR con 1 aprobación, CODEOWNERS en los controles, checks requeridos "Secrets (Gitleaks)" y "Malicious packages (OSV)",
#      sin force push ni borrado, y bypass para los equipos de BYPASS_TEAMS.
#   Si el paso 1 encuentra algo, los pasos 2 o 3 se saltean en ese repo y se dice por qué.
#   FORCE=1 los aplica igual (rompe esos workflows: usar sólo con el equipo avisado).
#
# La política para toda la organización (los 185 repos de una vez) NO corre por defecto.
# Se pide aparte con ORG_WIDE=1, y sólo tiene sentido cuando todos los repos pasan el paso 1.
#
# Bypass del ruleset: los equipos de BYPASS_TEAMS (por defecto `aprobadores-prod`: Demian, Pablo,
# Wadi y Lautaro; y `seguridad`: Demian y Felipe) pueden saltear las reglas en una emergencia.
# Cada salteo queda en el log de auditoría de la organización (acción
# `protected_branch.policy_override` / eventos de rulesets) y se revisa cada semana.
# Los equipos tienen que existir antes de aplicar; si falta uno, el script no aplica el ruleset.
#
# Por defecto NO cambia nada (muestra lo que haría). Para aplicar: APPLY=1 y CONFIRM_ORG con el
# nombre de la organización. El ruleset no se aplica en un repo donde falte algún equipo de CODEOWNERS.
# Requisitos: gh autenticado con admin de los repos (y owner de la organización para ORG_WIDE=1); jq.
# En repos privados, los rulesets requieren GitHub Team o superior.
#
# Uso:
#   GITHUB_ORG=Olelife REPOS="repo-piloto" ./infra/github-hardening.sh            # simulación
#   APPLY=1 CONFIRM_ORG=Olelife GITHUB_ORG=Olelife REPOS="repo-piloto" ./infra/github-hardening.sh   # aplica
#   ORG_WIDE=1 GITHUB_ORG=Olelife ./infra/github-hardening.sh                     # simula la política de la org

set -euo pipefail

GITHUB_ORG="${GITHUB_ORG:?Definir GITHUB_ORG}"
REPOS="${REPOS:-}"
APPLY="${APPLY:-0}"
FORCE="${FORCE:-0}"
ORG_WIDE="${ORG_WIDE:-0}"
BYPASS_TEAMS="${BYPASS_TEAMS:-aprobadores-prod seguridad}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RULESET_FILE="${RULESET_FILE:-${SCRIPT_DIR}/../.github/rulesets/main-proteccion.json}"

command -v gh >/dev/null || { echo "Falta gh (GitHub CLI)."; exit 1; }
command -v jq >/dev/null || { echo "Falta jq."; exit 1; }
jq empty "$RULESET_FILE"

# Candado: para aplicar hay que repetir el nombre de la organización (evita aplicar en otra).
if [ "$APPLY" = "1" ] && [ "${CONFIRM_ORG:-}" != "$GITHUB_ORG" ]; then
  echo "APPLY=1 exige CONFIRM_ORG=${GITHUB_ORG}. No se cambió nada."
  exit 1
fi

# Equipos que nombra CODEOWNERS. Si un equipo no existe o no tiene escritura en el repo,
# GitHub no lo puede pedir como revisor y, con "Require review from Code Owners", ningún PR
# que toque esos archivos se puede mergear. Por eso el ruleset no se aplica hasta que estén.
CODEOWNERS_FILE="${CODEOWNERS_FILE:-${SCRIPT_DIR}/../.github/CODEOWNERS}"
TEAMS=$(grep -vE '^[[:space:]]*#' "$CODEOWNERS_FILE" | grep -oE "@${GITHUB_ORG}/[A-Za-z0-9_.-]+" | sed "s|@${GITHUB_ORG}/||" | sort -u || true)
[ -z "$TEAMS" ] && TEAMS=$(grep -vE '^[[:space:]]*#' "$CODEOWNERS_FILE" | grep -oE "@[A-Za-z0-9_-]+/[A-Za-z0-9_.-]+" | sed 's|@[^/]*/||' | sort -u || true)

run() {
  if [ "$APPLY" = "1" ]; then
    "$@"
  else
    printf '   [simulación] %s\n' "$*"
  fi
}

# ---------------------------------------------------------------------------------------------
# Política de toda la organización: sólo con ORG_WIDE=1
# ---------------------------------------------------------------------------------------------
if [ "$ORG_WIDE" = "1" ]; then
  echo "== Política de Actions de TODA la organización ${GITHUB_ORG}"
  echo "   ATENCIÓN: afecta a todos los repos. Cualquier workflow con una action por tag (@v4)"
  echo "   o que escriba con el token por defecto se rompe en el próximo run."
  current=$(gh api "orgs/${GITHUB_ORG}/actions/permissions")
  enabled=$(jq -r '.enabled_repositories' <<<"$current")
  echo "   Estado actual: $(jq -c '{enabled_repositories, allowed_actions, sha_pinning_required}' <<<"$current")"
  run gh api -X PUT "orgs/${GITHUB_ORG}/actions/permissions" \
    -f enabled_repositories="$enabled" -F sha_pinning_required=true
  run gh api -X PUT "orgs/${GITHUB_ORG}/actions/permissions/workflow" \
    -f default_workflow_permissions=read -F can_approve_pull_request_reviews=false
fi

if [ -z "$REPOS" ]; then
  echo "== Sin REPOS definidos: no se toca ningún repo."
  exit 0
fi

# ---------------------------------------------------------------------------------------------
# Ruleset con los equipos de bypass resueltos
# ---------------------------------------------------------------------------------------------
bypass_ids=""
missing=""
for t in $BYPASS_TEAMS; do
  # gh api escribe el JSON del error en stdout cuando el equipo no existe: sólo vale un número.
  tid=$(gh api "orgs/${GITHUB_ORG}/teams/${t}" --jq '.id' 2>/dev/null || true)
  if [[ "$tid" =~ ^[0-9]+$ ]]; then
    bypass_ids="${bypass_ids:+${bypass_ids},}${tid}"
    echo "== Bypass del ruleset: equipo ${t} (id ${tid})"
  else
    missing="${missing} ${t}"
  fi
done
if [ -n "$missing" ]; then
  if [ "$APPLY" = "1" ]; then
    echo "No existe en ${GITHUB_ORG} el equipo:${missing}. Crearlo antes (o ajustar BYPASS_TEAMS)."
    exit 1
  fi
  echo "== Aviso: no existe el equipo:${missing}; en la simulación el ruleset va sin su bypass."
fi
RULESET_TMP="$(mktemp)"
trap 'rm -f "$RULESET_TMP"' EXIT
jq --argjson ids "[${bypass_ids}]" \
  '.bypass_actors = [$ids[] | {actor_type: "Team", actor_id: ., bypass_mode: "always"}]' \
  "$RULESET_FILE" > "$RULESET_TMP"
name=$(jq -r '.name' "$RULESET_TMP")

# ---------------------------------------------------------------------------------------------
# Repo por repo
# ---------------------------------------------------------------------------------------------
for repo in $REPOS; do
  full="${GITHUB_ORG}/${repo}"
  echo ""
  echo "== ${full}"

  # 1. Revisión de los workflows
  unpinned=""
  noperms=""
  files=$(gh api "repos/${full}/contents/.github/workflows" --jq '.[] | select(.type=="file") | select(.name|(endswith(".yml") or endswith(".yaml"))) | .path' 2>/dev/null || true)
  # Si la carpeta no existe, gh deja el JSON del error en stdout: sólo valen rutas de workflows.
  files=$(printf '%s\n' "$files" | grep -E '^\.github/workflows/[^[:space:]]+\.ya?ml$' || true)
  for f in $files; do
    body=$(gh api -H "Accept: application/vnd.github.raw" "repos/${full}/contents/${f}")
    # `uses:` que no son locales (./), ni docker://, ni están fijados por un SHA de 40 caracteres.
    bad=$(printf '%s\n' "$body" | grep -E '^[[:space:]-]*uses:[[:space:]]*' \
      | sed -E 's/^[[:space:]-]*uses:[[:space:]]*["'"'"']?([^"'"'"'[:space:]#]+).*/\1/' \
      | grep -vE '^(\./|docker://)' | grep -vE '@[0-9a-f]{40}$' || true)
    [ -n "$bad" ] && unpinned+="$(printf '%s\n' "$bad" | sed "s|^|     ${f}: |")"$'\n'
    printf '%s\n' "$body" | grep -qE '^[[:space:]]*permissions:' || noperms+="     ${f}"$'\n'
  done
  [ -z "$files" ] && echo "   El repo no tiene workflows."

  # 2. SHA pinning en el repo
  current=$(gh api "repos/${full}/actions/permissions")
  echo "   Actions hoy: $(jq -c '{enabled, allowed_actions, sha_pinning_required}' <<<"$current")"
  if [ -n "$unpinned" ] && [ "$FORCE" != "1" ]; then
    echo "   Actions sin fijar por SHA (no se exige SHA en este repo hasta fijarlas):"
    printf '%s' "$unpinned"
  else
    run gh api -X PUT "repos/${full}/actions/permissions" \
      -F enabled="$(jq -r '.enabled' <<<"$current")" -F sha_pinning_required=true
  fi

  # 3. Token por defecto de solo lectura
  if [ -n "$noperms" ] && [ "$FORCE" != "1" ]; then
    echo "   Workflows sin bloque permissions: (el token queda como está hasta declararlo):"
    printf '%s' "$noperms"
  else
    run gh api -X PUT "repos/${full}/actions/permissions/workflow" \
      -f default_workflow_permissions=read -F can_approve_pull_request_reviews=false
  fi

  # 4. Ruleset (sólo si todos los equipos de CODEOWNERS existen y escriben en el repo)
  missing=""
  for t in $TEAMS; do
    gh api "orgs/${GITHUB_ORG}/teams/${t}/repos/${full}" >/dev/null 2>&1 || missing+=" ${t}"
  done
  if [ -n "$missing" ]; then
    echo "   Equipos de CODEOWNERS que no existen o no tienen escritura en el repo:${missing}"
    echo "   El ruleset NO se aplica en este repo: frenaría todos los PRs que tocan esos archivos."
    continue
  fi
  existing=$(gh api "repos/${full}/rulesets" --jq ".[] | select(.name==\"${name}\") | .id" 2>/dev/null || true)
  if [ -n "$existing" ] && ! [[ "$existing" =~ ^[0-9]+$ ]]; then
    echo "   No se pudieron leer los rulesets de ${full}: no se aplica."
    continue
  fi
  if [ -n "$existing" ]; then
    run gh api -X PUT "repos/${full}/rulesets/${existing}" --input "$RULESET_TMP"
  else
    run gh api -X POST "repos/${full}/rulesets" --input "$RULESET_TMP"
  fi
done

echo ""
if [ "$APPLY" != "1" ]; then
  echo "Simulación terminada. Revisar y repetir con APPLY=1 para aplicar."
fi
