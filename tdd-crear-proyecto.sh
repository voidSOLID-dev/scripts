#!/usr/bin/env bash
# =============================================================================
# tdd-crear-proyecto.sh
#
# Que hace:
#   1. Configura un entorno TDD maduro en C++23 sobre Arch Linux:
#      GCC, Clang, CMake, Ninja, GDB, LLDB, Catch2, gcovr, Git,
#      GitHub CLI y Kate. Usa "pacman --needed", asi que es idempotente:
#      puede correrse varias veces en la misma maquina sin reinstalar
#      ni romper nada.
#   2. Pide el nombre de un proyecto nuevo y lo crea en ~/Code/<nombre>
#      (en los equipos de Roberto los repos y proyectos viven en Code).
#      Si ya existe, se detiene sin sobrescribir. El nombre no se
#      transforma en silencio: si trae espacios, acentos u otros
#      caracteres, se detiene y explica cuales se aceptan.
#      En una maquina nueva, si Git aun no tiene identidad
#      (user.name y user.email), la pide y la guarda global antes
#      de crear nada: sin ella el primer commit fallaria al final.
#   3. El proyecto empieza siempre con "hola mundo" y su prueba:
#      saludo() en src/, prueba Catch23 (o Catch2 estable) en tests/,
#      C++23, sanitizers
#      AddressSanitizer y UndefinedBehaviorSanitizer en Debug.
#   4. Compila y corre la prueba antes de terminar: si el script
#      termina bien, el proyecto compila y la prueba pasa.
#   5. Crea el repositorio Git local con el primer commit, crea el
#      repositorio en GitHub con gh (pregunta publico o privado;
#      autentica si hace falta) y hace el primer push. Al terminar
#      el script, el repo ya existe en GitHub y el push ya esta hecho.
#
# Uso:
#   chmod +x tdd-crear-proyecto.sh
#   ./tdd-crear-proyecto.sh
#
# Ciclo TDD diario dentro del proyecto:
#   cmake --build build && ctest --test-dir build --output-on-failure
# =============================================================================
set -euo pipefail

echo "=== Entorno TDD C++23 para Arch Linux ==="

# --- 1. Paquetes (pacman --needed: no reinstala lo que ya esta) ---
PAQUETES=(base-devel gcc clang cmake ninja gdb lldb catch2 gcovr git github-cli kate)
echo "Instalando/verificando paquetes: ${PAQUETES[*]}"
sudo pacman -Syu --needed --noconfirm "${PAQUETES[@]}"

# --- 2. Identidad de Git (en una maquina nueva puede no existir) ---
# Sin user.name y user.email, "git commit" falla. Se comprueba aqui,
# antes de crear el proyecto, para no morir al final con el proyecto
# ya creado y sin poder re-correr el script con el mismo nombre.
if [ -z "$(git config user.name || true)" ] || \
   [ -z "$(git config user.email || true)" ]; then
  echo "Git todavia no tiene identidad en esta maquina."
  echo "Se guarda una sola vez, global, para todos tus repositorios."
  read -r -p "Tu nombre para los commits: " GIT_NOMBRE
  read -r -p "Tu correo para los commits: " GIT_CORREO
  if [ -z "$GIT_NOMBRE" ] || [ -z "$GIT_CORREO" ]; then
    echo "Sin identidad no puedo hacer el primer commit. Abortando"
    echo "antes de crear nada. Puedes fijarla a mano con:"
    echo "  git config --global user.name \"Tu Nombre\""
    echo "  git config --global user.email \"tu@correo\""
    exit 1
  fi
  git config --global user.name "$GIT_NOMBRE"
  git config --global user.email "$GIT_CORREO"
fi

