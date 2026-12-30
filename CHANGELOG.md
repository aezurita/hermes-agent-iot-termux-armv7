# Changelog

Todos los cambios relevantes de este repositorio se documentan en este archivo.

## [0.2.0] - 2026-12-30

### Corregido (gran hallazgo en Android 32 bits / Python 3.13)
- **Resueltos TODOS los `Segmentation fault`** (`cryptography.exceptions`, `firecrawl-anydoc` y el **chat interactivo `hermes`**).
  - **Causa raíz exacta:** en Termux con Python `3.14` como default, `libpython3.so` pertenece a Python `3.14` (`Dec 19`, `2692` bytes) mientras el `venv` corre Python `3.13` (`Oct 30`, `libpython3.13.so`). Los dos wheels `abi3` (`_rust.abi3.so` de `cryptography` y `_anydoc.abi3.so` de `firecrawl-anydoc`) enlazaban a `libpython3.so` y chocaban al cargarse en Python `3.13` (lo que crasheaba el hilo `_warm` de `model_switch.py` en la TUI interactiva).
  - **Solución:** `pkg install patchelf` y `patchelf --replace-needed libpython3.so libpython3.13.so` en ambos `.so` (incorporado automáticamente en `install_hermes_armv7_termux.sh`).
- **Verificado en vivo:** `CRYPTO_AND_ANYDOC_OK` y sesión de chat interactivo `hermes` completamente operativa en el Moto G5 Plus.

## \[0.1.0\] - 2026-12-30

### Logrado

* Instalación nativa y reproducible de **`hermes-agent-iot 0.21.0.post1`** en un **Motorola Moto G5 Plus (`potter`, Android 8.1 Oreo stock, 32 bits `armeabi-v7a`)** usando Termux y Python `3.13.18` (`tur-repo`) en un `venv` aislado (`~/.venvs/hermes-iot`), sin modificar el Python `3.14` del sistema.

* Compilación nativa de los wheels Rust/C en el propio dispositivo con `rust 1.100.1-1`, `rust-std-armv7-linux-androideabi` y `maturin 1.17.3` (`arm`):

  * `firecrawl_anydoc-0.2.4-cp310-abi3-android_24_armeabi_v7a.whl` (11m 32s)

  * `cryptography-50.0.0-cp313-abi3-android_24_armeabi_v7a.whl` (3m 41s)

  * `jiter-0.21.0-cp313-cp313-android_24_armeabi_v7a.whl` (2m 49s)

  * `pydantic_core-2.46.4-cp313-cp313-android_24_armeabi_v7a.whl` (10m 22s)

  * `psutil-7.2.2-cp36-abi3-android_24_armeabi_v7a.whl` (< 1m, parcheado)

  * `Pillow`, `pyyaml`, `MarkupSafe`, `ruamel.yaml.clib` (compilación C automática vía `pip`)

* **Tiempos de referencia:** la suma exacta de los 4 wheels Rust medidos es **28m 24s**. Una reinstalación limpia desde cero con el script se estima en **\~35–45 min** (o **\~2–5 min** reutilizando los `.whl` en `./wheels/`). El script ahora imprime el tiempo total transcurrido al finalizar. Como referencia histórica, el proyecto completo desde el inicio de la sesión (`28/12/2026 16:34 ART` hasta `30/12/2026 13:33 ART`) abarcó **44h 58m calendario** (incluyendo pausas, investigación, BioGrow 5.0 y resolución de los 9 bloqueos).

* Script instalador `install_hermes_armv7_termux.sh` con detección de cache local de wheels (`./wheels/` o `~/tmp_build/wheels/`), compilación de respaldo y prueba de humo (`RUNTIME_OK`).

* Verificación en vivo del perfil `minimal` (`config.pi2-core.yaml`), `pip check` limpio, RAM medida (`2857 MB` total / `1349 MB` libres), `hermes model` conectado a **Google AI Studio (API nativa de Gemini, `gemini-3.5-flash-lite`)** y ejecución de `hermes -z` con *tool calling* real en terminal (`free -h` + lectura de logs JSONL).

### Problemas resueltos

* Incompatibilidad de Python 3.14 → `python3.13` desde `tur-repo` en `venv` aislado.

* Error de `rustup` con `arm-unknown-linux-androideabi` → `rust` nativo de Termux + `CARGO_BUILD_TARGET=armv7-linux-androideabi`.

* `SIGSYS (signal 31)` en `zstd-sys` compilando `maturin` → `pkg install maturin zstd` + `ZSTD_SYS_USE_PKG_CONFIG=1`.

* Falta de wrapper Python de `maturin` con `--no-build-isolation` → descarga de `sdist` vía API JSON de PyPI y build directo con `maturin build --release`.

* Dependencias faltantes de build (`setuptools`, `wheel`, `cffi`, `pybind11`).

* `psutil==7.2.2` rechazando `sys.platform == "android"` en Python 3.13 → parche en `psutil/_common.py`.

* `PermissionError: [Errno 13]` en `os.link(temporary, path)` por SELinux en Android 8.1 → parche a `os.replace(temporary, path)` en `hermes_cli/iot_cli.py`.

### Limitaciones conocidas

* `firecrawl-anydoc` (`import anydoc`) genera `Segmentation fault (exit 139)` en Python 3.13 / Android 32 bits (`cp310-abi3`). No afecta el arranque ni el uso de `hermes` / `hermes-iot`.

* `psutil.cpu_percent()` falla con `PermissionError` en `/proc/stat` por restricciones de Android 8.1 (`psutil.virtual_memory()` sí funciona).