#!/usr/bin/env bash

# 1. Asegurar que el servicio Bluetooth esté activo
if ! systemctl is-active --quiet bluetooth.service; then
    echo "Iniciando bluetooth.service..."
    sudo systemctl enable --now bluetooth.service
fi

# 2. Desbloquear y encender el adaptador si está apagado
if command -v rfkill &> /dev/null && rfkill list bluetooth | grep -q "Soft blocked: yes"; then
    sudo rfkill unblock bluetooth
    sleep 1
fi
bluetoothctl power on &> /dev/null

# 3. Obtener lista de dispositivos enlazados (Paired)
mapfile -t ENLAZADOS < <(bluetoothctl devices Paired)

if [ ${#ENLAZADOS[@]} -eq 0 ]; then
    echo "❌ No tienes dispositivos Bluetooth enlazados."
    exit 0
fi

echo "🔍 Buscando dispositivos enlazados encendidos..."

# Escaneo breve de 4 segundos para despertar/detectar dispositivos recién encendidos
bluetoothctl --timeout 4 scan on > /dev/null 2>&1

CONECTADOS=0

for LINEA in "${ENLAZADOS[@]}"; do
    MAC=$(echo "$LINEA" | awk '{print $2}')
    NOMBRE=$(echo "$LINEA" | cut -d ' ' -f 3-)
    INFO=$(bluetoothctl info "$MAC")

    # Si ya está conectado, pasar al siguiente
    if echo "$INFO" | grep -q "Connected: yes"; then
        echo "✅ $NOMBRE ($MAC) ya está conectado."
        ((CONECTADOS++))
        continue
    fi

    # Asegurar que sea confiable (trust) para futuras reconexiones automáticas
    if echo "$INFO" | grep -q "Trusted: no"; then
        bluetoothctl trust "$MAC" &> /dev/null
    fi

    echo "🔄 Intentando conectar con $NOMBRE ($MAC)..."
    if bluetoothctl connect "$MAC" &> /dev/null; then
        echo "🎧 ¡Conectado a $NOMBRE!"
        ((CONECTADOS++))
    else
        echo "💤 $NOMBRE no responde (apagado o fuera de alcance)."
    fi
done

if [ "$CONECTADOS" -eq 0 ]; then
    echo -e "\n⚠️ Ningún dispositivo enlazado estaba encendido o disponible."
fi
