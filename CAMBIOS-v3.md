# Cambios del kit v3 (27-nov-2026)

Base: kit v2 revisado el 27-nov. La regla de diseño: **ningún PR se frena salvo por un secreto**
(check `Secrets (Gitleaks)`) **o, desde el 30-nov, por un paquete catalogado como malware** (check
`Malicious packages (OSV)`). Todo lo demás informa.

## Lo que se arregló

| # | Qué fallaba en el v2 | Qué hace el v3 | Archivos | Cómo se probó |
|---|---|---|---|---|
| 1 | `github-hardening.sh` cambiaba la organización entera en el primer paso: SHA obligatorio y token de solo lectura en los 185 repos antes del piloto. Todo workflow con `@v4` o que escribe con el token por defecto se rompía ese día | Trabaja **repo por repo**. Antes de tocar un repo lista sus actions sin fijar y sus workflows sin `permissions:`; en ese repo no exige SHA ni cambia el token hasta que se corrijan (o `FORCE=1`). La política de toda la organización va aparte, con `ORG_WIDE=1` | `infra/github-hardening.sh` | Sintaxis; detección de actions sin fijar probada contra los 4 workflows del kit (0) y uno con `@v4` (1) |
| 2 | Las reglas propias de Semgrep cubrían sólo TS/JS y Python. Los servicios con `x-user` sólo por presencia son Go y Spring | Reglas nuevas `ole-identidad-desde-header-go` (net/http, gin, fiber) y `ole-identidad-desde-header-java` (`@RequestHeader`, `getHeader`) con sus casos de prueba | `.semgrep/ole-rules.yml`, `.semgrep/tests/ole-rules.go`, `.semgrep/tests/ole-rules.java` | `bash tools/ci/test-semgrep-rules.sh`: 9/9 reglas pasan |
| 3 | El comando de prueba de Semgrep documentado fallaba (`IndexError` en semgrep 1.187) | Script que copia regla y casos a una carpeta temporal y corre `semgrep --test` (local o con Docker) | `tools/ci/test-semgrep-rules.sh` | Corrido con Docker |
| 4 | El hook de agentes buscaba sobre el JSON entero: un `npm test` cuya descripción mencionaba `.env.test` se bloqueaba | Analiza **sólo el comando** (`tool_input.command` o `command`). Si no puede extraerlo, analiza todo: falla cerrado | `tools/agents/guard-shell.sh` | 25 casos en `tools/agents/test-guard-shell.sh` |
| 5 | El hook dejaba pasar nombres armados en tiempo de ejecución: `cat $(printf %s .e nv)` y `chr()` en Python | Esos casos **piden confirmación** a la persona (Claude Code y Cursor) o se bloquean (Grok). `base64 -d \| sh` se bloquea | `tools/agents/guard-shell.sh` | Mismos 25 casos |
| 6 | El hook se llamaba al `.sh` directo. Si pierde el permiso de ejecución (clon en Windows), la herramienta lo toma como error no bloqueante y deja pasar todo | Se llama con `bash` delante | `.claude/settings.json`, `.cursor/hooks.json` | JSON válido; ⚠️ falta probarlo dentro de Claude Code y Cursor (PoC) |
| 7 | El ruleset no tenía salida de emergencia, aunque el esquema promete un bypass auditado | Bypass `always` para el equipo `seguridad` (Demian y Felipe). El script resuelve el id del equipo; sin el equipo creado no aplica. Cada salteo queda en el log de auditoría | `.github/rulesets/main-proteccion.json`, `infra/github-hardening.sh` | Inyección del id probada con jq |
| 8 | CODEOWNERS exigía a Seguridad en `auth/`, `payments/` y `webhooks/`: todo PR de producto esperaba a Seguridad | Seguridad deja de ser un paso obligatorio. Las rutas de la aplicación quedan comentadas para la Ola 2 | `.github/CODEOWNERS` | — |
| 9 | Los resúmenes de Trivy y Gitleaks decían «sin hallazgos» aunque la herramienta hubiera fallado | Distinguen «falló» de «sin hallazgos». Un error de Gitleaks sigue frenando el merge | `.github/workflows/devsecops-pr.yml` | zizmor sin hallazgos; YAML válido |
| 10 | zizmor ponía el check en rojo por cada hallazgo, aunque es informativo | Hallazgo = aviso amarillo y resumen; rojo sólo si zizmor falló. En todos los checks informativos el rojo ahora significa «no se pudo revisar» | `.github/workflows/devsecops-pr.yml` | — |
| 11 | Ningún control miraba el bundle del frontend. El pentest del 26-nov encontró una clave en el bundle (G7) y source maps públicos (G8) | Job nuevo **«Bundle (claves y source maps)»**, informativo: construye el frontend y revisa la salida con gitleaks, busca `.map` y `sourceMappingURL`, y claves tipo `apiKey` con valor largo | `tools/ci/check-bundle.sh`, `.github/workflows/devsecops-pr.yml` | Probado con una clave UUID, un token de GitHub y un `.map` plantados: detecta los tres; carpeta limpia: sin hallazgos |
| 12 | Nuclei armaba el resumen con `.matched`, que no existe en el JSONL (es `matched-at`) | `."matched-at" // .host` | `plantillas/workflows/dast-staging.yml` | — |
| 13 | Dependabot tenía npm y Docker activos aunque el repo no los usara | Activos sólo Actions y pre-commit. npm, Go, Python (pip), Maven y Docker quedan comentados para activar según el repo | `.github/dependabot.yml` | YAML válido |
| 14 | Trivy sobre el repo entero: el día que se bloquee CRITICAL, un crítico viejo frena cualquier PR | Sigue informativo. El comentario deja escrito que, si se bloquea, tiene que ser sólo lo **nuevo** contra la rama base | `.github/workflows/devsecops-pr.yml` | — |
| 15 | `aws-oidc-setup.sh` creaba el proveedor OIDC y el rol en IAM apenas se corría, sin simulación. Y si el rol ya existía, le reemplazaba la trust policy | Simula por defecto: sólo lee y muestra lo que haría. Para aplicar pide `APPLY=1` **y** `EXPECTED_ACCOUNT_ID` igual a la cuenta de las credenciales. **Nunca modifica un rol que ya existe** (muestra la trust policy actual y la propuesta, y sale) salvo `UPDATE_EXISTING=1` | `infra/aws-oidc-setup.sh` | Con un `aws` simulado: simulación, APPLY sin cuenta, cuenta equivocada y rol existente: 0 cambios sobre roles; APPLY correcto: crea (control positivo) |
| 16 | El deploy (`deploy-oidc.yml`) corría en cada push a main apenas se copiaba al repo, y Prowler y Nuclei quedaban programados | Los tres pasan a `plantillas/workflows/`, donde GitHub no los ejecuta. Moverlos a `.github/workflows/` es un PR que aprueba uno de los aprobadores de producción | `plantillas/workflows/*` | Lo único activo al copiar el kit es `devsecops-pr.yml`, con permisos de lectura |
| 17 | `github-hardening.sh` aplicaba con sólo `APPLY=1`, y aplicaba el ruleset aunque faltaran los equipos de CODEOWNERS (con revisión de dueños obligatoria, eso frena todos los PRs) | Pide además `CONFIRM_ORG` con el nombre de la organización. No aplica el ruleset en un repo donde algún equipo de CODEOWNERS no exista o no tenga escritura | `infra/github-hardening.sh` | Con un `gh` simulado: simulación y APPLY sin confirmar: 0 cambios; equipo faltante: no aplica el ruleset; todo en orden: aplica (control positivo) |
| 18 | CODEOWNERS no decía quién aprueba un PR de producto | `* @Olelife/aprobadores-prod`: Demian, Pablo, Wadi y Lautaro, los mismos de hoy. En los controles del pipeline aprueba uno de ellos o Felipe, y Seguridad recibe el pedido de revisión como aviso. El equipo `devops` y el `pipeline-bypass` se eliminaron: quedan dos equipos | `.github/CODEOWNERS` | Verificación de equipos con `gh` simulado |
| 19 | Un agente podía correr los scripts con `APPLY=1`, o cambiar GitHub o IAM por API | El hook bloquea `APPLY=1`/`ORG_WIDE=1`/`UPDATE_EXISTING=1` en esos scripts, `gh api` con PUT/POST/PATCH/DELETE y escrituras en IAM, Organizations, SSO y KMS. Las lecturas y las simulaciones pasan. `infra/` y `plantillas/` no se editan desde Claude Code | `tools/agents/guard-shell.sh`, `.claude/settings.json` | 25 casos |
| 20 | `.cursor/permissions.json` tenía comentarios `//`: si Cursor lo lee como JSON estricto, el archivo entero se ignora | JSON estricto; la explicación pasó a `docs/agentes-ia.md`. Suma la instrucción de no aplicar los scripts de infra ni cambiar GitHub por API | `.cursor/permissions.json`, `docs/agentes-ia.md` | `jq` valida los 4 JSON del kit |

