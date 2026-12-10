"""Publish the exact GitHub release ZIPs with their cumulative changelog."""

from collections import Counter
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys
import urllib.error
import urllib.request
import uuid
import zipfile


VERSION = r"(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)"
HEADING = re.compile(rf"^##[ \t]+v?({VERSION})(?=[ \t]|$)", re.MULTILINE)
API = "https://wow.curseforge.com/api"
GAME_TYPES = {"retail": 517, "forever": 88568}
PUBLIC_STATUSES = {4, 10}
FAILED_STATUSES = {2, 5, 6, 7, 8, 12, 15}
PROJECTS = {
    "Antrakt92/LootRollsPlus": (
        1806323, "Loot Rolls Plus", "LootRollsPlus", {"forever": "LootRollsPlus-{version}.zip"},
    ),
    "Antrakt92/AntraktFonts": (
        1783613, "Antrakt Fonts", "AntraktFonts",
        {"retail": "AntraktFonts-{version}-retail.zip", "forever": "AntraktFonts-{version}-forever.zip"},
    ),
    "Antrakt92/AntraktGuildRecruiter": (
        1840735, "Antrakt Guild Recruiter", "GuildWelcomeForever",
        {"forever": "AntraktGuildRecruiter-{version}.zip"},
    ),
    "Antrakt92/DungeonPro": (
        1753176, "Dungeon Pro", "DungeonPro", {"forever": "DungeonPro-{version}-Forever.zip"},
    ),
    "Antrakt92/LFGPartyFinder": (
        1806423, "LFG Party Finder", "PartyFinderForever", {"forever": "LFGPartyFinder-{version}.zip"},
    ),
}

GUILD_RECRUITER_RESOURCES = (
    "Bindings.xml",
    "Media/Icon.tga",
    "Media/font-star-filled.tga",
    "Media/font-star-outline.tga",
)
GUILD_RECRUITER_BUNDLED_FONTS = (
    "Media/fonts/AntraktUISans.ttf",
    "Media/fonts/NOTICE.txt",
    "Media/fonts/licenses/Apache-2.0.txt",
    "Media/fonts/licenses/Droid-NOTICE.txt",
    "Media/fonts/licenses/Droid-README.txt",
    "Media/fonts/licenses/NotoSans-OFL.txt",
)
LOOT_ROLLS_RESOURCES = (
    "LICENSE", "README.md", "media/addon-icon.png", "media/font-star-filled.tga", "media/font-star-outline.tga",
)


def command(*args):
    return subprocess.check_output(args)


def text(data):
    return data.decode("utf-8-sig").replace("\r\n", "\n").replace("\r", "\n")


def select_assets(release, tag, patterns):
    if release["draft"] or release["tag_name"] != tag or not release["published_at"]:
        raise ValueError("GitHub release is not published for the requested tag")
    names = {pattern.format(version=tag[1:]): flavor for flavor, pattern in patterns.items()}
    assets = [asset for asset in release["assets"] if asset["name"].lower().endswith(".zip")]
    if not assets or not {asset["name"] for asset in assets} <= names.keys():
        raise ValueError("GitHub release must contain only the expected installable ZIPs")
    if len(assets) != len({asset["name"] for asset in assets}):
        raise ValueError("GitHub release contains duplicate ZIP names")
    for asset in assets:
        if asset["state"] != "uploaded" or not re.fullmatch(r"sha256:[0-9a-f]{64}", asset.get("digest") or ""):
            raise ValueError(f"GitHub has no SHA-256 receipt for {asset['name']}")
    return [(names[asset["name"]], asset) for asset in assets]


def verify_release_snapshot(repository, tag, published, current):
    patterns = PROJECTS[repository][3]

    def fingerprints(release):
        return {
            (flavor, asset["name"], asset["id"], asset["digest"])
            for flavor, asset in select_assets(release, tag, patterns)
        }

    if published["prerelease"] != current["prerelease"] or fingerprints(published) != fingerprints(current):
        raise ValueError("GitHub release assets or channel changed after publication")


def toc_runtime_files(toc):
    return [line.replace("\\", "/") for line in map(str.strip, toc.splitlines())
            if line and not line.startswith("#")]


def tagged_runtime_resources(commit, toc, additional):
    toc_bytes = command("git", "show", f"{commit}:{toc}")
    paths = dict.fromkeys((*toc_runtime_files(text(toc_bytes)), *additional))
    return {toc: toc_bytes, **{path: command("git", "show", f"{commit}:{path}") for path in paths}}


