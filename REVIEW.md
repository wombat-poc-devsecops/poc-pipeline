> **Registro histórico.** Esta es la revisión del kit v1 (26-nov). Los archivos corregidos de entonces ya están incorporados al kit; la carpeta `corrected/` que se menciona abajo no existe más. Los cambios del v3 están en `CAMBIOS-v3.md`.

# Revisión técnica: propuesta "Pipeline Ágil con Seguridad Embebida" y archivos de implementación

Fecha: 26/11/2026. Alcance: los 11 archivos recibidos, revisados línea por línea, contrastados con la
propuesta (etapas 0 a 3 y olas 1 a 3) y con la documentación vigente de cada herramienta.
Herramientas usadas: actionlint v1.7.12, zizmor v1.33.1, validación contra los schemas de CodeRabbit
(schema.v2.json) y Dependabot (SchemaStore), y pruebas locales de gitleaks v8.30.1 y OSV-Scanner v2.7.1.
Versiones y SHA de las actions consultados en la API de GitHub el 26/11/2026.

Los archivos corregidos están en `corrected/` y pasan actionlint y zizmor sin hallazgos (queda una
excepción documentada de zizmor en `dast-staging.yml`).

## Correspondencia de archivos

| Archivo recibido | Archivo | Corregido |
|---|---|---|
| `4d994aff…md` | `README.md` | `corrected/README.md` |
| `efac0970…md` | `CLAUDE.md` | `corrected/CLAUDE.md` |
| `74f51770…yaml` | `.coderabbit.yaml` | `corrected/.coderabbit.yaml` |
| `65a7957d…yaml` | `.pre-commit-config.yaml` | `corrected/.pre-commit-config.yaml` |
| `20cd85a3…toml` | `.gitleaks.toml` | `corrected/.gitleaks.toml` |
| `fa237364…bin` | `.gitignore` | `corrected/.gitignore` |
| `038e9355…yml` | `.github/dependabot.yml` | `corrected/.github/dependabot.yml` |
| `cabdbd44…yml` | `.github/workflows/devsecops-pr.yml` | `corrected/.github/workflows/devsecops-pr.yml` |
| `a67af863…yml` | `.github/workflows/deploy-oidc.yml` | `corrected/.github/workflows/deploy-oidc.yml` |
| `fc9d0745…yml` | `.github/workflows/dast-staging.yml` | `corrected/.github/workflows/dast-staging.yml` |
| `e4f9a497…sh` | `infra/aws-oidc-setup.sh` | `corrected/infra/aws-oidc-setup.sh` |

El README menciona `docs/devsecops-vibe-coding-esquema.html`, que no vino entre los archivos.

## Resumen por prioridad

### Críticos (el control no hace lo que dice el plan)

1. **El único check bloqueante no bloquea** (`devsecops-pr.yml`, job `gitleaks`, línea 21). El job tiene
   `continue-on-error: true`: aunque gitleaks encuentre un secreto, el check `Secrets (Gitleaks)` queda en
   verde y la regla "1 revisión + gitleaks en verde" de la branch protection deja mergear igual. El
   comentario dice "quitar en Ola 2", pero el plan lo pone como bloqueante desde la Ola 1. *Corregido:* sin
   `continue-on-error`; el check falla (exit 1) cuando hay un secreto.
2. **gitleaks-action necesita licencia en repos de organización y falla en los PRs de Dependabot**
   (`devsecops-pr.yml`, líneas 28 a 32). Según el README de gitleaks-action v3.0.0, `GITLEAKS_LICENSE` es
   obligatoria en organizaciones (la licencia es gratuita, con registro). Además, los workflows que dispara
   Dependabot no reciben los secretos de Actions, así que en esos PRs el check fallaría siempre. *Corregido:*
   se usa el binario oficial de gitleaks v8.30.1 con checksum SHA-256 verificado y sin licencia; escanea
   `base..head` del PR. Probado en local: detecta y devuelve exit 1.
