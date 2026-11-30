#!/usr/bin/env bash
# Habilita GitHub OIDC en una cuenta de AWS y crea UN rol de deploy por repo y environment.
# Ejecutar una vez por cuenta/entorno con credenciales de administrador de IAM.
#
# SEGURIDAD DEL SCRIPT
#   - Por defecto NO cambia nada: sólo lee (sts get-caller-identity, iam get-*) y muestra lo que
#     haría. Para aplicar: APPLY=1 y EXPECTED_ACCOUNT_ID con el número de la cuenta. Si la cuenta
#     de las credenciales no es esa, sale sin tocar nada (evita correrlo en la cuenta equivocada).
#   - Nunca modifica un rol que ya existe: si el rol está, muestra la trust policy actual y la
#     propuesta, y sale. Para reemplazarla a propósito: UPDATE_EXISTING=1.
#   - No borra nada ni crea access keys.
#
# Uso:
#   GITHUB_ORG="mi-org" GITHUB_REPO="mi-api" GITHUB_ENV="staging" ./infra/aws-oidc-setup.sh       # simulación
#   APPLY=1 EXPECTED_ACCOUNT_ID=123456789012 GITHUB_ORG="mi-org" GITHUB_REPO="mi-api" GITHUB_ENV="staging" ./infra/aws-oidc-setup.sh
#   Rol de auditoría para Prowler (solo lectura, adjunta SecurityAudit y ViewOnlyAccess):
#   ROLE_PURPOSE=audit GITHUB_ORG="mi-org" GITHUB_REPO="seguridad-cspm" GITHUB_ENV="audit" ./infra/aws-oidc-setup.sh
#
# Formato del claim `sub` (GitHub, desde el 15/07/2026):
#   - Repos creados, renombrados o transferidos después del 15/07/2026 usan el formato
#     inmutable: repo:ORG@ORG_ID/REPO@REPO_ID:environment:ENV
#   - Repos anteriores siguen con repo:ORG/REPO:environment:ENV salvo que se active el
#     formato inmutable (recomendado) en la configuración OIDC de la org o del repo.
#   SUB_FORMAT=immutable (por defecto) toma los IDs con `gh api`; SUB_FORMAT=legacy usa nombres.
#   Verificar el formato real del repo antes de aplicar: si no coincide, el deploy falla (no abre acceso).

set -euo pipefail

GITHUB_ORG="${GITHUB_ORG:?Definir GITHUB_ORG}"
GITHUB_REPO="${GITHUB_REPO:?Definir GITHUB_REPO}"
GITHUB_ENV="${GITHUB_ENV:?Definir GITHUB_ENV (staging | production)}"
SUB_FORMAT="${SUB_FORMAT:-immutable}"
ROLE_PURPOSE="${ROLE_PURPOSE:-deploy}"
case "$ROLE_PURPOSE" in
  deploy|audit) ;;
  *) echo "ROLE_PURPOSE debe ser deploy o audit"; exit 1 ;;
esac
ROLE_NAME="${ROLE_NAME:-gha-${ROLE_PURPOSE}-${GITHUB_REPO}-${GITHUB_ENV}}"
APPLY="${APPLY:-0}"
UPDATE_EXISTING="${UPDATE_EXISTING:-0}"

AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
echo "Cuenta de las credenciales: ${AWS_ACCOUNT_ID}"
if [ "$APPLY" = "1" ]; then
  if [ "${EXPECTED_ACCOUNT_ID:-}" != "$AWS_ACCOUNT_ID" ]; then
    echo "APPLY=1 exige EXPECTED_ACCOUNT_ID=${AWS_ACCOUNT_ID} (la cuenta donde se va a aplicar). No se cambió nada."
    exit 1
  fi
else
  echo "Modo simulación: no se cambia nada. Para aplicar: APPLY=1 EXPECTED_ACCOUNT_ID=<cuenta>."
fi

# Ejecuta un cambio sólo con APPLY=1; si no, lo muestra.
run() {
  if [ "$APPLY" = "1" ]; then
    "$@"
  else
    printf '   [simulación] %s\n' "$*"
  fi
}
PROVIDER_ARN="arn:aws:iam::${AWS_ACCOUNT_ID}:oidc-provider/token.actions.githubusercontent.com"

case "$SUB_FORMAT" in
  immutable)
    command -v gh >/dev/null || { echo "Se necesita gh (autenticado) para leer los IDs, o usar ORG_ID/REPO_ID."; exit 1; }
    ORG_ID="${ORG_ID:-$(gh api "repos/${GITHUB_ORG}/${GITHUB_REPO}" --jq '.owner.id')}"
    REPO_ID="${REPO_ID:-$(gh api "repos/${GITHUB_ORG}/${GITHUB_REPO}" --jq '.id')}"
    SUB="repo:${GITHUB_ORG}@${ORG_ID}/${GITHUB_REPO}@${REPO_ID}:environment:${GITHUB_ENV}"
    ;;
  legacy)
    SUB="repo:${GITHUB_ORG}/${GITHUB_REPO}:environment:${GITHUB_ENV}"
    ;;
  *) echo "SUB_FORMAT debe ser immutable o legacy"; exit 1 ;;
