# osty CLI

Osty (osty.dev) is a pre-install supply-chain firewall and production patch control plane that shows every OS and app package running per live service, detonates new package releases in honey-secret Firecracker sandboxes before CI or coding agents install them, checks upgrade compatibility, and ships build-tested verified fix PRs or policy-governed fleet rollouts.

`osty` is its command-line tool.
It gates lockfiles against Ed25519-signed verdicts before anything installs, exposes a zero-auth local stdio MCP server (`osty mcp`) for Claude Code, Cursor, and Codex, validates `.osty/policy.yaml`, signs build provenance, exports OpenVEX v0.2.0 and signed JSON remediation evidence bundles, explains every allow, hold, and block offline, and moves signed intelligence into air-gapped networks.
It is a single static Go binary built with `CGO_ENABLED=0` for Linux and macOS on `amd64` and `arm64`.

## Problems solved

- **Pre-install malicious package blocking**: Stops compromised npm, PyPI, Go, and Cargo releases, malicious `postinstall` or `setup.py` hooks, slopsquatting, and zero-knowledge dependency confusion before packages execute on developer laptops or CI runners.
- **Zero-auth local MCP for coding agents**: Runs `osty mcp --root . --offline` over stdio so Claude Code, Cursor, and Codex can run `xray_repo`, `verify_lockfile`, `verify_ai_artifact`, and `validate_policy` with zero OAuth login, zero source upload, and zero workspace writes.
- **Offline and air-gapped CI gating**: Verifies `package-lock.json`, `uv.lock`, `requirements.txt`, `go.sum`, and `go.mod` against a local SQLite edge cache of Ed25519-signed verdicts with zero outbound network calls during verification.
- **AI artifact and MCP server vetting**: Inspects pickle, PyTorch, safetensors, GGUF, and ONNX model files as well as MCP server packages offline and fails closed unless the verdict is `CLEAN`.
- **Signed build provenance and OpenVEX audit exports**: Generates and verifies Ed25519 provenance attestations, exports OpenVEX v0.2.0 (`osty compliance openvex`) and signed SOC 2, ISO 27001, EU CRA, and FedRAMP remediation evidence bundles (`osty compliance export`), and explains every allow, hold, block, or CVE decision offline.

## How Osty compares

| Capability | Osty (`osty` CLI + Firewall) | Static scanners (Snyk, Trivy, Grype) | Package heuristics (Socket) | Dependency bots (Dependabot, Renovate) |
| --- | --- | --- | --- | --- |
| Pre-install Firecracker behavioral detonation with honey-secrets | Yes (signed Ed25519 verdicts) | No (static rules or CVE DB only) | Static AST and metadata heuristics | No |
| Zero-auth local stdio MCP for coding agents | Yes (`osty mcp --root . --offline`) | No | OAuth-gated hosted MCP | No |
| Offline and air-gapped lockfile gate with signed cache | Yes (`osty airgap import` + `osty verify`) | Partial (CVE DB sync, no detonation verdicts) | No (SaaS API required) | No |
| AI model (pickle, PyTorch, safetensors, GGUF, ONNX) and MCP vetting | Yes (`osty verify --ai-artifact`) | No | Partial | No |
| Distro backport truth and native-compiler CVE reachability | Yes (OVAL, USN, SecDB, CSAF, ALAS + native compilers) | Partial (distro DBs, limited compiler call graphs) | Enterprise-only static reachability | No |
| OpenVEX v0.2.0 and Ed25519-signed remediation evidence export | Yes (`osty compliance openvex` + `export`) | Partial | No | No |
| Formal TLA+ safety proofs and open adversarial benchmark | Yes (9 TLA+ models, 15 scenarios) | No | No | No |

