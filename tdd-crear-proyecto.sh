#!/usr/bin/env bash
# =============================================================================
# tdd-crear-proyecto.sh
#
# Que hace:
#   1. Configura un entorno TDD maduro en C++23 sobre Arch Linux:
#      GCC, Clang, CMake, Ninja, GDB, LLDB, Catch2, gcovr, Git,
#      GitHub CLI y Kate, con los servidores de lenguaje de JS, TS,
#      C#, C, C++, Python, Go, Bash, CSS y HTML, sus embellecedores,
#      los colores de comentario REQUISITO/NOTA/DIALOGO y el tema
#      nocturno Breeze Dark. Usa "pacman --needed", asi que es idempotente:
#      puede correrse varias veces en la misma maquina sin reinstalar
#      ni romper nada.
#   2. Pide el nombre de un proyecto nuevo y lo crea en ~/Code/<nombre>
#      (en los equipos de Roberto los repos y proyectos viven en Code).
#      Si ya existe, no lo sobrescribe y pide otro nombre. El nombre
#      no se transforma en silencio: si trae espacios, acentos u otros
#      caracteres, sugiere una version valida y tu decides.
#      En una maquina nueva, si Git aun no tiene identidad
#      (user.name y user.email), la pide y la guarda global antes
#      de crear nada: sin ella el primer commit fallaria al final.
#      Lo mismo con la sesion de GitHub (gh), con que el nombre no
#      exista ya en GitHub y con la descarga de la licencia GPL-2.0:
#      todo eso se comprueba ANTES de crear el proyecto, para que un
#      fallo no deje un proyecto a medias cuyo nombre ya no se pueda
#      reutilizar al volver a correr el script.
#   3. El proyecto empieza siempre con "hola mundo" y su prueba:
#      saludo() y su prueba juntos en src/saludo/: el modulo es
#      autocontenible y la carpeta grita su funcion, no la tecnica.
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
#   cmake --build build -j2 && ctest --test-dir build --output-on-failure
# =============================================================================
set -euo pipefail

echo "=== Entorno TDD C++23 para Arch Linux ==="
# Ninguna respuesta se interpreta en silencio: una opcion no valida
# se vuelve a preguntar aqui, al principio, en vez de caer en la
# opcion predeterminada sin que te enteres.
while true; do
  read -r -p "Entorno: [Enter=Kate, q=Qt Creator con QML, k=Kirigami]: " ENTORNO
  case "$ENTORNO" in
    "") ENTORNO="kate"; break ;;
    q|Q) ENTORNO="qtcreator"; break ;;
    k|K) ENTORNO="kirigami"; break ;;
    *) echo "Opcion no valida: Enter, q o k." ;;
  esac
done

# Todas las preguntas van al principio, antes de instalar o crear
# nada; despues el script corre solo y solo vuelve a preguntar si
# el proceso lo necesita (un nombre ocupado en GitHub, una
# autenticacion en maquina nueva).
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
# Valida NOMBRE hasta tener uno valido y libre en ~/Code. Se usa
# tambien cuando GitHub rechaza un nombre por ocupado: ese segundo
# nombre pasa por la misma validacion, para que no pueda traer
# espacios ni apuntar a un proyecto local ya existente que el
# script sobrescribiria al crear los archivos.
pedir_nombre_valido() {
  while true; do
    if [[ "$NOMBRE" =~ ^[A-Za-z][A-Za-z0-9_-]*$ ]]; then
      DIR="$HOME/Code/$NOMBRE"
      if [ -e "$DIR" ]; then
        echo "Ya existe $DIR; no lo sobrescribo."
        read -r -p "Escribe otro nombre: " NOMBRE
        continue
      fi
      break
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
  DIR="$HOME/Code/$NOMBRE"
  export NOMBRE
}
read -r -p "Nombre del proyecto nuevo: " NOMBRE
pedir_nombre_valido
# Catch2 es la opcion predeterminada; solo "23" elige Catch23 y
# cualquier otra respuesta se vuelve a preguntar, no se interpreta.
while true; do
  read -r -p "Marco de pruebas: [Enter=Catch2 estable, 23=Catch23]: " MARCO
  case "$MARCO" in
    "") MARCO="2"; break ;;
    23) break ;;
    *) echo "Opcion no valida: Enter o 23." ;;
  esac
done
if [ "$MARCO" = "23" ]; then NOMBRE_MARCO="Catch23"; else NOMBRE_MARCO="Catch2"; fi
# Todas las preguntas van al principio; despues el script corre solo
# y solo vuelve a preguntar si el proceso lo necesita (un nombre
# ocupado, una autenticacion).
while true; do
  read -r -p "Repositorio en GitHub: [Enter=publico, p=privado]: " VIS
  case "$VIS" in
    "") BANDERA="--public"; break ;;
    p|P) BANDERA="--private"; break ;;
    *) echo "Opcion no valida: Enter o p." ;;
  esac
done

