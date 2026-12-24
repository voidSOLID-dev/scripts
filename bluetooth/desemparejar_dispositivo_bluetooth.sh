#!/usr/bin/env bash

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

echo "=== Dispositivos Bluetooth registrados ==="

# Obtener lista de dispositivos conocidos
mapfile -t DISPOSITIVOS < <(bluetoothctl devices)

if [ ${#DISPOSITIVOS[@]} -eq 0 ]; then
    echo "No hay dispositivos Bluetooth emparejados o registrados."
    exit 0
fi

# Mostrar lista numerada
declare -a MACS
for i in "${!DISPOSITIVOS[@]}"; do
    # Formato de salida de bluetoothctl: Device XX:XX:XX:XX:XX:XX Nombre
    LINEA="${DISPOSITIVOS[$i]}"
    MAC=$(echo "$LINEA" | awk '{print $2}')
    NOMBRE=$(echo "$LINEA" | cut -d ' ' -f 3-)
    MACS[$i]="$MAC"
    
    printf "[%d] %-25s (%s)\n" "$((i + 1))" "$NOMBRE" "$MAC"
done

echo "=========================================="
read -rp "Ingresa el número de índice del dispositivo (o 0 para salir): " INDICE

# Validar entrada
if ! [[ "$INDICE" =~ ^[0-9]+$ ]] || [ "$INDICE" -eq 0 ]; then
    echo "Operación cancelada."
    exit 0
fi

ARRAY_IDX=$((INDICE - 1))

if [ -z "${MACS[$ARRAY_IDX]}" ]; then
    echo "Error: Índice fuera de rango."
    exit 1
fi

MAC_SELECCIONADA="${MACS[$ARRAY_IDX]}"

echo ""
echo "=== Información detallada del dispositivo ==="
# Mostrar toda la metadata disponible (Alias, Clase, Icono, Emparejado, Confiable, Conectado, UUIDs, etc.)
bluetoothctl info "$MAC_SELECCIONADA"
echo "============================================="

echo ""
read -rp "¿Deseas eliminar y desemparejar este dispositivo ($MAC_SELECCIONADA)? [s/N]: " CONFIRMACION

if [[ "$CONFIRMACION" =~ ^[sS]$ ]]; then
    echo "Eliminando dispositivo..."
    # 'remove' elimina el emparejamiento, la confianza y los datos en caché
    if bluetoothctl remove "$MAC_SELECCIONADA"; then
        echo "Dispositivo eliminado correctamente."
    else
        echo "Hubo un error al intentar eliminar el dispositivo."
        exit 1
    fi
else
    echo "Acción cancelada. El dispositivo no fue eliminado."
fi
