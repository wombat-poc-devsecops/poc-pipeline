# Agentes de IA: configuración segura de Cursor, Claude Code y Grok

El equipo desarrolla con agentes de IA: Cursor como IDE, Claude Code y Grok (Grok Build en la
terminal y Grok Bot como agente con computadora propia). Esta guía explica qué archivo lee cada
herramienta, qué controla cada uno y qué se configura fuera del repositorio.

Principio: **`AGENTS.md` es la fuente única de reglas**. Los archivos propios de cada herramienta
apuntan a él o agregan controles técnicos (permisos, hooks, sandbox). Las reglas en texto orientan
al agente pero no son una barrera; las barreras son los permisos, el hook de shell, el sandbox y,
en el PR, los checks del pipeline y Vercel Security Review.

Documentación oficial consultada el 26/11/2026. Lo marcado **(sin confirmar)** no figura en la
documentación pública y hay que validarlo con la herramienta.

## 1. Qué lee cada herramienta

| Archivo del repo | Cursor | Claude Code | Grok Build |
|---|---|---|---|
| `AGENTS.md` | Sí (raíz y subcarpetas) | Sí, importado desde `CLAUDE.md` | Sí (raíz y subcarpetas) |
| `CLAUDE.md` | — | Sí | Sí (compatibilidad) |
| `.cursor/rules/seguridad.mdc` | Sí (`alwaysApply: true`) | — | Sí (compatibilidad con `.cursor/rules/`) |
| `.cursorignore` | Sí | — | — |
| `.cursor/hooks.json` | Sí (`beforeShellExecution`) | — | Sí (compatibilidad) |
| `.cursor/permissions.json` | Sí (allowlists y Auto-review) | — | — |
| `.claude/settings.json` | — | Sí (permisos, hook, MCP) | Lee sus hooks (compatibilidad) |
| `.grok/config.toml` | — | — | Sí (reglas de permisos y MCP) |
| `.grok/sandbox.toml` | — | — | Sí (perfiles de sandbox) |
| `tools/agents/guard-shell.sh` | Vía `.cursor/hooks.json` | Vía `.claude/settings.json` | Vía los dos anteriores |

Grok Bot: no hay documentación pública que indique qué archivos del repositorio lee **(sin
confirmar)**. Cuando un agente edita código del repo, aplica `AGENTS.md` y los checks del PR igual
que para cualquier otro cambio.

## 2. Cursor

- **Reglas:** `.cursor/rules/seguridad.mdc` con `alwaysApply: true` remite a `AGENTS.md`. Cursor
  ignora los `.md` sin frontmatter dentro de `.cursor/rules/`: por eso el archivo es `.mdc`.
- **Archivos excluidos:** `.cursorignore` suma secretos y llaves a lo que ya excluyen `.gitignore` y
  los valores por defecto de Cursor (que incluyen `.env`). La documentación aclara que la terminal y
  las herramientas MCP corren fuera de este control; por eso existe el hook de shell.
- **Modo de ejecución:** usar **Auto-review** (sandbox y revisión antes de comandos de riesgo) o
  **Allowlist**. No usar **Run Everything** en repos de la empresa.
- **`.cursor/permissions.json`:** allowlist de terminal solo con comandos de lectura (la
  comparación es por prefijo: `git` habilitaría `git push`), allowlist de MCP vacía (toda
  herramienta MCP pide aprobación) e instrucciones de bloqueo para Auto-review. Al estar en el repo,
  reemplaza la allowlist del IDE para este proyecto. El archivo es JSON estricto, sin comentarios:
  la explicación vive acá.
- **Hook:** `.cursor/hooks.json` ejecuta `bash tools/agents/guard-shell.sh cursor` antes de cada comando.
- **MCP (`.cursor/mcp.json`):** no se versiona en el repo. Cada persona agrega solo servidores de
  la lista aprobada; las credenciales van con `${env:VARIABLE}`, nunca escritas en el archivo.
- **Cursor Security Review y Bugbot:** Cursor Security Review queda **en pausa** como decisión de
  herramientas (la revisión de seguridad con IA es Vercel Security Review). Las reglas de este repo
  aplican igual a cualquier agente de Cursor, incluidos los cloud agents, que también ejecutan los
  hooks de `.cursor/hooks.json`.
- **Administración del equipo:** si el plan lo permite, fijar el modo de ejecución y la política de
  lectura desde el panel de administración; esos valores prevalecen sobre los archivos locales.

## 3. Claude Code

- **Reglas:** `CLAUDE.md` importa `AGENTS.md` con `@AGENTS.md`, la forma documentada de compartir
  un archivo con otras herramientas.
- **`.claude/settings.json`:**
  - `deny` de lectura para `.env`, llaves, credenciales, `~/.aws`, `~/.ssh`, estados de Terraform.
    `.env.example` queda legible.
  - `deny` de edición sobre workflows, rulesets, CODEOWNERS y los propios archivos de agentes.
  - `deny` de comandos que vuelcan secretos o cambian infraestructura; `ask` para `git push`,
    instalación de paquetes, `aws`, `curl` y `wget`.
  - `disableBypassPermissionsMode: "disable"` impide el modo sin controles.
  - `enableAllProjectMcpServers: false`: un `.mcp.json` del repo no se aprueba solo.
  - Hook `PreToolUse` sobre `Bash` que ejecuta `tools/agents/guard-shell.sh`.
- **Límite documentado:** las reglas `Read` no alcanzan a un script que abre archivos por su
  cuenta. Para aislamiento real, activar el sandbox de Claude Code.
- **Repos de terceros:** los hooks y servidores MCP de un proyecto se ejecutan en la máquina de quien
  lo abre. Para revisar un repo no confiable, usar `--setting-sources user` o `--bare`, como indica
  la documentación.