# Kate abierta guarda su configuracion en memoria y la escribe al
# salir: si corre este script con Kate abierta, al cerrarla puede
# sobrescribir el tema y la lista de plugins que el script deje en
# katerc, y los servidores nuevos no se leen hasta reabrirla. Se
# avisa aqui, con las demas preguntas, antes de instalar nada.
if command -v pgrep >/dev/null 2>&1 && pgrep -x kate >/dev/null 2>&1; then
  echo "Kate esta abierta. Cierrala antes de seguir: al salir escribe"
  echo "su configuracion y puede pisar el tema y los plugins que este"
  echo "script configure. Al terminar el script, abrela de nuevo."
  while pgrep -x kate >/dev/null 2>&1; do
    read -r -p "[Enter cuando la hayas cerrado, s=seguir de todos modos]: " RESPUESTA_KATE
    case "$RESPUESTA_KATE" in
      s|S) echo "Siguiendo con Kate abierta: el tema y los plugins"; \
           echo "pueden no quedar aplicados hasta cerrar y reabrir Kate."; break ;;
      "") ;;
      *) echo "Opcion no valida: Enter o s." ;;
    esac
  done
fi


# --- 1. Paquetes (pacman --needed: no reinstala lo que ya esta) ---
# Servidores de lenguaje para Kate: clangd (C/C++), typescript
# (JS/TS), omnisharp (C#), python-lsp-server, gopls (Go),
# bash-language-server y los de VS Code para CSS/HTML. Los
# embellecedores: clang-format viene dentro de clang (C/C++),
# prettier (JS/TS, lo usa el plugin de formateo de Kate),
# autopep8 (Python: es el que usa ese plugin; black queda para
# consola), shfmt (Bash, lo usa bash-language-server) y gofmt
# (con go). El servidor de lenguaje aporta el coloreado semantico,
# el renombrado y las referencias en Kate.
PAQUETES=(base-devel gcc clang cmake ninja gdb lldb catch2 gcovr git github-cli kate
  typescript-language-server python-lsp-server
  gopls bash-language-server vscode-css-languageserver
  vscode-html-languageserver
  prettier python-black autopep8 shfmt go)
if [ "$ENTORNO" = "qtcreator" ] || [ "$ENTORNO" = "kirigami" ]; then
  PAQUETES+=(qtcreator qt6-base qt6-declarative)
fi
if [ "$ENTORNO" = "kirigami" ]; then
  PAQUETES+=(kirigami)
fi
echo "Instalando/verificando paquetes: ${PAQUETES[*]}"
sudo pacman -Syu --needed --noconfirm "${PAQUETES[@]}"

# El servidor de C# no esta en los repos oficiales: va por AUR.
# El paquete que AUR lista hoy es omnisharp-roslyn (sin -bin);
# pedir el nombre con -bin haria fallar a yay sin instalar nada.
# Si no hay yay o la instalacion falla, se avisa en voz alta: en
# silencio, el script terminaria bien y C# quedaria sin servidor
# sin que nadie se enterara (en una maquina recien instalada yay
# todavia no existe).
if command -v yay >/dev/null 2>&1; then
  if ! yay -S --needed --noconfirm omnisharp-roslyn; then
    echo "AVISO: no se pudo instalar omnisharp-roslyn desde AUR;"
    echo "C# quedara sin servidor de lenguaje en Kate."
  fi
else
  echo "AVISO: no hay yay en esta maquina, asi que no instalo el"
  echo "servidor de C# (omnisharp-roslyn, de AUR). Instala yay"
  echo "y vuelve a correr el script para tenerlo."
fi


# Colores de comentario propios en Kate, por prefijo:
#   // REQUISITO: rojo  (requisito funcional aun no implementado)
#   // NOTA:      gris  (por que se tomo una decision)
#   // DIALOGO:   verde (conversacion con otro programador)
mkdir -p "$HOME/.local/share/org.kde.syntax-highlighting/syntax"
# Se sobrescribe la definicion Comments que todos los lenguajes
# incluyen dentro de sus comentarios: asi los colores aplican en
# todos sin reemplazar la definicion de ningun lenguaje.
cat > "$HOME/.local/share/org.kde.syntax-highlighting/syntax/comments.xml" <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE language>
<language name="Comments" version="99" kateversion="5.0" section="Other" extensions="" mimetype="" hidden="true">
  <highlighting>
    <contexts>
      <context name="Normal" attribute="Normal" lineEndContext="#stay">
        <RegExpr attribute="Requisito" context="#stay" String="REQUISITO:.*$" />
        <RegExpr attribute="Nota" context="#stay" String="NOTA:.*$" />
        <RegExpr attribute="Dialogo" context="#stay" String="DIALOGO:.*$" />
        <IncludeRules context="##Modelines" />
        <IncludeRules context="##SPDX-Comments" />
        <IncludeRules context="##Alerts" />
      </context>
    </contexts>
    <itemDatas>
      <itemData name="Normal" defStyleNum="dsComment" />
      <itemData name="Requisito" defStyleNum="dsComment" color="#ff5252" bold="true" />
      <itemData name="Nota" defStyleNum="dsComment" color="#b0bec5" italic="true" />
      <itemData name="Dialogo" defStyleNum="dsComment" color="#69f0ae" />
    </itemDatas>
  </highlighting>
