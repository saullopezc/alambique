#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# mensaje.sh — Banco de prueba de la puerta del mensaje de commit.
#
# Uso:
#   pruebas/mensaje.sh [raíz]   raíz del repositorio que se prueba
#                               (por defecto, la de este script)
#
# Salidas: 0 todos los casos pasan · 1 alguno falla · 2 no se pudo montar
#
# Cada caso va CON SU CONTROL: lo que debe detenerse y el gemelo que debe pasar.
# Una puerta que solo se prueba con lo que detiene no se distingue de una que
# lo detiene todo.
#
# La puerta se prueba por su EFECTO: se intenta un `git commit` de verdad, con
# la puerta puesta como commit-msg igual que la pone el instalador, y se mira
# si el commit existe. Con editor y sin él, porque git no conserva lo mismo en
# los dos casos: lo que se espera de cada uno se comprueba también en el
# commit que queda, no solo en lo que dice la puerta.
#
# Es autosuficiente y no toca el puesto: monta repositorios temporales con un
# HOME desechable, y los borra al salir.
#
# Author       : Saul López
# Created Date : 2026-11-24

set -uo pipefail
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export PATH
unset -f grep sed awk find head cut sort tr wc cat 2>/dev/null || true
unset CDPATH

RAIZ="$(cd -- "${1:-$(dirname "$0")/..}" 2>/dev/null && pwd)" \
    || { printf 'no existe la raíz indicada\n' >&2; exit 2; }
MENSAJE="$RAIZ/marco/mecanismos/mensaje.sh"
[ -x "$MENSAJE" ] || { printf 'no encuentro %s, o no es ejecutable\n' "$MENSAJE" >&2; exit 2; }

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/casa/conf/_local"

# Entorno vacío: ni la configuración de git ni los nombres de modelo del
# puesto entran en la prueba. GIT_EDITOR no se fija aquí: lo pone git.
ENT=(env -i PATH="$PATH" HOME="$TMP/casa" ALAMBIQUE_CONF="$TMP/casa/conf"
     GIT_CONFIG_NOSYSTEM=1
     GIT_AUTHOR_NAME=Prueba GIT_AUTHOR_EMAIL=prueba@example.org
     GIT_COMMITTER_NAME=Prueba GIT_COMMITTER_EMAIL=prueba@example.org)
G() { "${ENT[@]}" git "$@"; }

N=0; MAL=0
comprobar() {  # <caso> <esperado> <obtenido>
    N=$((N+1))
    if [ "$2" = "$3" ]; then
        printf 'ok     %s\n' "$1"
    else
        printf 'FALLA  %s — esperado: %s · obtenido: %s\n' "$1" "$2" "$3"
        MAL=$((MAL+1))
    fi
}
dice() {  # <fichero> <texto> → sí | no
    if grep -qF -- "$2" "$1"; then echo sí; else echo no; fi
}

# Repositorio con un commit inicial y, como commit-msg, la puerta que se
# indique (por defecto, la que se prueba), en la forma que escribe el
# instalador: una línea que la llama por su ruta y le pasa el mensaje.
repo_nuevo() {  # [puerta]
    local r
    r="$(mktemp -d "$TMP/repo.XXXXXX")"
    G -C "$r" -c init.defaultBranch=principal init -q
    printf 'inicio\n' > "$r/LEEME.md"
    G -C "$r" add LEEME.md
    G -C "$r" commit -q --no-verify -m inicio
    printf '#!/usr/bin/env sh\n# alambique — puerta del mensaje de commit\nexec "%s" "$1"\n' "${1:-$MENSAJE}" \
        > "$r/.git/hooks/commit-msg"
    chmod +x "$r/.git/hooks/commit-msg"
    printf '%s' "$r"
}
REPO="$(repo_nuevo)"
# Cada caso corre en su propia subshell: un contador no sobreviviría, y un
# contenido repetido dejaría el índice sin cambios y el commit sin hacer.
preparar() {  # <repo>: un cambio cualquiera en el índice
    mktemp -u XXXXXXXXXXXX > "$1/cambio.txt"; G -C "$1" add cambio.txt
}
# Dice «hecho» o «detenido» según exista o no un commit nuevo; lo que imprimió
# la puerta queda en $TMP/salida.
resultado() {  # <repo> <HEAD de antes>
    if [ "$(G -C "$1" rev-parse HEAD)" != "$2" ]; then echo hecho; else echo detenido; fi
}
# Sin editor: el mensaje, con escapes de printf %b, va por `-F`.
sin_editor() {  # <mensaje> [repo]
    local r="${2:-$REPO}" antes
    preparar "$r"; antes="$(G -C "$r" rev-parse HEAD)"
    printf '%b' "$1" > "$TMP/mensaje"
    G -C "$r" commit -q -F "$TMP/mensaje" > "$TMP/salida" 2>&1
    resultado "$r" "$antes"
}
# Con editor: el «editor» sustituye la plantilla de git por el texto dado.
con_editor() {  # <texto> [opción de git commit]
    local antes
    preparar "$REPO"; antes="$(G -C "$REPO" rev-parse HEAD)"
    printf '%b' "$1" > "$TMP/plantilla"
    "${ENT[@]}" GIT_EDITOR="cp '$TMP/plantilla'" git -C "$REPO" commit -q ${2:+"$2"} > "$TMP/salida" 2>&1
    resultado "$REPO" "$antes"
}
ultimo() { G -C "$REPO" log -1 --format=%B > "$TMP/ultimo"; }

