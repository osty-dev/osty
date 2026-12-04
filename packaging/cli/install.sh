#!/usr/bin/env bash
set -euo pipefail

readonly release_base_url="${OSTY_RELEASE_BASE_URL:-https://github.com/osty-dev/osty/releases/download}"
readonly latest_release_url="${OSTY_LATEST_RELEASE_URL:-https://github.com/osty-dev/osty/releases/latest}"
readonly install_dir="${OSTY_INSTALL_DIR:-$HOME/.local/bin}"
readonly requested_version="${OSTY_VERSION:-latest}"
readonly require_signature_setting="${OSTY_REQUIRE_SIGNATURE:-0}"
readonly allow_unsigned_setting="${OSTY_ALLOW_UNSIGNED:-0}"
readonly signing_cutover_version="0.1.0"
readonly signature_oidc_issuer="https://token.actions.githubusercontent.com"
readonly signature_workflow_prefix='^https://github\.com/osty-dev/osty/\.github/workflows/release-cli\.yml@refs/tags/v'

dry_run=false
work_dir=""

cleanup() {
	if [ -n "$work_dir" ]; then
		rm -rf "$work_dir"
	fi
}
trap cleanup EXIT

usage() {
	cat <<'USAGE'
usage: install.sh [--dry-run]

Installs the osty CLI from https://github.com/osty-dev/osty/releases after
verifying the archive against the release checksums.txt (SHA-256). When cosign
is on PATH, checksums.txt must also carry a valid Sigstore signature from the
osty-dev/osty release-cli.yml workflow (required by default for v0.1.0+).

environment:
  OSTY_VERSION               release to install, such as 0.1.0 or v0.1.0 (default latest)
  OSTY_INSTALL_DIR           directory for the osty binary (default $HOME/.local/bin)
  OSTY_RELEASE_BASE_URL      release download base URL
                             (default https://github.com/osty-dev/osty/releases/download)
  OSTY_REQUIRE_SIGNATURE     1 fails closed unless cosign verifies checksums.txt (default 0)
  OSTY_ALLOW_UNSIGNED        1 permits a missing signature bundle on v0.1.0+ when cosign is
                             on PATH and OSTY_REQUIRE_SIGNATURE is 0 (unsafe, default 0)
  OSTY_CHECKSUMS_BUNDLE_URL  Sigstore bundle for checksums.txt
                             (default <release>/checksums.txt.sigstore.json)
USAGE
}

say() {
	printf 'osty-install: %s\n' "$*"
}

die() {
	printf 'osty-install: error: %s\n' "$*" >&2
	exit 1
}

need() {
	command -v "$1" >/dev/null 2>&1 || die "$1 is required"
}

sha256_of() {
	if command -v sha256sum >/dev/null 2>&1; then
		sha256sum "$1" | cut -d' ' -f1
	elif command -v shasum >/dev/null 2>&1; then
		shasum -a 256 "$1" | cut -d' ' -f1
	else
		die "sha256sum or shasum is required to verify the download"
	fi
}

detect_os() {
	case "$(uname -s)" in
	Linux) printf 'linux' ;;
	Darwin) printf 'darwin' ;;
	*) die "unsupported OS $(uname -s); osty releases cover linux and darwin" ;;
	esac
}

detect_arch() {
	case "$(uname -m)" in
	x86_64 | amd64) printf 'amd64' ;;
	arm64 | aarch64) printf 'arm64' ;;
	*) die "unsupported architecture $(uname -m); osty releases cover amd64 and arm64" ;;
	esac
}

flag_setting() {
	local name="$1" value="$2"
	case "$(printf '%s' "$value" | tr '[:upper:]' '[:lower:]')" in
	1 | true | yes) printf 'true' ;;
	0 | false | no | "") printf 'false' ;;
	*) die "$name must be 1 or 0, got \"$value\"" ;;
	esac
}

signature_required() {
	flag_setting OSTY_REQUIRE_SIGNATURE "$require_signature_setting"
}

unsigned_allowed() {
	flag_setting OSTY_ALLOW_UNSIGNED "$allow_unsigned_setting"
}

release_is_signed() {
	local core="${1%%[-+]*}" index
	local -a release_parts cutover_parts
	IFS=. read -r -a release_parts <<<"$core"
	IFS=. read -r -a cutover_parts <<<"$signing_cutover_version"
	for index in 0 1 2; do
		if [ "$((10#${release_parts[index]}))" -ne "$((10#${cutover_parts[index]}))" ]; then
			[ "$((10#${release_parts[index]}))" -gt "$((10#${cutover_parts[index]}))" ]
			return
		fi
	done
	return 0
}

bundle_mandatory() {
	local version="$1" required="$2" allow_unsigned="$3"
	[ "$required" = true ] || { [ "$allow_unsigned" != true ] && release_is_signed "$version"; }
}

signature_identity_regexp() {
	local escaped="${1//./\\.}"
	escaped="${escaped//+/\\+}"
	printf '%s%s$' "$signature_workflow_prefix" "$escaped"
}

