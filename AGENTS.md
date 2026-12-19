# Host Build, Runtime & Debugging Rules (`syndwars-godot`)

When building, verifying, or debugging `syndwars-godot` on the Arch Linux host, follow these rules:

- **Build & architecture**: Always build inside the Podman toolchain container (`syndwars-godot-builder:4.3`, `debian:bookworm`, `linux/amd64` / `x86_64`) using `Makefile` targets (`make build`, `make debug`, `make gdext`, `make toolchain`). Do not rely on host Godot/SCons packages.
- **ABI compatibility (Debian container -> Arch host)**: Never dynamically link extra Debian `apt` `.so` libraries into `gdext`. Keep `libsyndwars_gdext.linux.template_*.x86_64.so` dependent only on core runtime libraries (`libc`, `libm`, `libgcc_s`, `libstdc++`), or link additional libraries statically. Verify with `make check` (`ldd` + headless smoke test).
- **Debug builds**: Build debug binaries/symbols with `make debug` (full export) or `make gdext MODE=debug` (C++ GDExtension only, compiled with `-O0 -g`, `DEBUG_ENABLED`, `DEBUG_METHODS_ENABLED`).
- **`gdb` on host (container source path mapping)**: Because compilation mounts the repo at `/workspace`, DWARF debug info references `/workspace/...`. Always map paths when running `gdb` on the host:
  - `gdb -ex "set substitute-path /workspace /home/nixxa/repos/syndwars-godot" ./dist/syndwars-godot.x86_64`
  - Or inside `gdb`: `set substitute-path /workspace /home/nixxa/repos/syndwars-godot`
- **Headless runs & smoke tests**: Use `make smoke` or `make check` for headless testing, or explicitly set writable temporary `XDG_DATA_HOME` and `XDG_CONFIG_HOME` (e.g., `/tmp/syndwars-godot-smoke`). Running `./dist/syndwars-godot.x86_64 --headless` without a writable `XDG_DATA_HOME` fails on `user://logs` creation and crashes with exit code 139. Use `make run` for normal interactive host runs.
- **Porting code from `syndwarsfx` (no active ASM)**: When porting code from `syndwarsfx` to `syndwars-godot`, always rewrite assembly (`ASM_*` / inline `asm`) into native C/C++. Keep the original assembly code **only as a comment** in the new C/C++ code for future debugging and behavior comparison. When porting `syndwarsfx` C functions that contain both a C implementation and an assembly branch inside an `if` / conditional block, keep only the native C/C++ implementation active and preserve the assembly branch strictly as a comment.
