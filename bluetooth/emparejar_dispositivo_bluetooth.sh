#!/usr/bin/env bash

# Lista de MACs prioritarias para emparejar automáticamente si se detectan sin emparejar
AUTO_MACS=(
    "94:DB:56:E0:BA:46" # Sony WH-1000XM4
    "94:DB:56:E0:BA:44" # Dispositivo prioritario 2
)

# 1. Verificar que bluetoothctl esté instalado
if ! command -v bluetoothctl &> /dev/null; then
    echo "bluetoothctl no está instalado (se requiere 'bluez' y 'bluez-utils')."
    read -p "¿Deseas instalarlos ahora con pacman? [s/N]: " respuesta

    if [[ "$respuesta" =~ ^[sS]$ ]]; then
        sudo pacman -S --needed bluez bluez-utils
        if ! command -v bluetoothctl &> /dev/null; then
            echo "Error: No se pudo completar la instalación."
            exit 1
        fi
    else
        echo "Instalación cancelada. Saliendo..."
        exit 1
    fi
fi

# 2. Verificar que el servicio Bluetooth esté activo
if ! systemctl is-active --quiet bluetooth.service; then
    echo "Iniciando bluetooth.service..."
    sudo systemctl enable --now bluetooth.service
fi

# 3. Desbloquear adaptador si está bloqueado por software (rfkill) y encenderlo
if command -v rfkill &> /dev/null && rfkill list bluetooth | grep -q "Soft blocked: yes"; then
    echo "Desbloqueando Bluetooth con rfkill..."
    sudo rfkill unblock bluetooth
    sleep 1
fi

bluetoothctl power on &> /dev/null
bluetoothctl pairable on &> /dev/null

# Bucle principal de escaneo y selección
while true; do
    echo -e "\n🔵 Iniciando escaneo Bluetooth por 10 segundos..."
    bluetoothctl --timeout 10 scan on > /dev/null 2>&1

    # Obtener lista de dispositivos detectados
    mapfile -t DISPOSITIVOS < <(bluetoothctl devices)

    if [ ${#DISPOSITIVOS[@]} -eq 0 ]; then
        echo "❌ No se encontraron dispositivos Bluetooth."
        read -rp "Presiona 'a' para volver a escanear o '0' para salir: " SELECCION
        if [[ "$SELECCION" =~ ^[aA]$ ]]; then
            continue
        else
            echo "👋 Saliendo..."
            exit 0
        fi
    fi

    # --- AUTO-EMPAREJAMIENTO DE LISTA PRIORITARIA ---
    AUTO_ENLAZADOS=()

    for LINEA in "${DISPOSITIVOS[@]}"; do
        MAC=$(echo "$LINEA" | awk '{print $2}')
        NOMBRE=$(echo "$LINEA" | cut -d ' ' -f 3-)

        for TARGET in "${AUTO_MACS[@]}"; do
            if [[ "${MAC^^}" == "${TARGET^^}" ]]; then
                EMPAREJADO=$(bluetoothctl info "$MAC" | grep "Paired:" | awk '{print $2}')
                
                if [[ "$EMPAREJADO" != "yes" ]]; then
                    echo -e "\n⚡ Dispositivo prioritario detectado sin emparejar: $NOMBRE ($MAC)"
                    echo "🔗 Emparejando automáticamente..."
                    
                    # Intenta emparejar hasta 3 veces (9s) para no bloquear el script si está apagado
                    INTENTOS=0
                    EXITO=false
                    while [ $INTENTOS -lt 3 ]; do
                        if bluetoothctl pair "$MAC" &> /dev/null; then
                            EXITO=true
                            break
                        fi
                        ((INTENTOS++))
                        sleep 3
                    done

                    if [ "$EXITO" = true ]; then
                        bluetoothctl trust "$MAC" &> /dev/null
                        bluetoothctl connect "$MAC" &> /dev/null
                        AUTO_ENLAZADOS+=("$NOMBRE ($MAC)")
                    else
                        echo "⚠️  No se pudo completar el auto-emparejamiento con $NOMBRE."
                    fi
                fi
            fi
        done
    done
    # ------------------------------------------------

    echo -e "\n=========================================="
    echo " 📋 DISPOSITIVOS ENCONTRADOS"
    echo "=========================================="

    MACS=()
    INDEX=1

    for LINEA in "${DISPOSITIVOS[@]}"; do
        MAC=$(echo "$LINEA" | awk '{print $2}')
        NOMBRE=$(echo "$LINEA" | cut -d ' ' -f 3-)
        MACS+=("$MAC")

        INFO=$(bluetoothctl info "$MAC")
        ICONO=$(echo "$INFO" | grep "Icon:" | awk '{print $2}')
        RSSI=$(echo "$INFO" | grep "RSSI:" | awk '{print $2}')
        EMPAREJADO=$(echo "$INFO" | grep "Paired:" | awk '{print $2}')
        UUIDS=$(echo "$INFO" | grep "UUID:" | sed -E 's/.*UUID: ([^(]+).*/\1/' | xargs | tr '\n' ',')

        echo "[$INDEX] $NOMBRE"
        echo "    ├─ MAC:        $MAC"
        echo "    ├─ Tipo:       ${ICONO:-Desconocido}"
        echo "    ├─ Señal RSSI: ${RSSI:-N/A} dBm"
        echo "    ├─ Emparejado: ${EMPAREJADO:-no}"
        [ -n "$UUIDS" ] && echo "    └─ Servicios:  $UUIDS" || echo "    └─ Servicios:  No anunciados"
        echo "------------------------------------------"

        ((INDEX++))
    done

    # Mostrar resumen de dispositivos enlazados automáticamente si hubo alguno
    if [ ${#AUTO_ENLAZADOS[@]} -gt 0 ]; then
        echo -e "\n✅ DISPOSITIVOS ENLAZADOS AUTOMÁTICAMENTE EN ESTA SESIÓN:"
        for ITEM in "${AUTO_ENLAZADOS[@]}"; do
            echo "   • $ITEM"
        done
        echo "=========================================="
    fi

    # Menú interactivo para emparejar o reescanear
    echo ""
    read -rp "Ingresa el número del dispositivo, 'a' para reescanear o '0' para salir: " SELECCION

    if [[ "$SELECCION" =~ ^[aA]$ ]]; then
        echo "🔄 Reiniciando escaneo..."
        continue
    elif [[ "$SELECCION" =~ ^[0-9]+$ ]] && [ "$SELECCION" -ge 1 ] && [ "$SELECCION" -le ${#MACS[@]} ]; then
        TARGET_MAC="${MACS[$((SELECCION-1))]}"
        echo -e "\n🔗 Iniciando proceso de emparejamiento con $TARGET_MAC..."
        echo "💡 Presiona Ctrl+C en cualquier momento para cancelar."

        # Bucle de reintento indefinido cada 3 segundos
        until bluetoothctl pair "$TARGET_MAC"; do
            echo "⚠️  Fallo al emparejar. Reintentando en 3 segundos..."
            sleep 3
        done

        echo -e "\n✅ ¡Emparejamiento exitoso!"
        echo "🛡️  Marcando como confiable y conectando..."
        bluetoothctl trust "$TARGET_MAC"
        bluetoothctl connect "$TARGET_MAC"
        break
    else
        echo "👋 Saliendo sin realizar cambios."
        break
    fi
done
