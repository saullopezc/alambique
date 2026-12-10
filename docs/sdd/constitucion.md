---
proyecto: alambique
actualizado: 2026-12-10
estado: vigente
clasificacion: C0
responsable: Saul López
---

# Constitución — alambique

El marco fundamental: lo que ninguna spec de este proyecto puede contradecir. Se enmienda
con una entrada en «Enmiendas»; no se reescribe.

## Propósito

Un marco de doce reglas para trabajar con agentes de IA sobre datos ajenos, sus mecanismos
y la skill `operacion-puesto`. Los principios, la validación y las trampas viven en
[`AGENTS.md`](../../AGENTS.md), y las reglas en [`marco/NORMA.md`](../../marco/NORMA.md):
aquí se citan, no se copian.

## Principios no negociables

Los de «Reglas de este repositorio» en `AGENTS.md` (observado). Ninguno se añade aquí.

## Ramas

**Excepción a GitFlow** (`skill-guia-desarrollo`, `references/git.md`): un mantenedor y
entrega continua. Se trabaja sobre `main` con commits directos —observado: `git log
--merges main` vacío—; un cambio que conviene revisar puede ir en una rama corta con PR
(decidido 2026-12-10). Sin `develop` ni `release/*`; las ramas `historia/*` y `respaldo-*`
son copias de seguridad locales, no ramas de trabajo. El push a `main` necesita aprobación
explícita en su turno (R-08).

## Documentos de la constitución

No hay `definiciones.md`, `convenciones.md` ni `estilos.md`: viven en `AGENTS.md`,
`CLASIFICACION.md` y `marco/NORMA.md`. Se crean cuando haya algo que no quepa allí.

## Enmiendas

| Fecha | Cambio | Motivo |
|---|---|---|
| 2026-12-10 | Creada | Cumplir la excepción de ramas de `git.md`, que exige declararla aquí |
