#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# mensaje.sh — La puerta del mensaje de commit (R-11).
#
# Se instala como hook commit-msg: git le pasa como $1 la ruta del fichero con
# el mensaje. Comprueba dos cosas y solo dos:
#   1. que ninguna línea del mensaje parezca una atribución a IA
#      (`Co-Authored-By:` de un asistente, `Generated with …`): de cada
#      artefacto responde una persona, y un commit también es un artefacto. El
#      patrón es el de `lib/atribucion.sh`, el mismo con el que
#      `guard-autoria-docs` mira los ficheros, ampliado con `modelos.conf`
#   2. que la primera línea sea un commit convencional,
#      `tipo(ámbito)!: descripción`, con tipo feat, fix, docs, chore,
#      refactor, test, perf, build, ci, style o revert. No es una de las doce
#      reglas: es la convención del marco (CONTRIBUTING.md), y un repositorio
#      que siga otra la apaga, solo para sí, con
#      `git config alambique.formato libre`. La atribución no se apaga
#
# QUÉ LÍNEAS MIRA: las que quedarán en el commit, y eso depende de si hubo
# editor. Git lo dice al hook: sin editor (`-m`, `-F`, `merge --no-edit`)
# pone `GIT_EDITOR=:`.
#   - con editor, git borra después las líneas de comentario (las que empiezan
#     por `#`, o por el carácter de `core.commentChar`), y aquí no cuentan; y
#     desde la línea de tijera que añade `git commit -v` no se lee nada: lo de
#     debajo es el diff, que git descarta
#   - sin editor, git conserva esas líneas en el commit: aquí cuentan como
#     cualquier otra. `-m "# Co-Authored-By: …"` queda en el mensaje, y se mira
# Los saltos de línea CRLF cuentan como LF.
# QUÉ MENSAJES NO PASAN EL FORMATO, a propósito: los que git escribe solo. Una
# primera línea que empieza por `Merge `, `Revert "`, `Reapply "`, `fixup! `,
# `squash! ` o `amend! ` es la que ponen `git merge` (que sí ejecuta
# `commit-msg`), el `git commit` que cierra un revert con conflictos y `git
# commit --fixup/--squash`; exigirles otra forma obliga a reescribir lo que git
# generó, y los tres últimos desaparecen al hacer `rebase --autosquash`. A
# esos mensajes SÍ se les mira la atribución, en todas sus líneas.
#
# FALLA EN CERRADO, como la puerta de commit: si este script se rompe —falta la
# librería, no hay mensaje que leer, el patrón no detecta su propio control—
# el commit no pasa. Una puerta que deja pasar ante su propio error no es una
# puerta. Antes de mirar el mensaje se prueba a sí misma: una atribución
# conocida tiene que salir, y una primera línea convencional tiene que pasar.
#
# LO QUE NO VE:
#   - Se salta con `git commit --no-verify`, y nada lo anota. Tampoco corre
#     donde git no ejecuta `commit-msg`: `revert` y `cherry-pick` sin
#     conflictos (medido con git 2.53), `rebase` que no edita el mensaje,
#     `git am`, ni un merge que avanza la rama (fast-forward) y no escribe
#     mensaje. Lo que entra así trae el mensaje de otro commit, sin mirar.
#   - Una atribución redactada de otra manera: las formas que reconoce son
#     las de `lib/atribucion.sh`, cuya cabecera dice cuáles no.
#   - Datos C2 o C3 en el mensaje: una IP, un host o un nombre de cliente
#     escritos en el mensaje no los busca esta puerta, ni el barrido.
#   - Un mensaje editado con `--cleanup=verbatim` o `whitespace`: ahí git
#     conserva las líneas de comentario y esta puerta, que ve el editor, las
#     salta. Y con `core.commentChar=auto` se toma `#`: el carácter que elegirá
#     git no se sabe desde el hook. Al revés, sin editor y con
#     `--cleanup=strip`, mira líneas que git va a borrar: avisa de más.
#   - Una primera línea escrita a mano que empiece como las de git
#     (`Merge lo mío`): pasa el formato sin mirarlo.
# Y LO QUE VE DE MÁS: una línea que nombra a un asistente sin atribuirle nada
# y casa con el patrón (`Editor: Cursor`). La puerta da la línea; si habla de
# otra cosa, se reescribe o se pasa con `--no-verify`.
#
# Author       : Saul López
# Created Date : 2026-11-24

