#!/usr/bin/env bash
#
# bluetooth.sh — Gestión de Bluetooth en Linux (Arch)
#
# Consolida los tres scripts originales en uno solo:
#   1) Conectar dispositivos ya emparejados que estén encendidos
#   2) Emparejar un dispositivo nuevo (con auto-emparejamiento prioritario)
#   3) Desemparejar / eliminar un dispositivo registrado
#
# Uso:
#   ./bluetooth.sh              # muestra el menú
#   ./bluetooth.sh conectar     # salta el menú
#   ./bluetooth.sh emparejar
#   ./bluetooth.sh desemparejar

# MACs prioritarias: si se detectan sin emparejar, se emparejan solas.
AUTO_MACS=(
    "94:DB:56:E0:BA:46" # Sony WH-1000XM4
    "94:DB:56:E0:BA:44" # Dispositivo prioritario 2
)

# ---------------------------------------------------------------------------
# Utilidades comunes (antes repetidas en los tres scripts)
# ---------------------------------------------------------------------------

# Formato de salida de bluetoothctl: "Device XX:XX:XX:XX:XX:XX Nombre"
mac_de()    { awk '{print $2}' <<<"$1"; }
nombre_de() { cut -d ' ' -f 3- <<<"$1"; }

# Campo de "bluetoothctl info": campo_info "$INFO" "Paired:" -> yes/no
campo_info() { grep -m1 "$2" <<<"$1" | awk '{print $2}'; }

confirmar() { # confirmar "pregunta" -> éxito si responde s/S
    local respuesta
    read -rp "$1 [s/N]: " respuesta
    [[ "$respuesta" =~ ^[sS]$ ]]
}

verificar_instalacion() {
    command -v bluetoothctl &>/dev/null && return 0

    echo "bluetoothctl no está instalado (se requiere 'bluez' y 'bluez-utils')."
    if confirmar "¿Deseas instalarlos ahora con pacman?"; then
        sudo pacman -S --needed bluez bluez-utils
        if ! command -v bluetoothctl &>/dev/null; then
            echo "Error: No se pudo completar la instalación."
            exit 1
        fi
    else
        echo "Instalación cancelada. Saliendo..."
        exit 1
    fi
}

# Servicio activo, adaptador desbloqueado (rfkill) y encendido.
preparar_adaptador() {
    if ! systemctl is-active --quiet bluetooth.service; then
        echo "Iniciando bluetooth.service..."
        sudo systemctl enable --now bluetooth.service
    fi

    if command -v rfkill &>/dev/null && rfkill list bluetooth | grep -q "Soft blocked: yes"; then
        echo "Desbloqueando Bluetooth con rfkill..."
        sudo rfkill unblock bluetooth
        sleep 1
    fi

    bluetoothctl power on &>/dev/null
}

