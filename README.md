# syndwars-godot

Ремейк **Syndicate Wars** на **Godot 4.3** (**GDScript + C++ GDExtension**) с полностью контейнерной сборкой и запуском на хосте.

## Документация

- [План проекта и этапы Vertical Slice](docs/PLAN.md)
- [Трекер задач по этапам](docs/TASKS.md)
- [Архитектура и контейнерная сборка](docs/ARCHITECTURE.md)

## Быстрый старт (только Podman на хосте)

1. Собрать контейнер со всеми зависимостями (Godot 4.3, export templates, `godot-cpp`, компилятор C++):

```bash
./scripts/build-toolchain.sh
```

2. Собрать C++ GDExtension и экспортировать бинарник для хоста:

```bash
./scripts/build.sh release
```

3. Запустить на хосте:

```bash
./dist/syndwars-godot.x86_64
# или headless smoke-test:
./dist/syndwars-godot.x86_64 --headless --quit-after 3
```