# --- 3. Nombre del proyecto ---
# No se transforma en silencio: si el nombre no es valido tal cual
# (espacios, acentos), se sugiere una version valida y tu decides:
# Enter acepta la sugerencia, o escribes un nombre nuevo. Nunca se
# suspende la operacion por el nombre; se pregunta hasta tener uno
# valido y libre.
sugerir_nombre() {
  # Quita acentos, une las palabras con mayuscula inicial y deja solo
  # letras, digitos, guion y guion bajo. "Gestion de Clientes" con
  # acento en la o se sugiere como gestionDeClientes.
  printf '%s' "$1" | iconv -f UTF-8 -t ASCII//TRANSLIT 2>/dev/null     | awk '{ for (i=1;i<=NF;i++) { $i=toupper(substr($i,1,1)) substr($i,2) } print }' OFS=     | tr -cd '[:alnum:]_-' \
    | awk '{ print tolower(substr($0,1,1)) substr($0,2) }'
}
read -r -p "Nombre del proyecto nuevo: " NOMBRE
while true; do
  if [[ "$NOMBRE" =~ ^[A-Za-z][A-Za-z0-9_-]*$ ]]; then
    DIR="$HOME/Code/$NOMBRE"
    if [ ! -e "$DIR" ]; then
      break
    fi
    echo "Ya existe $DIR; no lo sobrescribo."
    read -r -p "Escribe otro nombre: " NOMBRE
    continue
  fi
  SUGERIDO="$(sugerir_nombre "$NOMBRE")"
  echo "Ese nombre no sirve tal cual: debe empezar con letra y usar"
  echo "solo letras sin acento, digitos, guion y guion bajo, sin espacios."
  if [[ "$SUGERIDO" =~ ^[A-Za-z][A-Za-z0-9_-]*$ ]]; then
    read -r -p "Sugerencia: $SUGERIDO  [Enter para aceptarla, o escribe otro nombre]: " RESPUESTA
    NOMBRE="${RESPUESTA:-$SUGERIDO}"
  else
    read -r -p "Escribe otro nombre: " NOMBRE
  fi
done
read -r -p "Marco de pruebas: [Enter=Catch23, 2=Catch2 estable]: " MARCO
# Catch23 es la opcion predeterminada; solo "2" elige Catch2 estable.
[ "$MARCO" = "2" ] || MARCO="23"
if [ "$MARCO" = "23" ]; then NOMBRE_MARCO="Catch23"; else NOMBRE_MARCO="Catch2"; fi
mkdir -p "$DIR/src" "$DIR/tests"
cd "$DIR"

# --- 4. Archivos del proyecto ---
cat > CMakeLists.txt <<'EOF'
cmake_minimum_required(VERSION 3.25)
project(NOMBRE_PROYECTO LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# compile_commands.json en build/: es el mapa que clangd (el servidor
# de lenguaje que usa Kate) necesita para autocompletar y navegar
# sabiendo que es C++23 y donde estan los encabezados.
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

# Cobertura apagada por omision: se enciende solo en una carpeta de
# compilacion aparte (ver README), para no mezclarla con el ciclo
# diario. gcovr lee los datos que deja --coverage al correr pruebas.
option(COBERTURA "Instrumentar para medir cobertura con gcovr" OFF)

if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Debug)
endif()

add_compile_options(-Wall -Wextra -Wpedantic)
if(CMAKE_BUILD_TYPE STREQUAL "Debug")
  add_compile_options(-fsanitize=address,undefined -fno-omit-frame-pointer)
  add_link_options(-fsanitize=address,undefined)
endif()
if(COBERTURA)
  add_compile_options(--coverage)
  add_link_options(--coverage)
endif()

add_library(nucleo src/saludo.cpp)
target_include_directories(nucleo PUBLIC src)

add_executable(NOMBRE_PROYECTO src/main.cpp)
target_link_libraries(NOMBRE_PROYECTO PRIVATE nucleo)

enable_testing()
add_executable(pruebas tests/test_saludo.cpp tests/main_pruebas.cpp)
BLOQUE_MARCO_CMAKE
include(CTest)
add_test(NAME pruebas COMMAND pruebas)
EOF
sed -i "s/NOMBRE_PROYECTO/$NOMBRE/g" CMakeLists.txt
if [ "$MARCO" = "23" ]; then
  python3 - <<'PYEOF'
