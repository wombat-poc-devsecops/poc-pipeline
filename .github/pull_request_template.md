## Qué cambia y por qué

<!-- Descripción breve. Si lo generó un agente de IA, igual lo revisa y firma quien abre el PR. -->

## Dependencias nuevas

<!-- Nombre, versión y motivo de cada paquete agregado. Escribir "Ninguna" si no hay. -->

## Checklist de seguridad

- [ ] No hay secretos, tokens ni URLs internas en el código, los tests ni los workflows.
- [ ] Cada endpoint, webhook o acción nueva exige autenticación y verifica que el usuario sea dueño del recurso (sin confiar en IDs, UUID ni headers del cliente).
- [ ] Las entradas externas se validan con un esquema estricto.
- [ ] Los webhooks verifican firma; los JWT, firma, emisor, audiencia y vencimiento.
- [ ] Las dependencias nuevas existen en el registro oficial, están declaradas arriba y el lockfile está actualizado.
- [ ] Los tests no usan usuarios, URLs ni credenciales de producción.
- [ ] Revisé los hallazgos de Vercel Security Review y de los checks del PR (o no hubo).
