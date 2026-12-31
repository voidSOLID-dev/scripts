#!/usr/bin/env bash
# qtcreator-entorno.sh
#
# Instala o repara un entorno de Qt Creator en Arch Linux.
# Es silencioso: primero muestra qué hay y qué falta, pregunta
# antes de tocar nada y manda el ruido de pacman a un registro.
#
# Uso:
#   ./qtcreator-entorno.sh              revisa y pregunta
#   ./qtcreator-entorno.sh --revisar    solo revisa, no instala
#
# No borra ni sobrescribe tu configuración de Qt Creator.

set -u

SOLO_REVISAR=0
[[ "${1:-}" == "--revisar" ]] && SOLO_REVISAR=1

REGISTRO="$HOME/qtcreator-entorno.log"

# Paquetes necesarios: IDE, Qt 6, QML, documentación integrada
# (qt6-doc: sin él, la ayuda de Qt Creator sale vacía; qt6-examples:
# ejemplos en la pantalla de bienvenida) y herramientas de compilación.
PAQUETES=(
    qtcreator
    qt6-base
    qt6-declarative
    qt6-doc
    qt6-examples
    base-devel
    cmake
    ninja
    gdb
    git
)

# Herramientas que deben quedar en el PATH, con su paquete.
declare -A HERRAMIENTAS=(
    [qtcreator]=qtcreator
    [qmake6]=qt6-base
    [qmlls]=qt6-declarative
    [cmake]=cmake
    [ninja]=ninja
    [g++]=gcc
    [gdb]=gdb
    [git]=git
)

# Configuración de Qt Creator que se revisa sin tocarla.
CONFIG_DIR="$HOME/.config/QtProject/qtcreator"
declare -A CONFIGURACIONES=(
    ["Carpeta de configuración"]="$CONFIG_DIR"
    ["Kits (profiles.xml)"]="$CONFIG_DIR/profiles.xml"
    ["Compiladores (toolchains.xml)"]="$CONFIG_DIR/toolchains.xml"
    ["CMake (cmaketools.xml)"]="$CONFIG_DIR/cmaketools.xml"
)

FALTAN=()
PRESENTES=0
TOTAL=0

ok()    { printf '  ✓ %s\n' "$1"; }
falta() { printf '  ✗ %s\n' "$1"; }
info()  { printf '%s\n' "$1"; }

paquete_instalado() {
    # base-devel hoy es un metapaquete (pacman -Q lo ve); antes era
    # solo un grupo (pacman -Qg). Se acepta cualquiera de las dos.
    if pacman -Q "$1" >/dev/null 2>&1; then
        return 0
    fi
    [[ "$1" == "base-devel" ]] && pacman -Qg base-devel >/dev/null 2>&1
}

version_paquete() {
    pacman -Q "$1" 2>/dev/null | awk '{print $2}'
}

# --- Comprobaciones previas ---------------------------------------------

if ! command -v pacman >/dev/null 2>&1; then
    info "✗ Esto no parece Arch Linux: no encuentro pacman."
    exit 1
fi

if [[ $EUID -eq 0 ]]; then
    info "✗ No lo corras como root: la configuración es de tu usuario."
    info "  Córrelo normal; el script pedirá sudo solo para pacman."
    exit 1
fi

# --- 1. ¿Ya está instalado? ---------------------------------------------

info "Entorno de Qt Creator en Arch Linux"
info ""

if paquete_instalado qtcreator; then
    ESCENARIO="reparacion"
    info "Qt Creator ya está instalado ($(version_paquete qtcreator))."
    info "Escenario: reparación / reinstalación."
else
    ESCENARIO="instalacion"
    info "Qt Creator no está instalado."
    info "Escenario: instalación nueva."
fi

# --- 2. Dependencias y configuración: qué hay y qué falta ---------------

info ""
info "Paquetes necesarios:"
for paquete in "${PAQUETES[@]}"; do
    TOTAL=$((TOTAL + 1))
    if paquete_instalado "$paquete"; then
        PRESENTES=$((PRESENTES + 1))
        version="$(version_paquete "$paquete")"
        if [[ -n "$version" ]]; then
            ok "$paquete $version"
        else
            ok "$paquete (grupo)"
        fi
    else
        falta "$paquete — falta"
        FALTAN+=("$paquete")
    fi
done