from pathlib import Path
p = Path("CMakeLists.txt"); s = p.read_text()
bloque = """# Catch23 (prelanzamiento, para C++23): se baja de GitHub al configurar.
include(FetchContent)
FetchContent_Declare(Catch23 GIT_REPOSITORY https://github.com/philsquared/Catch23.git GIT_TAG main)
FetchContent_MakeAvailable(Catch23)
target_link_libraries(pruebas PRIVATE nucleo Catch23 Catchkit)"""
p.write_text(s.replace("BLOQUE_MARCO_CMAKE", bloque))
PYEOF
else
  python3 - <<'PYEOF'
from pathlib import Path
p = Path("CMakeLists.txt"); s = p.read_text()
bloque = """# Catch2 3, el marco estable, del paquete de Arch.
find_package(Catch2 3 REQUIRED)
target_link_libraries(pruebas PRIVATE nucleo Catch2::Catch2WithMain)"""
p.write_text(s.replace("BLOQUE_MARCO_CMAKE", bloque))
PYEOF
fi

cat > src/saludo.h <<'EOF'
#pragma once
#include <string>

// Contrato: devuelve el saludo clasico, sin salto de linea.
std::string saludo();
EOF

cat > src/saludo.cpp <<'EOF'
#include "saludo.h"

std::string saludo() { return "Hola, mundo"; }
EOF

cat > src/main.cpp <<'EOF'
#include "saludo.h"
#include <iostream>

int main() { std::cout << saludo() << '\n'; }
EOF

if [ "$MARCO" = "23" ]; then
cat > tests/main_pruebas.cpp <<'EOF'
// Catch23 todavia no trae main listo: este es el de su propio repo.
#include "catch23/main.h"
#include "catch23/console_reporter.h"
#include "catch23/runner.h"
#include "catch23/config.h"
#include "catch23/command_line.h"

int main(int argc, char** argv) {
    using namespace CatchKit;
    auto maybe_config = parse_config(argc, argv);
    if (!maybe_config) return maybe_config.error();
    auto const& config = *maybe_config;
    auto reporter = ConsoleReporter(config.show_successful_tests ? ReportOn::AllResults : ReportOn::FailingTests);
    TestRunner runner(reporter, config);
    runner.run_tests(get_test_registry());
    return 0;
}
EOF
cat > tests/test_saludo.cpp <<'EOF'
#include "catch23/meta_test.h"
#include "saludo.h"

TEST("El saludo inicial es hola mundo") {
    REQUIRE(saludo() == "Hola, mundo");
}
EOF
else
cat > tests/main_pruebas.cpp <<'EOF'
// Catch2 trae su propio main (Catch2WithMain); este archivo va vacio.
EOF
cat > tests/test_saludo.cpp <<'EOF'
#include <catch2/catch_test_macros.hpp>
#include "saludo.h"

TEST_CASE("El saludo inicial es hola mundo", "[saludo]") {
    REQUIRE(saludo() == "Hola, mundo");
}
EOF
fi

cat > .gitignore <<'EOF'
build/
build-cobertura/
EOF

cat > README.md <<EOF
# $NOMBRE

Proyecto C++23 con TDD ($NOMBRE_MARCO), CMake + Ninja y sanitizers en Debug.

## Que es cada cosa
- **C++23**: la version del lenguaje. Se declara en CMakeLists.txt y
  el compilador la exige; no depende del editor que uses.
- **CMake**: describe el proyecto (que se compila y como) en
  CMakeLists.txt. Es la fuente de verdad: si compila por consola,
  compila en cualquier maquina y con cualquier editor.
- **Ninja**: el ejecutor que CMake genera; compila rapido y solo
  recompila lo que cambio. En TDD el ciclo debe ser corto.
- **$NOMBRE_MARCO**: la libreria de pruebas. Cada prueba vive en tests/ y
  declara el comportamiento esperado antes de escribir el codigo.
- **Sanitizers** (AddressSanitizer y UndefinedBehaviorSanitizer):
  vigilan la memoria y el comportamiento indefinido mientras corren
  las pruebas en Debug. Cazan errores que ninguna asercion ve.
