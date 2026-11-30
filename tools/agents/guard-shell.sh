#!/usr/bin/env bash
# Hook compartido que bloquea comandos de shell de riesgo antes de que un agente los ejecute.
# Lo usan:
#   - Claude Code: PreToolUse (matcher Bash) en .claude/settings.json
#   - Grok Build:  lee los hooks de .claude/settings.json y .cursor/hooks.json (requiere /hooks-trust)
#   - Cursor:      beforeShellExecution en .cursor/hooks.json
# Contrato común a las tres herramientas: el evento llega como JSON por stdin; exit 2 = bloquear,
# con el motivo en stderr. Cursor además exige JSON válido en stdout cuando se permite (exit 0).
#
# Uso: bash tools/agents/guard-shell.sh [claude|grok|cursor]
# Se invoca siempre con `bash` delante: si se llama al .sh directo y pierde el permiso de
# ejecución (pasa al clonar en Windows), la herramienta lo toma como error no bloqueante y deja
# pasar todo. Con `bash` delante no depende del permiso.
#
# Qué analiza: SÓLO el comando (tool_input.command en Claude Code y Grok, command en Cursor),
# no el JSON entero. Así la descripción del comando no dispara falsos positivos
# (un `npm test` cuya descripción menciona .env.test ya no se bloquea).
# Si no puede extraer el comando (sin jq ni python), analiza el JSON entero: falla cerrado.
#
# No reemplaza los permisos de cada herramienta ni el sandbox: es una segunda barrera.
# Limitación: analiza el texto del comando. Un nombre armado en tiempo de ejecución
# (`$(printf ...)`, `chr()` en Python, base64) no se puede leer; esos casos se mandan a
# confirmación de una persona en lugar de pasar en silencio. Un script que lea archivos por su
# cuenta no se detecta: para eso están los permisos `deny` de lectura.

set -u

MODE="${1:-claude}"
PAYLOAD="$(cat)"

extract_command() {
  if command -v jq >/dev/null 2>&1; then
    printf '%s' "$PAYLOAD" | jq -r '.tool_input.command // .command // empty' 2>/dev/null
  elif command -v python3 >/dev/null 2>&1 || command -v python >/dev/null 2>&1; then
    local py; py="$(command -v python3 || command -v python)"
    printf '%s' "$PAYLOAD" | "$py" -c 'import json,sys
try:
    d=json.load(sys.stdin)
    print((d.get("tool_input") or {}).get("command") or d.get("command") or "")
except Exception:
    pass'
  fi
}

COMMAND="$(extract_command)"
if [ -z "$COMMAND" ]; then
  # Sin comando extraído: se analiza el JSON entero (puede dar falsos positivos, nunca negativos).
  COMMAND="$PAYLOAD"
fi

allow() {
  if [ "$MODE" = "cursor" ]; then
    printf '{"permission":"allow"}\n'
  fi
  exit 0
}

deny() {
  local reason="$1"
  if [ "$MODE" = "cursor" ]; then
    printf '{"permission":"deny","user_message":"Bloqueado por política de seguridad: %s","agent_message":"Comando bloqueado por política de seguridad (%s). Ver AGENTS.md. Pedir a una persona que lo ejecute si es necesario."}\n' "$reason" "$reason"
  fi
  echo "Bloqueado por política de seguridad del repositorio: ${reason}. Ver AGENTS.md. Si es imprescindible, pedir a una persona que lo ejecute." >&2
  exit 2
}

# Pide confirmación a la persona en lugar de bloquear (para lo que no se puede leer).
ask() {
  local reason="$1"
  case "$MODE" in
    cursor)
      printf '{"permission":"ask","user_message":"Revisar antes de ejecutar: %s","agent_message":"El comando necesita confirmación de una persona (%s)."}\n' "$reason" "$reason"
      exit 0 ;;
    claude)
      printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"Revisar antes de ejecutar: %s"}}\n' "$reason"
      exit 0 ;;
    *)
      # Grok: no está documentado un "ask" por hook; se bloquea con el motivo.
      deny "$reason" ;;
  esac
}

# Se quitan los nombres de plantillas permitidas antes de buscar archivos de secretos.
TEXT="$(printf '%s' "$COMMAND" | sed -E 's/\.env\.(example|sample|template)//g')"

check() {
  # $1 = regex extendida, $2 = motivo
  if printf '%s' "$TEXT" | grep -Eiq -- "$1"; then
    deny "$2"
  fi
}

