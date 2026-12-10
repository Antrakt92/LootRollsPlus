import hashlib
import importlib.util
import io
import json
from pathlib import Path
import unittest
from unittest.mock import patch
from zipfile import ZipFile


SOURCE = Path(__file__).resolve().parents[1] / ".github/actions/curseforge-publish/publish.py"
SPEC = importlib.util.spec_from_file_location("curseforge_publish", SOURCE)
publish = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(publish)

HISTORY = "# Changelog\n\n## 1.4.6 — Current\n\n- Fix\n\n## 1.4.5 — Previous\n\n- Feature\n"
REPO = "Antrakt92/LootRollsPlus"
TAG = "v1.4.6"
RUNTIME_MEMBER = "LootRollsPlus/Modules/Rolls.lua"
RUNTIME_CODE = b"local validRoll = true"


def fixture(changelog=HISTORY, interface=16001, include_runtime=True, corrupt_runtime=False,
            extra_member=None, resources=None):
    dest = io.BytesIO()
    with ZipFile(dest, "w") as archive:
        archive.writestr("LootRollsPlus/CHANGELOG.md", changelog)
        archive.writestr(
            "LootRollsPlus/LootRollsPlus.toc",
            f"## Interface: {interface}\n## Version: 1.4.6\n\nModules\\Rolls.lua\n",
        )
        if include_runtime:
            archive.writestr(RUNTIME_MEMBER, RUNTIME_CODE)
        if extra_member:
            archive.writestr(extra_member, b"local validRoll = false")
        for path, content in (resources or {}).items():
            archive.writestr(f"LootRollsPlus/{path}", content)
    data = dest.getvalue()
    if corrupt_runtime:
        data = data.replace(RUNTIME_CODE, RUNTIME_CODE.upper(), 1)
    return data, {
        "draft": False, "tag_name": TAG, "published_at": "2026-12-03T20:00:00Z", "prerelease": False,
        "assets": [{
            "id": 42, "name": "LootRollsPlus-1.4.6.zip", "state": "uploaded",
            "digest": "sha256:" + hashlib.sha256(data).hexdigest(),
        }],
    }