set -uo pipefail
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export PATH
unset -f grep sed awk head cut tr cat mktemp rm git 2>/dev/null || true

# Fallo propio -> se bloquea. Es la diferencia entre una puerta y un adorno.
set -E
ROTA='printf "\n  BLOQUEADO: la puerta del mensaje falló (línea %s). No se hace commit a ciegas.\n\n" "$LINENO"; exit 1'
trap "$ROTA" ERR

AQUI="$(cd "$(dirname "$0")" && pwd)"
TIPOS='feat|fix|docs|chore|refactor|test|perf|build|ci|style|revert'
CONVENCIONAL="^(${TIPOS})(\\(.+\\))?!?: .+"

bloquear() { # <motivo>…
    printf '\n  BLOQUEADO — %s\n' "$1"; shift
    for l in "$@"; do
        if [ -n "$l" ]; then printf '  %s\n' "$l"; else printf '\n'; fi
    done
    printf '\nCommit detenido. El mensaje está en %s.\nSi estás seguro: git commit --no-verify\n\n' "${MSG:-?}"
    exit 1
}
# Un texto ajeno ocupa siempre una línea del aviso, y no más de 100 caracteres.
visible() { printf '%.100s' "${1//[[:cntrl:]]/?}"; }

printf '\nmensaje de commit\n'

MSG="${1:-}"
[ -n "$MSG" ] || bloquear "git no ha pasado la ruta del mensaje: este script es un hook commit-msg."
[ -r "$MSG" ] || bloquear "no puedo leer el mensaje: $(visible "$MSG")"

# --- La librería y su propio control -----------------------------------------
[ -r "$AQUI/lib/atribucion.sh" ] || bloquear "no encuentro lib/atribucion.sh. Una puerta que no puede comprobar no deja pasar."
# shellcheck source=lib/atribucion.sh
. "$AQUI/lib/atribucion.sh"
if [ -r "$AQUI/lib/harness.sh" ]; then
    # shellcheck source=lib/harness.sh
    . "$AQUI/lib/harness.sh"
    # `conf_puesto` corta su tabla en cuanto encuentra un harness, y con
    # pipefail eso es un código ≠ 0 sin error. Su respuesta sale igual: se lee
    # sin el trap, y si no hay respuesta vale el defecto de abajo.
    trap - ERR; CONF="$(conf_puesto)"; trap "$ROTA" ERR
fi
[ -n "${CONF:-}" ] || CONF="${ALAMBIQUE_CONF:-$HOME/.alambique}"
MODELOS_CONF="${ALAMBIQUE_MODELOS:-${ALAMBIQUE_LOCAL:-$CONF/_local}/modelos.conf}"
ia_cargar "$MODELOS_CONF"

# Un instrumento no vale hasta verlo detectar: con un grep o un awk que no
# entiendan el patrón, la puerta pasaría todo en silencio.
# Sin tubería hacia un `grep -q`: con pipefail, el que sale pronto mata al que
# escribe, y el control fallaría sin que el patrón tuviera culpa.
CONTROL="$(mktemp)"; EFECTIVO="$(mktemp)"
trap 'rm -f "$CONTROL" "$EFECTIVO"' EXIT
printf 'feat: algo\n\nCo-Authored-By: Claude <x@example.org>\n' > "$CONTROL"
_c="$(ia_coincidencias "$CONTROL" || true)"
if [ "${_c%%:*}" != 3 ]; then
    bloquear "la puerta no detecta su propio control de atribución: el grep o el awk del sistema no entienden el patrón."