info ""
info "Herramientas:"
# En Arch, las herramientas de Qt viven en /usr/lib/qt6/bin y no todas
# tienen atajo en /usr/bin: qmlls, por ejemplo, no está en el PATH
# aunque qt6-declarative esté instalado. Se revisan las dos rutas.
QT6_BIN_DIR="${QT6_BIN_DIR:-/usr/lib/qt6/bin}"
HERRAMIENTAS_FALTAN=0
for herramienta in qtcreator qmake6 qmlls cmake ninja g++ gdb git; do
    TOTAL=$((TOTAL + 1))
    if command -v "$herramienta" >/dev/null 2>&1; then
        PRESENTES=$((PRESENTES + 1))
        ok "$herramienta"
    elif [[ -x "$QT6_BIN_DIR/$herramienta" ]]; then
        PRESENTES=$((PRESENTES + 1))
        ok "$herramienta (en $QT6_BIN_DIR)"
    else
        HERRAMIENTAS_FALTAN=$((HERRAMIENTAS_FALTAN + 1))
        falta "$herramienta — falta (paquete ${HERRAMIENTAS[$herramienta]})"
    fi
done

info ""
info "Configuración de Qt Creator (solo se revisa, no se toca):"
for nombre in "Carpeta de configuración" "Kits (profiles.xml)" \
              "Compiladores (toolchains.xml)" "CMake (cmaketools.xml)"; do
    ruta="${CONFIGURACIONES[$nombre]}"
    if [[ -e "$ruta" ]]; then
        ok "$nombre"
    else
        falta "$nombre — aún no existe (se crea al primer arranque)"
    fi
done

info ""
info "Resumen: $PRESENTES de $TOTAL piezas presentes; faltan ${#FALTAN[@]} paquetes."

if [[ $SOLO_REVISAR -eq 1 ]]; then
    info "Modo revisión: no se instaló nada."
    exit 0
fi

# --- 3. Preguntar antes de tocar nada -----------------------------------

if [[ "$ESCENARIO" == "instalacion" ]]; then
    PREGUNTA="¿Inicio la instalación del entorno de Qt Creator? [s/N] "
    ACCION="instalando"
else
    if [[ ${#FALTAN[@]} -eq 0 && $HERRAMIENTAS_FALTAN -eq 0 ]]; then
        PREGUNTA="Todo está presente. ¿Reinstalo los paquetes para reparar el entorno? [s/N] "
    else
        PREGUNTA="¿Inicio la reparación instalando lo que falta? [s/N] "
    fi
    ACCION="reparando"
fi

printf '%s' "$PREGUNTA"
read -r respuesta
case "$respuesta" in
    s|S|si|sí|SI) ;;
    *)
        info "Sin cambios. Cuando quieras, vuelve a correr el script."
        exit 0
        ;;
esac

# --- 4. Instalar o reparar, en silencio ---------------------------------
# En reparación se reinstalan todos los paquetes del entorno;
# en instalación basta con pedirlos: pacman salta los que ya están.
# -Syu completo para no dejar Arch en actualización parcial.

info ""
info "Pidiendo sudo para pacman…"
if ! sudo -v; then
    info "✗ No se pudo obtener sudo. Revisa tu contraseña y reintenta."
    exit 1
fi

instalar() {
    info "Actualizando Arch e $ACCION el entorno (detalle en $REGISTRO)…"
    {
        echo "=== $(date '+%F %T') escenario=$ESCENARIO paquetes=${PAQUETES[*]}"
        if [[ "$ESCENARIO" == "reparacion" ]]; then
            # Sin --needed: reinstala también lo que ya está, por si
            # algún archivo del entorno quedó dañado.
            sudo pacman -Syu --noconfirm "${PAQUETES[@]}"
        else
            sudo pacman -Syu --noconfirm --needed "${PAQUETES[@]}"
        fi
    } >>"$REGISTRO" 2>&1
}

while ! instalar; do
    info "✗ pacman falló. Últimas líneas del registro:"
    tail -n 15 "$REGISTRO" | sed 's/^/    /'
    info "Diagnóstico rápido:"
    info "  - ¿Hay internet? Prueba: ping -c1 archlinux.org"
    info "  - ¿Otro pacman corriendo? Revisa si hay una terminal instalando algo."
    info "  - ¿Conflicto de paquetes? El detalle completo está en $REGISTRO"
    printf 'Pulsa Enter para reintentar, o q para salir: '
    read -r otra
    [[ "$otra" == "q" ]] && exit 1
done

# --- 5. Verificación final, breve ---------------------------------------

info ""
info "Verificación:"
FALLOS=0
for paquete in "${PAQUETES[@]}"; do
    if paquete_instalado "$paquete"; then
        ok "$paquete"
    else
        falta "$paquete — sigue sin estar"
        FALLOS=$((FALLOS + 1))
    fi
done

if [[ $FALLOS -eq 0 ]]; then
    info ""
    info "✓ Entorno de Qt Creator listo."
    if [[ ! -d "$CONFIG_DIR" ]]; then
        info "  Al abrir Qt Creator por primera vez creará su configuración"
        info "  y detectará el kit de escritorio con Qt 6, CMake y Ninja."
    fi
    info "  Ábrelo con: qtcreator"
else
    info ""
    info "✗ Quedaron $FALLOS paquetes sin instalar. Revisa $REGISTRO"
    exit 1
fi
