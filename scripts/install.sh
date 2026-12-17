#!/usr/bin/env bash
set -euo pipefail

DEFAULT_VERSION="v0.4.0"
VERSION="${VERSION:-$DEFAULT_VERSION}"
INSTALL_PATH="${INSTALL_PATH:-$HOME/.local/bin}"
MAN_PATH="${MAN_PATH:-$HOME/.local/share/man/man1}"
RELEASE_BASE_URL="${RELEASE_BASE_URL:-https://github.com/tinacms/tinacloud-cli/releases/download}"

if [[ -t 1 && -z "${NO_COLOR:-}" && "${TERM:-}" != "dumb" ]]; then
    GREEN=$'\033[0;32m'
    RED=$'\033[0;31m'
    YELLOW=$'\033[0;33m'
    NC=$'\033[0m'
else
    GREEN=''
    RED=''
    YELLOW=''
    NC=''
fi

TMP_DIR=""

cleanup() {
    if [[ -n "$TMP_DIR" && -d "$TMP_DIR" ]]; then
        rm -rf "$TMP_DIR"
    fi
}
trap cleanup EXIT

log() {
    printf '%s\n' "$*"
}

warn() {
    printf '%sWARNING:%s %s\n' "$YELLOW" "$NC" "$*" >&2
}

die() {
    printf '%sERROR:%s %s\n' "$RED" "$NC" "$*" >&2
    exit 1
}

die_unwritable() {
    local target="$1"
    local var_name="$2"
    local blocked_dir="${3:-}"
    local detail="${target}"

    if [[ -n "$blocked_dir" && "$blocked_dir" != "$target" ]]; then
        detail="${target} (parent directory ${blocked_dir} is not writable)"
    fi

    printf '%sERROR:%s %s (%s) is not writable.\n' "$RED" "$NC" "$var_name" "$detail" >&2
    printf 'This installer does not use sudo.\n' >&2
    printf "Choose a writable %s (defaults: \$HOME/.local/bin and \$HOME/.local/share/man/man1), or download and install the archive manually from https://github.com/tinacms/tinacloud-cli/releases\n" "$var_name" >&2
    exit 1
}

strip_trailing_slash() {
    local value="$1"
    while [[ "$value" != "/" && "$value" == */ ]]; do
        value="${value%/}"
    done
    printf '%s' "$value"
}

shell_quote() {
    local value="$1"
    if [[ "$value" =~ ^[A-Za-z0-9_./:@+-]+$ ]]; then
        printf '%s' "$value"
        return 0
    fi
    local sq="'"
    local escaped="'\\''"
    printf "'%s'" "${value//$sq/$escaped}"
}

canonical_dir() {
    local dir="$1"
    (cd -P -- "$dir" 2>/dev/null && pwd -P) || printf '%s' "$dir"
}

