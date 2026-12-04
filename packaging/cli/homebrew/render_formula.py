#!/usr/bin/env python3
import argparse
import pathlib
import re
import sys

TEMPLATE = pathlib.Path(__file__).resolve().parent / "osty.rb.tmpl"
PLATFORMS = (("darwin", "arm64"), ("darwin", "amd64"), ("linux", "arm64"), ("linux", "amd64"))
PLACEHOLDER = re.compile(r"\{\{([A-Z0-9_]+)\}\}")
VERSION = re.compile(r"^[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?$")
VERSION_MAX_LENGTH = 64
SHA256 = re.compile(r"^[0-9a-f]{64}$")


class RenderError(ValueError):
    pass


def archive_name(version: str, goos: str, goarch: str) -> str:
    return f"osty_{version}_{goos}_{goarch}.tar.gz"


def parse_checksums(text: str) -> dict[str, str]:
    sums: dict[str, str] = {}
    for line in text.splitlines():
        fields = line.split()
        if len(fields) != 2:
            continue
        digest, name = fields[0].lower(), fields[1].lstrip("*")
        if not SHA256.match(digest):
            raise RenderError(f"checksums.txt line for {name} is not a sha256 digest")
        if name in sums and sums[name] != digest:
            raise RenderError(f"checksums.txt lists {name} twice with different digests")
        sums[name] = digest
    return sums


def render(template: str, version: str, checksums: str) -> str:
    version = version.removeprefix("v")
    if len(version) > VERSION_MAX_LENGTH or not VERSION.fullmatch(version):
        raise RenderError(f"version must look like 0.1.0, got {version!r}")
    sums = parse_checksums(checksums)
    values = {"VERSION": version}
    for goos, goarch in PLATFORMS:
        name = archive_name(version, goos, goarch)
        if name not in sums:
            raise RenderError(f"checksums.txt has no entry for {name}")
        values[f"SHA256_{goos.upper()}_{goarch.upper()}"] = sums[name]
    unknown = sorted(set(PLACEHOLDER.findall(template)) - set(values))
    if unknown:
        raise RenderError(f"template uses unknown placeholders {unknown}")
    return PLACEHOLDER.sub(lambda match: values[match.group(1)], template)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Render the osty Homebrew formula for osty-dev/homebrew-tap from a release checksums.txt.")
    parser.add_argument("--version", required=True, help="release version, such as 0.1.0 or v0.1.0")
    parser.add_argument("--checksums", required=True, type=pathlib.Path, help="the release checksums.txt")
    parser.add_argument("--template", type=pathlib.Path, default=TEMPLATE, help="formula template")
    parser.add_argument("--out", type=pathlib.Path, help="write the formula here instead of stdout")
    args = parser.parse_args(argv)
    try:
        formula = render(args.template.read_text(encoding="utf-8"), args.version, args.checksums.read_text(encoding="utf-8"))
    except (OSError, RenderError) as exc:
        print(f"render_formula: {exc}", file=sys.stderr)
        return 1
    if args.out is None:
        sys.stdout.write(formula)
    else:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(formula, encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
