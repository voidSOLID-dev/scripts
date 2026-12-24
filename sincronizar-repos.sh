#!/usr/bin/env bash
# =============================================================================
# sincronizar-repos.sh
#
# Que hace:
#   1. Lista los repositorios Git que viven dentro de ~/Code (en los
#      equipos de Roberto los repos y proyectos van en Code).
#   2. Pide confirmacion, porque el paso siguiente es destructivo.
#   3. Para cada repositorio: descarta TODOS los cambios locales sin
#      confirmar (modificados y sin rastrear) y deja la copia local
#      exactamente igual a la version actual de GitHub
#      (git fetch + git reset --hard origin/<rama> + git clean -fd).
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
for r in "${REPOS[@]}"; do echo "  - $(basename "$r")"; done
echo
echo "Se descartaran los cambios locales sin confirmar de TODOS ellos"
echo "y quedaran iguales a la version actual de GitHub."
read -r -p "Escribe SI para continuar: " RESPUESTA
[ "$RESPUESTA" = "SI" ] || { echo "Cancelado, no se toco nada."; exit 0; }

for r in "${REPOS[@]}"; do
  echo
  echo "=== $(basename "$r") ==="
  cd "$r" || continue
  RAMA="$(git symbolic-ref --short HEAD 2>/dev/null || echo main)"
  if git fetch origin && git reset --hard "origin/$RAMA" && git clean -fd; then
    echo "Sincronizado con origin/$RAMA"
  else
    echo "FALLO en $(basename "$r"); revisalo a mano."
  fi
done

echo
echo "Listo."