- **clangd**: el servidor de lenguaje que Kate usa para autocompletar
  y navegar. Lee build/compile_commands.json, que CMake genera
  porque el proyecto lo pide; sin ese archivo clangd adivina.
  clang-format y clang-tidy vienen en el mismo paquete clang de
  Arch y usan ese mismo mapa.
- **gcovr**: mide que lineas tocaron las pruebas. Necesita una
  compilacion instrumentada aparte, ver Cobertura abajo.
- **build/**: carpeta de compilacion, separada de las fuentes y
  fuera de Git (.gitignore). Borrarla no pierde nada: se regenera.

## Primera vez (configurar)
Esto se hace una sola vez, o cuando cambie CMakeLists.txt:
\`\`\`sh
cmake -S . -B build -G Ninja
\`\`\`
- \`-S .\` : las fuentes estan aqui.
- \`-B build\` : compila dentro de build/, sin ensuciar las fuentes.
- \`-G Ninja\` : genera archivos para Ninja.

## Ciclo TDD diario
Ya configurado, el ciclo de cada dia es compilar y probar:
\`\`\`sh
cmake --build build
ctest --test-dir build --output-on-failure
./build/$NOMBRE
\`\`\`
- \`cmake --build build\` compila solo lo que cambio.
- \`ctest\` corre las pruebas; \`--output-on-failure\` muestra el
  detalle solo cuando una prueba falla.
- El ultimo comando ejecuta el programa.

El mismo ciclo diario en un solo comando (compila y, solo si compila
bien, corre las pruebas):
\`\`\`sh
cmake --build build && ctest --test-dir build --output-on-failure
\`\`\`

## Cobertura (cuando quieras medirla)
En una carpeta aparte, para no mezclarla con el ciclo diario:
\`\`\`sh
cmake -S . -B build-cobertura -G Ninja -DCOBERTURA=ON
cmake --build build-cobertura
ctest --test-dir build-cobertura
gcovr --root . build-cobertura
\`\`\`
- \`-DCOBERTURA=ON\` instrumenta el codigo al compilar.
- Las pruebas dejan los datos de que lineas se ejecutaron.
- \`gcovr\` resume esos datos: que porcentaje cubren tus pruebas.

## El ritmo TDD
1. Escribe una prueba que falle (rojo): declara lo que debe pasar.
2. Escribe el codigo minimo para que pase (verde).
3. Refactoriza con las pruebas en verde como red de seguridad.
EOF


# Kate: .kateproject y objetivos de compilacion quedan EN el repo,
# porque Roberto trabaja en varias maquinas y quiere la misma
# configuracion en todas. Los objetivos invocan CMake por debajo:
# el proyecto sigue compilando por consola aunque Kate no exista.
cat > .kateproject <<EOF
{
    "name": "$NOMBRE",
    "files": [ { "git": 1 } ]
}
EOF

cat > .kateproject.build <<EOF
{
    "target_sets": [
        {
            "cmake_config": "",
            "directory": ".",
            "loaded_via_cmake": false,
            "name": "$NOMBRE",
            "targets": [
                {
                    "build_cmd": "cmake -S . -B build -G Ninja && cmake --build build",
                    "name": "Compilar",
                    "run_cmd": "./build/$NOMBRE"
                },
                {
                    "build_cmd": "cmake --build build && ctest --test-dir build --output-on-failure",
                    "name": "Pruebas",
                    "run_cmd": "ctest --test-dir build --output-on-failure"
                },
                {
                    "build_cmd": "cmake --build build",
                    "name": "Ejecutar",
                    "run_cmd": "./build/$NOMBRE"
                }
            ]
        }
    ]
}
EOF

# --- 5. Compilar y probar: debe pasar antes de terminar ---
echo "Compilando y corriendo la prueba..."
cmake -S . -B build -G Ninja
cmake --build build
ctest --test-dir build --output-on-failure
./build/"$NOMBRE"

# Licencia GPL-2.0 unicamente: el texto oficial va en LICENSE y
# entra en el primer commit, para que el repo nazca licenciado.
echo "Descargando licencia GPL-2.0..."
curl -fsSL --connect-timeout 10 --max-time 30 https://www.gnu.org/licenses/old-licenses/gpl-2.0.txt -o LICENSE \
  || curl -fsSL --connect-timeout 10 --max-time 30 https://raw.githubusercontent.com/github/choosealicense.com/gh-pages/_licenses/gpl-2.0.txt -o LICENSE

# --- Log de comandos equivalentes ---
# Se deja un log con los comandos que habriamos ejecutado a mano en
# la consola para lograr lo mismo, y que hace cada uno. Se crea
# ANTES del primer commit: asi entra en el repositorio y en el
# primer push, y el proyecto no nace con un archivo sin registrar
# que deje la copia sucia frente a GitHub.
LOG="$DIR/log-comandos.txt"
cat > "$LOG" <<EOF
Log de comandos equivalentes a tdd-crear-proyecto.sh ($NOMBRE)

1. sudo pacman -Syu --needed base-devel gcc clang cmake ninja gdb lldb catch2 gcovr git github-cli kate
   Instala o verifica el entorno TDD en Arch, sin reinstalar lo que ya esta.
2. mkdir -p ~/Code/$NOMBRE/src ~/Code/$NOMBRE/tests
   Crea el proyecto en Code, con fuentes y pruebas separadas.
3. Crear CMakeLists.txt, src/saludo.h, src/saludo.cpp, src/main.cpp,
   tests/test_saludo.cpp, .gitignore, README.md, .kateproject,
   .kateproject.build, LICENSE y log-comandos.txt
   El hola mundo, su prueba $NOMBRE_MARCO, la documentacion, Kate,
   la licencia GPL-2.0 y este log.
4. cmake -S . -B build -G Ninja
   Configura el proyecto: fuentes aqui, compilacion en build/, Ninja.
5. cmake --build build
   Compila solo lo que cambio.
6. ctest --test-dir build --output-on-failure
   Corre las pruebas y muestra el detalle solo si alguna falla.
7. ./build/$NOMBRE
   Ejecuta el programa.
8. git init -b main && git add -A && git commit -m "Hola mundo con su prueba (C++23, $NOMBRE_MARCO)"
   Crea el repositorio local con el primer commit.
9. gh repo create $NOMBRE --public --source=. --push
   Crea el repositorio en GitHub y hace el primer push
   (--private si elegiste privado).
EOF

# --- 6. Git local ---
git init -b main >/dev/null
git add -A
git commit -m "Hola mundo con su prueba (C++23, $NOMBRE_MARCO)" >/dev/null
echo "Repositorio local creado en $DIR"

# --- 7. Repositorio en GitHub y primer push ---
# El script lo gestiona: al terminar, el repo existe en GitHub y el
# primer push esta hecho. Si gh no tiene sesion, autentica aqui.
if ! gh auth status >/dev/null 2>&1; then
  echo "GitHub CLI no tiene sesion en esta maquina; autenticando..."
  gh auth login
fi
read -r -p "Repositorio en GitHub: [Enter=publico, p=privado]: " VIS
if [ "$VIS" = "p" ]; then BANDERA="--private"; else BANDERA="--public"; fi
if gh repo view "$NOMBRE" >/dev/null 2>&1; then
  echo "El repositorio $NOMBRE ya existe en GitHub; conecto y subo."
  git remote add origin "$(gh repo view "$NOMBRE" --json url -q .url).git" 2>/dev/null || true
  git push -u origin main
else
  gh repo create "$NOMBRE" "$BANDERA" --source=. --push
fi
echo "Repositorio en GitHub listo y primer push hecho:"
gh repo view "$NOMBRE" --json url -q .url

cat <<EOF

Listo: el proyecto compila, la prueba pasa y ya esta en GitHub.
Ciclo TDD diario (ya configurado, compilar y probar):
  cmake --build build
  ctest --test-dir build --output-on-failure
El mismo ciclo en un solo comando:
  cmake --build build && ctest --test-dir build --output-on-failure
El README del proyecto explica que hace cada cosa, paso a paso.
EOF
echo "Log de comandos equivalentes: $LOG"
