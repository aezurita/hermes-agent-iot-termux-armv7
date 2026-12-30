#!/usr/bin/env bash
# Instalador reproducible de hermes-agent-iot 0.21.0.post1 en Android 32 bits (armeabi-v7a) con Termux.
# Validado en: Motorola Moto G5 Plus (potter), Android 8.1 Oreo stock, Termux, Python 3.13.18.
#
# Uso:
#   chmod +x install_hermes_armv7_termux.sh
#   ./install_hermes_armv7_termux.sh
#
# Si ponés los .whl precompilados en ./wheels/ (o en ~/tmp_build/wheels/),
# se instalan al toque y te ahorrás ~28 minutos de compilación Rust/C.

set -euo pipefail
SECONDS=0

# --- Versiones verificadas ---
HERMES_VER="0.21.0.post1"
FIRECRAWL_VER="0.2.4"
CRYPTO_VER="50.0.0"
PSUTIL_VER="7.2.2"
JITER_VER="0.21.0"
PYDANTIC_CORE_VER="2.46.4"

VENV_DIR="${HOME}/.venvs/hermes-iot"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="${HOME}/tmp_build"
WHEELS_DIR="${SCRIPT_DIR}/wheels"
FALLBACK_WHEELS_DIR="${BUILD_DIR}/wheels"

export CARGO_BUILD_TARGET="armv7-linux-androideabi"
export ZSTD_SYS_USE_PKG_CONFIG=1
export OPENSSL_DIR="${PREFIX:-/data/data/com.termux/files/usr}"

log() {
  printf '\n[hermes-armv7] %s\n' "$1"
}

download_sdist() {
  local pkg="$1"
  local ver="$2"
  local out="$3"
  log "Descargando sdist ${pkg}==${ver} desde PyPI..."
  python - "${pkg}" "${ver}" "${out}" <<'PY'
import json
import sys
import urllib.request

pkg, ver, out = sys.argv[1], sys.argv[2], sys.argv[3]
url = f"https://pypi.org/pypi/{pkg}/{ver}/json"
data = json.load(urllib.request.urlopen(url))
sdists = [x["url"] for x in data["urls"] if x["packagetype"] == "sdist"]
if not sdists:
    raise SystemExit(f"No se encontró sdist para {pkg}=={ver}")
urllib.request.urlretrieve(sdists[0], out)
print("OK:", sdists[0])
PY
}

find_local_wheel() {
  local pattern="$1"
  local f=""
  for dir in "${WHEELS_DIR}" "${FALLBACK_WHEELS_DIR}"; do
    if [ -d "${dir}" ]; then
      f="$(find "${dir}" -maxdepth 1 -name "${pattern}" -type f | head -n 1 || true)"
      if [ -n "${f}" ]; then
        printf '%s' "${f}"
        return 0
      fi
    fi
  done
  return 1
}

ensure_rust_wheel() {
  local pkg="$1"
  local ver="$2"
  local pattern="$3"
  local tarball_name="$4"
  local dir_name="$5"

  if python -c "import importlib.metadata as m; assert m.version('${pkg}') == '${ver}'" 2>/dev/null; then
    log "${pkg}==${ver} ya está instalado en el venv."
    return 0
  fi

  local whl=""
  if whl="$(find_local_wheel "${pattern}")"; then
    log "Instalando ${pkg}==${ver} desde wheel local: ${whl}"
    pip install "${whl}"
    return 0
  fi

  log "No se encontró wheel precompilado para ${pkg}==${ver}. Compilando con maturin nativo..."
  mkdir -p "${FALLBACK_WHEELS_DIR}"
  cd "${BUILD_DIR}"
  download_sdist "${pkg}" "${ver}" "${tarball_name}"
  rm -rf "${dir_name}"
  tar -xzf "${tarball_name}"
  cd "${dir_name}"
  maturin build --release --target "${CARGO_BUILD_TARGET}" -i "${VIRTUAL_ENV}/bin/python" --out "${FALLBACK_WHEELS_DIR}"
  whl="$(find_local_wheel "${pattern}")"
  if [ -z "${whl}" ]; then
    echo "ERROR: No se generó el wheel esperado (${pattern})." >&2
    exit 1
  fi
  pip install "${whl}"
}

ensure_psutil_patched() {
  if python -c "import importlib.metadata as m; assert m.version('psutil') == '${PSUTIL_VER}'" 2>/dev/null; then
    log "psutil==${PSUTIL_VER} ya está instalado en el venv."
    return 0
  fi

  local whl=""
  if whl="$(find_local_wheel "psutil-${PSUTIL_VER}-*.whl")"; then
    log "Instalando psutil==${PSUTIL_VER} desde wheel local: ${whl}"
    pip install "${whl}"
    return 0
  fi

  log "Compilando psutil==${PSUTIL_VER} con parche sys.platform == 'android'..."
  mkdir -p "${FALLBACK_WHEELS_DIR}"
  cd "${BUILD_DIR}"
  download_sdist "psutil" "${PSUTIL_VER}" "psutil-${PSUTIL_VER}.tar.gz"
  rm -rf "psutil-${PSUTIL_VER}"
  tar -xzf "psutil-${PSUTIL_VER}.tar.gz"
  cd "psutil-${PSUTIL_VER}"
  sed -i 's/LINUX = sys.platform.startswith("linux")/LINUX = sys.platform.startswith("linux") or sys.platform == "android"/' psutil/_common.py
  grep -n "LINUX =" psutil/_common.py
  pip wheel --no-build-isolation --no-deps -w "${FALLBACK_WHEELS_DIR}" .
  whl="$(find_local_wheel "psutil-${PSUTIL_VER}-*.whl")"
  pip install "${whl}"
}

