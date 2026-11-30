# Instrucciones para Claude Code

Las reglas de seguridad de este repositorio están en `AGENTS.md`, que es la fuente única para
todos los agentes. Claude Code lo importa con la línea siguiente:

@AGENTS.md

Los controles técnicos para Claude Code (permisos denegados, hook que bloquea comandos de riesgo y
política de servidores MCP) están en `.claude/settings.json`.