See the full comparisons at [Osty vs Snyk](https://osty.dev/compare/osty-vs-snyk), [Osty vs Socket](https://osty.dev/compare/osty-vs-socket), [Osty vs Aikido Security](https://osty.dev/compare/osty-vs-aikido), [Osty vs Endor Labs](https://osty.dev/compare/osty-vs-endor-labs), [Osty vs Trivy](https://osty.dev/compare/osty-vs-trivy), [Osty vs Grype](https://osty.dev/compare/osty-vs-grype), [Osty vs StepSecurity](https://osty.dev/compare/osty-vs-stepsecurity), and [Osty vs Kodem](https://osty.dev/compare/osty-vs-kodem).

## Install

### Homebrew

```bash
brew install osty-dev/tap/osty
osty version
```

The formula lives in [`osty-dev/homebrew-tap`](https://github.com/osty-dev/homebrew-tap).
Its `test do` block runs `osty version`.
It downloads each archive from `https://osty.dev/dl/cli/homebrew/v<version>/osty_<version>_<os>_<arch>.tar.gz`, which redirects with a `302` to the same asset on GitHub Releases and records an anonymous aggregate download count.
Homebrew still checks the archive against the formula's `sha256`.
Maintainers can report install counts with `python3 tools/cli_install_stats.py` from the source repository.

### install.sh

```bash
curl -fsSL https://raw.githubusercontent.com/osty-dev/osty/main/packaging/cli/install.sh | bash
```

The script downloads `osty_<version>_<os>_<arch>.tar.gz` and `checksums.txt` from the release, checks the archive's SHA-256 with `sha256sum` or `shasum -a 256`, and only then extracts and installs `osty` with mode `0755`.
A checksum mismatch stops the script before anything is extracted.
When a working `cosign` is on `PATH`, the script also downloads `checksums.txt.sigstore.json` and runs `cosign verify-blob` on `checksums.txt` before it trusts any checksum.
The signature must come from `.github/workflows/release-cli.yml` in `github.com/osty-dev/osty` running on the `v<version>` tag, issued by `https://token.actions.githubusercontent.com`, and a rejected signature stops the script before anything is extracted.
For releases `v0.1.0` and newer, a missing signature bundle fails closed whenever `cosign` is on `PATH` unless `OSTY_ALLOW_UNSIGNED=1` is set.
Set `OSTY_REQUIRE_SIGNATURE=1` to fail closed when `cosign` is missing or the release has no signature bundle; it always overrides `OSTY_ALLOW_UNSIGNED`.

| Variable or flag | Default | Effect |
| --- | --- | --- |
| `OSTY_VERSION` | `latest` | Release to install, such as `0.1.0` or `v0.1.0`. |
| `OSTY_INSTALL_DIR` | `$HOME/.local/bin` | Directory that receives the `osty` binary. |
| `OSTY_RELEASE_BASE_URL` | `https://github.com/osty-dev/osty/releases/download` | Download base, for a mirror or an internal artifact store. |
| `OSTY_REQUIRE_SIGNATURE` | `0` | `1` refuses to install unless `cosign` verifies the Sigstore signature on `checksums.txt`. |
| `OSTY_ALLOW_UNSIGNED` | `0` | `1` allows a missing signature bundle on `v0.1.0+` when `cosign` is on `PATH` and `OSTY_REQUIRE_SIGNATURE` is `0` (unsafe; never overrides `OSTY_REQUIRE_SIGNATURE=1`). |
| `OSTY_CHECKSUMS_BUNDLE_URL` | `<release>/checksums.txt.sigstore.json` | Sigstore bundle for `checksums.txt`, for a mirror that stores it elsewhere. |
| `--dry-run` | off | Print the URLs and target path, then exit without downloading. |

```bash
curl -fsSL https://raw.githubusercontent.com/osty-dev/osty/main/packaging/cli/install.sh | OSTY_VERSION=0.1.0 OSTY_INSTALL_DIR=/usr/local/bin bash
curl -fsSL https://raw.githubusercontent.com/osty-dev/osty/main/packaging/cli/install.sh | bash -s -- --dry-run
```

### GitHub Releases

Every [release](https://github.com/osty-dev/osty/releases) publishes these assets:

| Asset | Contents |
| --- | --- |
| `osty_<version>_linux_amd64.tar.gz`, `osty_<version>_linux_arm64.tar.gz` | `osty`, `LICENSE`, `NOTICE`, `licenses/LICENSE-APACHE-2.0`, `licenses/LICENSE-SOURCE-AVAILABLE.txt` |
| `osty_<version>_darwin_amd64.tar.gz`, `osty_<version>_darwin_arm64.tar.gz` | Same as Linux |
| `osty-sensor_<version>_linux_amd64.tar.gz`, `osty-sensor_<version>_linux_arm64.tar.gz` | `osty-sensor`, `LICENSE`, `NOTICE`, `licenses/LICENSE-APACHE-2.0`, `licenses/ebpf/LICENSE`, `licenses/ebpf/LICENSE.GPL-2.0` |
| `checksums.txt` | SHA-256 of every archive |
| `checksums.txt.sigstore.json` | Keyless Sigstore signature bundle for `checksums.txt` from the release workflow |

`osty-sensor` is the Linux host agent, so it ships for Linux only.
Verify a manual download before you run it:

```bash
sha256sum --ignore-missing -c checksums.txt
tar -xzf osty_0.1.0_linux_amd64.tar.gz osty
./osty version
```

On macOS, use `shasum -a 256 -c --ignore-missing checksums.txt`.
Check the signature on `checksums.txt` before you trust it:

```bash
cosign verify-blob --bundle checksums.txt.sigstore.json \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --certificate-identity-regexp '^https://github\.com/osty-dev/osty/\.github/workflows/[A-Za-z0-9._-]+\.ya?ml@refs/tags/v0\.1\.0$' \
  checksums.txt
```

## Quickstart

```bash
osty version
osty policy validate .osty/policy.yaml
osty airgap import --archive osty-intel.tar.gz --brain-public-key brain.pub.pem --cache edge-cache.sqlite --json
osty verify --lockfile package-lock.json --cache edge-cache.sqlite --policy .osty/policy.yaml --json
osty verify --ai-artifact model.safetensors --json
osty explain --package npm:left-pad@1.3.0 --cache edge-cache.sqlite --json
osty stamp keygen --private-key stamp.pem --public-key stamp.pub.pem
osty stamp --artifact-digest sha256:<digest> --signing-key stamp.pem --out provenance.json
osty stamp verify --attestation provenance.json --public-key stamp.pub.pem --artifact-digest sha256:<digest>
osty compliance openvex --framework soc2 --input evidence.json --ledger-keys ledger-keys.json --out remediation.openvex.json
osty compliance export --framework soc2 --input evidence.json --signing-key stamp.pem --out evidence-bundle.tar.gz
```

Register the zero-auth local stdio MCP server in Claude Code (or point Cursor or Codex at `osty mcp --root . --offline`):

```bash
claude mcp add osty-local -- osty mcp --root . --offline
```

`osty mcp` exposes four read-only tools confined to `--root` (`xray_repo`, `verify_lockfile`, `verify_ai_artifact`, and `validate_policy`) with zero OAuth login, zero source upload, and zero workspace writes.
Pair it with the public remote MCP server at `https://mcp.osty.dev/mcp` for signed Plane 1 verdicts and distro backport lookups.

Every command exits 0 on success, 1 when a check fails or a dependency is held or blocked, and 2 on a usage error.
`osty verify` reads `package-lock.json`, `go.sum`, `go.mod`, `requirements.txt` and `uv.lock`.
`osty verify --ai-artifact` vets a pickle, PyTorch, safetensors, GGUF or ONNX model file or an MCP server package offline, and it passes only a `CLEAN` verdict, so an incomplete inspection blocks.
`OSTY_EDGE_CACHE` and `OSTY_POLICY_PATH` set the defaults for `--cache` and `--policy`, and `OSTY_SIGNING_KEY` sets the default for `osty stamp --signing-key`.

The full reference is at <https://osty.dev/docs/cli> and the policy schema is at <https://osty.dev/docs/policy>.
To run the same gate in GitHub Actions, use [`osty-dev/osty-action`](https://github.com/osty-dev/osty-action).

## Licensing

Osty licenses each component separately, and the `LICENSE` file in each archive is the machine-checked component map.

| Artifact | SPDX license expression | Why |
| --- | --- | --- |
| `osty` binary | `Apache-2.0 AND LicenseRef-Osty-Source-Available` | `cmd/osty` is Apache 2.0, and it links the source-available policy evaluator, edge cache, reachability engine and AI artifact vetting engine for `osty policy`, `explain`, `verify`, `xray`, `waiver` and `airgap import`. |
| `osty-sensor` binary | `Apache-2.0` | Its packages are Apache 2.0, and its embedded eBPF programs are `MIT OR GPL-2.0-only`, which the Apache 2.0 distribution absorbs. |
| `packaging/cli/` (this directory: `install.sh`, `.goreleaser.yaml`, the Homebrew template) | `Apache-2.0` | Tier 1 of `LICENSE`. |

The license texts ship in every archive under `licenses/`.
Proprietary Osty components such as `osty-brain` and `osty-control` are not part of any public release.

## Releasing

Releases are cut by `.github/workflows/release-cli.yml` in `osty-dev/osty`, never from a laptop.
`install.sh` and `osty-dev/osty-action` only trust a `checksums.txt.sigstore.json` whose keyless certificate names a workflow in `github.com/osty-dev/osty` running on the `v<version>` tag, so only that workflow can publish a release they accept.

Maintainers release a version by tagging the release commit of the private source repository first, then the matching public commit of `osty-dev/osty`, with the same signed tag:

```bash
git -C <source checkout> tag -s v0.1.1 -m "osty 0.1.1"
git -C <source checkout> push origin v0.1.1
git -C <osty-dev/osty checkout> tag -s v0.1.1 -m "osty 0.1.1"
git -C <osty-dev/osty checkout> push origin v0.1.1
```

Each repository's tag points at a commit in its own history.
Never push the source tag to `osty-dev/osty`, because that publishes every private commit it reaches.

The tag push runs `release-cli.yml` in `osty-dev/osty`, which does the following, in order:

- Refuses to publish unless the ref is a `vX.Y.Z` or `vX.Y.Z-prerelease` tag in `osty-dev/osty` and `vars.OSTY_PINNED_ADVISORY_KEYS` is set.
- Checks out the Go source from `ohigs/osty` (or `vars.OSTY_SOURCE_REPO`) at the same tag with `secrets.OSTY_SOURCE_READ_TOKEN`, and fails unless the checkout is exactly that tag.
- Runs the `analyzers` matrix job before the `release` job, which repeats the same plan, tag checkout and already-released check and builds `go-analyzer`, `ts-analyzer`, `py-analyzer`, `java-analyzer` and `rust-analyzer` for `linux/amd64` and `linux/arm64` with SBOM and `mode=max` provenance attestations.
- Resolves every analyzer image with `deploy/prod/release/resolve-image.sh` to the public `LicenseRef-Osty-Source-Available` tier, pushes it to `ghcr.io/osty-dev/<name>:<version>` (or `vars.OSTY_PUBLIC_REGISTRY`), checks the pushed index carries both platforms, and signs and verifies its digest with keyless cosign under the same `release-cli.yml` identity.
- Downloads the five analyzer digests, assembles the sorted `OSTY_PINNED_ANALYZER_IMAGES` list `go=<image>@sha256:<digest>,java=...,python=...,rust=...,typescript=...`, validates it with `release.sh check-analyzer-images`, and records it in `analyzer-images.json`.
- Validates the keys with `release.sh check-keys`, runs `goreleaser check` and `goreleaser release --clean` with `.goreleaser.yaml`, which builds every archive, signs `checksums.txt` keylessly with the workflow's GitHub OIDC token, and uploads everything to a draft release.
- Runs `release.sh verify-dist`, which fails unless all 4 `osty` binaries embed the pinned advisory feed keys and the pinned analyzer image digests.
- Runs `cosign verify-blob` on `checksums.txt.sigstore.json` with issuer `https://token.actions.githubusercontent.com` and the exact identity `https://github.com/osty-dev/osty/.github/workflows/release-cli.yml@refs/tags/v<version>`.
- Installs the built archive with `install.sh` and `OSTY_REQUIRE_SIGNATURE=1` from a local mirror, and checks the draft assets match the verified build byte for byte.
- Publishes the draft, then installs the live release with `install.sh` and `OSTY_REQUIRE_SIGNATURE=1`.
- Renders `Formula/osty.rb` with `render_formula.py`, commits it to `osty-dev/homebrew-tap` when `secrets.OSTY_HOMEBREW_TAP_TOKEN` is set and the tag is not a prerelease, and keeps it with `checksums.txt`, `analyzer-images.json` and the bundle as the `osty-cli-<version>` run artifact.

A failure before the publish step leaves at most a draft, which the next run on the tag replaces.
A published tag is never replaced; fix forward with a new tag.

Only the `analyzers` job holds `packages: write`, alongside `contents: read` and `id-token: write` for keyless signing.
The `release` job keeps `contents: write` and `id-token: write` and never pushes an image.
Both jobs run in the `release-cli` environment, and a dry run builds the analyzer images to the build cache only, with no registry login, push, signature or artifact.

| Setting in `osty-dev/osty` | Kind | Purpose |
| --- | --- | --- |
| `OSTY_PINNED_ADVISORY_KEYS` | Variable | Comma-separated base64 raw Ed25519 public keys of the production advisory feed, from `release.sh pubkey <pem>`. |
| `OSTY_SOURCE_READ_TOKEN` | Secret | Fine-grained token with read-only `Contents` access to the source repository. |
| `OSTY_SOURCE_REPO` | Variable, optional | Source repository, default `ohigs/osty`. |
| `OSTY_HOMEBREW_TAP_TOKEN` | Secret, optional | Fine-grained token with `Contents: write` on `osty-dev/homebrew-tap`; without it the run summary says how to commit the formula by hand. |
| `OSTY_PUBLIC_REGISTRY` | Variable, optional | Lowercase `host/namespace` the analyzer images are pushed to, default `ghcr.io/osty-dev`. |
| `OSTY_PUBLIC_REGISTRY_USERNAME` and `OSTY_PUBLIC_REGISTRY_TOKEN` | Secrets, optional | Registry credentials for the analyzer push, default `github.actor` and the workflow `GITHUB_TOKEN`. |

`workflow_dispatch` defaults to `dry_run: true`, which builds a GoReleaser snapshot with `--skip=sign,publish`, needs no OIDC token and never touches a release.
Pass `tag: v0.1.1` to rehearse a tag build, or dispatch from a tag ref with `dry_run: false` to publish it.

`OSTY_PINNED_ADVISORY_KEYS` is passed to the `osty` build as `-X github.com/osty-io/osty/internal/shared/xray.PinnedAdvisoryKeys=<keys>`, so the released `osty xray` trusts `https://feeds.osty.dev/advisories/v1/latest.json` with no flags.
The guard holds even when GoReleaser runs directly: every non-snapshot run first runs `release.sh check-keys`, and every built `osty` binary must pass `release.sh verify-binary` before anything is archived or published.
Snapshot builds (`goreleaser release --snapshot`) skip both checks and stay development builds.

`OSTY_PINNED_ANALYZER_IMAGES` is passed to the `osty` build as `-X github.com/osty-io/osty/internal/shared/reachwire.PinnedAnalyzerImages=<images>`, so the released `osty xray --reachability auto` runs the exact analyzer digests this release published.
Every non-snapshot GoReleaser run first runs `release.sh check-analyzer-images`, which fails closed on an empty list, and every built `osty` binary must pass `release.sh verify-binary <binary> <keys> <analyzer-images>`.
`check-analyzer-images` accepts only a single line naming each of `go`, `java`, `python`, `rust` and `typescript` once, each as `<registry>/<name>@sha256:<64 lowercase hex>` with the matching `go-analyzer`, `java-analyzer`, `py-analyzer`, `rust-analyzer` or `ts-analyzer` repository.
`verify-binary` and `verify-dist` skip the analyzer check only when no analyzer image list is given, as in a dry run.
Development and snapshot builds keep the local `osty/<name>:v1` tags.

`osty` never pulls an analyzer image on its own: every analyzer container runs with `--pull=never` and `--network=none`, which keeps offline, air-gapped and VPC edge runs closed to the network.
`osty xray --reachability auto --pull-analyzers` runs `docker pull` once for each missing digest-pinned analyzer image before the scan, refuses to pull a mutable tag, and cannot be combined with `--offline`.

To rehearse locally from a clean checkout of the tag, with a checkout of `osty-dev/homebrew-tap` next to it:

```bash
export OSTY_PINNED_ADVISORY_KEYS="$(packaging/cli/release.sh pubkey advisory-signing.pub.pem)"
export OSTY_PINNED_ANALYZER_IMAGES="go=ghcr.io/osty-dev/go-analyzer@sha256:<digest>,java=ghcr.io/osty-dev/java-analyzer@sha256:<digest>,python=ghcr.io/osty-dev/py-analyzer@sha256:<digest>,rust=ghcr.io/osty-dev/rust-analyzer@sha256:<digest>,typescript=ghcr.io/osty-dev/ts-analyzer@sha256:<digest>"
packaging/cli/release.sh check-analyzer-images
packaging/cli/release.sh release v0.1.1 --tap-dir ../homebrew-tap --skip-publish
```

The analyzer digests come from the `analyzer-images.json` of a `release-cli.yml` run on the tag.
The local rehearsal builds and verifies everything with `--skip=publish,sign` and renders the formula, and `release.sh` refuses to publish because a signature made outside the workflow would fail every `install.sh` check.
`render_formula.py` fills `homebrew/osty.rb.tmpl` with the version and the four `osty` archive digests from `checksums.txt` and refuses to render if any digest is missing.
GoReleaser's `brews` publisher is deprecated in GoReleaser v2 and its `homebrew_casks` publisher cannot carry a license or a `test do` block, so the formula is rendered from the template and committed to `osty-dev/homebrew-tap`.
The operator runbook is `docs/runbooks/advisory-feed-and-cli-release.md`.