</language>
XML
rm -f "$HOME"/.local/share/org.kde.syntax-highlighting/syntax/comentarios-*.xml

# Tema nocturno de Kate con colores de alto contraste.
mkdir -p "$HOME/.config"
kwriteconfig6 --file katerc --group "KTextEditor Renderer" --key "Color Theme" "Breeze Dark" 2>/dev/null || true
kwriteconfig6 --file katerc --group UiSettings --key ColorScheme "BreezeDark" 2>/dev/null || true

# Configuracion del cliente LSP de Kate: cada servidor queda
# registrado para su lenguaje, funcionando sin tocar nada.
# Formato nuevo de Kate 26.12: cada lenguaje lleva su
# highlightingModeRegex y un subobjeto "servers" con el servidor.
# El formato anterior (command directo bajo el lenguaje) ya no se
# lee: Kate avisa "Found old LSP config format" y no arranca
# ningun servidor de los escritos asi. Ojo con CSS y HTML: el
# paquete se llama vscode-css-languageserver, pero el ejecutable
# que instala Arch es vscode-css-language-server, con guion.
# El ejecutable de OmniSharp puede llamarse omnisharp u OmniSharp
# segun el paquete; se registra en Kate el que exista de verdad,
# no el que suponemos. Si no hay ninguno, se avisa abajo y queda
# el nombre en minuscula como referencia de lo que falta.
OMNISHARP_CMD="omnisharp"
if ! command -v omnisharp >/dev/null 2>&1 && command -v OmniSharp >/dev/null 2>&1; then
  OMNISHARP_CMD="OmniSharp"
fi
# Ojo: el heredoc va sin comillas para que $OMNISHARP_CMD se
# expanda, asi que las barras del regex de C++ van cuadruplicadas
# para que en el JSON queden dobles, como Kate las espera.
mkdir -p "$HOME/.config/kate/lspclient"
# Se escribe primero a un archivo .nuevo y solo se pone en su sitio
# al final: si ya tenias un settings.json con servidores tuyos, el
# anterior se guarda como respaldo con fecha en vez de perderse en
# silencio al correr el script otra vez.
AJUSTES_LSP="$HOME/.config/kate/lspclient/settings.json"
cat > "$AJUSTES_LSP.nuevo" <<JSON
{
  "servers": {
    "c": {
      "highlightingModeRegex": "^(C|ANSI C89|Objective-C)$",
      "servers": { "clangd": { "command": ["clangd"], "rootIndicationFileNames": ["compile_commands.json", "CMakeLists.txt"] } }
    },
    "cpp": {
      "highlightingModeRegex": "^(C\\\\+\\\\+|ISO C\\\\+\\\\+|Objective-C\\\\+\\\\+)$",
      "servers": { "clangd": { "command": ["clangd"], "rootIndicationFileNames": ["compile_commands.json", "CMakeLists.txt"] } }
    },
    "javascript": {
      "highlightingModeRegex": "^JavaScript.*$",
      "servers": { "typescript-language-server": { "command": ["typescript-language-server", "--stdio"] } }
    },
    "typescript": {
      "highlightingModeRegex": "^TypeScript.*$",
      "servers": { "typescript-language-server": { "command": ["typescript-language-server", "--stdio"] } }
    },
    "c-sharp": {
      "highlightingModeRegex": "^C#$",
      "servers": { "omnisharp": { "command": ["$OMNISHARP_CMD", "--languageserver"] } }
    },
    "python": {
      "highlightingModeRegex": "^Python$",
      "servers": { "pylsp": { "command": ["pylsp"] } }
    },
    "go": {
      "highlightingModeRegex": "^Go$",
      "servers": { "gopls": { "command": ["gopls"] } }
    },
    "bash": {
      "highlightingModeRegex": "^Bash$",
      "servers": { "bash-language-server": { "command": ["bash-language-server", "start"] } }
    },
    "css": {
      "highlightingModeRegex": "^CSS.*$",
      "servers": { "vscode-css-language-server": { "command": ["vscode-css-language-server", "--stdio"] } }
    },
    "html": {
      "highlightingModeRegex": "^HTML.*$",
      "servers": { "vscode-html-language-server": { "command": ["vscode-html-language-server", "--stdio"] } }
    }
  }
}
JSON
if [ -f "$AJUSTES_LSP" ] && ! cmp -s "$AJUSTES_LSP" "$AJUSTES_LSP.nuevo"; then
  RESPALDO_LSP="$AJUSTES_LSP.respaldo-$(date +%Y%m%d-%H%M%S)"
  cp "$AJUSTES_LSP" "$RESPALDO_LSP"
  echo "Tu settings.json anterior de Kate quedo respaldado en:"
  echo "  $RESPALDO_LSP"
fi
mv "$AJUSTES_LSP.nuevo" "$AJUSTES_LSP"