canonical_path() {
    local target="$1"
    local depth=0
    local link_target=""
    local dir_part=""
    local base_part=""
    local resolved_dir=""

    while [[ -L "$target" && "$depth" -lt 40 ]]; do
        if ! command -v readlink >/dev/null 2>&1; then
            break
        fi
        link_target="$(readlink "$target" 2>/dev/null || true)"
        if [[ -z "$link_target" ]]; then
            break
        fi
        if [[ "$link_target" == /* ]]; then
            target="$link_target"
        else
            dir_part="$(dirname "$target")"
            dir_part="$(canonical_dir "$dir_part")"
            target="${dir_part}/${link_target}"
        fi
        depth=$((depth + 1))
    done

    dir_part="$(dirname "$target")"
    base_part="$(basename "$target")"
    resolved_dir="$(canonical_dir "$dir_part")"
    if [[ "$resolved_dir" == "/" ]]; then
        printf '/%s' "$base_part"
    else
        printf '%s/%s' "$resolved_dir" "$base_part"
    fi
}

path_contains_dir() {
    local target_dir
    target_dir="$(strip_trailing_slash "$1")"
    local target_real
    target_real="$(canonical_dir "$target_dir")"
    local remaining="${PATH:-}:"
    local entry=""
    local entry_real=""

    while [[ -n "$remaining" ]]; do
        entry="${remaining%%:*}"
        remaining="${remaining#*:}"
        if [[ -z "$entry" ]]; then
            continue
        fi
        entry="$(strip_trailing_slash "$entry")"
        if [[ "$entry" == "$target_dir" ]]; then
            return 0
        fi
        if [[ -d "$entry" ]]; then
            entry_real="$(canonical_dir "$entry")"
            if [[ "$entry_real" == "$target_real" ]]; then
                return 0
            fi
        fi
    done

    return 1
}

check_writable_dir() {
    local target="$1"
    local var_name="$2"

    if [[ -z "$target" ]]; then
        die "${var_name} cannot be empty."
    fi

    if [[ -e "$target" || -L "$target" ]]; then
        if [[ ! -d "$target" ]]; then
            die "${var_name} (${target}) exists and is not a directory."
        fi
        if [[ ! -w "$target" || ! -x "$target" ]]; then
            die_unwritable "$target" "$var_name"
        fi
        return 0
    fi

    local probe="$target"
    local parent=""
    while [[ ! -e "$probe" && ! -L "$probe" ]]; do
        parent="$(dirname "$probe")"
        if [[ "$parent" == "$probe" ]]; then
            break
        fi
        probe="$parent"
    done

    if [[ ! -d "$probe" ]]; then
        die "${var_name} parent path (${probe}) exists and is not a directory."
    fi
    if [[ ! -w "$probe" || ! -x "$probe" ]]; then
        die_unwritable "$target" "$var_name" "$probe"
    fi
}

detect_platform() {
    local unamestr
    unamestr="$(uname)"
    case "$unamestr" in
        Linux)
            printf 'linux'
            ;;
        Darwin)
            printf 'darwin'
            ;;
        *)
            die "Unsupported OS platform: ${unamestr}"
            ;;
    esac
}

detect_arch() {
    local archstr
    archstr="$(uname -m)"
    case "$archstr" in
        x86_64|amd64)
            printf 'x86_64'
            ;;
        arm64|aarch64)
            printf 'aarch64'
            ;;
        *)
            die "Prebuilt binaries for ${archstr} architecture are not available; try building from source at https://github.com/tinacms/tinacloud-cli"
            ;;
    esac
}

extract_expected_checksum() {
    local checksums_file="$1"
    local archive_name="$2"
    local line=""
    local hash=""
    local file=""
    local expected=""
    local match_count=0

    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        line="${line#"${line%%[![:space:]]*}"}"
        if [[ -z "$line" || "$line" == \#* ]]; then
            continue
        fi

        hash="${line%%[[:space:]]*}"
        file="${line#"$hash"}"
        file="${file#"${file%%[![:space:]]*}"}"
        file="${file#\*}"

        if [[ "$file" == "$archive_name" ]]; then
            expected="$hash"
            match_count=$((match_count + 1))
        fi
    done < "$checksums_file"

    if [[ "$match_count" -eq 0 ]]; then
        die "No checksum entry found for ${archive_name} in checksums.txt"
    fi
    if [[ "$match_count" -gt 1 ]]; then
        die "Multiple checksum entries found for ${archive_name} in checksums.txt"
    fi
    if [[ ! "$expected" =~ ^[0-9a-fA-F]{64}$ ]]; then
        die "Invalid SHA256 checksum format for ${archive_name} in checksums.txt"
    fi

    printf '%s' "$expected"
}

detect_sha256_tool() {
    if command -v sha256sum >/dev/null 2>&1; then
        printf 'sha256sum'
    elif command -v shasum >/dev/null 2>&1; then
        printf 'shasum'
    else
        die "SHA256 verification requires either sha256sum or shasum, but neither was found in PATH."
    fi
}

compute_sha256() {
    local tool="$1"
    local file="$2"
    local raw=""

    case "$tool" in
        sha256sum)
            raw="$(sha256sum "$file")"
            ;;
        shasum)
            raw="$(shasum -a 256 "$file")"
            ;;
        *)
            die "Unsupported SHA256 tool: ${tool}"
            ;;
    esac

    local digest="${raw%%[[:space:]]*}"
    if [[ ! "$digest" =~ ^[0-9a-fA-F]{64}$ ]]; then
        die "Failed to compute valid SHA256 checksum for ${file}"
    fi
    printf '%s' "$digest"
}

main() {
    INSTALL_PATH="$(strip_trailing_slash "$INSTALL_PATH")"
    MAN_PATH="$(strip_trailing_slash "$MAN_PATH")"
    RELEASE_BASE_URL="$(strip_trailing_slash "$RELEASE_BASE_URL")"

    command -v curl >/dev/null 2>&1 || die "curl is required to install TinaCloud CLI."
    command -v tar >/dev/null 2>&1 || die "tar is required to install TinaCloud CLI."
    local sha256_tool
    sha256_tool="$(detect_sha256_tool)"

    check_writable_dir "$INSTALL_PATH" "INSTALL_PATH"
    check_writable_dir "$MAN_PATH" "MAN_PATH"

    local platform
    platform="$(detect_platform)"
    local arch
    arch="$(detect_arch)"

    local archive_name="tinacloud-${platform}-${arch}.tar.gz"
    local archive_url="${RELEASE_BASE_URL}/${VERSION}/${archive_name}"
    local checksums_url="${RELEASE_BASE_URL}/${VERSION}/checksums.txt"

    local tmp_base
    tmp_base="$(strip_trailing_slash "${TMPDIR:-/tmp}")"
    TMP_DIR="$(mktemp -d "${tmp_base}/tinacloud-install.XXXXXX")"

    local checksums_file="${TMP_DIR}/checksums.txt"
    log "Downloading checksums for TinaCloud CLI ${VERSION}..."
    if ! curl -fsSL -o "$checksums_file" "$checksums_url"; then
        die "Failed to download checksums from ${checksums_url}. If this release has no checksums (as with v0.3.0 and earlier), download and install it manually from https://github.com/tinacms/tinacloud-cli/releases"
    fi

    local expected_sha256
    expected_sha256="$(extract_expected_checksum "$checksums_file" "$archive_name")"
    expected_sha256="$(printf '%s' "$expected_sha256" | tr '[:upper:]' '[:lower:]')"

    local archive_file="${TMP_DIR}/${archive_name}"
    log "Downloading TinaCloud CLI ${VERSION} (${platform}-${arch})..."
    if ! curl -fsSL -o "$archive_file" "$archive_url"; then
        die "Failed to download release archive from ${archive_url}"
    fi

    local actual_sha256
    actual_sha256="$(compute_sha256 "$sha256_tool" "$archive_file")"
    actual_sha256="$(printf '%s' "$actual_sha256" | tr '[:upper:]' '[:lower:]')"
    if [[ "$actual_sha256" != "$expected_sha256" ]]; then
        die "SHA256 checksum mismatch for ${archive_name}: expected ${expected_sha256}, got ${actual_sha256}"
    fi

    mkdir -p "${TMP_DIR}/extract"
    if ! tar -xzf "$archive_file" -C "${TMP_DIR}/extract"; then
        die "Failed to extract ${archive_name}"
    fi

    local extracted_bin="${TMP_DIR}/extract/tinacloud"
    if [[ ! -f "$extracted_bin" ]]; then
        die "Downloaded archive ${archive_name} did not contain tinacloud binary"
    fi
    chmod +x "$extracted_bin"

    mkdir -p "$INSTALL_PATH"
    local installed_bin="${INSTALL_PATH}/tinacloud"
    mv -f "$extracted_bin" "$installed_bin"

    local installed_man_count=0
    if [[ -d "${TMP_DIR}/extract/man" ]]; then
        local man_file
        for man_file in "${TMP_DIR}/extract/man"/*; do
            if [[ -f "$man_file" ]]; then
                if [[ "$installed_man_count" -eq 0 ]]; then
                    mkdir -p "$MAN_PATH"
                fi
                mv -f "$man_file" "${MAN_PATH}/$(basename "$man_file")"
                installed_man_count=$((installed_man_count + 1))
            fi
        done
    fi

    local version_output
    if ! version_output="$("$installed_bin" -v 2>&1)"; then
        die "Installed binary verification failed (${installed_bin} -v): ${version_output}"
    fi
    log "$version_output"

    hash -r

    if ! path_contains_dir "$INSTALL_PATH"; then
        warn "${INSTALL_PATH} is not in your PATH."
        printf 'Add it to your shell profile, for example:\n' >&2
        printf "  export PATH=\"%s:\$PATH\"\n" "$INSTALL_PATH" >&2
    fi

    local resolved_bin=""
    if resolved_bin="$(command -v tinacloud 2>/dev/null)" && [[ -n "$resolved_bin" ]]; then
        local resolved_real=""
        local installed_real=""
        resolved_real="$(canonical_path "$resolved_bin")"
        installed_real="$(canonical_path "$installed_bin")"
        if [[ "$resolved_real" != "$installed_real" ]]; then
            warn "Another tinacloud binary at ${resolved_bin} appears earlier in PATH and shadows ${installed_bin}."
            if [[ "$resolved_real" == */Cellar/tinacloud/* ]]; then
                printf 'It appears to be managed by Homebrew. Uninstall it to avoid running the wrong version:\n' >&2
                printf '  brew uninstall tinacloud\n' >&2
            else
                local quoted_resolved_bin
                quoted_resolved_bin="$(shell_quote "$resolved_bin")"
                printf 'Remove the older binary to avoid running the wrong version:\n' >&2
                printf '  rm %s\n' "$quoted_resolved_bin" >&2
            fi
        fi
    fi

    local quoted_installed_bin
    quoted_installed_bin="$(shell_quote "$installed_bin")"
    local quoted_man_path
    quoted_man_path="$(shell_quote "$MAN_PATH")"

    printf '\n'
    printf '%sTinaCloud CLI %s installed.%s\n' "$GREEN" "$VERSION" "$NC"
    printf '\n'
    printf 'Installed files:\n'
    printf '  Binary:    %s\n' "$installed_bin"
    if [[ "$installed_man_count" -gt 0 ]]; then
        local man_label="files"
        if [[ "$installed_man_count" -eq 1 ]]; then
            man_label="file"
        fi
        printf '  Man pages: %s/tinacloud*.1 (%d %s)\n' "$MAN_PATH" "$installed_man_count" "$man_label"
    fi
    printf '\n'
    printf 'To uninstall later:\n'
    if [[ "$installed_man_count" -gt 0 ]]; then
        printf '  rm -f %s %s/tinacloud*.1\n' "$quoted_installed_bin" "$quoted_man_path"
    else
        printf '  rm -f %s\n' "$quoted_installed_bin"
    fi
    printf 'To clear cached authentication tokens as well, run "tinacloud auth logout" before uninstalling (or remove the tinacloud directory in your user config directory).\n'
}

main "$@"
