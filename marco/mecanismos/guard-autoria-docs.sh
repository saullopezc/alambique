#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# guard-autoria-docs.sh — Vigila la autoría de documentos y de código fuente (R-11).
#
# QUÉ VIGILA: el fichero que el agente acaba de escribir con las herramientas
# de edición del harness. Tres reglas que se olvidan con facilidad, cada una
# con su alcance:
#   1. ATRIBUCIÓN A IA: ninguna IA figura como autor, analista, editor ni
#      revisor. De cada artefacto responde una persona identificada (R-11); una
#      IA es una herramienta, como el teclado.
#      ALCANCE: todo `.md`, esté donde esté, y los ficheros con estas
#      extensiones, y solo estas: `.c`, `.h`, `.cpp`, `.hpp`, `.pl`, `.pm`,
#      `.php`, `.py`, `.sh`, `.java` y `.xml`, tengan o no cabecera de
#      autoría. Cualquier otro fichero (`.js`, `.go`, un `Dockerfile`) no se
#      mira. Se lee el fichero entero y se nombran las líneas que casan, hasta
#      cinco: una línea ambigua arriba no tapa una atribución real más abajo.
#   2. FIRMA: los documentos de proyecto llevan firma. Vale cualquiera de las
#      dos: la cabecera `responsable:` rellena (la que piden la norma y las
#      plantillas de documentación), o la firma al pie con el correo de la capa
#      local.
#      ALCANCE: los `.md` bajo `docs/`, `doc/`, `qa/` o `runbooks/`, y los
#      `README.md` y `CHANGELOG.md`. A un `.md` suelto en otro sitio no se le
#      pide firma.
#   3. SELLO: el código cuya cabecera lleva fecha de modificación se sella al
#      modificarlo, con un par "Modified By / Modified Date" con la fecha de hoy.
#      ALCANCE: los ficheros de esas extensiones que en sus primeras 40
#      líneas traen una línea `Author:` (o `Autor:`) Y un campo `Modified
#      Date:` (o `Fecha de modificación:`). A una cabecera con `Author` y
#      `Created Date` y nada más no se le pide sello: el guard no le inventa a
#      un fichero una convención que no trae.
# FUERA DE ALCANCE, las tres: la configuración del propio harness (<conf>), y
# lo que cuelga de un directorio `skills/` o `.config/`.
# Devuelve el aviso al modelo para que lo corrija en el mismo turno, sin
# molestar a la persona.
#
# LO QUE NO VE:
#   - Lo que no se escribe con las herramientas de edición: el hook se
#     registra para ellas. Un documento escrito por redirección de shell
#     (`cat > notas.md`) no llega aquí. Tampoco el mensaje de un commit: lo
#     mira la puerta del mensaje (`mensaje.sh`), con el mismo patrón, en los
#     proyectos dados de alta.
#   - Una atribución redactada de otra manera, y los nombres de una línea de
#     `modelos.conf` que no sirve (esa línea se ignora, y se dice a la persona
#     con su número). Qué formas reconoce y cuáles no lo dice la cabecera de
#     `lib/atribucion.sh`, que es donde vive el patrón.
# Y LO QUE VE DE MÁS:
#   - El alcance de la firma se decide sobre la RUTA COMPLETA del fichero, no
#     desde la raíz del proyecto: si el proyecto cuelga de un directorio
#     llamado `docs`, `doc`, `qa` o `runbooks`, todos sus `.md` reciben el
#     aviso de firma. Y todo `README.md` cuenta como documento de proyecto,
#     también el de `_local/`.
#   - Un nombre ambiguo que de verdad es otra cosa (`Editor: Cursor` en una
#     tabla de herramientas). Por eso el aviso da la línea y pide juzgarla.
#
# DATO DE LA CAPA LOCAL:
#   - QUIÉN firma no se escribe aquí: se lee de `negocio.conf`, en cascada. Gana
#     el `_local/negocio.conf` más cercano al fichero escrito (proyecto o
#     cliente); si no hay, <conf>/_local/negocio.conf. $ALAMBIQUE_NEGOCIO fija
#     uno y salta la cascada. La regla se publica, la identidad no.
#     $ALAMBIQUE_LOCAL cambia la capa local del puesto entera.
#   - La lista de asistentes trae los nombres más corrientes, de varios
#     proveedores: la regla dice "ninguna IA", no "ninguna IA de marca X". Se
#     amplía desde <conf>/_local/modelos.conf (o $ALAMBIQUE_MODELOS), un nombre
#     por línea; cada línea entra en el patrón como expresión regular.
#   - El aviso de atribución da los números de línea y pide juzgarlas: el patrón
#     encuentra, quien lee decide (más abajo, qué ve y qué no).
#
# CONTRATO: ninguno propio. La carga de entrada y la respuesta las habla
# `lib/hook.sh`, y el patrón de atribución es el de `lib/atribucion.sh`. La
# comprobación se hace sobre el fichero ya escrito en disco y vale para
# cualquier harness.
#
# FALLO PROPIO: no bloquea (ver `lib/hook.sh`). Si un documento no trae
# cabecera `responsable` y tampoco hay identidad configurada lo DICE: una
# comprobación que se degrada en silencio es peor que no tenerla. Por lo mismo,
# una línea de `modelos.conf` que no sirve se ignora y se dice, en vez de
# dejar que apague la detección.
#
# Author       : Saul López
# Created Date : 2026-08-24
# Modified By  : Saul López
# Modified Date: 2026-11-24