# El settings.json solo sirve si el plugin LSP Client esta activo.
# Si katerc ya guarda tu lista de plugins y lspclient no esta en
# ella, se agrega al final sin quitar ninguno. Si no hay lista
# guardada, Kate usa sus plugins por omision y no se toca nada:
# escribir una lista con solo lspclient apagaria los demas.
PLUGINS_KATE="$(kreadconfig6 --file katerc --group MainWindow --key Plugins 2>/dev/null || true)"
if [ -n "$PLUGINS_KATE" ]; then
  case ",$PLUGINS_KATE," in
    *,lspclient,*) ;;
    *) kwriteconfig6 --file katerc --group MainWindow --key Plugins "$PLUGINS_KATE,lspclient" 2>/dev/null || true ;;
  esac
fi

# Comprobacion visible: cada servidor registrado debe existir como
# ejecutable. Si falta alguno, se nombra aqui en vez de descubrirlo
# en Kate como un lenguaje que "no hace nada".
for SERVIDOR in clangd typescript-language-server "$OMNISHARP_CMD" pylsp \
    gopls bash-language-server vscode-css-language-server \
    vscode-html-language-server; do
  if ! command -v "$SERVIDOR" >/dev/null 2>&1; then
    echo "AVISO: falta el ejecutable $SERVIDOR; su lenguaje quedara"
    echo "sin servidor de lenguaje en Kate hasta instalarlo."
  fi
done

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

# --- 2b. Sesion de GitHub (en una maquina nueva puede no existir) ---
# Tambien antes de crear nada: autenticar al final, con el proyecto
# ya creado y compilado, dejaria todo a medias si algo sale mal.
if ! gh auth status >/dev/null 2>&1; then
  echo "GitHub CLI no tiene sesion en esta maquina; autenticando..."
  gh auth login
fi
USUARIO_GH="$(gh api user -q .login)"
echo "Sesion de GitHub: $USUARIO_GH"
# Ojo: que "gh repo view" falle no prueba que el nombre este libre.
# Solo el error "Could not resolve to a Repository" significa que
# ese repositorio no existe. Un fallo de red o de sesion tambien
# devuelve error, y tomarlo por nombre libre dejaba crear y compilar
# todo el proyecto para morir al final en "gh repo create", con el
# nombre ya ocupado en ~/Code. Ante cualquier otro error se aborta
# aqui, antes de crear nada, y se muestra el error tal cual.
while true; do
  if SALIDA_GH="$(gh repo view "$USUARIO_GH/$NOMBRE" --json name 2>&1)"; then
    echo "Ya existe el repositorio $USUARIO_GH/$NOMBRE en GitHub."
    read -r -p "Escribe otro nombre: " NOMBRE
    # El nombre de reemplazo se valida igual que el primero: formato
    # y que no exista ya en ~/Code.
    pedir_nombre_valido
    continue
  fi
  case "$SALIDA_GH" in
    *"Could not resolve to a Repository"*) break ;;
    *)
      echo "No pude comprobar si el nombre $NOMBRE esta libre en GitHub:"
      echo "$SALIDA_GH"
      echo "Abortando antes de crear el proyecto; revisa la red o la"
      echo "sesion de GitHub y vuelve a correr el script."
      exit 1
      ;;
  esac
done
# URI del modulo QML de la aplicacion: un URI no admite guion ni
# guion bajo, aunque el nombre del proyecto si. Se derivan solo
# para el URI; el nombre del proyecto queda tal cual lo elegiste.
NOMBRE_MODULO_QML="$(printf '%s' "$NOMBRE" | tr -d '_-')Modulo"
export NOMBRE_MODULO_QML

# --- 3b. Descargas, antes de crear el proyecto ---
# La licencia GPL-2.0 se baja ahora, a un archivo temporal: si la red
# falla, se aborta sin haber creado nada, y el nombre sigue libre
# para volver a intentarlo. Bajarla despues de compilar dejaba el
# proyecto a medias ante cualquier fallo de red.
echo "Descargando licencia GPL-2.0..."
LICENCIA_TMP="$(mktemp)"
trap 'rm -f "$LICENCIA_TMP"' EXIT
if ! curl -fsSL --connect-timeout 10 --max-time 30 https://www.gnu.org/licenses/old-licenses/gpl-2.0.txt -o "$LICENCIA_TMP" \
  && ! curl -fsSL --connect-timeout 10 --max-time 30 https://raw.githubusercontent.com/github/choosealicense.com/gh-pages/_licenses/gpl-2.0.txt -o "$LICENCIA_TMP"; then
  echo "No pude descargar la licencia GPL-2.0. Abortando antes de"
  echo "crear el proyecto; revisa la red y vuelve a correr el script."
  exit 1
fi
# Catch23 se baja de GitHub al configurar con CMake. Se comprueba
# ahora que ese repositorio responde, con limite de tiempo, por la
# misma razon: no crear el proyecto si la descarga va a fallar.
if [ "$MARCO" = "23" ]; then
  echo "Comprobando que el repositorio de Catch23 responde..."
  if ! timeout 20 git ls-remote https://github.com/philsquared/Catch23.git HEAD >/dev/null 2>&1; then
    echo "No responde el repositorio de Catch23. Abortando antes de"
    echo "crear el proyecto; revisa la red o elige Catch2 estable."
    exit 1
  fi