def archive_game_version(data, addon, flavor, version, changelog, project_id, resources=None):
    if not changelog.lstrip().startswith("# ") or HEADING.findall(changelog)[:1] != [version]:
        raise ValueError("Tagged changelog must start with the published version")
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        names = [entry.orig_filename for entry in archive.infolist()]
        entries = set(names)
        if any(
            not name.startswith(f"{addon}/") or re.search(r'[<>:"\\|?*\x00-\x1f]', name)
            or any(
                not part or part.endswith((".", " "))
                or re.fullmatch(r"CON|PRN|AUX|NUL|COM[1-9¹²³]|LPT[1-9¹²³]", part.split(".", 1)[0].rstrip(), re.IGNORECASE)
                for part in name.removesuffix("/").split("/")
            )
            for name in names
        ):
            raise ValueError("Unsafe or unexpected ZIP layout")
        paths = {name: PurePosixPath(name.casefold()) for name in names}
        if len(set(paths.values())) != len(names):
            raise ValueError("ZIP contains duplicate paths on a case-insensitive filesystem")
        files = {path for name, path in paths.items() if not name.endswith("/")}
        if any(files.intersection(path.parents) for path in paths.values()):
            raise ValueError("ZIP path is both a file and a directory")
        tocs = [name for name in names if name.lower().endswith(".toc")]
        if tocs != [f"{addon}/{addon}.toc"]:
            raise ValueError("Expected one primary addon TOC")
        corrupt_member = archive.testzip()
        if corrupt_member is not None:
            raise ValueError(f"Corrupt ZIP member {corrupt_member}")
        if text(archive.read(f"{addon}/CHANGELOG.md")) != changelog:
            raise ValueError("ZIP changelog differs from the tagged changelog")
        toc = text(archive.read(tocs[0]))
        for path, expected in (resources or {}).items():
            member = f"{addon}/{path}"
            if member not in entries:
                raise ValueError(f"ZIP is missing runtime resource: {path}")
            if archive.read(member) != expected:
                raise ValueError(f"ZIP runtime resource differs from the tag: {path}")
        if addon == "GuildWelcomeForever" and resources and not any(
            path in resources for path in GUILD_RECRUITER_BUNDLED_FONTS
        ):
            if not re.search(r"^## OptionalDeps: AntraktFonts\s*$", toc, re.MULTILINE) or re.search(
                r"^## (?:RequiredDeps|Dependencies):[^\n]*\bAntraktFonts\b", toc, re.MULTILINE
            ):
                raise ValueError("Guild Recruiter must declare Antrakt Fonts as optional in its TOC")
            if any(name.lower().endswith((".ttf", ".otf", ".woff", ".woff2")) for name in entries):
                raise ValueError("Guild Recruiter must use the shared font files")
        if addon == "LootRollsPlus" and resources:
            expected_members = {f"{addon}/{path}" for path in (*resources, "CHANGELOG.md")}
            if any(not name.endswith("/") and name not in expected_members for name in entries):
                raise ValueError("ZIP contains files outside the Loot Rolls Plus install manifest")
    references = toc_runtime_files(toc)
    if not references:
        raise ValueError("ZIP TOC contains no runtime files")
    for reference in references:
        if reference.endswith("/") or f"{addon}/{reference}" not in entries:
            raise ValueError(f"TOC file is missing from the ZIP: {reference}")
    if re.findall(r"^## Version:[ \t]*(\S+)[ \t]*$", toc, re.MULTILINE) != [version]:
        raise ValueError("ZIP TOC version does not match the tag")
    project_ids = re.findall(r"^## X-Curse-Project-ID:[ \t]*(\S+)[ \t]*$", toc, re.MULTILINE)
    if project_ids and project_ids != [str(project_id)]:
        raise ValueError("ZIP TOC CurseForge project does not match")
    interfaces = re.findall(r"^## Interface:[ \t]*([0-9]{5,6})[ \t]*$", toc, re.MULTILINE)
    if len(interfaces) != 1:
        raise ValueError("Expected one numeric Interface in the ZIP TOC")
    interface = int(interfaces[0])
    major, remainder = divmod(interface, 10000)
    minor, patch = divmod(remainder, 100)
    if (flavor == "forever" and major != 1) or (flavor == "retail" and major < 10):
        raise ValueError("ZIP TOC Interface does not match the client flavor")
    return f"{major}.{minor}.{patch}"


def game_version_id(rows, version, flavor):
    matches = [
        row["id"] for row in rows
        if row.get("name") == version and row.get("gameVersionTypeID") == GAME_TYPES[flavor]
        and type(row.get("id")) is int and row["id"] > 0
    ]
    if len(matches) != 1:
        raise ValueError(f"Expected one CurseForge game version for {flavor} {version}")
    return matches[0]