## Arreglos de la PoC (29 y 30-nov)

El kit corrió en una organización de GitHub de prueba, con código inventado y un PR por caso. Lo que
la prueba local no había mostrado:

| # | Qué fallaba | Qué se cambió | Archivos | Cómo se probó |
|---|---|---|---|---|
| 21 | **Semgrep no corría nunca.** El paso va dentro del contenedor de Semgrep, cuyo shell es `sh`, y usaba un arreglo de bash: `syntax error: unexpected "("` en todos los PR | `set --` en lugar del arreglo | `.github/workflows/devsecops-pr.yml` | Error reproducido con `dash` antes y después; en GitHub, Semgrep pasa en todos los PR |
| 22 | La regla de identidad desde un header no veía FastAPI (`x_user: str = Header(...)`): la falla de KYC del pentest pasaba sin aviso | Regla nueva `ole-identidad-desde-header-fastapi` | `.semgrep/ole-rules.yml`, `.semgrep/tests/ole-rules.py` | 10/10 con la imagen de Semgrep del pipeline; en GitHub marca `main.py:50` |
| 23 | Trivy, OSV, Semgrep y el Bundle dejaban el check en verde y el hallazgo sólo en el resumen de la corrida: desde el PR no se veía | Además del resumen, una advertencia visible en el PR (sobre el archivo; Semgrep, en la línea). Siguen sin frenar | `.github/workflows/devsecops-pr.yml` | En GitHub, verificado por API en cada PR de prueba; el Bundle, en local con un bundle con source map, uno limpio y uno sin build |
| 24 | El resumen de zizmor salía con códigos de color | `--color=never` | `.github/workflows/devsecops-pr.yml` | Mismo binario: mismo código (14) y mismos hallazgos, sin códigos |
| 25 | Faltaba Python en Dependabot | Bloque `pip`, comentado como los demás lenguajes | `.github/dependabot.yml` | YAML válido |
| 26 | **Decisión del 30-nov: el malware conocido frena.** Antes OSV sólo avisaba | `BLOCK_MALICIOUS: "true"` y `Malicious packages (OSV)` como segundo check requerido. Frena, deja el aviso visible y el equipo `seguridad` lo puede saltear con el bypass (registrado). Mira todo el repo: un paquete de `main` que pase a ser malware frena todos los PR hasta sacarlo. Un error de la herramienta también frena | `.github/workflows/devsecops-pr.yml`, `.github/rulesets/main-proteccion.json`, `infra/github-hardening.sh`, `README.md` | En la PoC: ver abajo |