set -uo pipefail
GUARD="guard-autoria-docs"
_lib="$(cd "$(dirname "$0")" 2>/dev/null && pwd)/lib/hook.sh"
if [ ! -r "$_lib" ]; then
    # La única salida que no puede delegarse: avisa de que falta el delegado.
    printf '{"systemMessage":"%s: falta lib/hook.sh — el control NO está actuando"}\n' "$GUARD"
    exit 0
fi
# shellcheck source=lib/hook.sh
. "$_lib"

CONF="$(hook_conf)"
LOCAL_PUESTO="${ALAMBIQUE_LOCAL:-$CONF/_local}"

hook_leer
f="$(hook_fichero)"
[ -n "$f" ] && [ -f "$f" ] || exit 0

# La configuración del propio harness y las skills no son documentos de proyecto.
case "$f" in
    "$CONF"/*|*/skills/*|*/.config/*) exit 0 ;;
esac

avisos=""

# --- Identidad de quien firma: dato local, no regla --------------------------
# Se resuelve en cascada, como los alias: gana el `_local/negocio.conf` más
# cercano al fichero escrito —el del proyecto, o el de su cliente— y, si no hay
# ninguno, el del puesto. Así un puesto firma con una identidad o con varias.
# $ALAMBIQUE_NEGOCIO fija una y salta la cascada.
# Se lee con grep, nunca con `source`: un fichero de datos no ejecuta nada.
NEGOCIO="${ALAMBIQUE_NEGOCIO:-}"
if [ -z "$NEGOCIO" ]; then
    d="$(cd "$(dirname "$f")" 2>/dev/null && pwd)"
    while [ -n "$d" ] && [ "$d" != "/" ] && [ "$d" != "${HOME:-}" ]; do
        if [ -r "$d/_local/negocio.conf" ]; then NEGOCIO="$d/_local/negocio.conf"; break; fi
        d="$(dirname "$d")"
    done
    [ -n "$NEGOCIO" ] || NEGOCIO="$LOCAL_PUESTO/negocio.conf"
fi
dato() { grep -m1 "^$1=" "$NEGOCIO" 2>/dev/null | cut -d= -f2-; }
CORREO="$(dato autor_correo)"
FIRMA="$(dato firma_doc)"

# --- Cómo se reconoce una atribución: lib/atribucion.sh ----------------------
# Los nombres de asistente, la lectura de modelos.conf y el patrón viven en la
# librería, que comparte con la puerta del mensaje de commit (`mensaje.sh`): las
# dos miran lo mismo con lo mismo. Sin ella la atribución no se vigila, y se
# dice; la firma y el sello se siguen comprobando.
MODELOS_CONF="${ALAMBIQUE_MODELOS:-$LOCAL_PUESTO/modelos.conf}"
VER_IA=0
if [ -r "$HOOK_LIB/atribucion.sh" ]; then
    # shellcheck source=lib/atribucion.sh
    . "$HOOK_LIB/atribucion.sh"
    ia_cargar "$MODELOS_CONF"; VER_IA=1
    [ -n "$IA_MALAS" ] && hook_avisar "$GUARD: en $MODELOS_CONF se ignoran las líneas $IA_MALAS: no son una expresión regular válida, o casan con cualquier nombre. Esos nombres NO se están vigilando."
else
    hook_avisar "$GUARD: falta lib/atribucion.sh — la atribución a IA NO se está vigilando"
fi

aviso_ia() { # <cuántas>:<líneas>
    if [ "${1%%:*}" = 1 ]; then
        printf 'La línea %s parece una atribución a IA: si lo es, retirarla — una IA es una herramienta, nunca autor, analista ni revisor (R-11). Si la línea habla de otra cosa, no tocarla.' "${1#*:}"
    else
        printf 'Las líneas %s parecen, cada una, una atribución a IA: la que lo sea, retirarla — una IA es una herramienta, nunca autor, analista ni revisor (R-11). La que hable de otra cosa, no tocarla.' "${1#*:}"
    fi
}

# Cabecera YAML con `responsable:` relleno. No cuenta el valor vacío, ni un
# marcador `<...>`, ni un pendiente (`TODO`), con o sin comillas.
# Sin tubería: con `pipefail`, un `awk` que sale pronto mataría al productor.
tiene_responsable() {
    awk '{ sub(/\r$/, "") }
         NR == 1 { if ($0 != "---") exit; next }
         $0 == "---" || NR > 40 { exit }
         /^responsable:/ {
             v = $0
             sub(/^responsable:[[:space:]]*/, "", v); sub(/[[:space:]]+#.*$/, "", v)
             gsub(/^["\047]|["\047]$/, "", v); gsub(/^[[:space:]]+|[[:space:]]+$/, "", v)
             if (v != "" && v !~ /^[<#]/ && tolower(v) !~ /^(todo|tbd|pendiente|\?+)$/) ok = 1
             exit
         }
         END { exit ok ? 0 : 1 }' "$1" 2>/dev/null
}

case "$f" in
  *.md)
    # ---- firma: solo la documentación de proyecto ----
    if grep -qiE '(^|/)(docs?|qa|runbooks)/|(README|CHANGELOG)\.md$' <<< "$f"; then
        if tiene_responsable "$f"; then
            :   # firmado por cabecera: es la forma que piden la norma y las plantillas
        elif [ -z "$CORREO" ]; then
            avisos="El documento no declara 'responsable' en su cabecera, y no hay identidad de autoría configurada (falta ${NEGOCIO} o su clave autor_correo) para comprobar una firma al pie: la firma NO se ha comprobado."
        else
            grep -qF -- "$CORREO" "$f" 2>/dev/null || \
                avisos="El documento no lleva firma. Declarar 'clasificacion' y 'responsable' en su cabecera, o añadir al pie: ${FIRMA:-la firma indicada en $NEGOCIO}."
        fi
    fi
    ;;

  *.c|*.h|*.cpp|*.hpp|*.pl|*.pm|*.php|*.py|*.sh|*.java|*.xml)
    # ---- sello: solo si la cabecera YA lleva autoría y fecha de modificación ----
    cab="$(head -n 40 "$f")"
    if grep -qiE '^[^A-Za-z0-9]*(Author|Autor)[[:space:]]*:' <<< "$cab" \
       && grep -qiE '(Modified Date|Fecha de modificaci(o|ó)n)[[:space:]]*:' <<< "$cab"; then
        # Las cabeceras usan meses en inglés: forzar el locale C.
        hoy_a="$(LC_TIME=C date '+%-d %b %Y')"   # 4 Aug 2026
        hoy_b="$(LC_TIME=C date '+%d %b %Y')"    # 04 Aug 2026
        hoy_c="$(LC_TIME=C date '+%B %-d %Y')"   # August 4 2026
        hoy_d="$(date '+%Y-%m-%d')"              # 2026-08-04
        if ! grep -qF -e "$hoy_a" -e "$hoy_b" -e "$hoy_c" -e "$hoy_d" <<< "$cab"; then
            avisos="El fichero tiene cabecera de autoría con fecha y hoy se modificó, pero no se selló. Añadir un par nuevo tras el último: 'Modified By   : $(dato autor_nombre)' / 'Modified Date : ${hoy_a}' (respetar el estilo de comentario y el formato de fecha del propio fichero; si el par existente está vacío, rellenarlo en lugar de añadir otro)."
        fi
    fi
    ;;

  *) exit 0 ;;
esac

# ---- atribución a IA: todo `.md` y las extensiones de arriba, con cabecera o sin ella ----
# Se mira el fichero entero, no solo la cabecera: la atribución también se
# deja en un comentario a mitad de fichero, o al pie.
if [ "$VER_IA" -eq 1 ]; then
    ln="$(ia_lineas "$f")"; [ -n "$ln" ] && avisos="${avisos:+$avisos }$(aviso_ia "$ln")"
fi

[ -z "$avisos" ] && exit 0
hook_contexto "AUTORIA [$f]: $avisos"
