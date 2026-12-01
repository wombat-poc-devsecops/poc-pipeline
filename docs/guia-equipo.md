# Pipeline de seguridad · Guía del equipo

Cada PR pasa por 7 controles automáticos en GitHub. **Sólo dos frenan el merge: un secreto o un
paquete con malware.** El resto avisa. No se instala nada en las máquinas.

## Parte 1 · Cómo funciona (para todos)

| Paso | Qué pasa | ¿Frena? | Qué hacés |
|---|---|---|---|
| 1 · PR | 7 controles en paralelo (objetivo: 1 minuto) | Sólo Gitleaks y OSV | Leer los avisos y corregir lo que aplique |
| 2 · Merge | 1 aprobación de Demian, Pablo, Wadi o Lautaro, con Gitleaks y OSV en verde | Sí | Pedir la revisión |
| 3 · Deploy | Plantilla, todavía no activa | — | Nada por ahora |
| 4 · Vigilancia | Dependabot abre PRs de actualización cada semana | No | Revisarlos y mergearlos |

**Los 7 controles del PR**

| Control | Qué busca | Resultado |
|---|---|---|
| Gitleaks | Claves y tokens en el código | **Frena** |
| OSV | Paquetes catalogados como malware | **Frena** |
| Vercel SR | Revisión con IA: autorización, IDOR, lógica de negocio | Comenta en el PR |
| Semgrep | Código inseguro, con reglas propias de Olé | Avisa |
| Trivy | Librerías vulnerables; Docker y Terraform | Avisa |
| zizmor | Workflows de GitHub inseguros | Avisa |
| Bundle | Claves y source maps en lo que baja el navegador | Avisa |

**Si te frena**

- **Secreto:** sacarlo del código y **rotarlo**, porque ya llegó a GitHub. Si es un falso positivo, lo resuelve Seguridad.
- **Malware:** sacar o cambiar el paquete.
- **Emergencia** (control caído o arreglo urgente): un aprobador o Seguridad usa el bypass. Queda registrado.

Un control que sólo avisa en rojo significa que la herramienta falló, no que encontró algo.

## Parte 2 · Cómo se implementa (Seguridad e Infraestructura)

**Una vez**

1. En GitHub, crear dos equipos con escritura en los repos: `aprobadores-prod` (Demian, Pablo, Wadi
   y Lautaro) y `seguridad` (Demian y Felipe).
2. En Vercel, en Agent settings > Security Reviews: elegir repos específicos, poner un tope mensual y
   pegar la política de `docs/vercel-security-review-politica.md`.

**Por repo**

1. Copiar el kit en un PR, todo menos `docs/` y `plantillas/`. Ajustar `.github/dependabot.yml` al
   lenguaje del repo.
2. Simular, sin cambiar nada: `GITHUB_ORG=Olelife REPOS="repo" ./infra/github-hardening.sh`
3. Aplicar las reglas de `main`: lo mismo, con `APPLY=1 CONFIRM_ORG=Olelife` adelante.
4. Abrir un PR de prueba y ver los 7 controles.

**Todavía no:** el deploy con OIDC (falta definir cómo despliega cada repo), y Nuclei y Prowler (fase 2).

Los scripts de `infra/` los corre una persona, nunca un agente, y sin `APPLY=1` no cambian nada.
El detalle técnico está en el `README.md`.