def font_relation(repository, optional, required="false"):
    if optional == "false" and required == "false":
        return {}
    if optional == "false" and required == "true" and repository in {
        "Antrakt92/LFGPartyFinder", "Antrakt92/LootRollsPlus", "Antrakt92/AntraktGuildRecruiter",
    }:
        relation_type = "requiredDependency"
    elif required == "false" and optional == "true" and repository in {
        "Antrakt92/AntraktGuildRecruiter", "Antrakt92/LootRollsPlus",
    }:
        relation_type = "optionalDependency"
    else:
        raise ValueError("Unexpected Antrakt Fonts relation for this release")
    return {"relations": {"projects": [
        {"slug": "antrakt-fonts", "projectID": 1783613, "type": relation_type},
    ]}}


def form(metadata, name, data):
    boundary = uuid.uuid4().hex
    fields = [
        f'--{boundary}\r\nContent-Disposition: form-data; name="metadata"\r\n'
        'Content-Type: application/json\r\n\r\n',
        f'\r\n--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="{name}"\r\n'
        'Content-Type: application/zip\r\n\r\n',
    ]
    payload = fields[0].encode() + json.dumps(metadata, ensure_ascii=False).encode()
    payload += fields[1].encode() + data + f"\r\n--{boundary}--\r\n".encode()
    return f"multipart/form-data; boundary={boundary}", payload


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def curseforge(path, token, body=None, content_type=None, timeout=60):
    headers = {"Accept": "application/json", "X-Api-Token": token}
    if content_type:
        headers["Content-Type"] = content_type
    request = urllib.request.Request(f"{API}/{path}", data=body, headers=headers)
    try:
        with urllib.request.build_opener(NoRedirect()).open(request, timeout=timeout) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        raise ValueError(f"CurseForge returned HTTP {error.code} for {path}") from None
    except (OSError, ValueError):
        raise ValueError(f"Could not confirm CurseForge response for {path}") from None


def verify_public_file(project, file_id, name, size, version, prerelease):
    url = f"https://www.curseforge.com/api/v1/mods/{project}/files/{file_id}"
    request = urllib.request.Request(url, headers={"Accept": "application/json", "User-Agent": "CurseForge-release-verifier/1"})
    try:
        with urllib.request.urlopen(request, timeout=10) as response:
            row = json.load(response)["data"]
    except (OSError, ValueError, KeyError, TypeError):
        return "public visibility not yet verified"
    if not isinstance(row, dict):
        return "public visibility not yet verified"
    status = row.get("status")
    if type(status) is not int:
        return "public visibility not yet verified"
    if status in FAILED_STATUSES:
        raise ValueError(f"CurseForge file {file_id} entered terminal status {status}")
    if status not in PUBLIC_STATUSES:
        return f"awaiting public approval (status {status})"
    if (row.get("id"), row.get("projectId"), row.get("fileName"), row.get("fileLength")) != (file_id, project, name, size):
        raise ValueError(f"CurseForge public file {file_id} does not match the accepted upload")
    if row.get("gameVersions") != [version]:
        raise ValueError(f"CurseForge public file {file_id} has unexpected game versions")
    if row.get("releaseType") != (2 if prerelease else 1):
        raise ValueError(f"CurseForge public file {file_id} has an unexpected release channel")
    return "public file verified"


def make_plan(repository, tag, release, changelog, download, resources=None):
    project, title, addon, patterns = PROJECTS[repository]
    plan = []
    for flavor, asset in select_assets(release, tag, patterns):
        name = asset["name"]
        data = download(asset)
        if "sha256:" + hashlib.sha256(data).hexdigest() != asset["digest"]:
            raise ValueError(f"ZIP digest mismatch: {name}")
        version = archive_game_version(data, addon, flavor, tag[1:], changelog, project, resources)
        label = f"{title} {tag[1:]}" + (" Beta" if release["prerelease"] else "")
        plan.append((flavor, name, data, version, f"{label} — {flavor.title()}"))
    return project, plan


def check_previous_runs(repository, tag, run_number):
    endpoint = f"repos/{repository}/actions/workflows/curseforge-release.yml/runs"
    runs = command(
        "gh", "api", "--method", "GET", "--paginate", endpoint,
        "-f", "event=release", "-f", f"branch={tag}",
        "-F", "per_page=100", "--jq", ".workflow_runs[].run_number",
    ).decode().splitlines()
    if any(int(previous) < run_number for previous in runs):
        raise ValueError(f"{tag} already had a publication run. Reconcile CurseForge before recovery.")


def verify_history(commit, version, changelog):
    previous = command(
        "git", "for-each-ref", "--merged", commit, "--sort=-version:refname",
        "--format=%(refname:short)", "refs/tags",
    ).decode().splitlines()
    published_before = next((
        candidate for candidate in previous
        if candidate != f"v{version}" and re.fullmatch(rf"v{VERSION}", candidate)
    ), None)
    if published_before is None:
        return
    old_history = text(command("git", "show", f"{published_before}:CHANGELOG.md"))
    missing = release_sections(old_history) - release_sections(changelog)
    if missing:
        versions = ", ".join(sorted({section.splitlines()[0] for section in missing}))
        raise ValueError(f"Tagged changelog lost or changed published entries from {published_before}: {versions}")


