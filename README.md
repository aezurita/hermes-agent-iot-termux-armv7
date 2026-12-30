# Hermes Agent IoT en Android 32 bits (`armeabi-v7a` / Termux)

<img src="docs/demo-moto-g5-plus.png" alt="Hermes Agent IoT running natively on Moto G5 Plus (Android 8.1 ARMv7)" width="100%" />

Guía verificada e instalador reproducible para correr **`hermes-agent-iot 0.21.0.post1`** de forma nativa en un **Motorola Moto G5 Plus (`potter`, Android 8.1 Oreo stock, 32 bits)** usando Termux y Python 3.13 en paralelo (sin tocar el Python 3.14 del sistema).

> **Resultado verificado en vivo (30/12/2026):**
> - `pip check` → `No broken requirements found.`
> - `hermes --version` → `Hermes Agent v0.21.0.post1 (2026.8.31)`
> - `hermes-iot setup --profile minimal` → `config.yaml` creado desde `config.pi2-core.yaml`
> - `Python` → `3.13.18` (aislado en `~/.venvs/hermes-iot`)
> - `OpenAI SDK` → `2.24.0`
> - Imports nativos en ejecución (`psutil` RAM, `pydantic`, `jiter`, `cryptography.exceptions`, `anydoc`, `PIL`) → **`RUNTIME_OK`** (0 *segfaults*)
> - Proveedor LLM conectado vía `hermes model` → **Google AI Studio (API nativa de Gemini, `gemini-3.5-flash-lite`)**
> - *Tool calling* real en terminal (`hermes -z`) → ejecutó `free -h` y resumió las últimas 5 líneas de un log JSONL local

## Por qué esto es un aporte