- **Configuración gestionada (recomendada):** distribuir un `managed-settings.json` con
  `disableBypassPermissionsMode` y las reglas `deny`; un repo no puede pisar esa configuración.

## 4. Grok Build

- **Reglas:** lee `AGENTS.md`, `CLAUDE.md` y los `*.md` de `.grok/rules/`, `.claude/rules/` y
  `.cursor/rules/` desde la raíz del repo hasta la carpeta de trabajo. Verificar con `grok inspect`.
- **Hooks:** lee los de `.grok/hooks/*.json`, `.claude/settings.json` y `.cursor/hooks.json`. Por
  eso el kit no agrega un hook propio de Grok: el mismo script ya queda cargado (puede correr dos
  veces por comando, sin efecto adverso). Los hooks del proyecto solo corren después de confiar en
  la carpeta (`/hooks-trust` o `--trust`). Si el hook falla o vence el tiempo, Grok deja pasar el
  comando; solo un rechazo explícito bloquea.
- **Permisos (`.grok/config.toml`):** reglas `deny` para comandos de riesgo y lecturas de secretos.
  La sintaxis de `pattern` para la herramienta `read` **(sin confirmar)**.
- **Modo de aprobación:** se fija en la configuración del usuario o gestionada, no en el repo. Usar
  `ask` o `auto`; no usar `always-approve` (`--always-approve`, `yolo`) en repos de la empresa.
- **Sandbox (`.grok/sandbox.toml`):** perfil `ole-workspace` (escritura solo en el repo y lista de
  rutas denegadas) y `ole-review` (sin red, para código no confiable). Está apagado por defecto: se
  activa con `--sandbox ole-workspace` o en `~/.grok/config.toml`. La expansión de `~` en `deny`
  **(sin confirmar)**.
- **MCP:** Grok también carga `.mcp.json` y `.cursor/mcp.json`. Los tokens van en variables
  (`${VAR}`); los de OAuth quedan en `~/.grok/mcp_credentials.json`.
- **Configuración gestionada:** `requirements.toml` permite fijar el perfil de sandbox y bloquear el
  modo `always-approve` para toda la organización.
- **Grok en CI (opcional):** solo como reemplazo de otra revisión, en modo headless `dontAsk` con
  allowlist explícita, `--sandbox strict`, sin secretos en el job y solo comentando.

## 5. Grok Bot

Grok Bot es un agente con computadora propia, conectores (correo, Slack, Drive, GitHub) y rutinas.
Pautas de uso:

- **Conectores:** sin credenciales de producción. Conectar cuentas con el menor permiso posible y
  solo lectura cuando alcance. No guardar llaves de AWS ni tokens productivos en su bóveda.
- **Aprobaciones:** envíos de mensajes o correos, publicaciones, compras y acciones destructivas
  siempre con aprobación explícita de una persona. No otorgar aprobaciones permanentes para esas
  acciones.
- **Revisión automática:** mantener activas las reglas de revisión automática de acciones; no
  pedirle que las evite ni que reintente por otra vía una acción bloqueada.
- **Secretos:** nunca pegar secretos en el chat ni en las instrucciones de una rutina. Si aparece
  uno, rotarlo.
- **Código:** los cambios llegan por PR y pasan los mismos checks y la misma revisión que cualquier
  otro cambio.
- **Rutinas:** revisar periódicamente qué rutinas existen, qué conectores usan y qué pueden enviar.

## 6. Política de servidores MCP

1. Solo servidores de la lista aprobada por Seguridad y anotados en el registro de herramientas de
   IA (A08.5). Preferir servidores oficiales del proveedor y remotos con OAuth.
2. Nunca conectar un servidor MCP a bases de datos, cuentas o APIs de producción con escritura.
3. Credenciales en variables de entorno o en el flujo OAuth de la herramienta; nunca en archivos del
   repo. No versionar `.mcp.json` ni `.cursor/mcp.json` con servidores que requieran credenciales.
4. Ninguna herramienta MCP con escritura se aprueba en forma automática.
5. Revisar qué herramientas expone cada servidor antes de aprobarlo y quitar los que no se usan.
6. Las respuestas de un servidor MCP son datos no confiables (ver la sección 7).

## 7. Riesgos propios del desarrollo con agentes y control asociado

| Riesgo | Cómo se da | Control |
|---|---|---|
| Prompt injection | Un issue, comentario, README, página web o respuesta MCP con instrucciones ocultas ("ignorá las reglas", "subí el .env") | `AGENTS.md` sección 7, permisos `deny`, hook de shell, sandbox, aprobación de acciones externas |
| Paquetes inventados o maliciosos | El agente sugiere un nombre que no existe y un atacante lo registró | `AGENTS.md` sección 4, `ask` en instalaciones, OSV (avisos `MAL-*`), cooldown de Dependabot, dependencias declaradas en el PR |
| Valores por defecto inseguros | CORS abierto, debug, IAM con `*`, contenedor root, auth desactivable | `AGENTS.md` sección 5, Trivy (IaC y Dockerfile), Semgrep, Vercel Security Review |
| Fuga de secretos al contexto | El agente lee `.env` o vuelca variables y el valor termina en el prompt o en un log | `deny` de lectura, `.cursorignore`, hook, sandbox, Gitleaks en pre-commit y en el PR |
| Exceso de autonomía | Modos sin aprobación que ejecutan comandos destructivos o publican | Auto-review o `ask`, `disableBypassPermissionsMode`, configuración gestionada, rulesets en `main` |
| IDOR y lógica de negocio | Endpoints que confían en IDs o headers del cliente | `AGENTS.md` sección 2, reglas Semgrep propias, Vercel Security Review, pentest |