def release_sections(changelog):
    sections = re.split(r"^##[ \t]+", changelog, flags=re.MULTILINE)[1:]
    return Counter(section.strip() for section in sections if re.match(rf"v?{VERSION}(?=[ \t\n]|$)", section))


def main():
    if os.environ.get("GITHUB_EVENT_NAME") != "release" or os.environ.get("GITHUB_RUN_ATTEMPT") != "1":
        raise ValueError("Publishing requires the first run of a GitHub Release publication")
    event = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text(encoding="utf-8"))
    repository = os.environ["GITHUB_REPOSITORY"]
    tag = event["release"]["tag_name"]
    if event["action"] != "published" or not re.fullmatch(rf"v{VERSION}", tag):
        raise ValueError("Expected a published release with an exact vMAJOR.MINOR.PATCH tag")
    if repository not in PROJECTS or os.environ["GITHUB_REF"] != f"refs/tags/{tag}":
        raise ValueError("Unexpected repository or release ref")
    commit = command("git", "rev-parse", f"{tag}^{{commit}}").decode().strip()
    if commit != os.environ["GITHUB_SHA"]:
        raise ValueError("GitHub event and checked-out tag resolve to different commits")
    if subprocess.run(["git", "merge-base", "--is-ancestor", commit, "origin/main"], check=False).returncode:
        raise ValueError("Release tag must be reachable from origin/main")

    check_previous_runs(repository, tag, int(os.environ["GITHUB_RUN_NUMBER"]))
    release_id = int(event["release"]["id"])
    release = json.loads(command("gh", "api", f"repos/{repository}/releases/{release_id}"))
    verify_release_snapshot(repository, tag, event["release"], release)
    changelog = text(command("git", "show", f"{commit}:CHANGELOG.md"))
    verify_history(commit, tag[1:], changelog)
    relations = font_relation(repository, os.environ.get("OPTIONAL_ANTRAKT_FONTS", "false"),
                              os.environ.get("REQUIRED_ANTRAKT_FONTS", "false"))
    resources = {}
    if repository == "Antrakt92/LootRollsPlus":
        resources = tagged_runtime_resources(commit, "LootRollsPlus.toc", LOOT_ROLLS_RESOURCES)
    elif repository == "Antrakt92/AntraktGuildRecruiter" and relations:
        additional = GUILD_RECRUITER_RESOURCES
        if relations["relations"]["projects"][0]["type"] == "optionalDependency":
            additional += GUILD_RECRUITER_BUNDLED_FONTS
        resources = tagged_runtime_resources(commit, "GuildWelcomeForever.toc", additional)
    project, plan = make_plan(repository, tag, release, changelog, lambda asset: command(
        "gh", "api", "-H", "Accept: application/octet-stream", f"repos/{repository}/releases/assets/{int(asset['id'])}",
    ), resources)
    token = os.environ.get("CF_API_KEY", "").strip()
    if not token:
        raise ValueError("The marketplace-release environment needs the CF_API_KEY secret")
    rows = curseforge("game/wow/versions", token)
    uploads = []
    for flavor, name, data, version, display_name in plan:
        metadata = {
            "displayName": display_name,
            "gameVersions": [game_version_id(rows, version, flavor)],
            "releaseType": "beta" if release["prerelease"] else "release",
            "changelog": changelog,
            "changelogType": "markdown",
            **relations,
        }
        uploads.append((name, len(data), version, *form(metadata, name, data)))
    accepted = []
    for name, size, version, content_type, payload in uploads:
        try:
            receipt = curseforge(f"projects/{project}/upload-file", token, payload, content_type)
            file_id = receipt.get("id")
            if type(file_id) is not int or file_id <= 0:
                raise ValueError("Missing or invalid file ID")
        except (AttributeError, ValueError) as error:
            raise ValueError(f"{name}: {error}. Check CurseForge file state before any recovery.") from None
        print(f"Accepted {name}: CurseForge project {project}, file {file_id}", flush=True)
        accepted.append((file_id, name, size, version))
    for file_id, name, size, version in accepted:
        status = verify_public_file(project, file_id, name, size, version, release["prerelease"])
        print(f"CurseForge file {file_id}: {status}", flush=True)


if __name__ == "__main__":
    try:
        main()
    except (KeyError, OSError, subprocess.CalledProcessError, ValueError, zipfile.BadZipFile) as error:
        if isinstance(error, subprocess.CalledProcessError):
            sys.exit(f"Release validation command failed ({error.cmd[0]}, exit {error.returncode}).")
        sys.exit(str(error))