# 1. Lectura o volcado de secretos
check '(^|[[:space:]"'"'"'/=<:])\.env(rc|\.[A-Za-z0-9_-]+)?([[:space:]"'"'"';|&)>,]|$)' "acceso a archivos .env"
check '(id_rsa|id_ed25519|\.pem([^A-Za-z0-9]|$)|\.p12([^A-Za-z0-9]|$)|\.pfx([^A-Za-z0-9]|$))' "acceso a llaves privadas o certificados"
check '(\.aws/(credentials|config)|\.ssh/|\.kube/config|\.docker/config\.json|\.npmrc|\.pypirc|\.netrc|application_default_credentials|gcloud/credentials)' "acceso a archivos de credenciales"
check '(^|[;&|[:space:]"'"'"'(])printenv([[:space:]"'"'"';&|)]|$)' "volcado de variables de entorno"
check '(^|[;&|"'"'"'(]|[[:space:]])env[[:space:]]*($|[;&|"'"'"')])' "volcado de variables de entorno"
check '\$\{?[A-Za-z0-9_]*(SECRET|TOKEN|PASSWORD|PASSWD|API_KEY|PRIVATE_KEY|ACCESS_KEY)' "lectura de variables con secretos"
check '(vercel[[:space:]]+env[[:space:]]+pull|secretsmanager[[:space:]]+get-secret-value|ssm[[:space:]]+get-parameters?[^;&|]*--with-decryption|gh[[:space:]]+secret|railway[[:space:]]+variables|supabase[[:space:]]+secrets)' "lectura de secretos desde un gestor"

# 2. Acciones destructivas o irreversibles
check '(^|[;&|[:space:]"'"'"'(])rm[[:space:]]+(-[A-Za-z]*r[A-Za-z]*f|-[A-Za-z]*f[A-Za-z]*r|-r[[:space:]]+-f|-f[[:space:]]+-r|--recursive[[:space:]]+--force|--force[[:space:]]+--recursive)' "borrado recursivo forzado"
check 'git[[:space:]]+push[^;&|]*(--force|[[:space:]]-f([[:space:]]|$)|[[:space:]]\+)' "push forzado"
check 'git[[:space:]]+(commit|push)[^;&|]*--no-verify' "salteo de hooks de pre-commit"
check '(terraform|tofu)[[:space:]]+(apply|destroy)|pulumi[[:space:]]+(up|destroy)' "cambio de infraestructura"
check '(APPLY|UPDATE_EXISTING|ORG_WIDE|FORCE)=1[^;&|]*(github-hardening|aws-oidc-setup)' "aplicar cambios de la organización o de la cuenta (lo corre una persona)"
check 'gh[[:space:]]+api[^;&|]*(-X|--method)[[:space:]=]*(PUT|POST|PATCH|DELETE)' "cambio en GitHub por API (lo hace una persona)"
check 'gh[[:space:]]+(repo[[:space:]]+(delete|edit|archive)|ruleset|secret|variable[[:space:]]+(set|delete))' "cambio de configuración de GitHub (lo hace una persona)"
check 'aws[[:space:]]+(iam|organizations|sso-admin|kms)[[:space:]]+[a-z-]*(create|delete|update|put|attach|detach|tag|untag|add|remove|enable|disable)' "cambio de identidades o permisos en AWS (lo hace una persona)"
check 'aws[[:space:]]+s3[[:space:]]+(rm|rb)|--profile[= ]+(prod|production)([^A-Za-z0-9_-]|$)' "operación sobre recursos o perfiles productivos"

# 3. Ejecución de código remoto sin revisar
check '(curl|wget)[^|;&]*\|[[:space:]]*(sudo[[:space:]]+)?(ba|z|da)?sh([^A-Za-z0-9_-]|$)' "ejecución de un script remoto"
check 'base64[[:space:]]+(-d|--decode)[^;&]*\|[[:space:]]*(sudo[[:space:]]+)?(ba|z|da)?sh([^A-Za-z0-9_-]|$)' "ejecución de un script codificado"

# 4. Comandos que arman nombres o código en tiempo de ejecución: el texto no se puede leer,
#    así que se pide confirmación (no se bloquean, porque tienen usos legítimos).
check_ask() {
  if printf '%s' "$TEXT" | grep -Eiq -- "$1"; then
    ask "$2"
  fi
}
check_ask '(^|[;&|[:space:]"'"'"'(])eval[[:space:]]' "eval de un texto armado en tiempo de ejecución"
check_ask '\$\([[:space:]]*(printf|echo)[[:space:]]' "nombre armado con printf o echo"
check_ask '`[[:space:]]*(printf|echo)[[:space:]]' "nombre armado con printf o echo"
check_ask '(python[0-9.]*|node|perl|ruby)[[:space:]]+(-c|-e)[[:space:]].*(chr\(|fromCharCode|\\x[0-9a-f]{2}|b64decode|atob\()' "código que arma texto a partir de bytes"
check_ask '(xxd[[:space:]]+-r|base64[[:space:]]+(-d|--decode))' "contenido decodificado en tiempo de ejecución"

allow