fi

mkdir -p "$DIR/src/saludo"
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

# Codigo simple tambien en CMake: la raiz solo reune modulos.
# Cada modulo es autocontenible: su carpeta declara su libreria,
# su prueba y sus componentes QML en su propio CMakeLists.txt.
enable_testing()
include(CTest)
BLOQUE_QT_CMAKE
add_subdirectory(src/saludo)

BLOQUE_APP_CMAKE
EOF
sed -i "s/NOMBRE_PROYECTO/$NOMBRE/g" CMakeLists.txt
if [ "$ENTORNO" = "qtcreator" ] || [ "$ENTORNO" = "kirigami" ]; then
  python3 - <<'PYEOF'
from pathlib import Path
import os
p = Path("CMakeLists.txt"); s = p.read_text(); nombre = os.environ.get("NOMBRE", "app")
modulo = os.environ.get("NOMBRE_MODULO_QML", nombre + "Modulo")
bloque = f"""# Aplicacion QML para Qt Creator: Main.qml es el shell donde se
# agregan los componentes QML de los modulos.
qt_add_executable({nombre} src/main.cpp)
qt_add_qml_module({nombre} URI {modulo} VERSION 1.0 QML_FILES qml/Main.qml)
target_link_libraries({nombre} PRIVATE saludo saludoQmlplugin Qt6::Quick)"""
# find_package y qt_standard_project_setup van ANTES de
# add_subdirectory(src/saludo): el modulo usa qt_add_qml_module,
# comando que define el componente Qml de Qt6; si Qt se busca
# despues, CMake no conoce el comando al procesar el modulo.
bloque_qt = """find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick)
qt_standard_project_setup(REQUIRES 6.5)"""
s = s.replace("BLOQUE_QT_CMAKE", bloque_qt)
p.write_text(s.replace("BLOQUE_APP_CMAKE", bloque))
PYEOF
else
  python3 - <<'PYEOF'
from pathlib import Path
import os
p = Path("CMakeLists.txt"); s = p.read_text(); nombre = os.environ.get("NOMBRE", "app")
bloque = f"""add_executable({nombre} src/main.cpp)
target_link_libraries({nombre} PRIVATE saludo)"""
s = s.replace("BLOQUE_QT_CMAKE\n", "")
p.write_text(s.replace("BLOQUE_APP_CMAKE", bloque))
PYEOF
fi
cat > src/saludo/CMakeLists.txt <<'EOF'
# Modulo saludo: autocontenible. Declara su libreria, su prueba
# y, si hay entorno grafico, su componente QML.
add_library(saludo saludo.cpp saludo.h)
target_include_directories(saludo PUBLIC ${CMAKE_SOURCE_DIR}/src)

add_executable(saludo_pruebas saludo_test.cpp ../main_pruebas.cpp)
BLOQUE_MARCO_CMAKE
add_test(NAME saludo COMMAND saludo_pruebas)

BLOQUE_QML_MODULO
EOF

if [ "$MARCO" = "23" ]; then
  python3 - <<'PYEOF'
from pathlib import Path
p = Path("src/saludo/CMakeLists.txt"); s = p.read_text()
bloque = """# Catch23 (prelanzamiento, para C++23): se baja de GitHub al configurar.
# El commit va fijado, no "main": Catch23 aun no tiene versiones y su
# interfaz cambia; con main flotante, un proyecto recien creado podia
# dejar de compilar de un dia para otro sin tocar tu codigo. Este es
# el commit contra el que se escribio src/main_pruebas.cpp
# (2026-12-30); actualizalo a mano cuando quieras, probando despues.
include(FetchContent)
FetchContent_Declare(Catch23 GIT_REPOSITORY https://github.com/philsquared/Catch23.git GIT_TAG 062802f6a6e7d9e7646e34f654c60a7747de7fc2)
FetchContent_MakeAvailable(Catch23)
target_link_libraries(saludo_pruebas PRIVATE saludo Catch23 Catchkit)"""
p.write_text(s.replace("BLOQUE_MARCO_CMAKE", bloque))
PYEOF
else
  python3 - <<'PYEOF'
from pathlib import Path
p = Path("src/saludo/CMakeLists.txt"); s = p.read_text()
bloque = """# Catch2 3, el marco estable, del paquete de Arch.
find_package(Catch2 3 REQUIRED)
target_link_libraries(saludo_pruebas PRIVATE saludo Catch2::Catch2WithMain)"""
p.write_text(s.replace("BLOQUE_MARCO_CMAKE", bloque))
PYEOF
fi

if [ "$ENTORNO" = "qtcreator" ] || [ "$ENTORNO" = "kirigami" ]; then
  python3 - <<'PYEOF'
