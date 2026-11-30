# Kit de seguridad para desarrollo asistido por IA · v3

> **v3 (27-nov-2026).** Qué cambió respecto del v2 y por qué: `CAMBIOS-v3.md`.

Kit para copiar en los repositorios. El equipo desarrolla con agentes de IA (Cursor, Claude Code y
Grok) y necesita velocidad de entrega sin abrir brechas críticas. Alcance: **solo seguridad**.

Regla de diseño: **ningún PR se bloquea salvo por un secreto detectado** (check
`Secrets (Gitleaks)`) **o un paquete catalogado como malware** (check `Malicious packages (OSV)`,
avisos `MAL-*`); el resto de los controles informa. Los dos bloqueos se pueden saltear con el bypass
del equipo `seguridad`, que queda registrado. La revisión de seguridad con IA la hace
**Vercel Security Review** en cada push.

## Archivos, propósito y ola

| Archivo | Propósito | Ola |
|---|---|---|
| `AGENTS.md` | Fuente única de reglas de seguridad para todos los agentes | 1 |
| `CLAUDE.md` | Claude Code: importa `AGENTS.md` | 1 |
| `.claude/settings.json` | Claude Code: lecturas y comandos denegados, `ask` en push e instalaciones, sin modo bypass, hook de shell, MCP de proyecto sin aprobación automática | 1 |
| `.cursor/rules/seguridad.mdc` | Cursor: regla siempre activa que remite a `AGENTS.md` | 1 |
| `.cursorignore` | Cursor: secretos y llaves fuera del contexto del agente | 1 |
| `.cursor/hooks.json` | Cursor: hook de shell antes de cada comando | 1 |
| `.cursor/permissions.json` | Cursor: allowlist de terminal solo lectura, MCP siempre con aprobación, guía para Auto-review | 1 |
| `.grok/config.toml` | Grok Build: reglas de permisos `deny` | 1 |
| `.grok/sandbox.toml` | Grok Build: perfiles de sandbox con rutas de secretos denegadas | 1 |
| `tools/agents/guard-shell.sh` | Hook compartido (Claude, Cursor y Grok): analiza sólo el comando; bloquea lectura de secretos, volcado de variables, borrados forzados, push forzado, `--no-verify`, `curl \| sh` y cambios de infraestructura; pide confirmación ante nombres armados en tiempo de ejecución (`$(printf …)`, `chr()`, base64) | 1 |
| `tools/agents/test-guard-shell.sh` | Pruebas del hook (25 casos): `bash tools/agents/test-guard-shell.sh` | 1 |
| `docs/agentes-ia.md` | Guía de configuración por herramienta, Grok Bot, política MCP y riesgos de agentes | 1 |
| `.pre-commit-config.yaml` | Gitleaks y detección de llaves antes de cada commit | 1 |
| `.gitleaks.toml` | Allowlist acotada para placeholders y fixtures | 1 |
| `.gitignore` | `.env`, llaves, estados de Terraform, configuración personal de agentes | 1 |
| `.github/workflows/devsecops-pr.yml` | PR en paralelo: Gitleaks y OSV (bloquean) + Trivy, Semgrep, zizmor y bundle del frontend (informan) | 1 y 2 |
| `tools/ci/check-bundle.sh` | Revisa la salida del build: source maps publicados, secretos y claves de API embebidas | 1 |
| `.github/rulesets/main-proteccion.json` | Ruleset de `main`: PR con 1 aprobación y CODEOWNERS, checks `Secrets (Gitleaks)` y `Malicious packages (OSV)`, sin force push ni borrado, bypass auditado para el equipo `seguridad` | 1 |
| `.github/CODEOWNERS` | Aprueba uno de `@Olelife/aprobadores-prod` (Demian, Pablo, Wadi y Lautaro), como hoy. En los controles del pipeline también puede aprobar Felipe, y Seguridad recibe el aviso | 1 |
| `.github/pull_request_template.md` | Checklist breve de seguridad y declaración de dependencias nuevas | 1 |
| `.github/zizmor.yml` | zizmor: toda action fijada por SHA | 1 |
| `infra/github-hardening.sh` | Repo por repo: revisa los workflows, exige SHA y token de solo lectura sólo donde no rompe nada, y aplica el ruleset; la política de toda la organización va aparte con `ORG_WIDE=1`; simula por defecto | 1 |
| `infra/aws-oidc-setup.sh` | OIDC en AWS: un rol por repo y entorno; modo `audit` de solo lectura para Prowler | 1 y 3 |
| `plantillas/workflows/deploy-oidc.yml` | **Plantilla** (no corre desde acá). Deploy a staging con credenciales temporales de 15 minutos y escaneo de la imagen; se adapta al deploy real de cada repo | 1 |
| `docs/vercel-security-review-politica.md` | Vercel Security Review: repos específicos, tope de gasto y política de equipo para pegar | 1 |
| `SECURITY.md` | Política de divulgación de vulnerabilidades (contacto: security@olelife.com) | 1 |
| `.semgrep/ole-rules.yml` + `.semgrep/tests/` | Reglas propias: identidad desde headers (TS, Python, **Go y Java/Spring**), búsqueda por ID sin control de propiedad, webhooks sin firma, JWT sin verificar | 2 |
| `tools/ci/test-semgrep-rules.sh` | Pruebas de las reglas propias (local o con Docker) | 2 |
| `osv-scanner.toml` | Excepciones de OSV con motivo y vencimiento | 2 |
| `.trivyignore.yaml` | Excepciones de Trivy con motivo, alcance y vencimiento (máximo 90 días) | 2 |
| `.github/dependabot.yml` | Actualizaciones semanales agrupadas, con cooldown | 2 |
| `plantillas/workflows/dast-staging.yml` | **Plantilla de fase 2** (no corre desde acá). Nuclei sobre staging cada noche (y después del deploy si queda en el repo que despliega), alerta a Slack | 3 (fase 2) |
| `plantillas/workflows/cspm-prowler.yml` | **Plantilla de fase 2** (no corre desde acá). Prowler semanal sobre AWS con rol OIDC de solo lectura (en un repo privado de Seguridad) | 3 (fase 2) |
| `docs/devsecops-vibe-coding-esquema.html` | Esquema visual (vista ejecutiva y técnica), autocontenido | — |

