# PaperDIY maintenance

This repo is the community port of the TRMNL firmware to the M5Stack PaperDIY
(K159). Only changes that reach the PaperDIY path matter: `PARALLEL_EPD`,
FastEPD, the ED047TC1 panel, the M5PM1, the portal and image decoding.

## Trigger: dependency and upstream updates

When the user asks to update dependencies, pull upstream news, review M5Stack
components or check FastEPD/decoder/platform updates — for example
"actualizar dependencias", "bajar novedades de upstream", "componentes de M5",
"repos oficiales", "OTA" or "nuevas versiones" — run:

```bash
make check-updates
```

The target runs `scripts/paperdiy/check_upstreams.py` and prints a read-only
report. Do not bump anything from the report without checking the relevant
source first, and do not turn the trigger into an automatic update: the report
is a starting point, not a merge.

## What to look at

| Source | Why it matters | Where |
|---|---|---|
| `usetrmnl/trmnl-firmware` | Upstream firmware. Merge only commits that affect the PaperDIY path; skip unrelated board changes. | `upstream/main`, `docs/paperdiy.md` |
| `m5stack/M5PM1` | PM1 register map, timer, LVP and shutdown. | `src/paperdiy_board.cpp` |
| `m5stack/M5PaperDIY-UserDemo` | Official board/power/panel reference. | `src/paperdiy_board.cpp`, `docs/paperdiy.md` |
| `bmorcelli/Launcher` | OTA/partition layout, NVS keys and boot settings. | `src/paperdiy_board.cpp`, `docs/paperdiy.md` |
| `bitbank2/FastEPD` | Panel init, parallel bus and the gray matrix that drives the ED047TC1. | pinned in `platformio.ini`; `src/display.cpp` |
| `bitbank2/bb_epaper` | Not used by the PaperDIY (`lib_ignore = bb_epaper`); only relevant to the OG/other boards. | `platformio.ini` |
| `bitbank2/PNGdec` / `JPEGDEC` | Image decoding and security/boundary fixes. | `platformio.ini`, `src/png_render.cpp`, `src/jpeg_render.cpp` |
| `pioarduino/platform-espressif32` | Toolchain/framework; a platform bump changes app size and `sdkconfig`. | `platformio.ini`; keep PlatformIO Core 6.1.19 (`make venv`) |
| `dcarnicer/paperdiy-reader` | Sibling port; PM1, battery curve and board validation. | `src/paperdiy_board.cpp`, `src/paperdiy_battery.cpp` |
| `m5stack/M5GFX` / `M5Unified` | Not used by this port (FastEPD drives the panel). Ignore unless a shared component changes. | — |

## Applying an update

1. Prefer a focused pin bump or a cherry-picked commit; never bump a whole
   dependency set "because it is newer".
2. Keep the upstream platform/toolchain unless the change is required for the
   PaperDIY; a platform bump changes `sdkconfig` and the Launcher slot margin.
3. Run:

   ```bash
   make build
   make test
   ```

4. If the change touches the panel, PM1, power, sleep or image rendering, do a
   hardware smoke test with the board on USB:

   ```bash
   make flash-dev PORT=/dev/cu.usbmodemXXXX
   make smoke PORT=/dev/cu.usbmodemXXXX SMOKE_ARGS=--errors
   ```

   It points the board at `scripts/mock_server.py`, checks the log
   (`keeping FastEPD's ED047TC1 gray matrix`, `HTTPS_SUCCESS`, no FastEPD error
   or crash) and compares the framebuffer with the 4 bpp gradient it served,
   then restores the board's server. Look at the panel too: the capture is the
   framebuffer, not the panel. Power and battery paths (PM1 power-off, timer,
   low-battery cut-off) still need a manual check on battery. Flash the normal
   build back (`make flash-app`) when done; see `docs/paperdiy-dev.md`.
   For other checks, drive the dev build with `scripts/paperdiy/remote.py`
   (`status`, `shot`, `refresh`, `button:*`, `wake:timer`, `server:URL`).
5. Bump `PAPERDIY_PORT_REVISION` in `include/paperdiy_ota.h` and publish a
   release tag only after the hardware test. The GitHub release workflow builds
   `trmnl-paperdiy-latest.bin`, the app-only image and `latest.json`; M5Burner
   publication is manual (the package generator is in
   `scripts/paperdiy/make_m5burner_package.py`).

## Build environment

Use `make venv` once and then `make build`, `make test` (native and
`scripts/tests/`) and `make flash-app PORT=...` (`make flash-dev` for the dev
build with the serial remote; never leave it on someone else's board). PlatformIO Core 6.1.19 is required: 6.2.0 ships
SCons 4.11.1 and breaks pioarduino's 4.8.1 package with
`No module named 'SCons.Tool.FortranCommon'`.

`make` builds with the PlatformIO core for the platform of `ENV`, one per
platform release under `~/.platformio-cores` and shared by every clone and
worktree (`scripts/pio_core_dir.py` picks it; `make -s core-dir` prints it).
Builds write inside that core, so `make build`, `make test` and `make clean`
hold a lock on it (`scripts/pio_lock.py`); run manual `pio` commands through
the same script.

Do not commit `.platformio-core/`, `.platformio-venv/`, `.pio/` or `dist/`.

<!-- Upstream's AGENTS.md (usetrmnl/trmnl-firmware); keep it in sync on merges. -->

## Pull requests

- When creating a pull request, write its description from `.github/pull_request_template.md`:
  keep its sections, fill each one in, and check only the testing items that were actually done.
- Assign the PR to the milestone of the next upcoming version (the lowest open `v*` milestone;
  `gh api repos/{owner}/{repo}/milestones` lists them).
- Add at least one device label for each affected device (`TRMNL OG`, `TRMNL OG Gen2`,
  `TRMNL BWRY`, `TRMNL X`, `TRMNL Frame`; `BYOD` for any non-TRMNL device), or only
  `all devices` in their place if the PR affects every one of them. Also add at least one label
  describing the change, most commonly `bug` or `enhancement` (others: `performance`,
  `refactor`, `tooling`, `documentation`, `dependencies`, `new device`).
- The milestone and label rules are for pull requests to `usetrmnl/trmnl-firmware`; this fork
  (`dcarnicer/trmnl-paperdiy`) has no milestones or device labels.

## Building with PlatformIO

- `managed_components/` and `dependencies.lock` (both gitignored, in the project root) are shared
  by every env. Configuring an env runs the IDF component manager, which syncs
  `managed_components/` to that env's chip (C3, S3, C5) and platform. An env built earlier keeps
  its CMake configuration and does not rerun the component manager, so after building an env of
  another chip or platform it can fail with missing component files, typically:
  `Source 'managed_components/espressif__esp_insights/server_certs/https_server.crt' not found`
  (from `board_build.embed_txtfiles`), or missing component headers. Fix: delete that env's
  build directory (`rm -rf .pio/build/<env>`) and build it again; the reconfigure refetches its
  components. Expect this after every switch between envs of different chips, and after
  switching branches that change `dependencies.lock.<chip>`.
- Building can rewrite `dependencies.lock.esp32c3`/`.esp32s3`/`.esp32c5` (component version
  bumps). Don't commit those changes unless the PR is meant to change dependencies.
- The espressif32 6.x envs (`trmnl`, `trmnl_4clr`, ...) and the pioarduino envs (`TRMNL_X`, the
  gen-2 and Frame envs) install different packages under the same names in `~/.platformio`.
  `Error: Missing Arduino framework directory 'None'` means the other platform overwrote them:
  run `pio pkg install -e <env>`.