# --- Atribución a IA ---------------------------------------------------------------
printf '\natribución a IA: control positivo\n'
comprobar 'Co-Authored-By de un asistente: detenido'          detenido "$(sin_editor 'feat: algo\n\nCo-Authored-By: Claude <noreply@example.org>\n')"
comprobar '… y la puerta nombra la línea'                     sí       "$(dice "$TMP/salida" 'línea 3: Co-Authored-By: Claude')"
comprobar 'Generated with [asistente]: detenido'              detenido "$(sin_editor 'feat: algo\n\n🤖 Generated with [Claude Code](https://claude.com/claude-code)\n')"
comprobar 'Generado con un asistente: detenido'               detenido "$(sin_editor 'docs: algo\n\nGenerado con ChatGPT\n')"
comprobar 'finales CRLF: detenido igual'                      detenido "$(sin_editor 'fix: algo\r\n\r\nCo-Authored-By: Claude\r\n')"
comprobar 'un merge escrito a mano no se libra de la atribución' detenido "$(sin_editor "Merge branch 'otra'\n\nCo-Authored-By: Claude\n")"

printf '\natribución a IA: lo que no lo es\n'
comprobar 'convencional y limpio: pasa'                       hecho    "$(sin_editor 'feat: algo\n')"
comprobar 'una línea que habla de otra cosa (editor: vim)'    hecho    "$(sin_editor 'feat: algo\n\neditor: vim\n')"
comprobar 'nombrar la regla no es atribuir'                   hecho    "$(sin_editor 'docs: sin atribución a IA, ni Co-Authored-By\n')"
comprobar 'un autor que es una persona'                       hecho    "$(sin_editor 'fix: algo\n\nCo-Authored-By: Ana Ruiz <ana@example.org>\n')"

# --- Comentarios: con editor se borran, sin editor se quedan -------------------
printf '\ncomentarios de git\n'
comprobar 'con editor, una atribución en comentario: pasa'    hecho    "$(con_editor 'feat: algo\n# Co-Authored-By: Claude\n')"
ultimo
comprobar '… porque git la borra del commit'                  no       "$(dice "$TMP/ultimo" 'Claude')"
comprobar 'control: la misma línea sin # y con editor'        detenido "$(con_editor 'feat: algo\nCo-Authored-By: Claude\n')"
comprobar 'sin editor, la misma en comentario: detenido'      detenido "$(sin_editor 'feat: algo\n\n# Co-Authored-By: Claude\n')"
G -C "$REPO" commit -q --no-verify -F "$TMP/mensaje" >/dev/null 2>&1; ultimo
comprobar '… porque sin editor git la conserva'               sí       "$(dice "$TMP/ultimo" '# Co-Authored-By: Claude')"
comprobar 'bajo la tijera de commit -v (el diff): pasa'       hecho    "$(con_editor 'feat: algo\n# ------------------------ >8 ------------------------\n+Generado con Claude\n')"
comprobar 'control: lo mismo sin la tijera, detenido'         detenido "$(con_editor 'feat: algo\n+Generado con Claude\n')"
G -C "$REPO" config core.commentChar ';'
comprobar 'core.commentChar=; con editor: su comentario pasa' hecho    "$(con_editor 'feat: algo\n; Co-Authored-By: Claude\n')"
comprobar 'control: con ; la línea con # sí cuenta'           detenido "$(con_editor 'feat: algo\n# Co-Authored-By: Claude\n')"
G -C "$REPO" config --unset core.commentChar

# --- Formato -------------------------------------------------------------------------
printf '\nformato convencional\n'
comprobar 'sin formato: detenido'                             detenido "$(sin_editor 'arreglo cosas\n')"
comprobar '… y la puerta dice qué espera'                     sí       "$(dice "$TMP/salida" 'no sigue el formato convencional')"
comprobar 'tipo en mayúscula: detenido'                       detenido "$(sin_editor 'Feat: algo\n')"
comprobar 'sin espacio tras los dos puntos: detenido'         detenido "$(sin_editor 'feat:algo\n')"
comprobar 'tipo que no está en la lista: detenido'            detenido "$(sin_editor 'wip: algo\n')"
comprobar 'sin descripción: detenido'                         detenido "$(sin_editor 'fix: \n')"
comprobar 'con ámbito y ruptura: pasa'                        hecho    "$(sin_editor 'feat(barrido)!: algo\n')"
comprobar 'style y revert también son tipos'                  hecho    "$(sin_editor 'style: algo\n')"
comprobar 'líneas en blanco delante del asunto: pasa'         hecho    "$(sin_editor '\n\nfix: algo\n')"
comprobar 'con editor, la plantilla de git delante: pasa'     hecho    "$(con_editor '# Escribe el mensaje\n\nfix: algo\n# En la rama principal\n')"
comprobar 'Revert "…" de git: el formato no se exige'         hecho    "$(sin_editor 'Revert "feat: algo"\n\nThis reverts commit 0.\n')"
comprobar 'fixup! de git: el formato no se exige'             hecho    "$(sin_editor 'fixup! feat: algo\n')"
comprobar 'mensaje vacío: detenido'                           detenido "$(preparar "$REPO"; a="$(G -C "$REPO" rev-parse HEAD)"; G -C "$REPO" commit -q --allow-empty-message -m '' >"$TMP/salida" 2>&1; resultado "$REPO" "$a")"