## Escáneres: núcleo y fase 2

Son 9 escáneres más un control del bundle. Cada PR pasa por 7 checks en paralelo (Gitleaks,
Vercel Security Review, Semgrep, Trivy, OSV-Scanner, zizmor y bundle del frontend) y sólo Gitleaks
y OSV (malware conocido) bloquean. En los checks que informan, el rojo significa que la herramienta falló, no que encontró algo.

| Parte | Escáner | Cuándo corre | Bloquea |
|---|---|---|---|
| Núcleo | Gitleaks | Pre-commit y PR | Sí (merge) |
| Núcleo | Vercel Security Review | Cada push | No, comenta |
| Núcleo | zizmor | PR | No (aviso; rojo sólo si falla) |
| Núcleo | Bundle del frontend (gitleaks + source maps) | PR | No |
| Núcleo | Semgrep | PR | No |
| Núcleo | Trivy (dependencias, IaC e imagen) | PR y deploy | No; en la Ola 2, `CRITICAL` con parche |
| Núcleo | OSV-Scanner (paquetes maliciosos) | PR | Sí (merge), sólo avisos `MAL-*` |
| Núcleo | Dependabot | Semanal | No, abre PRs |
| Fase 2 | Nuclei | Nightly | No, alerta |
| Fase 2 | Prowler | Semanal | No, reporte |

La fase 2 corre desde el repo de Seguridad cuando staging y el rol de solo lectura de AWS estén
listos. Desde ese repo, Nuclei corre cada noche y a demanda; el disparo después de cada deploy
(`workflow_run`) solo funciona si `dast-staging.yml` queda en el mismo repo que despliega.

Los controles de agentes, el ruleset, CODEOWNERS y OIDC son configuración, no escáneres.

Fuera de alcance: la revisión general de calidad de código con IA (por ejemplo CodeRabbit) es una
decisión de Ingeniería y no forma parte de este kit.

## Puesta en marcha

### Ola 1 (semana 1)

