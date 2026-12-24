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
#      Si ya existe, se detiene sin sobrescribir.
#   3. El proyecto empieza siempre con "hola mundo" y su prueba:
#      saludo() en src/, prueba Catch2 en tests/, C++23, sanitizers
#      AddressSanitizer y UndefinedBehaviorSanitizer en Debug.
#   4. Compila y corre la prueba antes de terminar: si el script
#      termina bien, el proyecto compila y la prueba pasa.
#   5. Crea el repositorio Git local con el primer commit y guia,
#      paso a paso, para subirlo a GitHub (con gh o a mano).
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

# --- 2. Nombre del proyecto ---
read -r -p "Nombre del proyecto nuevo: " NOMBRE
NOMBRE="$(echo "$NOMBRE" | tr -cd '[:alnum:]_-')"
[ -n "$NOMBRE" ] || { echo "Nombre vacio. Abortando."; exit 1; }
DIR="$HOME/Code/$NOMBRE"
if [ -e "$DIR" ]; then
  echo "Ya existe $DIR; no lo sobrescribo. Elige otro nombre."
  exit 1
fi
mkdir -p "$DIR/src" "$DIR/tests"
cd "$DIR"

# --- 3. Archivos del proyecto ---
cat > CMakeLists.txt <<'EOF'
cmake_minimum_required(VERSION 3.25)
project(NOMBRE_PROYECTO LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Debug)
endif()

add_compile_options(-Wall -Wextra -Wpedantic)
if(CMAKE_BUILD_TYPE STREQUAL "Debug")
  add_compile_options(-fsanitize=address,undefined -fno-omit-frame-pointer)
  add_link_options(-fsanitize=address,undefined)
endif()

add_library(nucleo src/saludo.cpp)
target_include_directories(nucleo PUBLIC src)

add_executable(NOMBRE_PROYECTO src/main.cpp)
target_link_libraries(NOMBRE_PROYECTO PRIVATE nucleo)

enable_testing()
find_package(Catch2 3 REQUIRED)
add_executable(pruebas tests/test_saludo.cpp)
target_link_libraries(pruebas PRIVATE nucleo Catch2::Catch2WithMain)
include(CTest)
include(Catch)
catch_discover_tests(pruebas)
EOF
sed -i "s/NOMBRE_PROYECTO/$NOMBRE/g" CMakeLists.txt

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

cat > tests/test_saludo.cpp <<'EOF'
#include <catch2/catch_test_macros.hpp>
#include "saludo.h"

TEST_CASE("El saludo inicial es hola mundo", "[saludo]") {
    REQUIRE(saludo() == "Hola, mundo");
}
EOF

cat > .gitignore <<'EOF'
build/
EOF

cat > README.md <<EOF
# $NOMBRE

Proyecto C++23 con TDD (Catch2), CMake + Ninja y sanitizers en Debug.

## Que es cada cosa
- **C++23**: la version del lenguaje. Se declara en CMakeLists.txt y
  el compilador la exige; no depende del editor que uses.
- **CMake**: describe el proyecto (que se compila y como) en
  CMakeLists.txt. Es la fuente de verdad: si compila por consola,
  compila en cualquier maquina y con cualquier editor.
- **Ninja**: el ejecutor que CMake genera; compila rapido y solo
  recompila lo que cambio. En TDD el ciclo debe ser corto.
- **Catch2**: la libreria de pruebas. Cada prueba vive en tests/ y
  declara el comportamiento esperado antes de escribir el codigo.
- **Sanitizers** (AddressSanitizer y UndefinedBehaviorSanitizer):
  vigilan la memoria y el comportamiento indefinido mientras corren
  las pruebas en Debug. Cazan errores que ninguna asercion ve.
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

# --- 4. Compilar y probar: debe pasar antes de terminar ---
echo "Compilando y corriendo la prueba..."
cmake -S . -B build -G Ninja
cmake --build build
ctest --test-dir build --output-on-failure
./build/"$NOMBRE"

# --- 5. Git local ---
git init -b main >/dev/null
git add -A
git commit -m "Hola mundo con su prueba (C++23, Catch2)" >/dev/null
echo "Repositorio local creado en $DIR"

# --- 6. Guia para subirlo a GitHub ---
cat <<EOF

=== Subirlo a GitHub ===
Opcion A, con GitHub CLI (recomendada):
  gh auth login
  cd $DIR
  gh repo create $NOMBRE --public --source=. --push

Opcion B, manual:
  1. Crea el repositorio vacio "$NOMBRE" en github.com (sin README).
  2. cd $DIR
  3. git remote add origin https://github.com/TU_USUARIO/$NOMBRE.git
  4. git push -u origin main

Listo: el proyecto compila y la prueba pasa.
Ciclo TDD diario (ya configurado, compilar y probar):
  cmake --build build
  ctest --test-dir build --output-on-failure
El mismo ciclo en un solo comando:
  cmake --build build && ctest --test-dir build --output-on-failure
El README del proyecto explica que hace cada cosa, paso a paso.
EOF