# Llena el arreglo global DISPOSITIVOS; devuelve falso si está vacío.
# Sin argumento lista todos los conocidos; con "Paired", solo enlazados.
obtener_dispositivos() {
    mapfile -t DISPOSITIVOS < <(bluetoothctl devices "$@")
    ((${#DISPOSITIVOS[@]} > 0))
}

# Empareja con reintentos: emparejar_con_reintentos MAC [intentos]
# Sin intentos reintenta indefinidamente cada 3 segundos (Ctrl+C cancela).
emparejar_con_reintentos() {
    local mac="$1" max="${2:-0}" intentos=0
    until bluetoothctl pair "$mac" &>/dev/null; do
        intentos=$((intentos + 1))
        if ((max > 0 && intentos >= max)); then
            return 1
        fi
        echo "⚠️  Fallo al emparejar. Reintentando en 3 segundos..."
        sleep 3
    done
}

# Marca confiable y conecta (salida visible u oculta según $2 = "silencioso").
confiar_y_conectar() {
    if [[ "${2:-}" == "silencioso" ]]; then
        bluetoothctl trust "$1" &>/dev/null
        bluetoothctl connect "$1" &>/dev/null
    else
        bluetoothctl trust "$1"
        bluetoothctl connect "$1"
    fi
}

# ---------------------------------------------------------------------------
# 1) Conectar dispositivos ya emparejados
# ---------------------------------------------------------------------------
accion_conectar() {
    if ! obtener_dispositivos Paired; then
        echo "❌ No tienes dispositivos Bluetooth enlazados."
        return 0
    fi

    echo "🔍 Buscando dispositivos enlazados encendidos..."
    # Escaneo breve para despertar/detectar dispositivos recién encendidos
    bluetoothctl --timeout 4 scan on >/dev/null 2>&1

    local conectados=0 linea mac nombre info
    for linea in "${DISPOSITIVOS[@]}"; do
        mac=$(mac_de "$linea")
        nombre=$(nombre_de "$linea")
        info=$(bluetoothctl info "$mac")

        if [[ "$(campo_info "$info" 'Connected:')" == "yes" ]]; then
            echo "✅ $nombre ($mac) ya está conectado."
            conectados=$((conectados + 1))
            continue
        fi

        # Confiable para futuras reconexiones automáticas
        if [[ "$(campo_info "$info" 'Trusted:')" == "no" ]]; then
            bluetoothctl trust "$mac" &>/dev/null
        fi

        echo "🔄 Intentando conectar con $nombre ($mac)..."
        if bluetoothctl connect "$mac" &>/dev/null; then
            echo "🎧 ¡Conectado a $nombre!"
            conectados=$((conectados + 1))
        else
            echo "💤 $nombre no responde (apagado o fuera de alcance)."
        fi
    done

    if ((conectados == 0)); then
        echo -e "\n⚠️ Ningún dispositivo enlazado estaba encendido o disponible."
    fi
}

# ---------------------------------------------------------------------------
# 2) Emparejar un dispositivo nuevo
# ---------------------------------------------------------------------------

# Auto-empareja las MACs prioritarias detectadas sin emparejar.
# Llena el arreglo global AUTO_ENLAZADOS con los que lo lograron.
auto_emparejar_prioritarios() {
    AUTO_ENLAZADOS=()
    local linea mac nombre target
    for linea in "${DISPOSITIVOS[@]}"; do
        mac=$(mac_de "$linea")
        nombre=$(nombre_de "$linea")
        for target in "${AUTO_MACS[@]}"; do
            [[ "${mac^^}" == "${target^^}" ]] || continue
            [[ "$(campo_info "$(bluetoothctl info "$mac")" 'Paired:')" == "yes" ]] && continue

            echo -e "\n⚡ Dispositivo prioritario detectado sin emparejar: $nombre ($mac)"
            echo "🔗 Emparejando automáticamente..."
            # Hasta 3 intentos para no bloquear si está apagado
            if emparejar_con_reintentos "$mac" 3; then
                confiar_y_conectar "$mac" silencioso
                AUTO_ENLAZADOS+=("$nombre ($mac)")
            else
                echo "⚠️  No se pudo completar el auto-emparejamiento con $nombre."
            fi
        done
    done
}

# Lista numerada detallada; llena el arreglo global MACS en el mismo orden.
listar_detallado() {
    echo -e "\n=========================================="
    echo " 📋 DISPOSITIVOS ENCONTRADOS"
    echo "=========================================="

    MACS=()
    local i linea mac nombre info uuids
    for i in "${!DISPOSITIVOS[@]}"; do
        linea="${DISPOSITIVOS[$i]}"
        mac=$(mac_de "$linea")
        nombre=$(nombre_de "$linea")
        MACS+=("$mac")
        info=$(bluetoothctl info "$mac")
        uuids=$(grep "UUID:" <<<"$info" | sed -E 's/.*UUID: ([^(]+).*/\1/' | xargs | tr '\n' ',')

        echo "[$((i + 1))] $nombre"
        echo "    ├─ MAC:        $mac"
        echo "    ├─ Tipo:       $(campo_info "$info" 'Icon:' | grep . || echo Desconocido)"
        echo "    ├─ Señal RSSI: $(campo_info "$info" 'RSSI:' | grep . || echo N/A) dBm"
        echo "    ├─ Emparejado: $(campo_info "$info" 'Paired:' | grep . || echo no)"
        if [[ -n "$uuids" ]]; then
            echo "    └─ Servicios:  $uuids"
        else
            echo "    └─ Servicios:  No anunciados"
        fi
        echo "------------------------------------------"
    done

    if ((${#AUTO_ENLAZADOS[@]} > 0)); then
        echo -e "\n✅ DISPOSITIVOS ENLAZADOS AUTOMÁTICAMENTE EN ESTA SESIÓN:"
        printf '   • %s\n' "${AUTO_ENLAZADOS[@]}"
        echo "=========================================="
    fi
}

accion_emparejar() {
    bluetoothctl pairable on &>/dev/null

    local seleccion target_mac
    while true; do
        echo -e "\n🔵 Iniciando escaneo Bluetooth por 10 segundos..."
        bluetoothctl --timeout 10 scan on >/dev/null 2>&1

        if ! obtener_dispositivos; then
            echo "❌ No se encontraron dispositivos Bluetooth."
            read -rp "Presiona 'a' para volver a escanear o '0' para salir: " seleccion
            if [[ "$seleccion" =~ ^[aA]$ ]]; then
                continue
            fi
            echo "👋 Saliendo..."
            return 0
        fi

        auto_emparejar_prioritarios
        listar_detallado

        echo ""
        read -rp "Ingresa el número del dispositivo, 'a' para reescanear o '0' para salir: " seleccion

        if [[ "$seleccion" =~ ^[aA]$ ]]; then
            echo "🔄 Reiniciando escaneo..."
            continue
        elif [[ "$seleccion" =~ ^[0-9]+$ ]] && ((seleccion >= 1 && seleccion <= ${#MACS[@]})); then
            target_mac="${MACS[$((seleccion - 1))]}"
            echo -e "\n🔗 Iniciando proceso de emparejamiento con $target_mac..."
            echo "💡 Presiona Ctrl+C en cualquier momento para cancelar."
            # Reintento indefinido cada 3 segundos, mostrando la salida
            until bluetoothctl pair "$target_mac"; do
                echo "⚠️  Fallo al emparejar. Reintentando en 3 segundos..."
                sleep 3
            done
            echo -e "\n✅ ¡Emparejamiento exitoso!"
            echo "🛡️  Marcando como confiable y conectando..."
            confiar_y_conectar "$target_mac"
            return 0
        else
            echo "👋 Saliendo sin realizar cambios."
            return 0
        fi
    done
}

# ---------------------------------------------------------------------------
# 3) Desemparejar / eliminar un dispositivo registrado
# ---------------------------------------------------------------------------
accion_desemparejar() {
    echo "=== Dispositivos Bluetooth registrados ==="

    if ! obtener_dispositivos; then
        echo "No hay dispositivos Bluetooth emparejados o registrados."
        return 0
    fi

    MACS=()
    local i linea mac
    for i in "${!DISPOSITIVOS[@]}"; do
        linea="${DISPOSITIVOS[$i]}"
        mac=$(mac_de "$linea")
        MACS+=("$mac")
        printf "[%d] %-25s (%s)\n" "$((i + 1))" "$(nombre_de "$linea")" "$mac"
    done
    echo "=========================================="

    local indice
    read -rp "Ingresa el número de índice del dispositivo (o 0 para salir): " indice

    if ! [[ "$indice" =~ ^[0-9]+$ ]] || ((indice == 0)); then
        echo "Operación cancelada."
        return 0
    fi
    if ((indice > ${#MACS[@]})); then
        echo "Error: Índice fuera de rango."
        return 1
    fi

    local mac_seleccionada="${MACS[$((indice - 1))]}"

    echo ""
    echo "=== Información detallada del dispositivo ==="
    bluetoothctl info "$mac_seleccionada"
    echo "============================================="
    echo ""

    if confirmar "¿Deseas eliminar y desemparejar este dispositivo ($mac_seleccionada)?"; then
        echo "Eliminando dispositivo..."
        # 'remove' elimina emparejamiento, confianza y datos en caché
        if bluetoothctl remove "$mac_seleccionada"; then
            echo "Dispositivo eliminado correctamente."
        else
            echo "Hubo un error al intentar eliminar el dispositivo."
            return 1
        fi
    else
        echo "Acción cancelada. El dispositivo no fue eliminado."
    fi
}

# ---------------------------------------------------------------------------
# Menú principal
# ---------------------------------------------------------------------------
main() {
    verificar_instalacion
    preparar_adaptador

    local accion="${1:-}"
    if [[ -z "$accion" ]]; then
        echo "=== Bluetooth ==="
        echo "1) Conectar dispositivos emparejados"
        echo "2) Emparejar un dispositivo nuevo"
        echo "3) Desemparejar / eliminar un dispositivo"
        echo "0) Salir"
        read -rp "¿Qué quieres hacer? [0-3]: " accion
    fi

    case "$accion" in
        1 | conectar)     accion_conectar ;;
        2 | emparejar)    accion_emparejar ;;
        3 | desemparejar) accion_desemparejar ;;
        0 | salir)        echo "👋 Saliendo..." ;;
        *)
            echo "Opción no válida: $accion"
            echo "Uso: $0 [conectar|emparejar|desemparejar]"
            return 1
            ;;
    esac
}

main "$@"

# --- Log de comandos equivalentes ---
# Al final se deja un log con los comandos que habriamos ejecutado a
# mano en la consola para lograr lo mismo, y que hace cada uno.
LOG_BLUETOOTH="$HOME/Code/log-bluetooth.txt"
cat > "$LOG_BLUETOOTH" <<'EOF'
Log de comandos equivalentes a bluetooth.sh

Preparar el adaptador:
1. sudo pacman -S --needed bluez bluez-utils
   Instala bluetoothctl si falta.
2. sudo systemctl enable --now bluetooth.service
   Activa e inicia el servicio Bluetooth.
3. sudo rfkill unblock bluetooth
   Desbloquea el adaptador si estaba bloqueado por software.
4. bluetoothctl power on
   Enciende el adaptador.

Conectar un dispositivo ya emparejado:
5. bluetoothctl devices Paired
   Lista los dispositivos emparejados conocidos.
6. bluetoothctl connect MAC
   Conecta el dispositivo de esa MAC.

Emparejar uno nuevo:
7. bluetoothctl scan on
   Busca dispositivos cercanos (Ctrl+C detiene).
8. bluetoothctl pair MAC
   Empareja el dispositivo de esa MAC.
9. bluetoothctl trust MAC
   Lo marca confiable para que reconecte solo.
10. bluetoothctl connect MAC
    Lo conecta despues de emparejar.

Desemparejar:
11. bluetoothctl remove MAC
    Elimina el dispositivo registrado de esa MAC.
EOF
echo "Log de comandos equivalentes: $LOG_BLUETOOTH"