1. **Copiar** los archivos al repositorio (todo menos `docs/` y `plantillas/`). Lo único que corre
   solo al copiarlo es `.github/workflows/devsecops-pr.yml`, con permisos de lectura. Lo que toca AWS
   o staging está en `plantillas/workflows/` y no corre hasta que alguien lo mueva a
   `.github/workflows/` a propósito: el deploy se adapta al de cada repo, y Nuclei y Prowler van en
   el repo de Seguridad. Crear en la organización `Olelife` dos equipos, con escritura en el repo:
   `aprobadores-prod` (Demian, Pablo, Wadi y Lautaro: los que hoy aprueban un PR a producción) y
   `seguridad` (Demian y Felipe, que además pueden usar el bypass del ruleset en una emergencia).
   Si falta alguno, el script no aplica el ruleset. Descomentar en `.github/dependabot.yml` los ecosistemas del repo.
2. **Agentes:** cada persona confía en la carpeta en Grok Build (`/hooks-trust`) y verifica con
   `grok inspect`; en Cursor usa el modo Auto-review; en Claude Code revisa `/permissions`. Detalle
   en `docs/agentes-ia.md`.
3. **pre-commit** en cada máquina: `pip install pre-commit && pre-commit install`.
4. **GitHub** (en repos privados, los rulesets requieren GitHub Team o superior):
   ```bash
   GITHUB_ORG=Olelife REPOS="repo-piloto" ./infra/github-hardening.sh           # simulación
   APPLY=1 CONFIRM_ORG=Olelife GITHUB_ORG=Olelife REPOS="repo-piloto" ./infra/github-hardening.sh   # aplica
   ```
   La simulación lista, por repo, las actions sin fijar y los workflows sin `permissions:`. En esos
   repos el script no exige SHA ni cambia el token hasta que se corrijan (o `FORCE=1`).
   La política de toda la organización (`ORG_WIDE=1`) va recién cuando todos los repos pasen.
   El ruleset también se puede importar a mano en Settings > Rules > Rulesets > Import a ruleset.
   El check requerido usa `integration_id` 15368 (GitHub Actions).
5. **Vercel Security Review:** seguir `docs/vercel-security-review-politica.md` (repos específicos,
   tope y política de equipo).
6. **OIDC en AWS:** `infra/aws-oidc-setup.sh` por repo y entorno. Primero en simulación (no cambia
   nada); para aplicar, `APPLY=1 EXPECTED_ACCOUNT_ID=<cuenta>`. No toca roles que ya existen. Después
   cargar `AWS_DEPLOY_ROLE_ARN`, adaptar `plantillas/workflows/deploy-oidc.yml` al deploy real y
   borrar las access keys anteriores.

### Ola 2 (semanas 2 y 3)

- Trivy, Semgrep (con `.semgrep/ole-rules.yml`) y zizmor informan durante 10 días; después se
  decide si bloquea algo más (recomendado: `CRITICAL` con parche). El malware ya bloquea.
- Excepciones solo en `osv-scanner.toml` y `.trivyignore.yaml`, con motivo y vencimiento.
- Probar las reglas propias:
  ```bash
  bash tools/ci/test-semgrep-rules.sh
  ```

### Ola 3 · fase 2 (mes 2, repo de Seguridad)

- Requisitos: staging estable con `STAGING_URL` y rol de solo lectura en AWS
  (`ROLE_PURPOSE=audit GITHUB_ENV=audit ./infra/aws-oidc-setup.sh`).
- Nuclei sobre staging (`dast-staging.yml`) y Prowler semanal (`cspm-prowler.yml`).
- Baja de las access keys de CI restantes.

## Qué puede cambiar algo en GitHub o en AWS

Al copiar el kit a un repo sólo corre `devsecops-pr.yml`, con permisos de lectura. Los dos scripts de
`infra/` simulan por defecto y piden una confirmación explícita para aplicar; un agente de IA no los
puede aplicar (lo bloquea el hook). El detalle está en `CAMBIOS-v3.md`.

## Tiempos

Los jobs del PR corren en paralelo. El objetivo es menos de 65 segundos de reloj por PR; es una
meta a medir en los repositorios reales, no un valor medido.