from pathlib import Path
p = Path("src/saludo/CMakeLists.txt"); s = p.read_text()
bloque = """# Componente QML del modulo, dentro de su carpeta. STATIC para
# enlazarlo al ejecutable (via saludoQmlplugin): asi el motor QML
# encuentra el modulo Saludo dentro del binario, sin rutas de
# importacion que configurar en cada maquina.
qt_add_qml_module(saludoQml STATIC URI Saludo VERSION 1.0 QML_FILES qml/Saludo.qml)
target_link_libraries(saludoQml PRIVATE Qt6::Quick)"""
p.write_text(s.replace("BLOQUE_QML_MODULO", bloque))
PYEOF
else
  sed -i '/BLOQUE_QML_MODULO/d' src/saludo/CMakeLists.txt
fi

cat > src/saludo/saludo.h <<'EOF' 
#pragma once
#include <string>

// Contrato: devuelve el saludo clasico, sin salto de linea.
std::string saludo();
EOF

cat > src/saludo/saludo.cpp <<'EOF'
#include "saludo/saludo.h"

std::string saludo() { return "Hola, mundo"; }
EOF

if [ "$ENTORNO" = "qtcreator" ] || [ "$ENTORNO" = "kirigami" ]; then
mkdir -p qml src/saludo/qml
cat > src/saludo/qml/Saludo.qml <<'EOF'
import QtQuick
import QtQuick.Controls

// Componente QML del modulo saludo. Su interfaz es explicita:
// quien lo usa le pasa el texto; no depende de ninguna propiedad
// invisible que otro archivo tenga que haber creado antes.
Label {
    required property string texto
    text: texto
    font.pixelSize: 32
}
EOF
cat > src/main.cpp <<'EOF'
#include "saludo/saludo.h"
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QtQml/QQmlExtensionPlugin>

// Referencia al plugin estatico del modulo saludo: sin ella el
// enlazador lo descarta y "import Saludo" falla al correr.
Q_IMPORT_QML_PLUGIN(SaludoPlugin)

int main(int argc, char* argv[]) {
    QGuiApplication app(argc, argv);
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty("saludoTexto", QString::fromStdString(saludo()));
    engine.loadFromModule("NOMBRE_MODULO", "Main");
    if (engine.rootObjects().isEmpty()) return 1;
    return app.exec();
}
EOF
sed -i "s/NOMBRE_MODULO/$NOMBRE_MODULO_QML/g" src/main.cpp
if [ "$ENTORNO" = "kirigami" ]; then
cat > qml/Main.qml <<'EOF'
import QtQuick
import QtQuick.Controls
import Saludo
import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    visible: true
    width: 480
    height: 320
    title: "Hola mundo"
    pageStack.initialPage: Kirigami.Page {
        title: "Inicio"
        // Shell: aqui agregas componentes QML de tus modulos,
        // pasandoles sus datos por su interfaz declarada.
        Saludo { texto: saludoTexto; anchors.centerIn: parent }
    }
}
EOF
else
cat > qml/Main.qml <<'EOF'
import QtQuick
import QtQuick.Controls
import Saludo

ApplicationWindow {
    visible: true
    width: 480
    height: 320
    title: "Hola mundo"
    // Shell: aqui agregas componentes QML de tus modulos,
    // pasandoles sus datos por su interfaz declarada.
    Saludo { texto: saludoTexto; anchors.centerIn: parent }
}
EOF
fi
else
cat > src/main.cpp <<'EOF'
#include "saludo/saludo.h"
#include <iostream>

int main() { std::cout << saludo() << '\n'; }
EOF
fi

if [ "$MARCO" = "23" ]; then
cat > src/main_pruebas.cpp <<'EOF'
// Catch23 todavia no trae main listo: este sigue el de su propio
// repo, con una correccion necesaria para TDD. En el original,
// run_tests no devuelve nada y los totales del reportero son
// privados, asi que el programa terminaba siempre con codigo 0:
// una prueba en rojo se veia en el texto, pero ctest la daba por
// pasada. Aqui el reportero cuenta los fallos al cerrar cada
// prueba y main devuelve 1 si hubo alguno: el rojo tambien vive
// en el codigo de salida, que es lo que ctest y Kate miran.
#include "catch23/main.h"
#include "catch23/console_reporter.h"
#include "catch23/runner.h"
#include "catch23/config.h"
#include "catch23/command_line.h"

struct ReporteroConCodigoDeSalida : CatchKit::ConsoleReporter {
    using CatchKit::ConsoleReporter::ConsoleReporter;
    int fallos = 0;
    void on_test_end(CatchKit::TestInfo const& test_info,
                     CatchKit::Counters const& assertions) override {
        fallos += assertions.failed;
        CatchKit::ConsoleReporter::on_test_end(test_info, assertions);
    }
};

int main(int argc, char** argv) {
    using namespace CatchKit;
    auto maybe_config = parse_config(argc, argv);
    if (!maybe_config) return maybe_config.error();
    auto const& config = *maybe_config;
    auto reporter = ReporteroConCodigoDeSalida(config.show_successful_tests ? ReportOn::AllResults : ReportOn::FailingTests);
    TestRunner runner(reporter, config);
    runner.run_tests(get_test_registry());
    return reporter.fallos == 0 ? 0 : 1;
}
EOF
cat > src/saludo/saludo_test.cpp <<'EOF'
#include "catch23/meta_test.h"
#include "saludo/saludo.h"

