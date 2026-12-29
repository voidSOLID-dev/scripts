# scripts

Scripts personales de Roberto, cada uno en el nivel superior.
Solo cuando un script depende de otros archivos se le crea su carpeta.
Cada script documenta con comentarios, dentro de el, lo que hace.

- `tdd-crear-proyecto.sh` — configura el entorno TDD C++23 en Arch
  Linux (idempotente), pide el nombre de un proyecto nuevo, lo crea en
  `~/Code/<nombre>` con hola mundo y su prueba Catch2, compila, corre
  la prueba y guia para subirlo a GitHub.
- `qtcreator-entorno.sh` — instala o repara el entorno de Qt Creator
  en Arch Linux sin hacer ruido: primero muestra si ya esta instalado,
  lista dependencias y configuracion con lo que hay y lo que falta, y
  pregunta antes de instalar o reinstalar. Incluye la documentacion
  integrada (`qt6-doc`) y los ejemplos (`qt6-examples`). Con
  `--revisar` solo revisa.