printf '\nun merge de verdad\n'
R="$(repo_nuevo)"
G -C "$R" checkout -q -b otra; printf 'o\n' > "$R/o.txt"; G -C "$R" add o.txt; G -C "$R" commit -q -m 'feat: otra' >/dev/null 2>&1
G -C "$R" checkout -q principal; printf 'p\n' > "$R/p.txt"; G -C "$R" add p.txt; G -C "$R" commit -q -m 'feat: principal' >/dev/null 2>&1
G -C "$R" merge -q --no-edit otra > "$TMP/salida" 2>&1
comprobar 'git merge con su mensaje: hecho'                   sí       "$(G -C "$R" rev-parse -q --verify HEAD^2 >/dev/null && echo sí || echo no)"
comprobar '… y la puerta corrió'                              sí       "$(dice "$TMP/salida" 'escrita por git')"

printf '\nun repositorio con otra convención\n'
R="$(repo_nuevo)"; G -C "$R" config alambique.formato libre
comprobar 'alambique.formato=libre: sin formato pasa'         hecho    "$(sin_editor 'arreglo cosas\n' "$R")"
comprobar '… y lo dice'                                       sí       "$(dice "$TMP/salida" 'formato sin comprobar')"
comprobar '… pero la atribución sigue deteniendo'             detenido "$(sin_editor 'arreglo cosas\n\nCo-Authored-By: Claude\n' "$R")"

# --- modelos.conf ----------------------------------------------------------------------
printf '\nnombres del puesto (modelos.conf)\n'
comprobar 'control: sin modelos.conf, un nombre propio pasa'  hecho    "$(sin_editor 'feat: algo\n\nCo-Authored-By: modelo-x\n')"
printf 'modelo-x\na(b\n' > "$TMP/casa/conf/_local/modelos.conf"
comprobar 'con modelos.conf, ese nombre: detenido'            detenido "$(sin_editor 'feat: algo\n\nCo-Authored-By: modelo-x\n')"
comprobar 'una línea inválida no apaga lo demás'              detenido "$(sin_editor 'feat: algo\n\nCo-Authored-By: Claude\n')"
comprobar '… y la puerta dice cuál ignora'                    sí       "$(dice "$TMP/salida" 'se ignoran las líneas 2')"
rm -f "$TMP/casa/conf/_local/modelos.conf"

# --- Falla en cerrado ------------------------------------------------------------------
printf '\nfalla en cerrado\n'
mkdir -p "$TMP/sola"; cp "$MENSAJE" "$TMP/sola/mensaje.sh"
R="$(repo_nuevo "$TMP/sola/mensaje.sh")"
comprobar 'sin lib/atribucion.sh al lado: detenido'           detenido "$(sin_editor 'feat: algo\n' "$R")"
mkdir -p "$TMP/ciega/lib"; cp "$MENSAJE" "$TMP/ciega/mensaje.sh"
printf 'ia_cargar() { IA_MALAS=""; }\nia_coincidencias() { return 1; }\n' > "$TMP/ciega/lib/atribucion.sh"
R="$(repo_nuevo "$TMP/ciega/mensaje.sh")"
comprobar 'con un patrón que no detecta nada: detenido'       detenido "$(sin_editor 'feat: algo\n' "$R")"
comprobar '… y dice que falló su propio control'              sí       "$(dice "$TMP/salida" 'no detecta su propio control')"
printf 'feat: algo\n' > "$TMP/limpio"
comprobar 'control: el mensaje limpio, a mano, sale 0'        0        "$("${ENT[@]}" "$MENSAJE" "$TMP/limpio" >/dev/null 2>&1; echo $?)"
comprobar 'si el propio script falla (sin temporales): sale 1' 1       "$("${ENT[@]}" TMPDIR="$TMP/no-existe" "$MENSAJE" "$TMP/limpio" >"$TMP/salida" 2>&1; echo $?)"
comprobar '… y dice que la que falló es la puerta'            sí       "$(dice "$TMP/salida" 'la puerta del mensaje falló')"
comprobar 'sin la ruta del mensaje: sale 1'                   1        "$("${ENT[@]}" "$MENSAJE" >/dev/null 2>&1; echo $?)"
comprobar 'con un mensaje que no existe: sale 1'              1        "$("${ENT[@]}" "$MENSAJE" "$TMP/no-existe" >/dev/null 2>&1; echo $?)"

printf '\n%s casos, %s fallan\n' "$N" "$MAL"
[ "$MAL" -eq 0 ]