fi
if ! grep -qE -- "$CONVENCIONAL" <<< 'feat(x)!: algo' || grep -qE -- "$CONVENCIONAL" <<< 'algo'; then
    bloquear "la puerta no distingue su propio control de formato: el grep del sistema no entiende el patrón."
fi

# --- Las líneas que quedarán en el commit ------------------------------------
# Con editor, las de comentario se dejan vacías en vez de quitarlas: así el
# número de línea del aviso es el del fichero que se está editando. Sin editor
# (git pone GIT_EDITOR=:) se quedan en el commit, y se leen todas.
CON_EDITOR=1
if [ "${GIT_EDITOR:-}" = ":" ]; then CON_EDITOR=0; fi
CC="#"
_cc="$(git config --get core.commentChar 2>/dev/null || true)"
if [ "${#_cc}" -eq 1 ]; then CC="$_cc"; fi
CC="$CC" ED="$CON_EDITOR" awk '
    { sub(/\r$/, "") }
    ENVIRON["ED"] == 1 && $0 == ENVIRON["CC"] " ------------------------ >8 ------------------------" { exit }
    ENVIRON["ED"] == 1 && index($0, ENVIRON["CC"]) == 1 { print ""; next }
    { print }' "$MSG" > "$EFECTIVO"
ASUNTO="$(awk 'NF { print; exit }' "$EFECTIVO")"
[ -n "$ASUNTO" ] || bloquear "el mensaje está vacío."

# --- 1. Atribución a IA ------------------------------------------------------
[ -z "$IA_MALAS" ] || printf '  aviso en %s se ignoran las líneas %s: no son una expresión válida, o casan con cualquier nombre. Esos nombres NO se están mirando\n' "$(visible "$MODELOS_CONF")" "$IA_MALAS"
# La asignación va DENTRO de un `if`: el 1 de grep es «ninguna», no un fallo.
if HALLADAS="$(ia_coincidencias "$EFECTIVO")"; then IRC=0; else IRC=$?; fi
case $IRC in
    0) set --
       while IFS= read -r l; do set -- "$@" "  línea ${l%%:*}: $(visible "${l#*:}")"; done <<EOF
$(printf '%s\n' "$HALLADAS" | awk 'NR <= 5')
EOF
       [ "$(printf '%s\n' "$HALLADAS" | awk 'END { print NR }')" -le 5 ] || set -- "$@" "  … y más"
       bloquear "el mensaje parece atribuir el commit a una IA:" "" "$@" "" \
           "Una IA es una herramienta, no autor ni coautor (R-11): retira la línea." \
           "Si habla de otra cosa, reescríbela; el patrón encuentra, quien lee decide." ;;
    1) printf '  ok   sin atribución a IA\n' ;;
    *) bloquear "no pude buscar atribuciones en el mensaje (grep salió con $IRC). Sin veredicto no hay commit." ;;
esac

# --- 2. Formato convencional de la primera línea -----------------------------
FORMATO="$(git config --get alambique.formato 2>/dev/null || true)"
case "$ASUNTO" in
    "Merge "*|'Revert "'*|'Reapply "'*|"fixup! "*|"squash! "*|"amend! "*)
        printf '  ok   primera línea escrita por git: el formato no se exige\n' ;;
    *)
        if [ "$FORMATO" = libre ]; then
            printf '  aviso formato sin comprobar: este repositorio declara alambique.formato=libre\n'
        elif grep -qE -- "$CONVENCIONAL" <<< "$ASUNTO"; then
            printf '  ok   formato convencional\n'
        else
            bloquear "la primera línea no sigue el formato convencional:" "" \
                "  $(visible "$ASUNTO")" "" \
                "Se espera  tipo(ámbito opcional)!: descripción  con tipo uno de" \
                "  ${TIPOS//|/ }" \
                "p. ej.  fix(barrido): ...   ·   docs: ..."
        fi ;;
esac
printf '\n'
exit 0