El repositorio oficial [`matttest0080-prog/hermes-agent-iot`](https://github.com/matttest0080-prog/hermes-agent-iot) valida ARMv7 sobre **Linux puro** (Raspberry Pi 2B, `921 MiB` RAM, Python `3.13.5`) y documenta que el repo APT de Termux es solo `aarch64`. En Android de 32 bits (`armeabi-v7a`), la instalación directa con `pip` falla en cascada porque:

1. Termux trae Python 3.14 por defecto y `hermes-agent-iot` pide `>=3.11,<3.14`.
2. `rustup` no soporta el host/target `arm-unknown-linux-androideabi`.
3. `maturin` compilado desde código fuente choca con `SIGSYS (signal 31)` en `zstd-sys` bajo Android 8.1.
4. El paquete `maturin` de Termux trae el binario nativo (`/usr/bin/maturin`) pero no el wrapper Python que `pip` busca con `--no-build-isolation`.
5. `psutil==7.2.2` aborta en Python 3.13 porque `sys.platform` pasó de `'linux'` a `'android'`.
6. `hermes_cli/iot_cli.py` usa `os.link(temporary, path)`, bloqueado por SELinux en Android 8.1 (`PermissionError: [Errno 13]`).
7. En Termux con Python 3.14 como default, `libpython3.so` apunta a `3.14`. Los wheels `abi3` (`cryptography` y `firecrawl-anydoc`) enlazan a `libpython3.so` y dan `Segmentation fault` al cargarse dentro de Python 3.13 (incluido el modo interactivo `hermes`). Se soluciona en 1 segundo con `patchelf --replace-needed libpython3.so libpython3.13.so`.

## Hardware y entorno verificado

| Componente | Valor verificado |
| :--- | :--- |
| Dispositivo | Motorola Moto G5 Plus (`potter`) |
| CPU | Qualcomm Snapdragon 625 (MSM8953), 8× Cortex-A53 @ 2.0 GHz |
| RAM (medida con `psutil`) | `2857 MB` total / `1349 MB` libres (variante 3 GB) |
| SO | Android 8.1 Oreo stock (userland 32 bits `armeabi-v7a`) |
| Espacio libre en `/data` | `13 GB` disponibles (`24 GB` total) |
| Termux Python (principal) | `3.14` (intacto para otros scripts) |
| Termux Python (`venv` Hermes) | `3.13.18` (desde `tur-repo`) |
| Compilador Rust Termux | `rust 1.100.1-1` + `rust-std-armv7-linux-androideabi` |
| `maturin` Termux | `1.17.3` (`arm`) |

## Instalación en un solo comando (post-reseteo)

Una vez publicado tu repositorio en GitHub (reemplazá `aezurita` por tu handle):

```bash
pkg install -y git && git clone https://github.com/aezurita/hermes-agent-iot-termux-armv7.git && cd hermes-agent-iot-termux-armv7 && chmod +x install_hermes_armv7_termux.sh && ./install_hermes_armv7_termux.sh
```

*(Si ya estás dentro de la carpeta descargada localmente, alcanza con `chmod +x install_hermes_armv7_termux.sh && ./install_hermes_armv7_termux.sh`.)*

- **Con tus `.whl` en `./wheels/` (ej. bajados de tu GitHub Release):** instala sin compilar Rust/C.
- **Sin `.whl` locales:** compila todo desde cero con `maturin` nativo y guarda los `.whl` en `~/tmp_build/wheels/`.
- El script mide e imprime al final el **tiempo total exacto** (`Tiempo total de instalación: Xm Ys`) para tus futuras pruebas desde cero.

## Tiempos de referencia (creación vs. reinstalación)

| Escenario | Tiempo | Notas |
| :--- | :--- | :--- |
| **4 wheels Rust medidos (exacto)** | **28m 24s** | `11m 32s` + `3m 41s` + `2m 49s` + `10m 22s` en Moto G5 Plus |
| **Reinstalación desde cero (sin wheels)** | **~35–45 min** (est.) | Incluye `pkg install`, `28m 24s` de Rust, `psutil` (< 1m), wheels C de `pip` y verificación |
| **Reinstalación con wheels en `./wheels/`** | **~2–5 min** (est.) | Solo `pkg install`, `pip install` local, setup del perfil y prueba de humo |
| **Creación original del proyecto (calendario)** | **44h 58m** (28/12 16:34 → 30/12 13:33 ART) | Tiempo total desde el inicio de la sesión de trabajo (incluye pausas, tramo previo de BioGrow 5.0 y depuración de los 9 bloqueos) |

## Registro exacto de problemas y soluciones

| Paso | Error encontrado | Causa real | Solución aplicada |
| :--- | :--- | :--- | :--- |
| 1 | Python 3.14 incompatible | `hermes-agent-iot` requiere `>=3.11,<3.14` | `pkg install tur-repo && pkg install python3.13` (`3.13.18` en paralelo) |
| 2 | `Target triple not supported by rustup: arm-unknown-linux-androideabi` | `rustup` no soporta Android como host y adivinó mal el target | `pkg install rust clang` + `export CARGO_BUILD_TARGET=armv7-linux-androideabi` |
| 3 | `zstd-sys` muere con `signal: 31, SIGSYS` | Bloqueo `seccomp` en Android 8.1 al compilar `maturin` desde cero | `pkg install maturin zstd` (binario nativo precompilado) + `export ZSTD_SYS_USE_PKG_CONFIG=1` |
| 4 | `ModuleNotFoundError: No module named 'setuptools'` | `--no-build-isolation` requiere herramientas de build en el `venv` | `pip install setuptools wheel` |
| 5 | `Cannot import build backend 'maturin'` | El `.deb` de Termux solo trae `/usr/bin/maturin` | Descargar `sdist` vía API JSON de PyPI y compilar cada `.whl` directo con `maturin build --release --target armv7-linux-androideabi -i "$VIRTUAL_ENV/bin/python" --out ~/tmp_build/wheels` |
| 6 | `cryptography-cffi`: `No module named 'cffi'` | Falta `cffi` en el `venv` | `pip install cffi` (y `pkg install openssl libffi pkg-config`) |
| 7 | `psutil`: `platform android is not supported` | En Python 3.13 `sys.platform == "android"` | Parche de 1 línea en `psutil/_common.py`: `LINUX = sys.platform.startswith("linux") or sys.platform == "android"` |
| 8 | `Pillow`: `No module named 'pybind11'` | Falta `pybind11` en el `venv` | `pkg install libjpeg-turbo zlib freetype` + `pip install pybind11` |
| 9 | `hermes-iot setup`: `PermissionError` en `os.link` | Android SELinux bloquea *hardlinks* (`os.link`) | Parche de 1 línea en `hermes_cli/iot_cli.py`: `os.link(temporary, path)` → `os.replace(temporary, path)` |
| 10 | `Segmentation fault` en `anydoc`, `cryptography.exceptions` y chat interactivo `hermes` | En Termux, `libpython3.so` pertenece a Python `3.14`; los wheels `abi3` la cargaban dentro de Python `3.13` | `pkg install patchelf` y `patchelf --replace-needed libpython3.so libpython3.13.so` sobre `anydoc/_anydoc.abi3.so` y `cryptography/hazmat/bindings/_rust.abi3.so` |

## Limitaciones conocidas en Android 8.1 (probadas en vivo)

- **`firecrawl-anydoc` (`import anydoc`) y `cryptography.exceptions` (resuelto en `v0.2.0`):** originalmente daban `Segmentation fault` porque sus `.so` (`abi3`) enlazaban a `libpython3.so` (que en Termux apunta a Python 3.14). El parche `patchelf --replace-needed libpython3.so libpython3.13.so` **resolvió ambos crashes y dejó funcionando el chat interactivo `hermes`**.
- **`psutil.cpu_percent()`:** Android 8.1 bloquea la lectura de `/proc/stat` (`PermissionError: [Errno 13]`). `psutil.virtual_memory()` sí funciona y devuelve la RAM real (`2857 MB` total / `1349 MB` libres).

## Tiempos reales de compilación en Moto G5 Plus

| Paquete | Tipo | Wheel generado (`armeabi-v7a`) | Tiempo observado |
| :--- | :--- | :--- | :--- |
| `firecrawl-anydoc 0.2.4` | Rust (`maturin`) | `firecrawl_anydoc-0.2.4-cp310-abi3-android_24_armeabi_v7a.whl` | **11m 32s** |
| `cryptography 50.0.0` | Rust + OpenSSL (`maturin`) | `cryptography-50.0.0-cp313-abi3-android_24_armeabi_v7a.whl` | **3m 41s** |
| `psutil 7.2.2` | C (parcheado) | `psutil-7.2.2-cp36-abi3-android_24_armeabi_v7a.whl` | < 1m |
| `jiter 0.21.0` | Rust (`maturin`) | `jiter-0.21.0-cp313-cp313-android_24_armeabi_v7a.whl` | **2m 49s** |
| `pydantic-core 2.46.4` | Rust (`maturin`) | `pydantic_core-2.46.4-cp313-cp313-android_24_armeabi_v7a.whl` | **10m 22s** |
| `Pillow 12.3.0`, `pyyaml 6.0.3`, `MarkupSafe 3.0.4`, `ruamel.yaml.clib 0.2.15` | C | `*-cp313-cp313-android_24_armeabi_v7a.whl` | automáticos en `pip` |

## Qué subir al repo (y qué NO)

### En Git (liviano y auditable)
- `README.md` (esta documentación)
- `install_hermes_armv7_termux.sh` (el instalador)
- `SHA256SUMS.txt` (hashes de los `.whl` compilados)
- `.gitignore` (excluyendo `wheels/*.whl`, `*.env`, `config.json`, `*.key`, logs)

### En GitHub Releases (binarios)
En lugar de meter `.whl` binarios dentro del historial de Git, creá un **Release** (por ejemplo, `v0.21.0.post1-armv7-android24`) y adjuntá todos los `.whl` de `~/tmp_build/wheels/` junto con `SHA256SUMS.txt`.

### Nunca subir
- Claves API (`GEMINI_API_KEY`, `OPENAI_API_KEY`), tokens de Telegram ni `config.json`.

## Dónde compartirlo si querés aportar a la comunidad

1. **Tu propio repositorio en GitHub** (ejemplo: `hermes-agent-iot-termux-armv7`) con el script, el README y los wheels en Releases.
2. **Issue o PR de documentación** en [`matttest0080-prog/hermes-agent-iot`](https://github.com/matttest0080-prog/hermes-agent-iot) enlazando tu guía para Android 32 bits (`armeabi-v7a` / Termux) y reportando dos bugs reales:
   - `os.link` falla en Android SELinux (`os.replace` lo resuelve).
   - `psutil==7.2.2` rechaza `sys.platform == "android"` en Python 3.13.
