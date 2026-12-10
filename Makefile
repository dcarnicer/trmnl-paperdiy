# Build helpers for the PaperDIY port.
#
# The pioarduino platform pins exact toolchain/framework packages. Keeping them
# in a separate core directory stops other PlatformIO projects (which share
# ~/.platformio) from replacing them with a different version. There is one
# core per pinned platform release under ~/.platformio-cores (see
# scripts/pio_core_dir.py), chosen from the platform of $(ENV) and shared by
# every clone and worktree, so a toolchain is downloaded once per release.
# Environments with custom_sdkconfig would keep ./.platformio-core. Builds
# write inside the core, so the targets that build go through
# scripts/pio_lock.py: a second build on the same core waits for the first.
PIO       ?= $(if $(wildcard $(CURDIR)/.platformio-venv/bin/pio),$(CURDIR)/.platformio-venv/bin/pio,pio)
PYTHON    ?= python3.14
ENV       ?= TRMNL_X_PAPERDIY
# CORE_DIR=/path or an exported PLATFORMIO_CORE_DIR overrides the choice. It is
# resolved only by the targets that run pio.
CORE_DIR  ?= $(or $(PLATFORMIO_CORE_DIR),$(shell python3 "$(CURDIR)/scripts/pio_core_dir.py" --pio "$(PIO)" "$(ENV)"))
PIO_CORE   = $(or $(strip $(CORE_DIR)),$(error Cannot choose the PlatformIO core for ENV=$(ENV) (see the message above); set CORE_DIR=/path))
VENV      ?= $(CURDIR)/.platformio-venv
PORT      ?=

PIO_LOCK = PLATFORMIO_CORE_DIR="$(PIO_CORE)" python3 "$(CURDIR)/scripts/pio_lock.py"
PIO_RUN = $(PIO_LOCK) $(PIO) run -e $(ENV)
PORT_ARG = $(if $(PORT),--port "$(PORT)",)

.PHONY: venv build test check-updates flash-app flash-dev remote smoke factory monitor clean core-dir

# PlatformIO Core 6.2.0 moves SCons to 4.11.1 and fights pioarduino's 4.8.1
# package; 6.1.19 is the version the release workflow uses.
venv:
	$(PYTHON) -m venv "$(VENV)"
	"$(VENV)/bin/python" -m pip install --quiet "platformio==6.1.19"
	"$(VENV)/bin/pio" --version

build:
	$(PIO_RUN)

test:
	$(PIO_LOCK) $(PIO) test -e native
	python3 -m unittest discover -s scripts/tests

# Read-only report of upstream, M5Stack, bitbank2 and PlatformIO updates.
check-updates:
	python3 scripts/paperdiy/check_upstreams.py

# App-only update: keeps NVS (Wi-Fi, API URL), LittleFS and M5Launcher.
flash-app: build
	PLATFORMIO_CORE_DIR="$(PIO_CORE)" python3 scripts/paperdiy/flash_app.py \
		--app "$(CURDIR)/.pio/build/$(ENV)/firmware.bin" $(PORT_ARG)

# The dev build with the serial remote and USB logging, app only like flash-app.
# Never leave it on a board you do not control (docs/paperdiy-dev.md).
flash-dev:
	$(MAKE) flash-app ENV=TRMNL_X_PAPERDIY_dev PORT="$(PORT)"

# Steps for the dev remote: make remote STEPS="status shot:home" (docs/paperdiy-dev.md)
remote:
	python3 scripts/paperdiy/remote.py $(PORT_ARG) $(STEPS)

# Hardware smoke test over USB, on the dev build: make smoke PORT=... [SMOKE_ARGS=--errors]
smoke:
	python3 scripts/paperdiy/smoke.py $(PORT_ARG) $(SMOKE_ARGS)

# First install or recovery: bootloader + partition table + app at 0x0.
factory: build
	@test -n "$(PORT)" || (echo "Usage: make factory PORT=/dev/cu.usbmodemXXXX" && exit 1)
	PLATFORMIO_CORE_DIR="$(PIO_CORE)" $(PIO) pkg exec -- esptool --chip esp32s3 --port "$(PORT)" --baud 921600 \
		write_flash 0x0 "$(CURDIR)/.pio/build/$(ENV)/trmnl-paperdiy-factory.bin"

monitor:
	PLATFORMIO_CORE_DIR="$(PIO_CORE)" $(PIO) device monitor -e $(ENV)

clean:
	$(PIO_RUN) -t clean

# Print the PlatformIO core this checkout builds with (used by scripts).
core-dir:
	@echo "$(PIO_CORE)"
