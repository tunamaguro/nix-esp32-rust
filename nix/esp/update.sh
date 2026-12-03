# shellcheck shell=bash
# Regenerate nix/esp/sources.json from upstream GitHub releases.
#
# Usage: update-esp-sources [RUST_VERSION] [GCC_RELEASE] [LLVM_RELEASE]
#   RUST_VERSION  esp-rs/rust-build release, e.g. 1.100.0.0
#                 (default: the release GitHub marks as latest, as espup does)
#   GCC_RELEASE   espressif/crosstool-NG release, e.g. 16.1.0_20260609
#                 (default: the version pinned by the latest espup release)
#   LLVM_RELEASE  espressif/llvm-project release, e.g. 21.1.3_20260408
#                 (default: the version the latest espup release pairs with
#                 RUST_VERSION)
#
# Pass an empty string to use the default for an earlier argument, e.g.
# `update-esp-sources "" "" 21.1.3_20260408`.
#
# Set GITHUB_TOKEN to avoid the unauthenticated API rate limit.

set -euo pipefail
# Also stop on failures inside $(...); several values below are computed there.
shopt -s inherit_errexit

out="${ESP_SOURCES_FILE:-nix/esp/sources.json}"
# Cargo.lock of the toolchain's std, vendored by crane for `-Z build-std`.
# Kept in the repo (instead of read from the toolchain) to avoid IFD.
std_lock_out="${ESP_STD_LOCK_FILE:-nix/esp/std-Cargo.lock}"

api() {
  local auth=()
  if [[ -n "${GITHUB_TOKEN:-}" ]]; then
    auth=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
  fi
  curl -fsSL "${auth[@]}" -H "Accept: application/vnd.github+json" "https://api.github.com/$1"
}

rust_version="${1:-}"
gcc_release="${2:-}"
llvm_release="${3:-}"

if [[ -z "$rust_version" ]]; then
  rust_version="$(api repos/esp-rs/rust-build/releases/latest | jq -er '.tag_name | ltrimstr("v")')"
fi

# GCC and LLVM defaults are read from one espup release. Resolve its tag here,
# once, so both come from the same release.
espup_tag=""
if [[ -z "$gcc_release" || -z "$llvm_release" ]]; then
  espup_tag="$(api repos/esp-rs/espup/releases/latest | jq -er .tag_name)"
fi
# espup_source <path in espup repo>: file contents at that espup release
espup_source() {
  curl -fsSL "https://raw.githubusercontent.com/esp-rs/espup/${espup_tag}/$1"
}

if [[ -z "$gcc_release" ]]; then
  gcc_release="$(
    espup_source src/toolchain/gcc.rs |
      sed -nE 's/^const DEFAULT_GCC_RELEASE: &str = "([^"]+)";/\1/p'
  )"
  if [[ -z "$gcc_release" ]]; then
    echo "failed to read DEFAULT_GCC_RELEASE from espup ${espup_tag}" >&2
    exit 1
  fi
fi

if [[ -z "$llvm_release" ]]; then
  # Same pairing as espup's `Llvm::new` (src/toolchain/llvm.rs). The exact
  # release for each LLVM major is read from espup; only the Rust -> LLVM
  # major mapping is mirrored here.
  rust_minor="$(cut -d. -f2 <<<"$rust_version")"
  if ((rust_minor <= 88)); then
    echo "Rust ${rust_version} is too old for automatic LLVM selection; pass LLVM_RELEASE" >&2
    exit 1
  elif ((rust_minor <= 93)); then
    llvm_major=20
  elif ((rust_minor < 99)); then
    llvm_major=21
  else
    llvm_major=22
  fi
  llvm_release="$(
    espup_source src/toolchain/llvm.rs |
      sed -nE "s/^const DEFAULT_LLVM_${llvm_major}_VERSION: &str = \"esp-([^\"]+)\";/\1/p"
  )"
  if [[ -z "$llvm_release" ]]; then
    echo "espup ${espup_tag} has no LLVM ${llvm_major} release; pass LLVM_RELEASE" >&2
    exit 1
  fi
fi

echo "esp Rust toolchain: ${rust_version}" >&2
echo "xtensa-esp-elf GCC: ${gcc_release}" >&2
echo "esp-clang (LLVM):   ${llvm_release}" >&2

release_assets() {
  api "repos/$1/releases/tags/$2" | jq '[.assets[] | {name, url: .browser_download_url, digest}]'
}
rust_assets="$(release_assets esp-rs/rust-build "v${rust_version}")"
gcc_assets="$(release_assets espressif/crosstool-NG "esp-${gcc_release}")"
llvm_assets="$(release_assets espressif/llvm-project "esp-${llvm_release}")"

