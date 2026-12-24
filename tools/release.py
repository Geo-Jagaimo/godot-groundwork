"""Build the tagged add-on and prepare a release sync PR in the main checkout."""

import hashlib
import io
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import zipfile


VERSION = r"(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}"
PLUGIN = "addons/groundwork/plugin.cfg"
FETCHER = "addons/groundwork/core/tile_fetcher.gd"
FIELDS = {
    PLUGIN: re.compile(rf'^version="({VERSION})"$', re.M),
    FETCHER: re.compile(rf'^const DEFAULT_USER_AGENT := "GodotGroundwork/({VERSION}) ', re.M),
}
ASSET = "godot-groundwork.zip"


def numbers(version):
    return tuple(map(int, version.split(".")))


def stamp(path, text, version, *, keep_newer=False):
    matches = list(FIELDS[path].finditer(text))
    if len(matches) != 1:
        raise ValueError(f"Expected one version field in {path}")
    match = matches[0]
    if keep_newer and numbers(match[1]) > numbers(version):
        return text
    return text[:match.start(1)] + version + text[match.end(1):]


def package(commit, version, output):
    # Honor the tag's export-ignore rules without checking out or executing its code.
    archive = subprocess.check_output([
        "git", "archive", "--format=zip", commit, "--", "addons/groundwork", "LICENSE", "README.md"
    ])
    with zipfile.ZipFile(io.BytesIO(archive)) as source, zipfile.ZipFile(output, "w") as dest:
        for required in (*FIELDS, "LICENSE", "README.md"):
            source.getinfo(required)
        for item in source.infolist():
            data = source.read(item)
            if item.filename in FIELDS:
                data = stamp(item.filename, data.decode(), version).encode()
            dest.writestr(item, data)


def changelog(text, version, release):
    headings = list(re.finditer(rf"^## \[({VERSION})\]", text, re.M))
    if not headings:
        raise ValueError("Missing release headings in CHANGELOG.md")
    if any(h[1] == version for h in headings):
        return text
    index = next((h.start() for h in headings if numbers(h[1]) < numbers(version)), len(text))
    notes = (release["body"] or "").strip()
    if not notes:
        notes = subprocess.check_output([
            "gh", "api", "repos/{owner}/{repo}/releases/generate-notes",
            "-f", f"tag_name={release['tag_name']}", "--jq", ".body",
        ], text=True).strip()
    # Nest the headings in GitHub's generated notes under the version.
    notes = re.sub(r"^#{1,2} ", "### ", notes.replace("\r\n", "\n"), flags=re.M)
    date = release["published_at"][:10]
    entry = f"## [{version}]({release['html_url']}) ({date})\n\n{notes}\n\n"
    return (text[:index].rstrip() + "\n\n" + entry + text[index:]).rstrip() + "\n"


def prepare(tag, release, directory):
    if release["tag_name"] != tag or release["draft"] or release["prerelease"]:
        raise ValueError(f"Expected a published stable release for {tag}")
    version = tag.removeprefix("v")
    commit = subprocess.check_output(
        ["git", "rev-parse", "--verify", f"refs/tags/{tag}^{{commit}}"], text=True
    ).strip()
    if os.getenv("GITHUB_EVENT_NAME") == "release" and commit != os.environ["GITHUB_SHA"]:
        raise ValueError("Release tag moved since publication")

    output = io.BytesIO()
    package(commit, version, output)
    for asset in release["assets"]:
        if asset["name"] == ASSET:
            digest = "sha256:" + hashlib.sha256(output.getbuffer()).hexdigest()
            if asset.get("digest") != digest:
                raise ValueError(f"Refusing to replace an existing {ASSET} with a different digest")
            print(f"{ASSET} already uploaded")
            break
    else:
        (directory / ASSET).write_bytes(output.getvalue())

    for path in FIELDS:
        file = Path(path)
        file.write_text(stamp(path, file.read_text(), version, keep_newer=True))
    log = Path("CHANGELOG.md")
    log.write_text(changelog(log.read_text(), version, release))


def main(tag, directory):
    if not re.fullmatch(rf"v?{VERSION}", tag):
        sys.exit("Expected a stable release tag such as 1.0.5 or v1.0.5")
    release = json.loads(subprocess.check_output([
        "gh", "api", f"repos/{{owner}}/{{repo}}/releases/tags/{tag}"
    ]))
    prepare(tag, release, Path(directory))


if __name__ == "__main__":
    main(*sys.argv[1:])