class CurseForgePublishTests(unittest.TestCase):
    def test_font_relation_is_opt_in_and_serialized_as_an_optional_project(self):
        recruiter = "Antrakt92/AntraktGuildRecruiter"
        self.assertEqual(publish.font_relation(recruiter, "false"), {})
        self.assertEqual(publish.font_relation(REPO, "false"), {})
        with self.assertRaises(ValueError):
            publish.font_relation("Antrakt92/AntraktFonts", "true")
        with self.assertRaises(ValueError):
            publish.font_relation(recruiter, "required")
        relation = publish.font_relation(recruiter, "true")
        self.assertEqual(publish.font_relation(REPO, "true"), relation)
        _, payload = publish.form(relation, "test.zip", b"ZIP")
        body = json.loads(payload.split(b"\r\n\r\n", 1)[1].split(b"\r\n--", 1)[0])
        self.assertEqual(body["relations"]["projects"], [
            {"slug": "antrakt-fonts", "projectID": 1783613, "type": "optionalDependency"},
        ])
        self.assertIs(type(body["relations"]["projects"][0]["projectID"]), int)

    def test_font_relation_serializes_as_a_required_project(self):
        lfg = "Antrakt92/LFGPartyFinder"
        self.assertEqual(publish.font_relation(lfg, "false"), {})
        for owner, optional, required in (("Antrakt92/AntraktFonts", "false", "true"),
                                           (REPO, "true", "true"), (lfg, "false", "required")):
            with self.subTest(owner=owner, optional=optional, required=required):
                with self.assertRaises(ValueError):
                    publish.font_relation(owner, optional, required)
        relation = publish.font_relation(REPO, "false", "true")
        self.assertEqual(publish.font_relation(lfg, "false", "true"), relation)
        self.assertEqual(publish.font_relation("Antrakt92/AntraktGuildRecruiter", "false", "true"), relation)
        _, payload = publish.form(relation, "test.zip", b"ZIP")
        body = json.loads(payload.split(b"\r\n\r\n", 1)[1].split(b"\r\n--", 1)[0])
        self.assertEqual(body["relations"]["projects"], [
            {"slug": "antrakt-fonts", "projectID": 1783613, "type": "requiredDependency"},
        ])
        self.assertIs(type(body["relations"]["projects"][0]["projectID"]), int)

    def test_exact_package_and_full_history(self):
        data, event = fixture()
        project, [entry] = publish.make_plan(REPO, TAG, event, HISTORY, lambda _: data)
        self.assertEqual((project, *entry[:4]), (1806323, "forever", "LootRollsPlus-1.4.6.zip", data, "1.60.1"))
        content_type, payload = publish.form({"changelog": HISTORY}, entry[1], data)
        self.assertIn("multipart/form-data", content_type)
        self.assertIn(b"Previous", payload)
        self.assertIn(data, payload)

    def test_recruiter_runtime_resources_must_match_the_tag(self):
        toc = b"## Interface: 16001\n## Version: 1.4.6\n\nRecruiterFonts.lua\n"
        bundled = publish.GUILD_RECRUITER_RESOURCES + publish.GUILD_RECRUITER_BUNDLED_FONTS
        source = {
            "GuildWelcomeForever.toc": toc,
            "RecruiterFonts.lua": b"return {}",
            **{path: path.encode() for path in bundled},
        }
        with patch.object(publish, "command", side_effect=lambda *args: source[args[-1].split(":", 1)[1]]):
            required = publish.tagged_runtime_resources(
                "tag-commit", "GuildWelcomeForever.toc", bundled,
            )
        self.assertEqual(required, source)
        binary = "Media/fonts/AntraktUISans.ttf"

        def recruiter_archive(resources):
            target = io.BytesIO()
            with ZipFile(target, "w") as archive:
                root = "GuildWelcomeForever/"
                archive.writestr(root + "CHANGELOG.md", HISTORY)
                for path, content in resources.items():
                    archive.writestr(root + path, content)
            return target.getvalue()

        def validate(resources):
            return publish.archive_game_version(recruiter_archive(resources), "GuildWelcomeForever",
                                                "forever", "1.4.6", HISTORY, 1840735, required)

        self.assertEqual(validate(required), "1.60.1")
        shared = {path: data for path, data in required.items()
                  if path not in publish.GUILD_RECRUITER_BUNDLED_FONTS}
        with self.assertRaisesRegex(ValueError, "must declare Antrakt Fonts as optional"):
            publish.archive_game_version(recruiter_archive(shared), "GuildWelcomeForever",
                                         "forever", "1.4.6", HISTORY, 1840735, shared)
        shared["GuildWelcomeForever.toc"] = b"## OptionalDeps: AntraktFonts\n" + toc
        self.assertEqual(publish.archive_game_version(recruiter_archive(shared), "GuildWelcomeForever",
                                                     "forever", "1.4.6", HISTORY, 1840735, shared), "1.60.1")
        with self.assertRaisesRegex(ValueError, "must use the shared font files"):
            publish.archive_game_version(recruiter_archive({**shared, binary: b"duplicate"}), "GuildWelcomeForever",
                                         "forever", "1.4.6", HISTORY, 1840735, shared)
        hard_dependency = {**shared, "GuildWelcomeForever.toc":
                           b"## Dependencies: AntraktFonts\n" + shared["GuildWelcomeForever.toc"]}
        with self.assertRaisesRegex(ValueError, "must declare Antrakt Fonts as optional"):
            publish.archive_game_version(recruiter_archive(hard_dependency), "GuildWelcomeForever",
                                         "forever", "1.4.6", HISTORY, 1840735, hard_dependency)
        with self.assertRaisesRegex(ValueError, "missing runtime resource.*AntraktUISans"):
            validate({path: content for path, content in required.items() if path != binary})
        with self.assertRaisesRegex(ValueError, "resource differs from the tag.*AntraktUISans"):
            validate({**required, binary: b"old font"})

        with self.assertRaisesRegex(ValueError, "resource differs from the tag.*RecruiterFonts.lua"):
            validate({**required, "RecruiterFonts.lua": b"return nil"})
        with self.assertRaisesRegex(ValueError, "resource differs from the tag.*GuildWelcomeForever.toc"):
            validate({**required, "GuildWelcomeForever.toc": toc + b"# changed"})

    def test_loot_rolls_zip_requires_exact_tagged_interface_and_art(self):
        copies = {path: path.encode() for path in publish.LOOT_ROLLS_RESOURCES}
        data, event = fixture(resources=copies)
        with ZipFile(io.BytesIO(data)) as archive:
            tagged = {member.removeprefix("LootRollsPlus/"): archive.read(member)
                      for member in archive.namelist() if not member.endswith("CHANGELOG.md")}
        with patch.object(publish, "command", side_effect=lambda *args: tagged[args[-1].split(":", 1)[1]]):
            resources = publish.tagged_runtime_resources("tag-commit", "LootRollsPlus.toc", publish.LOOT_ROLLS_RESOURCES)
        self.assertEqual(resources, tagged)
        self.assertEqual(publish.make_plan(REPO, TAG, event, HISTORY, lambda _: data, resources)[0], 1806323)

        star = "media/font-star-outline.tga"
        for files, failure in (
            ({path: content for path, content in copies.items() if path != star}, "missing runtime resource"),
            ({**copies, star: b"old art"}, "resource differs from the tag"),
        ):
            stale, published = fixture(resources=files)
            with self.assertRaisesRegex(ValueError, f"{failure}.*font-star-outline"):
                publish.make_plan(REPO, TAG, published, HISTORY, lambda _: stale, resources)
        noisy, published = fixture(resources=copies, extra_member="LootRollsPlus/tests/test_addon.lua")
        with self.assertRaisesRegex(ValueError, "outside the Loot Rolls Plus install manifest"):
            publish.make_plan(REPO, TAG, published, HISTORY, lambda _: noisy, resources)

    def test_declines_truncated_archive(self):
        data, event = fixture(HISTORY.split("## 1.4.5")[0])
        with self.assertRaisesRegex(ValueError, "changelog differs"):
            publish.make_plan(REPO, TAG, event, HISTORY, lambda _: data)

    def test_declines_truncated_tagged_history(self):
        for changelog in (HISTORY.split("## 1.4.5")[0], HISTORY.replace("- Feature\n", "")):
            with patch.object(publish, "command", side_effect=[b"v1.4.6\nv1.4.5\n", HISTORY.encode()]):
                with self.assertRaisesRegex(ValueError, "lost or changed published entries"):
                    publish.verify_history("sha", "1.4.6", changelog)

    def test_retains_older_version_blocks(self):
        previous = "# Changelog\n\n## 1.4.5 — Previous\n\n- Feature\n"
        with patch.object(publish, "command", side_effect=[b"v1.4.6\nv1.4.5\n", previous.encode()]):
            publish.verify_history("sha", "1.4.6", HISTORY)

    def test_declines_wrong_flavor_and_changed_zip(self):
        data, event = fixture(interface=120107)
        with self.assertRaisesRegex(ValueError, "client flavor"):
            publish.make_plan(REPO, TAG, event, HISTORY, lambda _: data)
        with self.assertRaisesRegex(ValueError, "digest mismatch"):
            publish.make_plan(REPO, TAG, event, HISTORY, lambda _: data + b"other")

    def test_declines_zip_missing_a_toc_file(self):
        data, event = fixture(include_runtime=False)
        with self.assertRaisesRegex(ValueError, "TOC file .*Modules/Rolls.lua"):
            publish.make_plan(REPO, TAG, event, HISTORY, lambda _: data)

    def test_declines_zip_with_a_corrupt_runtime_member(self):
        data, event = fixture(corrupt_runtime=True)
        with self.assertRaisesRegex(ValueError, "Corrupt ZIP member .*Modules/Rolls.lua"):
            publish.make_plan(REPO, TAG, event, HISTORY, lambda _: data)

    def test_declines_zip_with_case_insensitive_name_collision(self):
        data, event = fixture(extra_member=RUNTIME_MEMBER.replace("Rolls.lua", "rolls.lua"))
        with self.assertRaisesRegex(ValueError, "duplicate paths on a case-insensitive filesystem"):
            publish.make_plan(REPO, TAG, event, HISTORY, lambda _: data)

    def test_declines_zip_with_path_aliases(self):
        relative_aliases = ("./Rolls.lua", "/Rolls.lua", "Rolls.lua.", "Rolls.lua ", "Rolls:Main.lua", "NUL.lua")
        for alias in relative_aliases:
            with self.subTest(alias=alias):
                data, event = fixture(extra_member=f"LootRollsPlus/Modules/{alias}")
                with self.assertRaisesRegex(ValueError, "Unsafe or unexpected ZIP layout"):
                    publish.make_plan(REPO, TAG, event, HISTORY, lambda _: data)

    def test_declines_encoded_nul_in_member_name(self):
        data, _ = fixture(extra_member="LootRollsPlus/Modules/Name#Suffix.lua")
        data = data.replace(b"Name#Suffix.lua", b"Name\x00Suffix.lua")
        with self.assertRaisesRegex(ValueError, "Unsafe or unexpected ZIP layout"):
            publish.archive_game_version(data, "LootRollsPlus", "forever", "1.4.6", HISTORY, 1806323)

    def test_declines_zip_with_file_shadowing_a_directory(self):
        data, event = fixture(extra_member="LootRollsPlus/modules")
        with self.assertRaisesRegex(ValueError, "ZIP path is both a file and a directory"):
            publish.make_plan(REPO, TAG, event, HISTORY, lambda _: data)

    def test_release_snapshot_detects_replaced_zip_or_changed_channel(self):
        _, published = fixture()
        publish.verify_release_snapshot(REPO, TAG, published, published)
        replaced = dict(published, assets=[dict(published["assets"][0], id=43)])
        reclassified = dict(published, prerelease=True)
        for current in (replaced, reclassified):
            with self.assertRaisesRegex(ValueError, "changed after publication"):
                publish.verify_release_snapshot(REPO, TAG, published, current)

    def test_game_versions_must_match_exactly_one_flavor(self):
        forever = {"id": 1600100, "name": "1.60.1", "gameVersionTypeID": 88568}
        retail = dict(forever, id=1, gameVersionTypeID=517)
        self.assertEqual(publish.game_version_id([forever, retail], "1.60.1", "forever"), 1600100)
        for rows in ([retail], [forever, forever]):
            with self.assertRaises(ValueError):
                publish.game_version_id(rows, "1.60.1", "forever")

    def test_declines_republished_release(self):
        with patch.object(publish, "command", return_value=b"20\n17\n") as command:
            with self.assertRaisesRegex(ValueError, "already had a publication run"):
                publish.check_previous_runs(REPO, TAG, 20)
            publish.check_previous_runs(REPO, TAG, 17)
            self.assertIn(f"branch={TAG}", command.call_args.args)
            self.assertFalse(any(arg.startswith("head_sha=") for arg in command.call_args.args))

    def test_public_readback_distinguishes_approval_from_acceptance(self):
        args = (1806323, 42, "LootRollsPlus-1.4.6.zip", 10, "1.60.1", False)
        row = dict(id=42, projectId=1806323, fileName=args[2], fileLength=10, gameVersions=["1.60.1"], releaseType=1)
        def verify(**changes):
            payload = json.dumps({"data": dict(row, **changes)}).encode()
            with patch.object(publish.urllib.request, "urlopen", return_value=io.BytesIO(payload)):
                return publish.verify_public_file(*args)

        self.assertEqual(verify(status=4), "public file verified")
        self.assertIn("awaiting public approval", verify(status=1))
        with self.assertRaisesRegex(ValueError, "terminal status"):
            verify(status=5)
        with self.assertRaisesRegex(ValueError, "unexpected game versions"):
            verify(status=4, gameVersions=["12.1.7"])
        with self.assertRaisesRegex(ValueError, "does not match"):
            verify(status=4, fileLength=11)
        with self.assertRaisesRegex(ValueError, "unexpected release channel"):
            verify(status=4, releaseType=2)
        with patch.object(publish.urllib.request, "urlopen", side_effect=OSError):
            self.assertEqual(publish.verify_public_file(*args), "public visibility not yet verified")


if __name__ == "__main__":
    unittest.main()
