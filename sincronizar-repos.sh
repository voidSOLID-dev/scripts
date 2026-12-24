#!/usr/bin/env bash
# =============================================================================
# sincronizar-repos.sh
#
# Que hace:
#   1. Lista los repositorios Git que viven dentro de ~/Code (en los
#      equipos de Roberto los repos y proyectos van en Code).
#   2. Permite elegir UN repositorio (o todos); los demas quedan
#      intactos. Pide confirmacion, porque el paso siguiente es
#      destructivo.
#   3. Para el elegido: descarta TODOS los cambios locales sin
#      confirmar (modificados y sin rastrear) y deja la copia local
#      exactamente igual a la version actual de GitHub
#      (git fetch + git reset --hard origin/<rama> + git clean -fd).
#   4. Antes de finalizar, da permiso de ejecucion a los .sh del
#      repositorio sincronizado.
#
# Para que sirve:
#   Cuando una copia local se ensucio (por ejemplo, el permiso de
#   ejecucion de un script) y solo quieres volver a la version de
#   GitHub sin pelear con git pull.
#
# Cuidado:
#   Lo que no este confirmado en un commit se pierde. Los commits
#   locales no subidos tambien se descartan al resetear a origin.
#   Si tienes trabajo sin subir, subelo antes o no corras esto.
#
# Uso:
#   bash sincronizar-repos.sh
#   (con bash no necesita permiso de ejecucion)
# =============================================================================
set -uo pipefail

BASE="$HOME/Code"
[ -d "$BASE" ] || { echo "No existe $BASE"; exit 1; }

REPOS=()
for d in "$BASE"/*/; do
  [ -d "$d/.git" ] && REPOS+=("${d%/}")
done

if [ "${#REPOS[@]}" -eq 0 ]; then
  echo "No hay repositorios Git dentro de $BASE"
  exit 0
fi

echo "Repositorios dentro de $BASE:"
i=1
for r in "${REPOS[@]}"; do echo "  $i) $(basename "$r")"; i=$((i+1)); done
echo "  0) Todos"
echo
read -r -p "Elige el numero del repositorio a sincronizar: " ELECCION
if [ "$ELECCION" = "0" ]; then
  ELEGIDOS=("${REPOS[@]}")
elif [[ "$ELECCION" =~ ^[0-9]+$ ]] && [ "$ELECCION" -ge 1 ] && [ "$ELECCION" -le "${#REPOS[@]}" ]; then
  ELEGIDOS=("${REPOS[$((ELECCION-1))]}")
else
  echo "Eleccion no valida; no se toco nada."
  exit 1
fi

echo
echo "Se sincronizara(n):"
for r in "${ELEGIDOS[@]}"; do echo "  - $(basename "$r")"; done
echo "Los demas quedan intactos."
echo "Se descartaran los cambios locales sin confirmar del elegido"
echo "y quedara igual a la version actual de GitHub."
read -r -p "Escribe SI para continuar: " RESPUESTA
[ "$RESPUESTA" = "SI" ] || { echo "Cancelado, no se toco nada."; exit 0; }

for r in "${ELEGIDOS[@]}"; do
  echo
  echo "=== $(basename "$r") ==="
  cd "$r" || continue
  RAMA="$(git symbolic-ref --short HEAD 2>/dev/null || echo main)"
  if git fetch origin && git reset --hard "origin/$RAMA" && git clean -fd; then
    echo "Sincronizado con origin/$RAMA"
    # Antes de finalizar: permiso de ejecucion a los .sh del repo,
    # para poder correrlos como ./script.sh sin chmod manual.
    find . -path ./.git -prune -o -type f -name '*.sh' -print0 \
      | xargs -0 -r chmod +x
    echo "Permiso de ejecucion dado a los .sh de $(basename "$r")"
  else
    echo "FALLO en $(basename "$r"); revisalo a mano."
  fi
done

echo
echo "Listo."

# --- Log de comandos equivalentes ---
# Al final se deja un log con los comandos que habriamos ejecutado a
# mano en la consola para lograr lo mismo, y que hace cada uno.
LOG="$HOME/Code/log-sincronizar-repos.txt"
{
  echo "Log de comandos equivalentes a sincronizar-repos.sh"
  echo
  for r in "${ELEGIDOS[@]}"; do
    echo "Repositorio: $(basename "$r")"
    echo "1. cd $r"
    echo "   Entra al repositorio elegido; los demas quedan intactos."
    echo "2. git fetch origin"
    echo "   Baja de GitHub lo ultimo, sin tocar tu copia todavia."
    echo "3. git reset --hard origin/main"
    echo "   Descarta los cambios locales y deja la copia igual a GitHub."
    echo "4. git clean -fd"
    echo "   Borra archivos y carpetas sin rastrear."
    echo "5. find . -path ./.git -prune -o -type f -name '*.sh' -print0 | xargs -0 -r chmod +x"
    echo "   Da permiso de ejecucion a los .sh del repositorio."
    echo
  done
} > "$LOG"
echo "Log de comandos equivalentes: $LOG"
