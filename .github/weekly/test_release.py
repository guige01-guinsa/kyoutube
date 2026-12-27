import json
from pathlib import Path
import unittest
from unittest.mock import Mock

from play import production, query
from resolve import choose, previous, discover

DB = json.loads(Path(__file__).with_name("releases.json").read_text())
V = DB["builds"]["109"]
A = "a" * 40
D = "b" * 64


class Selection(unittest.TestCase):
    def setUp(self):
        silent = unittest.mock.patch("builtins.print")
        silent.start()
        self.addCleanup(silent.stop)
        self.track = {"track": "production", "releases": [
            {"status": "completed", "versionCodes": ["99", "109"]},
            {"status": "draft", "versionCodes": ["115"]},
            {"status": "halted", "versionCodes": ["112"]},
            {"status": "inProgress", "versionCodes": ["110"]}]}
        self.bundles = {"bundles": [{"versionCode": 109, "sha256": V["sha256"].upper()}]}

    def test_completed_production_only(self):
        self.assertEqual(production(self.track, self.bundles), ("109", V["sha256"]))

    def test_ignore_testing_and_incomplete(self):
        for track in ["internal", "beta", "wear:production"]:
            with self.assertRaises(ValueError):
                production(dict(self.track, track=track), self.bundles)
        with self.assertRaises(ValueError):
            production(dict(self.track, releases=self.track["releases"][1:]), self.bundles)

    def test_missing_and_ambiguous_bundle(self):
        for bundles in [[], self.bundles["bundles"] * 2]:
            with self.assertRaises(ValueError):
                production(self.track, {"bundles": bundles})

    def test_never_commit_even_on_error(self):
        for result in [self.bundles, OSError()]:
            call = Mock(side_effect=[{"id": "test"}, self.track, result, {}])
            if isinstance(result, OSError):
                with self.assertRaises(OSError):
                    query(call)
            else:
                self.assertEqual(query(call)[0], "109")
            self.assertEqual([item.args for item in call.call_args_list], [
                ("POST", ""), ("GET", "/test/tracks/production"),
                ("GET", "/test/bundles"), ("DELETE", "/test")])

    def test_live_beats_registry_baseline(self):
        for code, record in DB["builds"].items():
            self.assertEqual(choose(DB, code, record["sha256"], prior=lambda: None),
                             (code, record["source"], "play"))

    def test_mismatch_never_validates_live(self):
        chosen = choose(DB, "109", D, prior=lambda: ("108", A, "play"))
        self.assertEqual(chosen, ("108", A, "previous"))

    def test_missing_connection(self):
        base = dict(DB, confirmed=None)
        self.assertEqual(choose(base, prior=lambda: None), ("109", V["source"], "baseline"))
        self.assertEqual(choose(base, confirmed="107", prior=lambda: None)[2], "confirmed")
        self.assertEqual(choose(base, confirmed="999", prior=lambda: None)[2], "baseline")
        self.assertEqual(choose(base, prior=lambda: ("110", A, "play"))[0], "110")

    def test_history_ignores_unverified_and_failed_checkout(self):
        job = {"name": "review play 110 " + A,
               "steps": [{"name": "Verify approved source", "conclusion": "success"}]}
        for name, steps, expected in [(job["name"], job["steps"], ("110", A, "play")),
                                      ("review baseline 110 " + A, job["steps"], None),
                                      (job["name"], [], None)]:
            getter = Mock(side_effect=[{"workflow_runs": [
                {"id": 1, "event": "schedule", "head_branch": "main"}]},
                {"jobs": [{"name": name, "steps": steps}]}])
            self.assertEqual(previous(getter), expected)

    def test_future_version(self):
        def logs(code, digest):
            getter = Mock(side_effect=[{"workflow_runs": [
                {"head_branch": "meta/lite-aab-aaaaaaa-110", "head_sha": "c"*40, "id": 1,
                 "path": ".github/workflows/internal-track-release-guard.yml", "conclusion": "success"}]},
                {"parents": [{"sha": A}], "files": [{"filename": ".github/workflows/internal-track-release-guard.yml"}]},
                {"jobs": [{"name": "release_guard", "conclusion": "success", "id": 2}]},
                A + "\n2026-12-30T03:00:00Z Verified simple preview com.kyoutube.app 1.0.1+110 SHA256 " + D.upper() + "\r\n"])
            return discover(code, digest, get=getter)
        self.assertEqual(choose(DB, "110", D, lookup=logs), ("110", A, "play"))
        last = lambda: ("109", V["source"], "play")
        self.assertEqual(choose(DB, "110", "e"*64, lookup=logs, prior=last)[2], "previous")
