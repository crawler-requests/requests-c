#!/usr/bin/env bash
# requests-c bash library
# Source this file to use: source lib/requests.sh
# Native CLI delivery: env override > local cache > GitHub Release (pinned
# version) > self-build fallback. See docs/delivery-model.md.

REQUESTS_ENGINE_VERSION="${REQUESTS_ENGINE_VERSION:-0.1.0}"
REQUESTS_RELEASE_BASE="https://github.com/crawler-requests/requests-go/releases/download/v${REQUESTS_ENGINE_VERSION}"
REQUESTS_CACHE_DIR="${REQUESTS_CACHE_DIR:-$HOME/.cache/requests}"

_requests_os() {
    case "$(uname -s)" in
        Linux)  echo linux ;;
        Darwin) echo darwin ;;
        MINGW*|MSYS*|CYGWIN*) echo windows ;;
        *)      echo linux ;;
    esac
}
_requests_arch() {
    case "$(uname -m)" in
        x86_64|amd64) echo amd64 ;;
        aarch64|arm64) echo arm64 ;;
        *) echo amd64 ;;
    esac
}

_find_requests_cli() {
    local name="requests-cli-$(_requests_os)-$(_requests_arch)"
    local candidates=(
        "${REQUESTS_CLI:-}"
        "${REQUESTS_CACHE_DIR}/v${REQUESTS_ENGINE_VERSION}/$(_requests_os)-$(_requests_arch)/requests-cli"
        "$(dirname "${BASH_SOURCE[0]}")/../libs/$name"
        "$(dirname "${BASH_SOURCE[0]}")/../libs_dist/$name"
        "$(dirname "${BASH_SOURCE[0]}")/$name"
        "$HOME/requests/$name"
        "$(dirname "${BASH_SOURCE[0]}")/../../requests/libs_dist/$name"
        "$(dirname "${BASH_SOURCE[0]}")/../../../requests/libs_dist/$name"
    )
    for c in "${candidates[@]}"; do
        if [ -n "$c" ] && [ -x "$c" ]; then echo "$c"; return; fi
    done
    return 1
}

_ensure_requests_cli() {
    local cli
    cli=$(_find_requests_cli) && { echo "$cli"; return; }
    # Download from GitHub Release into cache
    local os="$(_requests_os)" arch="$(_requests_arch)" name url
    name="requests-cli-${os}-${arch}"
    url="${REQUESTS_RELEASE_BASE}/${name}"
    local dest_dir="${REQUESTS_CACHE_DIR}/v${REQUESTS_ENGINE_VERSION}/${os}-${arch}"
    mkdir -p "$dest_dir"
    echo "requests: downloading $url" >&2
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --connect-timeout 15 --max-time 300 --retry 3 --retry-all-errors -o "$dest_dir/requests-cli" "$url" || cli=""
    elif command -v wget >/dev/null 2>&1; then
        wget -q -T 300 -t 3 -O "$dest_dir/requests-cli" "$url" || cli=""
    else
        cli=""
    fi
    if [ -x "$dest_dir/requests-cli" ]; then
        # Fetch libcurl-impersonate from the same Release so fingerprinting works.
        local lc="$dest_dir/libcurl-impersonate.so.4.8.0"
        if [ ! -f "$lc" ]; then
            local lc_url="${REQUESTS_RELEASE_BASE}/libcurl-impersonate.so.4.8.0"
            echo "requests: downloading $lc_url" >&2
            if command -v curl >/dev/null 2>&1; then
                curl -fsSL --connect-timeout 15 --max-time 300 --retry 3 --retry-all-errors -o "$lc" "$lc_url" || true
            elif command -v wget >/dev/null 2>&1; then
                wget -q -T 300 -t 3 -O "$lc" "$lc_url" || true
            fi
            [ -f "$lc" ] && ln -sf libcurl-impersonate.so.4.8.0 "$dest_dir/libcurl-impersonate.so"
            [ -f "$lc" ] && ln -sf libcurl-impersonate.so.4.8.0 "$dest_dir/libcurl-impersonate.so.4"
        fi
        echo "$dest_dir/requests-cli"; return
    fi
    # Self-build fallback (offline / no prebuilt platform)
    local root
    root="$(dirname "${BASH_SOURCE[0]}")/../../requests"
    if [ -x "$root/build-cli.sh" ]; then
        (cd "$root" && ./build-cli.sh) >&2 && echo "$root/libs_dist/requests-cli-${os}-${arch}" && return
    fi
    echo "CLI binary not found (set REQUESTS_CLI or install Rust toolchain)" >&2
    return 1
}

requests_version() {
    local cli
    cli=$(_ensure_requests_cli) || return 1
    "$cli" version
}

requests_request() {
    local cli config_json
    cli=$(_ensure_requests_cli) || return 1
    config_json="$1"
    echo "$config_json" | "$cli" request
}

requests_get() {
    local url="$1"
    requests_request '{"url":"'"$url"'","method":"GET","stream":false}'
}

requests_post() {
    local url="$1" body="$2"
    requests_request '{"url":"'"$url"'","method":"POST","body":"'"$body"'","stream":false}'
}