Lo que la PoC confirmó sin cambios: el candado de `github-hardening.sh` (sin `CONFIRM_ORG` o con otra
organización no cambia nada; con un equipo de CODEOWNERS inexistente no aplica el ruleset), Gitleaks
frena un PR **aunque esté aprobado**, Trivy marca una CVE crítica, OSV marca un paquete `MAL-*` (aun
con el paquete retirado del registro), zizmor marca inyección por el título del PR, CODEOWNERS pide al
equipo correcto, y el bypass de `seguridad` queda registrado con usuario y regla salteada
(Settings → Rules → Insights).

## Sin controles locales (30-nov, decisión de Felipe)

El kit ya no toca las máquinas de los devs: todo corre en GitHub, desde que se abre el PR.

**Salieron:** `AGENTS.md`, `CLAUDE.md`, `.claude/`, `.cursor/`, `.cursorignore`, `.grok/`,
`tools/agents/` (el hook de comandos y sus 25 pruebas), `docs/agentes-ia.md`,
`.pre-commit-config.yaml` y `docs/devsecops-vibe-coding-esquema.html` (el esquema original, que ya
estaba desactualizado; la versión al día es la página web del kit).

**Se ajustaron:** `README.md` (archivos y puesta en marcha sin los pasos de agentes y pre-commit),
`.github/CODEOWNERS` (sin las rutas que salieron), `.github/dependabot.yml` (sin el ecosistema
`pre-commit`), los mensajes de `.semgrep/ole-rules.yml` y `tools/ci/check-bundle.sh` (ya no remiten
a `AGENTS.md`). `.gitignore` sigue dejando afuera la configuración personal de los agentes.

