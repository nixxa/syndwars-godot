# Архитектура `syndwars-godot`

## 1. Структура каталогов

```text
syndwars-godot/
├── docs/                      # План (PLAN.md), трекер задач (TASKS.md), архитектура
├── container/                 # Dockerfile с Godot 4.3-stable, export templates и godot-cpp
├── scripts/                   # Скрипты сборки тулчейна, C++ расширения и экспорта бинарника
│   ├── build-toolchain.sh     # Сборка образа syndwars-godot-builder:4.3 на хосте через podman
│   ├── build.sh               # Запуск контейнерной сборки (podman run --userns=keep-id)
│   └── container-build.sh     # Сборка внутри контейнера: SCons (gdext) + Godot headless export
├── gdext/                     # C++ GDExtension (парсеры форматов, тяжелая математика, ядро)
│   ├── SConstruct
│   └── src/
│       ├── register_types.*   # Точка входа syndwars_gdext_init
│       └── sw_core.*          # Базовый класс SWCore (прототипы парсеров и связка с Godot)
├── project/                   # Godot 4 проект (GDScript, сцены, шейдеры, UI)
│   ├── project.godot
│   ├── export_presets.cfg     # Пресет "Linux" -> ../dist/syndwars-godot.x86_64
│   ├── bin/                   # syndwars.gdextension + собранные .so (в .gitignore)
│   ├── scenes/
│   └── scripts/
├── assets/                    # ВНЕ project/, чтобы Godot не импортировал тысячи сырых PNG
│   ├── gfx/                   # Скопировано из syndwarsfx-gfx (PNG спрайты, .ani, палитры)
│   └── levels/                # Скопировано из syndwarsfx-levels (MAPS/*.MAD, LEVELS/*.DAT)
└── dist/                      # Выходные артефакты для запуска на хосте (в .gitignore)
```

---

## 2. Разделение GDScript и C++ (GDExtension)

Действует строгое разделение границ ответственности:

| Слой | Язык | Ответственность |
|---|---|---|
| **Парсеры бинарных форматов и генерация данных** | **C++** (`gdext/`) | Только чтение бинарных форматов (`.MAD`, `.DAT`, `.OBJ`, `.PAL`, `tex*.dat`, `.ani`) и тяжёлая генерация данных/буферов вершин для `ArrayMesh`. Все парсеры пишутся через безопасный буферный reader с обязательной проверкой границ (без небезопасных raw-pointer кастов) и покрываются автотестами. |
| **Игровая логика Vertical Slice, сцены, визуал, UI** | **GDScript** (`project/`) | Вся геймплейная логика Vertical Slice (отряд, оружие, AI, цели миссии, транспорт), управление сценами, камера, шейдеры и освещение, `NavigationAgent3D`, `VisualRig`, HUD/радар. |

---

## 3. Контейнерная сборка и запуск на хосте

### Почему это работает без зависимостей на хосте
- Базовый образ контейнера — `debian:bookworm` (`x86_64`, `glibc 2.36`), что обеспечивает обратную ABI-совместимость со свежими Linux-дистрибутивами на хосте (например, Arch Linux с `glibc 2.44+`).
- Внутри контейнера предкомпилированы статические библиотеки `godot-cpp` для `template_debug` и `template_release`, а export templates установлены в общий путь `/opt/godot-xdg/godot/export_templates/4.3.stable` (`XDG_DATA_HOME=/opt/godot-xdg`).
- `scripts/build.sh` запускает контейнер с `--userns=keep-id`, монтируя корень репозитория в `/workspace`, поэтому все артефакты в `project/bin/` и `dist/` принадлежат текущему пользователю хоста.

### Поток сборки (`./scripts/build.sh [release|debug]`)
1. `scons` в `/workspace/gdext` компилирует `libsyndwars_gdext.linux.template_<mode>.x86_64.so` в `/workspace/project/bin/`.
2. `godot --headless --path /workspace/project --import` обновляет кэш и проверяет `.gdextension`.
3. `godot --headless --path /workspace/project --export-<mode> "Linux" /workspace/dist/syndwars-godot.x86_64` собирает исполняемый файл, `.pck` и копирует нужную `.so` в `dist/`.
4. На хосте запускается `./dist/syndwars-godot.x86_64`.

### Поиск внешних ассетов в рантайме
- Локальные ассеты репозитория (`assets/levels`, `assets/gfx`) и опциональная папка оригинальной игры (например, `~/games/syndwarsfx`) передаются путями или через конфигурацию. На этапе Phase 0 проверяется относительный и абсолютный доступ к `assets/levels/MAPS/MAP001.MAD`.
