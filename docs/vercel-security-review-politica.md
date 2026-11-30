# Vercel Security Review: configuración y política

Vercel Security Review es la herramienta de revisión de seguridad con IA del pipeline. Revisa cada
push (solo los cambios), publica un check en GitHub y, en repos privados con PR abierto, comenta los
hallazgos en el PR. Los hallazgos se pueden corregir con "Fix with Vercel Agent", que abre un PR y
no mergea solo. Está en beta pública para los planes Pro y Enterprise. Desde el 13/11/2026 también
revisa repositorios de GitHub sin proyecto de Vercel vinculado.

Datos tomados de la documentación de Vercel el 26/11/2026.

## Configuración obligatoria

1. **Repositorios:** en Agent settings > Security Reviews, elegir **Specific repositories** y
   **Specific projects**. Nunca dejar **All repositories**, que es el valor por defecto: cada push a
   cualquier repo que vea la app de Vercel en GitHub genera una revisión facturada.
2. **Tope de gasto:** no hay precio fijo por revisión. Se cobra la tarifa del proveedor del modelo
   más US$ 0,25 por millón de tokens, por cada push. Definir un tope mensual y revisar el uso en
   Agent > Usage cada semana.
3. **Roles:** activar las revisiones y elegir repositorios es tarea del rol Owner. Los hallazgos
   incluyen código y forma de explotación: en un repo privado los ve cualquiera con acceso al PR.
4. **Check en GitHub:** no se marca como requerido en el ruleset hasta confirmar cómo se comporta
   el check cuando hay hallazgos **(sin confirmar en la documentación)**.
5. **Corrección con Vercel Agent:** requiere "Enable Chat" y se factura aparte, a la misma tarifa.

## Política de equipo (texto para pegar en el campo Policy)

Una política es contexto para la revisión (hasta 32.000 caracteres); no reemplaza su criterio. En una
revisión de repositorio sin proyecto se aplica solo la política de equipo. Cambiar la política
puede hacer que se omitan hallazgos: cada cambio queda en el registro de actividad y lo aprueba
Seguridad.

```text
Contexto: plataforma de seguros de vida. Las APIs manejan datos personales y de salud de
solicitantes (screening, cotizaciones, pólizas) y pagos. El código se escribe en gran parte con
agentes de IA, por lo que interesan especialmente los errores de autorización y los valores por
defecto inseguros.

Prioridad alta:
- Autorización por recurso (IDOR): todo acceso a cotizaciones, pólizas, solicitudes, sesiones de
  screening o documentos debe verificar que el usuario autenticado sea el dueño o tenga permiso.
  Un UUID, un quote_id o un ID derivado del número de póliza no es control de acceso.
- Identidad tomada de headers del cliente (x-user, x-user-id, x-tenant) o de parámetros del body.
- JWT decodificado sin verificar firma, emisor, audiencia y vencimiento, o con algoritmo none.
- Flags o variables que desactivan la autenticación o la validación (por ejemplo *_AUTH_ENFORCE,
  validaciones de portal apagadas por defecto).
- Webhooks de pagos o proveedores sin verificación de firma.
- Lógica de negocio: cambios de cobertura, precios, descuentos o promociones después de confirmar,
  y operaciones que un cliente con API key puede hacer sobre recursos de otro cliente.
- API keys de frontend con permisos de escritura o acceso a datos de otros clientes.
- Secretos o credenciales en el código, en tests o en workflows; tests que usan usuarios o URLs de
  producción.

También revisar: inyección (SQL, comandos), SSRF, XSS, CORS abierto con credenciales, permisos IAM
con comodines y workflows de GitHub Actions con permisos excesivos o interpolación de datos del PR.

No reportar como hallazgo: estilo, rendimiento ni dependencias desactualizadas sin vulnerabilidad
(eso lo cubren otras herramientas).
```