3. **Semgrep no corre y el resumen dice "sin hallazgos"** (`devsecops-pr.yml`, líneas 88 a 105). Hay dos
   errores:
   - `--config auto` con `--metrics off` termina con código 2 ("Cannot create auto config when metrics are
     off"). Lo documentan issues del propio repositorio de Semgrep; no lo reproduje en local.
   - `--baseline-commit` necesita el merge-base, y con `actions/checkout` superficial más
     `git fetch --depth=1` no existe. Lo reproduje con git: `git merge-base` devuelve 1.

   Como el job tiene `continue-on-error` y el resumen solo mira si el archivo está vacío, el PR muestra
   "Sin hallazgos críticos de SAST" sin que se haya analizado nada. *Corregido:* `--config p/default`,
   `fetch-depth: 0`, baseline contra `pull_request.base.sha` y un resumen que distingue "error de la
   herramienta" de "sin hallazgos".
4. **`dast-staging.yml` no es YAML válido en la copia recibida** (líneas 56 a 60). Las líneas 57, 59 y 60
   arrancan en la columna 0 dentro del bloque `run: |` y cortan el bloque (actionlint: "could not parse as
   YAML", línea 57). GitHub no cargaría el workflow. Puede ser un efecto de la copia: los saltos `\n` de
   `paste -sd` y del texto de `jq` quedaron como saltos reales. Hay que confirmar si el original está igual.
   *Corregido:* reescrito y validado.
5. **El formato del claim `sub` de OIDC cambió para repos nuevos** (`aws-oidc-setup.sh`, líneas 42 a 46).
   Desde el 15/07/2026, GitHub usa por defecto el formato inmutable
   `repo:ORG@ORG_ID/REPO@REPO_ID:...` para los repos creados, renombrados o transferidos después de esa
   fecha; los anteriores conservan el formato con nombres salvo que se active el nuevo. La trust policy del
   script usa el formato con nombres, así que en esos repos el `AssumeRole` falla. Es un fallo seguro (no
   abre acceso), pero rompe el deploy. *Corregido:* el script arma el `sub` inmutable con los IDs (o el
   formato anterior con `SUB_FORMAT=legacy`).

### Altos

6. **Ninguna action está fijada por SHA** (todos los workflows; zizmor: 9 `unpinned-uses` y 1
   `unpinned-images`). Es especialmente relevante para `aquasecurity/trivy-action`: el 19/03/2026 se
   reescribieron 76 de sus 77 tags con un ladrón de credenciales (GHSA-69fq-xp46-6x23). Hoy v0.36.0 es
   legítima, pero un tag se puede volver a mover. *Corregido:* todas fijadas por SHA con la versión en
   comentario; imagen de Semgrep por versión y digest; Dependabot mantiene los SHA al día.
7. **Trust policy más amplia de lo necesario** (`aws-oidc-setup.sh`):
   - Un mismo rol para `ref:main`, `environment:staging` y `environment:production`: un job de staging
     puede asumir el rol que también despliega producción.
   - Con `environment:` en el job, el `sub` es el del environment, así que la entrada `ref:main` no se usa
     y el control "solo main" depende de que el environment esté restringido a main.
   - Usa `StringLike` sin comodines; alcanza con `StringEquals`.

   *Corregido:* un rol por repo y entorno, `StringEquals` con un único `sub`, `mktemp`, tags y, al final,
   instrucciones para restringir el environment a main y borrar las access keys.
8. **Credenciales de AWS antes del build y con duración de 1 hora** (`deploy-oidc.yml`, líneas 26 a 35).
   Se autentica antes de `docker build`. La acción no tiene `role-duration-seconds`, así que la sesión dura
   1 hora (valor por defecto según el `action.yml` de v6.3.1), no los 15 minutos que dicen el comentario y
   la propuesta. *Corregido:* build y escaneo primero, autenticación después,
   `role-duration-seconds: 900` y `permissions: {}` a nivel workflow.
9. **El DAST publica requests y responses completos** (`dast-staging.yml`, línea 52). Nuclei guarda por
   defecto los pares request/response en el JSONL (la opción `-omit-raw` existe justamente para eso), y el
   workflow vuelca el JSONL entero al resumen del job, que ve cualquiera con lectura en el repo. Puede
   incluir cookies, tokens o datos. Además, el tag `default-login` (que no está en la propuesta) prueba
   credenciales por defecto contra staging y puede bloquear cuentas. *Corregido:* `-omit-raw`, en el resumen
   y en Slack solo severidad, nombre, template y URL; se quitó `default-login`; versión del binario fija
   (v3.11.1, no `latest`); sin checkout; `permissions: contents: read`.
10. **La configuración de gitleaks se puede modificar desde el propio PR** (`.gitleaks.toml`): gitleaks lee el
    `.gitleaks.toml` del PR, así que un PR puede ampliar la allowlist para esconder su propio secreto.
    *Corregido:* el workflow toma la configuración de la rama base; el README pide CODEOWNERS para ese
    archivo.
11. **La allowlist de gitleaks es demasiado amplia** (`.gitleaks.toml`, líneas 8 a 12). Ignora carpetas
    enteras (`tests/fixtures`, `__mocks__`) y `.env.example` completo. Probado en local: un PAT de GitHub con
    formato real dentro de `tests/fixtures/` no se detecta con la configuración original y sí con la
    corregida. Además usa `[allowlist]`, deprecado desde v8.25.0. *Corregido:* `[[allowlists]]`;
    placeholders exactos; en fixtures y mocks solo se ignoran valores que además contengan palabras de prueba.

### Medios

12. **Paquetes maliciosos o "alucinados" no cubiertos.** Trivy y Dependabot detectan CVE conocidas, no
    paquetes maliciosos nuevos. *Agregado:* job `Malicious packages (OSV)` con OSV-Scanner v2.7.1 (binario
    con checksum) que reporta los avisos `MAL-*` de la base OSV. Probado en local con un `package-lock.json`
    que incluye un paquete malicioso conocido (MAL-2025-1): lo detecta. Arranca informando
    (`BLOCK_MALICIOUS: "false"`); se recomienda pasarlo a bloqueante. Además, `cooldown` de 7 días en
    Dependabot (30 para majors) y una pauta en `CLAUDE.md` y en CodeRabbit para dependencias nuevas. Sigue sin
    cubrirse un paquete recién registrado que todavía no esté catalogado como malicioso.
13. **Permisos de más en el workflow de PR** (`devsecops-pr.yml`, líneas 11 a 14). `pull-requests: write` y
    `security-events: write` a nivel workflow, para todos los jobs, sin que ninguno los necesite (no hay
    subida de SARIF; los comentarios eran de gitleaks-action). *Corregido:* `permissions: {}` y
    `contents: read` por job; `persist-credentials: false` en cada checkout (zizmor `artipacked`).
14. **El bloqueo de la imagen en el deploy no sigue las olas** (`deploy-oidc.yml`, línea 42). `exit-code: '1'`
    bloquea el deploy desde el primer día, mientras que la propuesta lo pone en la Ola 2 y después de revisar
    el ruido. *Corregido:* controlado por la variable `TRIVY_IMAGE_BLOCK` (arranca en `false`).
15. **Interpolación de `github.base_ref` en `run:`** (`devsecops-pr.yml`, líneas 92 y 93; zizmor
    `template-injection`). El riesgo real es bajo, porque el filtro `branches` limita los valores, pero es el
    patrón que el propio `CLAUDE.md` prohíbe. *Corregido:* los valores pasan por `env:`.
16. **Caché de Trivy duplicada** (`devsecops-pr.yml`, líneas 43 a 49). trivy-action v0.36.0 ya cachea la base
    (input `cache`, activo por defecto, con clave diaria). El `actions/cache@v4` agregado, con clave por
    `run_id`, guarda una caché nueva en cada corrida. *Corregido:* se quitó.
17. **CodeRabbit** (`.coderabbit.yaml`). Valida contra el schema v2 sin errores. Ajustes:
    - Se quitó `request_changes_workflow`: el schema lo marca como deprecado (alias de `auto_approvals`).
    - Se activaron `zizmor`, `osvScanner` y `checkov`, que el schema soporta. Con eso, la auditoría de
      workflows queda dentro de CodeRabbit sin sumar jobs al PR.
    - Se agregaron instrucciones con los patrones de hallazgos de Ole: header `x-user`, UUID como control de
      acceso, firma de webhooks y flags que apagan la autenticación.

    Tal como está, solo comenta y no bloquea, que es lo que dice la propuesta.

### Bajos

18. **`CLAUDE.md`**. Buen contenido. Ajustes:
    - Exigir SHA completo (el original acepta "major versions").
    - Prohibir `pull_request_target`/`workflow_run` con código del PR y credenciales productivas en tests.
    - Sumar las pautas que salen de los hallazgos reales: `x-user`, UUID, verificación completa de JWT, flags
      de autenticación, webhooks, API keys de frontend y declaración de dependencias nuevas en el PR.

    Sobre `.cursorrules`: la documentación actual de Cursor define como mecanismos `.cursor/rules/*.mdc` y
    `AGENTS.md`, y no menciona `.cursorrules`. *Corregido en el README:* enlace `AGENTS.md -> CLAUDE.md` en
    lugar de `.cursorrules`.
19. **`.pre-commit-config.yaml`**. gitleaks v8.24.2 → v8.30.1 y pre-commit-hooks v5.0.0 → v6.0.0, fijados
    por SHA. Se agregó `detect-aws-credentials`. El "<1 s" vale después de la primera instalación, que
    descarga las herramientas.
20. **`dependabot.yml`**. Válido. Se agregaron `cooldown`, `applies-to: version-updates` explícito y el
    ecosistema `pre-commit`. El grupo `security-patches` solo genera PRs si están activadas las "Dependabot
    security updates" del repo. No confirmé si CodeRabbit revisa los PRs de Dependabot por defecto, como
    dice el comentario.
21. **`.gitignore`**. Correcto. Se agregaron `.envrc`, `.aws/`, dumps y bases SQLite, y el reporte de gitleaks.

## Coherencia con la propuesta

| Afirmación de la propuesta | Estado en los archivos |
|---|---|
| Gitleaks bloqueante desde la Ola 1 | No bloqueaba (`continue-on-error`). Corregido. |
| `gitleaks-action@v2` | El archivo usa `@v3`. Se reemplazó por el binario. |
| Trivy y Semgrep informan y después bloquean CRITICAL | Trivy correcto. Semgrep no corría (ver punto 3). |
| Imagen: bloqueo CRITICAL con fix en la Ola 2 | Bloqueaba desde el día 1. Ahora va por variable. |
| OIDC con trust policy restringida a repo y main | Rol compartido entre entornos; formato de `sub` desactualizado. Corregido. |
| Nuclei `-tags misconfig,exposure,cves` | El archivo agrega `takeover,default-login`. Se quitó `default-login`. |
| Tokens de 15 minutos | El valor por defecto era 1 hora. Ahora son 900 s. |
| PR en menos de 65 s / −60 % de carga de revisión / 0 keys | Son metas: no hay medición. El README de los archivos dice "<90s". "0 keys" se cumple cuando se borren las access keys actuales. |

## Tiempos (estimados, no medidos)

Los jobs del PR corren en paralelo; el tiempo de reloj es el del job más lento más la cola del runner.
`fetch-depth: 0` (necesario para gitleaks por rango y para la baseline de Semgrep) suma tiempo en repos con
mucho historial, y la primera corrida del día descarga la base de Trivy. Hay que medirlo en 2 o 3 repos
reales antes de comunicar una cifra.

## Pendientes de confirmar

1. Plan de GitHub de la organización. Los rulesets y la branch protection en repos privados requieren Team
   o superior; los required reviewers de un environment en privados requieren Enterprise.
2. Si `dast-staging.yml` original tiene el mismo problema de YAML o fue un efecto de la copia.
3. Formato del claim `sub` de cada repo (inmutable o con nombres) y si se va a activar el formato
   inmutable a nivel organización.
4. Plan de CodeRabbit a contratar. En la página de precios: Essentials USD 24, Team USD 48 y Advanced
   USD 72 por usuario por mes. La página dice que las revisiones de seguridad en PRs y el monitoreo de
   seguridad continuo vienen en Advanced y Enterprise. No confirmé si esos valores son del plan anual o
   del mensual: la página ofrece las dos opciones. El costo depende de cuántos desarrolladores abren PRs.
   CodeRabbit procesa código fuera de la organización: corresponde registrarlo en el registro de
   herramientas de IA (NOR-034, Anexo B).
5. Cuál es la única herramienta de revisión de lógica de negocio con IA (CodeRabbit o Vercel Security
   Review), para no duplicar costo y ruido.
6. Si `BLOCK_MALICIOUS` arranca en `true`. La recomendación es que sí: un aviso `MAL-*` casi nunca es un
   falso positivo.

## Fuentes

- gitleaks-action, requisito de licencia: https://github.com/gitleaks/gitleaks-action (README de v3.0.0)
- gitleaks, `[[allowlists]]` desde v8.25.0: https://github.com/gitleaks/gitleaks/blob/master/README.md
- Compromiso de trivy-action (GHSA-69fq-xp46-6x23): https://github.com/aquasecurity/trivy/security/advisories/GHSA-69fq-xp46-6x23
- trivy-action v0.36.0, inputs `cache` y `version`: https://github.com/aquasecurity/trivy-action/blob/v0.36.0/action.yaml
- configure-aws-credentials v6.3.1, duración por defecto de 1 hora: https://github.com/aws-actions/configure-aws-credentials/blob/v6.3.1/action.yml
- Claim `sub` inmutable de OIDC: https://github.blog/changelog/2026-04-23-immutable-subject-claims-for-github-actions-oidc-tokens/
- Thumbprint opcional en el proveedor OIDC de IAM: https://docs.aws.amazon.com/cli/latest/reference/iam/create-open-id-connect-provider.html
- Semgrep, `--config auto` con métricas apagadas: https://github.com/semgrep/semgrep/issues/11649
- Nuclei, opción `-omit-raw`: https://github.com/projectdiscovery/nuclei (README de v3.11.1)
- nuclei-action v3.1.0, inputs: https://github.com/projectdiscovery/nuclei-action
- Dependabot, `cooldown`: https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference
- OSV-Scanner, códigos de salida: https://google.github.io/osv-scanner/output/
- Schema de CodeRabbit: https://coderabbit.ai/integrations/schema.v2.json · Precios: https://www.coderabbit.ai/pricing
- Reglas de Cursor (`.cursor/rules` y `AGENTS.md`): https://cursor.com/docs/context/rules
- GitHub, required reviewers de environments por plan: https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments

## Anexo: esquema visual `docs/devsecops-vibe-coding-esquema.html`

Revisado el 26/11/2026 contra la propuesta y contra los archivos corregidos. Versión corregida en
`corrected/docs/devsecops-vibe-coding-esquema.html`. Se mantienen el diseño, la estructura y el
funcionamiento de los botones (vistas y filtro por ola). Se verificó que se ve correctamente en un navegador.

**Seguridad del archivo.** No carga scripts, hojas de estilo, fuentes ni imágenes externas, y no tiene
trackers ni formularios. El único script es inline y alterna las vistas. Se agregó una Content-Security-Policy
(`default-src 'none'`) y `referrer: no-referrer`, para que el archivo siga sin poder cargar nada externo aunque
alguien lo modifique al reenviarlo. Slack no muestra el HTML renderizado: se comparte como archivo para abrir
en el navegador.

**Afirmaciones sin medir.** "< 65 seg", "-60% carga", "0 keys", "~12s", "~35 seg" y "~50 seg" aparecían como
resultados. Ahora figuran como metas a medir; "0 keys" queda supeditado a dar de baja las access keys actuales.

**Afirmaciones que no coincidían con la implementación corregida (y cómo quedaron):**
- **Gitleaks en CI.** Decía `gitleaks-action@v3`. Ahora: binario oficial v8.30.1 con checksum, rango
  `base..head` y configuración tomada de la rama base. La propuesta original decía `@v2`.
- **OIDC.** Estaba en la Ola 3. Pasa a la Ola 1: las credenciales estáticas de CI son un riesgo vigente
  (R11, A06.2). Ahora indica un rol por repo y entorno, `StringEquals` sobre el `sub` del environment con
  formato inmutable, `role-duration-seconds: 900` y autenticación después del build. Antes decía "15 minutos"
  y la acción daba 1 hora por defecto.
- **Imagen.** Decía "Bloquea Crit" desde que se activa. Ahora informa al inicio y bloquea CRITICAL con fix
  al activar `TRIVY_IMAGE_BLOCK`, después de revisar el ruido.
- **Semgrep.** Ahora `--config p/default` con historial completo.
- **Nuclei.** Ahora tags `misconfig,exposure,cves,takeover`, sin `default-login`, con `-omit-raw` y
  versiones fijas.
- **Pautas para agentes.** El enlace `.cursorrules` se reemplazó por `AGENTS.md`; Cursor usa `AGENTS.md` y
  `.cursor/rules`.
- **IDOR (matriz, punto 4).** Atribuía la cobertura a Semgrep y Nuclei, que detectan poco este tipo de
  falla. Ahora la capa es la revisión de lógica con IA en el PR (una sola herramienta), las pautas y el
  pentest interno con re-test.

**Faltantes agregados:**
- Tarjeta de hardening de GitHub Actions (SHA por política, `permissions: {}`, `persist-credentials: false`,
  zizmor/actionlint).
- Tarjeta de paquetes maliciosos (OSV `MAL-*`).
- Riesgo 5 en la matriz: action de terceros comprometida, con el antecedente de trivy-action (marzo de 2026).
- Plan de GitHub requerido para branch protection en repos privados.
- CODEOWNERS.
- Plan de CodeRabbit necesario para la revisión de seguridad.

**Redacción.** Se reemplazaron "100% Vibe Coding" y "Riesgos propios del Vibe Coding" por "desarrollo
asistido por IA", para un tono neutral.

### Ampliación del esquema (26/11/2026)

Se agregaron cinco secciones al HTML, manteniendo el diseño, las dos vistas y el filtro por olas:

1. **Racionalización de herramientas.** Tabla con estado actual, decisión, motivo, solapamiento y línea de presupuesto. Decisiones:
   - Revisor IA único, a decidir: Vercel Security Review (recomendado) o CodeRabbit (alternativa).
   - Cursor Security Review: en pausa.
   - Snyk: sale.
   - Grok en CI: opcional.
   - GitHub Secret Protection: opcional, más adelante.
   - Code Security / CodeQL: a decidir más adelante.
   - Prowler: entra.
   - Security Hub Essentials: a decidir.
   - Aikido: no entra.
2. **Costos estimados por escenario**, con una calculadora en JavaScript inline (compatible con la CSP del archivo). Los supuestos se pueden editar: committers, PRs, minutos, tope de Vercel SR, Security Hub, revisor IA y GitHub Team. Valores por defecto (11 committers): Mínimo US$ 14/mes, Recomendado US$ 523/mes, Completo US$ 853/mes.
3. **Responsables por rol y métricas de seguimiento.**
4. **Prerrequisitos y supuestos.**
5. **Riesgos de implementación.**

Además:
- Se agregaron notas al pie con las fuentes de precios consultadas el 26/11/2026; los valores sin confirmar quedan marcados.
- Las menciones fijas a CodeRabbit (KPI, tarjeta del PR gate, Ola 1 y matriz) pasaron a "revisor IA elegido".

## Anexo: alcance de seguridad y cobertura de agentes de IA (26/11/2026)

### Cambio de alcance
- El kit y el esquema pasan a cubrir **solo seguridad**.
- Vercel Security Review queda como la herramienta de revisión de seguridad con IA. Revisa por push, publica un check y comentarios en el PR, ofrece corrección con Vercel Agent y, desde el 13/11/2026, funciona sin proyecto de Vercel. Siempre con repos específicos, tope de gasto y política de equipo (`docs/vercel-security-review-politica.md`).
- Se quitó `.coderabbit.yaml`. CodeRabbit figura una sola vez, como decisión de Ingeniería fuera de alcance.
- De sus linters:
  - zizmor y actionlint pasan a un job nuevo, `Workflows (zizmor + actionlint)`, con binarios fijados por checksum.
  - checkov y hadolint no se agregan, porque Trivy (misconfig) ya analiza Dockerfile e IaC.

### Agentes de IA
- `AGENTS.md` pasa a ser la fuente única de reglas. Se sumaron secciones de valores por defecto inseguros, contenido no confiable (prompt injection) y permisos de agentes y MCP.
- `CLAUDE.md` importa `AGENTS.md`.
- Controles por herramienta:
  - Cursor: `.cursor/rules/seguridad.mdc`, `.cursorignore`, `.cursor/hooks.json` y `.cursor/permissions.json`.
  - Claude Code: `.claude/settings.json`.
  - Grok Build: `.grok/config.toml` y `.grok/sandbox.toml`.
  - Hook compartido para las tres: `tools/agents/guard-shell.sh`.
- Guía por herramienta, pautas para Grok Bot y política MCP en `docs/agentes-ia.md`.
- Sin confirmar en la documentación de Grok Build:
  - la sintaxis de `pattern` para la herramienta `read`;
  - la expansión de `~` en el sandbox.
- Sin confirmar para Grok Bot: qué archivos del repositorio lee.

### Archivos nuevos
- `SECURITY.md`. Hay que completar el correo de seguridad.
- `.github/CODEOWNERS` y `.github/pull_request_template.md`.
- `.github/rulesets/main-proteccion.json` e `infra/github-hardening.sh` (política de Actions de la organización y ruleset por API; simula por defecto).
- `.github/zizmor.yml`.
- `.semgrep/ole-rules.yml`, con 7 reglas y sus tests.
- `osv-scanner.toml` y `.trivyignore.yaml`, para excepciones con vencimiento.
- `.github/workflows/cspm-prowler.yml`, más el modo `ROLE_PURPOSE=audit` en `infra/aws-oidc-setup.sh` (rol de solo lectura).

### Validación
| Archivos | Herramienta o prueba | Resultado |
|---|---|---|
| Workflows | actionlint 1.7.12; zizmor 1.33.1 (con `.github/zizmor.yml`) | Sin hallazgos |
| Scripts | shellcheck 0.11.0 | Sin hallazgos |
| `.semgrep/ole-rules.yml` | `semgrep --validate` y `semgrep --test` (1.187.0) | Válidas; 7/7 tests |
| Ruleset | Esquema de la API de GitHub (OpenAPI) | Válido |
| `.claude/settings.json` | Esquema de SchemaStore | Válido |
| `dependabot.yml` | Esquema de SchemaStore | Válido |
| YAML, JSON, JSONC y TOML | Parseo | Correcto |
| `osv-scanner.toml` | osv-scanner 2.7.1 | Lo carga sin error |
| `.trivyignore.yaml` | trivy 0.76.2 | Lo carga sin error |
| Todo el kit | gitleaks | Sin secretos |
| Hook de shell | 23 casos en formato Claude, Grok y Cursor | Bloquea y permite lo esperado |

Los esquemas de validación se probaron también con casos inválidos, para confirmar que detectan errores.

### Costos
Sin CodeRabbit. Vercel SR se presupuesta por su tope de US$ 200 en los tres escenarios.

| Escenario | US$/mes | US$/año |
|---|---|---|
| Mínimo | 214 | 2.573 |
| Recomendado | 523 | 6.281 |
| Completo | 853 | 10.241 |
