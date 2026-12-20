SHELL := /usr/bin/env bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := help

MODE ?= release
IMAGE_NAME ?= syndwars-godot-builder:4.6.3
PODMAN ?= podman
BINARY := dist/syndwars-godot.x86_64
SMOKE_XDG_DIR ?= /tmp/syndwars-godot-smoke
ARGS ?=

.PHONY: help toolchain ensure-toolchain build release debug gdext run smoke check test-cpp test-headless test shell clean rebuild

help: ## Show available targets and variables
	@echo "Usage: make <target> [MODE=release|debug] [ARGS='...']"
	@echo ""
	@echo "Targets:"
	@awk 'BEGIN {FS = ":.*## "} /^[a-zA-Z0-9_.-]+:.*## / {printf "  %-14s %s\n", $$1, $$2}' $(MAKEFILE_LIST)
	@echo ""
	@echo "Variables:"
	@echo "  MODE=$(MODE)"
	@echo "  IMAGE_NAME=$(IMAGE_NAME)"
	@echo "  SMOKE_XDG_DIR=$(SMOKE_XDG_DIR)"
	@echo "  ARGS=$(ARGS)"

toolchain: ## Build or rebuild the Podman builder image
	./scripts/build-toolchain.sh

ensure-toolchain:
	@if ! $(PODMAN) image exists "$(IMAGE_NAME)"; then \
		echo "Builder image $(IMAGE_NAME) not found; building toolchain..."; \
		./scripts/build-toolchain.sh; \
	fi

build: ensure-toolchain ## Build GDExtension and export Linux binary (MODE=release|debug)
	./scripts/build.sh "$(MODE)"

release: ## Build and export release binary
	$(MAKE) --no-print-directory build MODE=release

debug: ## Build and export debug binary
	$(MAKE) --no-print-directory build MODE=debug

gdext: ensure-toolchain ## Build only the C++ GDExtension inside the container
	$(PODMAN) run --rm \
		--userns=keep-id \
		-v "$(CURDIR):/workspace" \
		-w /workspace/gdext \
		"$(IMAGE_NAME)" \
		bash -c 'scons target=template_$(MODE) -j"$$(nproc)"'

run: ## Run exported binary on host (builds first if missing)
	@if [ ! -x "$(BINARY)" ]; then \
		$(MAKE) --no-print-directory build; \
	fi
	./$(BINARY) $(ARGS)

smoke: ## Run headless smoke test on host (builds first if missing)
	@if [ ! -x "$(BINARY)" ]; then \
		$(MAKE) --no-print-directory build; \
	fi
	@mkdir -p "$(SMOKE_XDG_DIR)"
	XDG_DATA_HOME="$(SMOKE_XDG_DIR)" XDG_CONFIG_HOME="$(SMOKE_XDG_DIR)" \
		./$(BINARY) --headless --quit-after 3 $(ARGS)

check: ## Verify shared library deps (ldd) and run headless smoke test
	@if [ ! -x "$(BINARY)" ]; then \
		$(MAKE) --no-print-directory build; \
	fi
	@ldd_out="$$(ldd "$(BINARY)" dist/*.so)"; \
	if printf '%s\n' "$$ldd_out" | grep -q "not found"; then \
		printf '%s\n' "$$ldd_out" | grep "not found" >&2; \
		exit 1; \
	fi
	@echo "ldd check OK: all shared libraries resolved."
	@$(MAKE) --no-print-directory smoke

test-cpp: ensure-toolchain ## Build and run standalone C++ parser unit tests in container
	$(PODMAN) run --rm \
		--userns=keep-id \
		-v "$(CURDIR):/workspace" \
		-w /workspace/gdext \
		"$(IMAGE_NAME)" \
		bash -c 'mkdir -p build && g++ -std=c++17 -Wall -Wextra -Isrc tests/test_parsers.cpp src/mad_parser.cpp src/primveh_parser.cpp src/level_parser.cpp src/conf_parser.cpp src/map_blueprint.cpp -o build/test_parsers && ./build/test_parsers /workspace/assets'

test-headless: ## Run Godot headless Phase 1 parser assertion tests on host
	@if [ ! -x "$(BINARY)" ]; then \
		$(MAKE) --no-print-directory build; \
	fi
	@mkdir -p "$(SMOKE_XDG_DIR)"
	XDG_DATA_HOME="$(SMOKE_XDG_DIR)" XDG_CONFIG_HOME="$(SMOKE_XDG_DIR)" \
		./$(BINARY) --headless --test-phase1 $(ARGS)

test: test-cpp test-headless ## Run C++ unit tests and Godot headless parser tests

shell: ensure-toolchain ## Open interactive bash shell inside the builder container
	$(PODMAN) run --rm -it \
		--userns=keep-id \
		-v "$(CURDIR):/workspace" \
		-w /workspace \
		"$(IMAGE_NAME)" \
		bash

clean: ## Remove generated build artifacts (dist, gdext/build, project/.godot, .so)
	rm -rf dist gdext/build gdext/.sconsign.dblite project/.godot project/bin/*.so

rebuild: clean build ## Clean all build artifacts and run a full build
