# syndwars-godot

Ремейк **Syndicate Wars** на **Godot 4.3** (**GDScript + C++ GDExtension**) с полностью контейнерной сборкой и запуском на хосте.

## Документация

- [План проекта и этапы Vertical Slice](docs/PLAN.md)
- [Трекер задач по этапам](docs/TASKS.md)
- [Архитектура и контейнерная сборка](docs/ARCHITECTURE.md)

## Быстрый старт (только Podman и Make на хосте)

Список всех целей и текущих переменных:

```bash
make help
```

1. Собрать контейнер со всеми зависимостями (Godot 4.3, export templates, `godot-cpp`, компилятор C++):

```bash
make toolchain
```

2. Собрать C++ GDExtension и экспортировать бинарник для хоста (образ тулчейна соберётся автоматически, если отсутствует):

```bash
make build        # release (по умолчанию)
make debug        # debug-сборка (или make build MODE=debug)
```

3. Проверить зависимости, тесты и запустить на хосте:

```bash
make test         # C++ unit-тесты парсеров + Godot headless-тесты (--test-phase1)
make check        # ldd + headless smoke-test
make smoke        # только headless smoke-test (--headless --quit-after 3)
make run          # запуск бинарника на хосте
make clean        # очистка dist/, gdext/build/, project/.godot/ и .so
```

Под капотом `Makefile` вызывает `./scripts/build-toolchain.sh` и `./scripts/build.sh`.
