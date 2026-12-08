# Osty for Bitbucket Pipelines

These starter pipelines run `osty xray` on every push and publish the result to the commit as a Bitbucket Cloud Code Insights security report.
Reviewers then see one annotation per vulnerable package, with the upgrade that fixes it, on the commit and on its pull request.

## Files

| File | Use it for |
| --- | --- |
| `bitbucket-pipelines.rust.yml` | Rust repositories with a `Cargo.lock`. |
| `bitbucket-pipelines.yml` | Repositories that mix Node or TypeScript, Python, Go and Rust. |

## Setup

Copy one file to the root of your repository and name it `bitbucket-pipelines.yml`.
Enable Pipelines under Repository settings, Pipelines, Settings.
Push a commit.
The `Osty X-Ray` step installs `osty`, scans the repository and publishes a report named `Osty Security Scan` to the commit.

No token or repository variable is needed.
`--pipelines-proxy` sends the report through the authenticating proxy that Bitbucket Pipelines runs next to every step at `http://host.docker.internal:29418`.
If your runner exposes the proxy at another address, such as `http://localhost:29418`, add `--pipelines-proxy-url` with that address.

## How the Rust pipeline works

The step caches the Cargo registry, runs `cargo vendor` so `osty` can read every crate offline, and starts the Docker service for the reachability analyzers.
`osty xray --reachability auto --pull-analyzers --dependency-cache cargo=vendor --allow-build-scripts` checks whether your code can reach each vulnerable function and drops findings it proves unreachable.
`--allow-build-scripts` lets Cargo run crate build scripts and proc-macros inside the isolated analyzer container; remove it if you want `osty` to refuse build scripts.
`osty xray` only reads the repository, so it writes its JSON report to `/tmp` and the step copies it back as the `osty-xray.json` artifact.
`osty bitbucket publish-insights` then turns that report into the Code Insights report and annotations.

## Choosing when the pipeline fails

The report is `FAILED` when any actionable finding is `HIGH` or `CRITICAL`.
Change that with `--fail-on critical`, `medium`, `low`, `any` or `none` on the `publish-insights` line.
The step itself stays green so the report is always published.
Add `--exit-on-fail` to the `publish-insights` line to make the step fail with exit code 2 after publishing a `FAILED` report.
On Bitbucket Premium you can instead block merges with a merge check that requires the `Osty Security Scan` report to pass.

## Pinning the osty version

The pipelines install the latest `osty` release by default.
Set a repository variable named `OSTY_VERSION`, such as `0.2.0`, to pin a release.
The installer checks the archive against the release checksums, and against its Sigstore signature when `cosign` is on `PATH`, before it installs anything.

## Publishing from outside Pipelines

Outside Bitbucket Pipelines, publish with a token instead of the proxy.
Create a repository access token that can write Code Insights reports, store it in the `OSTY_BITBUCKET_TOKEN` environment variable, and run the command below.

```bash
osty bitbucket publish-insights --report osty-xray.json --repo <workspace>/<repo> --commit <sha>
```

Use `--auth-mode basic` with `username:app-password` in the variable for an app password.
Use `--token-env <NAME>` to read the token from another variable.
`osty` never accepts the token itself as a flag.
Add `--dry-run` to print the exact report and annotations as JSON without sending anything.