**Lo que se pierde:**
- Un secreto commiteado llega a GitHub antes de que Gitleaks lo frene en el PR. Igual hay que
  rotarlo: ya quedó en el historial de la rama.
- Nada controla lo que un agente hace en la máquina fuera de git: leer un `.env`, borrar archivos o
  correr comandos contra AWS. Eso queda en la configuración de cada herramienta y en los permisos
  de las credenciales que usa cada dev.
- Los scripts de `infra/` siguen pidiendo `APPLY=1` y la confirmación, pero ya no hay un hook que
  impida que un agente los corra.

## Qué puede cambiar algo en GitHub o en AWS

| Archivo | Qué cambia | Candado |
|---|---|---|
| `infra/github-hardening.sh` | Política de Actions y ruleset de los repos indicados | Simula por defecto. Aplica sólo con `APPLY=1` + `CONFIRM_ORG`. Toda la org sólo con `ORG_WIDE=1` |
| `infra/aws-oidc-setup.sh` | Proveedor OIDC y un rol en IAM | Simula por defecto. Aplica sólo con `APPLY=1` + `EXPECTED_ACCOUNT_ID`. No toca roles existentes |
| `plantillas/workflows/*` | Deploy con AWS, Prowler, Nuclei | No corren desde `plantillas/`. Moverlos a `.github/workflows/` es un PR con aprobación |
| `.github/workflows/devsecops-pr.yml` | Nada: sólo lee el código y escribe el resumen y las advertencias del PR | `permissions: {}` y `contents: read` por job |
| `.github/dependabot.yml` | Abre PRs de actualización en el mismo repo | Requiere activar Dependabot en el repo |
| `.github/rulesets/main-proteccion.json`, `.github/CODEOWNERS` | Nada por sí solos | Se aplican con el script de arriba |

## Bypass para los dos equipos (30-nov, decisión de Felipe)

En una emergencia pueden saltear las reglas de `main` los cuatro aprobadores (`aprobadores-prod`) y
Seguridad (`seguridad`), no sólo Seguridad. `infra/github-hardening.sh` toma la lista de
`BYPASS_TEAMS` (por defecto `aprobadores-prod seguridad`) y no aplica el ruleset si falta un equipo.

Al probarlo aparecieron tres defectos del script, ya arreglados:

- Con un equipo inexistente, `gh api` deja el JSON del error en stdout y el script lo tomaba como id:
  no frenaba. Ahora sólo acepta un número, y con `APPLY=1` corta antes de tocar nada (probado).
- La búsqueda del ruleset existente tenía el mismo problema: ahora, si no puede leerlo, no aplica.
- En Git Bash (Windows), la expresión de jq que lista los workflows llegaba rota y la revisión del
  paso 1 quedaba vacía sin avisar. Ahora usa `endswith` y lee los workflows en cualquier sistema.

## Lo que sigue abierto

- **Las 4 altas del pentest** (`quoteId` como llave, KYC con `x-user` arbitrario, ficheros sin auth,
  primas negativas) son de lógica de negocio. Las reglas de Semgrep marcan el patrón de header, pero
  ninguna herramienta determinista las encuentra enteras. Depende de Vercel Security Review, sin
  tasa de detección medida: se mide en la PoC.
- `REVIEW.md` es la revisión del v1 y habla de una carpeta `corrected/` que ya no existe. Se deja
  como registro histórico.