TEST("El saludo inicial es hola mundo") {
    REQUIRE(saludo() == "Hola, mundo");
}
EOF
else
cat > src/main_pruebas.cpp <<'EOF'
// Catch2 trae su propio main (Catch2WithMain); este archivo va vacio.
EOF
cat > src/saludo/saludo_test.cpp <<'EOF'
#include <catch2/catch_test_macros.hpp>
#include "saludo/saludo.h"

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
- **$NOMBRE_MARCO**: la libreria de pruebas. Cada prueba vive junto al modulo que prueba, en su misma carpeta, y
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
cmake --build build -j2
ctest --test-dir build --output-on-failure
./build/$NOMBRE
\`\`\`
- \`cmake --build build -j2\` compila solo lo que cambio, con dos
  trabajos: en la Dell, compilar en todos los nucleos la congela.
- \`ctest\` corre las pruebas; \`--output-on-failure\` muestra el
  detalle solo cuando una prueba falla. Si una prueba falla, ctest
  termina con codigo distinto de cero: el rojo no es solo texto.
- El ultimo comando ejecuta el programa.

El mismo ciclo diario en un solo comando (compila y, solo si compila
bien, corre las pruebas):
\`\`\`sh
cmake --build build -j2 && ctest --test-dir build --output-on-failure
\`\`\`

## Cobertura (cuando quieras medirla)
En una carpeta aparte, para no mezclarla con el ciclo diario:
\`\`\`sh
cmake -S . -B build-cobertura -G Ninja -DCOBERTURA=ON
cmake --build build-cobertura -j2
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
                    "build_cmd": "cmake -S . -B build -G Ninja && cmake --build build -j2",
                    "name": "Compilar",
                    "run_cmd": "./build/$NOMBRE"
                },
                {
                    "build_cmd": "cmake --build build -j2 && ctest --test-dir build --output-on-failure",
                    "name": "Pruebas",
                    "run_cmd": "ctest --test-dir build --output-on-failure"
                },
                {
                    "build_cmd": "cmake --build build -j2",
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
# -j2: en la Dell, compilar en todos los nucleos satura la maquina
# hasta congelar el puntero; con dos trabajos respira y termina.
cmake --build build -j2
ctest --test-dir build --output-on-failure
if [ "$ENTORNO" = "qtcreator" ] || [ "$ENTORNO" = "kirigami" ]; then
  QT_QPA_PLATFORM=offscreen timeout 3 ./build/"$NOMBRE" || [ $? -eq 124 ]
  echo "Aplicacion QML lista: abrela en Qt Creator con CMakeLists.txt"
else
  ./build/"$NOMBRE"
fi

# Licencia GPL-2.0 unicamente: el texto oficial, descargado antes
# de crear el proyecto, va en LICENSE y entra en el primer commit,
# para que el repo nazca licenciado.
cp "$LICENCIA_TMP" LICENSE

# --- Log de comandos equivalentes ---
# Se deja un log con los comandos que habriamos ejecutado a mano en
# la consola para lograr lo mismo, y que hace cada uno. Se crea
# ANTES del primer commit: asi entra en el repositorio y en el
# primer push, y el proyecto no nace con un archivo sin registrar
# que deje la copia sucia frente a GitHub.
LOG="$DIR/log-comandos.txt"
# El log nombra los paquetes y archivos de la opcion elegida, no
# los de otra: es el registro de lo que este proyecto recibio.
ARCHIVOS_QML=""
NOTA_CATCH23=""
if [ "$MARCO" = "23" ]; then
  NOTA_CATCH23=" Catch23 va fijado a un commit concreto en src/saludo/CMakeLists.txt, no a main, y src/main_pruebas.cpp devuelve 1 si una prueba falla, para que ctest no de por pasado un rojo."
fi
COMANDO_EJECUTAR="./build/$NOMBRE"
if [ "$ENTORNO" = "qtcreator" ] || [ "$ENTORNO" = "kirigami" ]; then
  ARCHIVOS_QML="qml/Main.qml, src/saludo/qml/Saludo.qml, "
  COMANDO_EJECUTAR="QT_QPA_PLATFORM=offscreen timeout 3 ./build/$NOMBRE"
fi
cat > "$LOG" <<EOF
Log de comandos equivalentes a tdd-crear-proyecto.sh ($NOMBRE)

1. sudo pacman -Syu --needed ${PAQUETES[*]}
   Instala o verifica el entorno TDD en Arch, sin reinstalar lo que ya esta.
   Incluye los servidores de lenguaje de Kate y los embellecedores.
2. yay -S --needed omnisharp-roslyn   (si hay yay; si no, se avisa)
   El servidor de C# no esta en los repos oficiales: va por AUR.
3. Crear ~/.local/share/org.kde.syntax-highlighting/syntax/comments.xml
   Sobrescribe la definicion Comments que todos los lenguajes incluyen:
   REQUISITO en rojo, NOTA en gris y DIALOGO en verde, en todo lenguaje.
4. kwriteconfig6 --file katerc --group "KTextEditor Renderer" --key "Color Theme" "Breeze Dark"
   Tema nocturno de Kate con colores de alto contraste.
5. Crear ~/.config/kate/lspclient/settings.json
   Registra cada servidor de lenguaje en Kate, en el formato nuevo
   (highlightingModeRegex y subobjeto servers por lenguaje), con el
   ejecutable de OmniSharp que exista (omnisharp u OmniSharp), y se
   comprueba que cada ejecutable exista, avisando si falta alguno.
   Si ya habia un settings.json distinto, el anterior queda como
   settings.json.respaldo-<fecha>, no se pierde. Y si Kate esta
   abierta, el script avisa al principio: al salir, Kate escribe su
   configuracion y puede pisar el tema y los plugins configurados.
   Si katerc ya guarda una lista de plugins sin lspclient, se le
   agrega lspclient sin quitar ninguno; sin lista guardada no se
   toca, para no apagar los plugins por omision de Kate.
6. gh auth status   (y gh auth login si no hay sesion)
   Comprueba la sesion de GitHub antes de crear nada; tambien se
   comprueba que el nombre este libre en GitHub y se descarga la
   licencia GPL-2.0, para no dejar un proyecto a medias si algo falla.
   Solo el error "Could not resolve to a Repository" cuenta como
   nombre libre; un fallo de red aborta antes de crear el proyecto.
7. mkdir -p ~/Code/$NOMBRE/src/saludo
   Crea el proyecto en Code; cada modulo lleva su prueba en su carpeta.
8. Crear CMakeLists.txt, src/saludo/CMakeLists.txt, src/saludo/saludo.h,
   src/saludo/saludo.cpp, src/saludo/saludo_test.cpp, src/main.cpp,
   src/main_pruebas.cpp, ${ARCHIVOS_QML}.gitignore, README.md, .kateproject,
   .kateproject.build, LICENSE y log-comandos.txt
   El hola mundo, su prueba $NOMBRE_MARCO, la documentacion, Kate,
   la licencia GPL-2.0 y este log.$NOTA_CATCH23
9. cmake -S . -B build -G Ninja
   Configura el proyecto: fuentes aqui, compilacion en build/, Ninja.
10. cmake --build build -j2
   Compila solo lo que cambio, con dos trabajos para no saturar la Dell.
11. ctest --test-dir build --output-on-failure
   Corre las pruebas y muestra el detalle solo si alguna falla.
12. $COMANDO_EJECUTAR
   Ejecuta el programa (en q/k, sin ventana y con limite de 3 s,
   solo para comprobar que la aplicacion QML arranca).
13. git init -b main && git add -A && git commit -m "Hola mundo con su prueba (C++23, $NOMBRE_MARCO)"
   Crea el repositorio local con el primer commit.
14. gh repo create $NOMBRE $BANDERA --source=. --push
   Crea el repositorio en GitHub y hace el primer push. Si este paso
   falla, el proyecto y su primer commit ya existen: se repite solo
   este comando desde la carpeta del proyecto, no todo el script.
EOF

# --- 6. Git local ---
git init -b main >/dev/null
git add -A
git commit -m "Hola mundo con su prueba (C++23, $NOMBRE_MARCO)" >/dev/null
echo "Repositorio local creado en $DIR"

# --- 7. Repositorio en GitHub y primer push ---
# El script lo gestiona: al terminar, el repo existe en GitHub y el
# primer push esta hecho. La sesion y que el nombre estuviera libre
# ya se comprobaron al principio, antes de crear el proyecto.
if ! gh repo create "$NOMBRE" "$BANDERA" --source=. --push; then
  echo "El proyecto quedo creado, compilado y con su primer commit en"
  echo "$DIR, pero no se pudo crear el repositorio en GitHub o hacer"
  echo "el primer push. No vuelvas a correr el script con este nombre:"
  echo "cuando la red o la sesion se arreglen, repite solo este paso:"
  echo "  cd $DIR"
  echo "  gh repo create $NOMBRE $BANDERA --source=. --push"
  echo "Si te dice que el repositorio ya existe, el push es lo que"
  echo "falta: git push -u origin main"
  exit 1
fi
echo "Repositorio en GitHub listo y primer push hecho:"
gh repo view "$USUARIO_GH/$NOMBRE" --json url -q .url

cat <<EOF

Listo: el proyecto compila, la prueba pasa y ya esta en GitHub.
Ciclo TDD diario (ya configurado, compilar y probar):
  cmake --build build -j2
  ctest --test-dir build --output-on-failure
El mismo ciclo en un solo comando:
  cmake --build build -j2 && ctest --test-dir build --output-on-failure
El README del proyecto explica que hace cada cosa, paso a paso.
EOF
echo "Log de comandos equivalentes: $LOG"