cosign_without_env_flags() {
	local name
	local -a unset_flags=()
	for name in $(compgen -e); do
		case "$name" in
		COSIGN_*) unset_flags+=(-u "$name") ;;
		esac
	done
	env ${unset_flags[@]+"${unset_flags[@]}"} cosign "$@"
}

verify_checksums_signature() {
	local version="$1" required="$2" bundle_url="$3" allow_unsigned="$4" bundle="$work_dir/checksums.txt.sigstore.json" identity
	if ! cosign version >/dev/null 2>&1; then
		if [ "$required" = true ]; then
			die "OSTY_REQUIRE_SIGNATURE=1 needs a working cosign on PATH to verify checksums.txt; nothing was extracted or installed"
		fi
		say "signature: cosign not found, checksums.txt signature not checked (install cosign or set OSTY_REQUIRE_SIGNATURE=1 to require it)"
		return 0
	fi
	if ! curl -fsL --retry 3 -o "$bundle" "$bundle_url"; then
		if bundle_mandatory "$version" "$required" "$allow_unsigned"; then
			die "could not download the checksums.txt signature bundle $bundle_url; nothing was extracted or installed"
		fi
		say "signature: no bundle at $bundle_url, checksums.txt signature not checked"
		return 0
	fi
	identity="$(signature_identity_regexp "$version")"
	if ! cosign_without_env_flags verify-blob --bundle "$bundle" --certificate-oidc-issuer "$signature_oidc_issuer" --certificate-identity-regexp "$identity" "$work_dir/checksums.txt" >"$work_dir/cosign.log" 2>&1; then
		die "cosign rejected the checksums.txt signature (issuer $signature_oidc_issuer, identity $identity): $(tail -n 3 "$work_dir/cosign.log" | tr '\n' ' '); nothing was extracted or installed"
	fi
	say "signature verified: checksums.txt signed by the osty-dev/osty release workflow for v$version"
}

resolve_version() {
	local version="$requested_version" effective
	if [ "$version" = "latest" ]; then
		effective="$(curl -fsSLI --retry 3 -o /dev/null -w '%{url_effective}' "$latest_release_url")" || die "could not resolve the latest release from $latest_release_url"
		version="${effective##*/}"
	fi
	version="${version#v}"
	if ! printf '%s' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.-]+)?$'; then
		die "OSTY_VERSION must be latest or a release such as 0.1.0, got \"$requested_version\""
	fi
	printf '%s' "$version"
}

parse_args() {
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--dry-run) dry_run=true ;;
		-h | --help)
			usage
			exit 0
			;;
		*)
			usage >&2
			printf 'osty-install: error: unknown argument %s\n' "$1" >&2
			exit 2
			;;
		esac
		shift
	done
}

main() {
	local version os arch archive url checksums_url bundle_url require_signature allow_unsigned expected actual
	parse_args "$@"
	require_signature="$(signature_required)"
	allow_unsigned="$(unsigned_allowed)"
	need curl
	need tar
	need uname
	os="$(detect_os)"
	arch="$(detect_arch)"
	version="$(resolve_version)"
	archive="osty_${version}_${os}_${arch}.tar.gz"
	url="$release_base_url/v$version/$archive"
	checksums_url="$release_base_url/v$version/checksums.txt"
	bundle_url="${OSTY_CHECKSUMS_BUNDLE_URL:-$checksums_url.sigstore.json}"
	say "osty $version for $os/$arch"
	say "archive:   $url"
	say "checksums: $checksums_url"
	say "signature: $bundle_url (required: $require_signature)"
	say "target:    $install_dir/osty"
	if [ "$dry_run" = true ]; then
		say "dry run: nothing downloaded or installed"
		return 0
	fi
	work_dir="$(mktemp -d "${TMPDIR:-/tmp}/osty-install.XXXXXX")"
	curl -fsSL --retry 3 -o "$work_dir/$archive" "$url" || die "could not download $url"
	curl -fsSL --retry 3 -o "$work_dir/checksums.txt" "$checksums_url" || die "could not download $checksums_url"
	verify_checksums_signature "$version" "$require_signature" "$bundle_url" "$allow_unsigned"
	expected="$(awk -v name="$archive" '$2 == name || $2 == "*" name { print $1 }' "$work_dir/checksums.txt")"
	if [ -z "$expected" ] || [ "$(printf '%s\n' "$expected" | wc -l | tr -d ' ')" != "1" ]; then
		die "checksums.txt has no single entry for $archive"
	fi
	actual="$(sha256_of "$work_dir/$archive")"
	if [ "$actual" != "$expected" ]; then
		die "sha256 mismatch for $archive: checksums.txt lists $expected, download is $actual; nothing was extracted or installed"
	fi
	say "sha256 verified: $actual"
	mkdir "$work_dir/extract"
	tar -xzf "$work_dir/$archive" -C "$work_dir/extract" osty || die "$archive does not contain an osty binary"
	mkdir -p "$install_dir"
	install -m 0755 "$work_dir/extract/osty" "$install_dir/osty"
	say "installed $("$install_dir/osty" version)"
	case ":$PATH:" in
	*":$install_dir:"*) ;;
	*) say "add $install_dir to PATH to run osty from any directory" ;;
	esac
}

main "$@"