esac

echo "1. Identity Provider de GitHub en la cuenta ${AWS_ACCOUNT_ID}..."
if ! aws iam get-open-id-connect-provider --open-id-connect-provider-arn "$PROVIDER_ARN" >/dev/null 2>&1; then
  # El thumbprint es opcional: AWS valida token.actions.githubusercontent.com con su librería de CAs.
  run aws iam create-open-id-connect-provider \
    --url "https://token.actions.githubusercontent.com" \
    --client-id-list "sts.amazonaws.com"
  [ "$APPLY" = "1" ] && echo "   Creado."
else
  echo "   Ya existe."
fi

TRUST_FILE=$(mktemp)
trap 'rm -f "$TRUST_FILE"' EXIT

echo "2. Trust policy limitada a: ${SUB}"
cat > "$TRUST_FILE" <<JSON
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": { "Federated": "${PROVIDER_ARN}" },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
          "token.actions.githubusercontent.com:sub": "${SUB}"
        }
      }
    }
  ]
}
JSON

echo "3. Rol ${ROLE_NAME}..."
if ! aws iam get-role --role-name "$ROLE_NAME" >/dev/null 2>&1; then
  run aws iam create-role \
    --role-name "$ROLE_NAME" \
    --assume-role-policy-document "file://${TRUST_FILE}" \
    --max-session-duration 3600 \
    --description "OIDC ${ROLE_PURPOSE} desde GitHub Actions (${GITHUB_ORG}/${GITHUB_REPO}, ${GITHUB_ENV})" \
    --tags Key=managed-by,Value=github-oidc Key=purpose,Value="${ROLE_PURPOSE}" Key=repo,Value="${GITHUB_ORG}/${GITHUB_REPO}" Key=environment,Value="${GITHUB_ENV}"
else
  echo "   El rol ya existe. Trust policy actual:"
  aws iam get-role --role-name "$ROLE_NAME" --query Role.AssumeRolePolicyDocument --output json | sed 's/^/     /'
  echo "   Trust policy propuesta:"
  sed 's/^/     /' "$TRUST_FILE"
  if [ "$UPDATE_EXISTING" != "1" ]; then
    echo "   No se modifica un rol existente. Para reemplazar la trust policy a propósito: UPDATE_EXISTING=1."
    exit 0
  fi
  run aws iam update-assume-role-policy --role-name "$ROLE_NAME" --policy-document "file://${TRUST_FILE}"
fi

if [ "$APPLY" != "1" ]; then
  echo ""
  echo "Simulación terminada. Revisar y repetir con APPLY=1 EXPECTED_ACCOUNT_ID=${AWS_ACCOUNT_ID} para aplicar."
  exit 0
fi

ROLE_ARN=$(aws iam get-role --role-name "$ROLE_NAME" --query Role.Arn --output text)

if [ "$ROLE_PURPOSE" = "audit" ]; then
  echo "4. Permisos de solo lectura para auditoría (SecurityAudit + ViewOnlyAccess)..."
  run aws iam attach-role-policy --role-name "$ROLE_NAME" --policy-arn arn:aws:iam::aws:policy/SecurityAudit
  run aws iam attach-role-policy --role-name "$ROLE_NAME" --policy-arn arn:aws:iam::aws:policy/job-function/ViewOnlyAccess
  cat <<MSG

Listo. Guardar el ARN como variable AWS_AUDIT_ROLE_ARN del environment "${GITHUB_ENV}" en GitHub:
  ${ROLE_ARN}
Restringir el environment "${GITHUB_ENV}" a la rama main. El rol no tiene permisos de escritura.
MSG
  exit 0
fi

cat <<MSG

Listo. Guardar el ARN como variable AWS_DEPLOY_ROLE_ARN del environment "${GITHUB_ENV}" en GitHub:
  ${ROLE_ARN}

Pendiente (manual, obligatorio):
  - Adjuntar SOLO los permisos de deploy de este entorno (p. ej. ECR push al repositorio
    de la imagen y ecs:UpdateService sobre el servicio), sin comodines.
  - En GitHub, restringir el environment "${GITHUB_ENV}" a la rama main
    (Settings > Environments > Deployment branches).
  - Borrar las access keys de IAM que usaba el repo y los secretos AWS_ACCESS_KEY_ID/AWS_SECRET_ACCESS_KEY.
MSG