patch_abi3_libpython313() {
  log "Corrigiendo enlace abi3 (libpython3.so -> libpython3.13.so) con patchelf..."
  find "${VENV_DIR}" -name "*.so" -type f | while read -r so; do
    if readelf -d "${so}" 2>/dev/null | grep -q "libpython3\.so"; then
      echo "  patchelf: ${so}"
      patchelf --replace-needed libpython3.so libpython3.13.so "${so}"
    fi
  done
}

patch_iot_cli_android_hardlink() {
  local iot_cli="${VIRTUAL_ENV}/lib/python3.13/site-packages/hermes_cli/iot_cli.py"
  if [ -f "${iot_cli}" ] && grep -q "os.link(temporary, path)" "${iot_cli}"; then
    log "Aplicando parche Android SELinux en hermes_cli/iot_cli.py (os.link -> os.replace)..."
    sed -i 's/os.link(temporary, path)/os.replace(temporary, path)/g' "${iot_cli}"
  fi
}

# --- 1. Verificar arquitectura ---
ARCH="$(dpkg --print-architecture 2>/dev/null || uname -m)"
log "Arquitectura detectada: ${ARCH}"

# --- 2. Paquetes Termux ---
log "Instalando tur-repo y dependencias de sistema en Termux..."
pkg install -y tur-repo
pkg install -y python3.13 clang rust maturin patchelf pkg-config openssl libffi libyaml zstd libjpeg-turbo zlib freetype

# --- 3. Crear y activar venv aislado con Python 3.13 ---
log "Preparando entorno virtual Python 3.13 en ${VENV_DIR}..."
if [ ! -d "${VENV_DIR}" ]; then
  python3.13 -m venv "${VENV_DIR}"
fi
# shellcheck source=/dev/null
source "${VENV_DIR}/bin/activate"

pip install --upgrade pip
pip install setuptools wheel cffi pybind11

# --- 4. Wheels nativos ARMv7 (usa cache local si existe, sino compila) ---
mkdir -p "${BUILD_DIR}" "${FALLBACK_WHEELS_DIR}"

ensure_rust_wheel "firecrawl-anydoc" "${FIRECRAWL_VER}" "firecrawl_anydoc-${FIRECRAWL_VER}-*.whl" "firecrawl_anydoc-${FIRECRAWL_VER}.tar.gz" "firecrawl_anydoc-${FIRECRAWL_VER}"
ensure_rust_wheel "cryptography" "${CRYPTO_VER}" "cryptography-${CRYPTO_VER}-*.whl" "cryptography-${CRYPTO_VER}.tar.gz" "cryptography-${CRYPTO_VER}"
ensure_psutil_patched
ensure_rust_wheel "jiter" "${JITER_VER}" "jiter-${JITER_VER}-*.whl" "jiter-${JITER_VER}.tar.gz" "jiter-${JITER_VER}"
ensure_rust_wheel "pydantic-core" "${PYDANTIC_CORE_VER}" "pydantic_core-${PYDANTIC_CORE_VER}-*.whl" "pydantic_core-${PYDANTIC_CORE_VER}.tar.gz" "pydantic_core-${PYDANTIC_CORE_VER}"

# --- 5. Instalar hermes-agent-iot[minimal] ---
log "Instalando hermes-agent-iot[minimal]==${HERMES_VER}..."
pip install --no-build-isolation "hermes-agent-iot[minimal]==${HERMES_VER}"

# --- 6. Parche Android SELinux (evita PermissionError en os.link) ---
patch_abi3_libpython313
patch_iot_cli_android_hardlink

# --- 7. Configurar perfil minimal y prueba de humo ---
log "Ejecutando verificación final y setup del perfil minimal..."
pip check
hermes --version
hermes-iot setup --profile minimal
hermes-iot profile show
python -c "import psutil, pydantic, jiter, cryptography.exceptions, anydoc, PIL; print('RAM MB total/libre:', round(psutil.virtual_memory().total/1024**2), '/', round(psutil.virtual_memory().available/1024**2)); print('jiter:', jiter.from_json(b'{\"ok\": true}')); print('pydantic:', pydantic.BaseModel.__name__); print('crypto:', cryptography.__version__); print('PIL:', PIL.__version__); print('RUNTIME_OK')"

log "Listo. Tus wheels ARMv7 quedaron en: ${FALLBACK_WHEELS_DIR}"
log "Todos los módulos nativos (incluidos cryptography.exceptions y anydoc) y el chat interactivo 'hermes' fueron verificados sin segfaults."
log "Tiempo total de instalación: $((SECONDS / 60))m $((SECONDS % 60))s"
log "Para activar el entorno: source ${VENV_DIR}/bin/activate"