# digest <assets-json> <file name> -> SHA-256 (hex) that GitHub reports
digest() {
  local hex
  hex="$(jq -er --arg n "$2" '.[] | select(.name == $n) | .digest | ltrimstr("sha256:")' <<<"$1")" || {
    echo "release asset or its digest not found: $2" >&2
    exit 1
  }
  if [[ ! "$hex" =~ ^[0-9a-f]{64}$ ]]; then
    echo "unexpected digest for $2: ${hex}" >&2
    exit 1
  fi
  echo "$hex"
}

# asset <assets-json> <file name> -> {"url": ..., "hash": "sha256-..."}
asset() {
  local url hex hash
  url="$(jq -er --arg n "$2" '.[] | select(.name == $n) | .url' <<<"$1")"
  hex="$(digest "$1" "$2")"
  hash="$(nix --extra-experimental-features nix-command hash convert --hash-algo sha256 --to sri "$hex")"
  if [[ "$hash" != sha256-* ]]; then
    echo "failed to convert the digest of $2: ${hash}" >&2
    exit 1
  fi
  jq -n --arg url "$url" --arg hash "$hash" '{url: $url, hash: $hash}'
}

# Nix system -> Rust host triple / Espressif (crosstool-NG, LLVM) host triple
declare -A rust_host=(
  [x86_64-linux]=x86_64-unknown-linux-gnu
  [aarch64-linux]=aarch64-unknown-linux-gnu
  [aarch64-darwin]=aarch64-apple-darwin
)
declare -A esp_host=(
  [x86_64-linux]=x86_64-linux-gnu
  [aarch64-linux]=aarch64-linux-gnu
  [aarch64-darwin]=aarch64-apple-darwin
)

rust_hosts='{}'
gcc_hosts='{}'
llvm_hosts='{}'
for system in "${!rust_host[@]}"; do
  rust="$(asset "$rust_assets" "rust-${rust_version}-${rust_host[$system]}.tar.xz")"
  gcc="$(asset "$gcc_assets" "xtensa-esp-elf-${gcc_release}-${esp_host[$system]}.tar.xz")"
  libs="$(asset "$llvm_assets" "libs-clang-esp-${llvm_release}-${esp_host[$system]}.tar.xz")"
  full="$(asset "$llvm_assets" "clang-esp-${llvm_release}-${esp_host[$system]}.tar.xz")"

  rust_hosts="$(jq --arg s "$system" --argjson a "$rust" '. + {($s): $a}' <<<"$rust_hosts")"
  gcc_hosts="$(jq --arg s "$system" --argjson a "$gcc" '. + {($s): $a}' <<<"$gcc_hosts")"
  llvm_hosts="$(jq --arg s "$system" --argjson libs "$libs" --argjson full "$full" \
    '. + {($s): {libs: $libs, full: $full}}' <<<"$llvm_hosts")"
done

# Prepare everything in a temporary directory and replace the two output files
# only at the end, so a failure never leaves them out of sync.
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

rust_src_name="rust-src-${rust_version}.tar.xz"
rust_src="$(asset "$rust_assets" "$rust_src_name")"
rust_src_url="$(jq -er .url <<<"$rust_src")"
rust_src_sha256="$(digest "$rust_assets" "$rust_src_name")"
curl -fsSL -o "$tmp/$rust_src_name" "$rust_src_url"
echo "${rust_src_sha256}  $tmp/$rust_src_name" | sha256sum --check --quiet -

lock_path='rust-src/lib/rustlib/src/rust/library/Cargo.lock'
tar -xJf "$tmp/$rust_src_name" -C "$tmp" --wildcards "*/${lock_path}"
std_locks=("$tmp"/*/"$lock_path")
if ((${#std_locks[@]} != 1)) || [[ ! -f "${std_locks[0]}" ]]; then
  echo "expected exactly one ${lock_path} in ${rust_src_name}" >&2
  exit 1
fi

jq -n --sort-keys \
  --arg rv "$rust_version" \
  --argjson rsrc "$rust_src" \
  --argjson rhosts "$rust_hosts" \
  --arg gv "$gcc_release" \
  --argjson ghosts "$gcc_hosts" \
  --arg lv "$llvm_release" \
  --argjson lhosts "$llvm_hosts" \
  '{
    "rust-xtensa": {"version": $rv, "rust-src": $rsrc, "hosts": $rhosts},
    "xtensa-esp-elf": {"version": $gv, "hosts": $ghosts},
    "esp-clang": {"version": $lv, "hosts": $lhosts}
  }' >"$tmp/sources.json"

cp "$tmp/sources.json" "$out"
cp "${std_locks[0]}" "$std_lock_out"
echo "wrote ${out} and ${std_lock_out}" >&2
