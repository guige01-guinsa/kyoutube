import json
from pathlib import Path
import unittest
from unittest.mock import Mock

from play import production, query, snapshot
from resolve import choose, previous, discover, assess

REGISTRY = json.loads(Path(__file__).with_name("releases.json").read_text())
# Keep the original hash-backed, pre-111 cases reproducible as the live registry changes.
DB = {"baseline": 109, "confirmed": None,
      "builds": {k: REGISTRY["builds"][k] for k in ("107", "108", "109")}}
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
        def logs(code, digest, package="com.kyoutube.app", checkout=A):
            getter = Mock(side_effect=[{"workflow_runs": [
                {"head_branch": "meta/lite-aab-aaaaaaa-110", "head_sha": "c"*40, "id": 1,
                 "path": ".github/workflows/internal-track-release-guard.yml", "conclusion": "success"}]},
                {"parents": [{"sha": A}], "files": [{"filename": ".github/workflows/internal-track-release-guard.yml"}]},
                {"jobs": [{"name": "release_guard", "conclusion": "success", "id": 2}]},
                checkout + "\n2026-12-30T03:00:00Z Verified simple preview " + package + " 1.0.1+110 SHA256 " + D.upper() + "\r\n"])
            return discover(code, digest, get=getter)
        self.assertEqual(choose(DB, "110", D, lookup=logs), ("110", A, "play"))
        last = lambda: ("109", V["source"], "play")
        self.assertEqual(choose(DB, "110", "e"*64, lookup=logs, prior=last)[2], "previous")

        for override in [{"package": "other.com.kyoutube.app"}, {"checkout": "prefix" + A}]:
            with self.assertRaises(ValueError):
                logs("110", D, **override)

    def test_multiple_codes_and_partial_rollouts_are_visible(self):
        self.assertEqual(snapshot(self.track, self.bundles),
                         ("109", V["sha256"], [99, 109], [110, 112]))

    def test_reject_invalid_codes_and_status(self):
        for invalid in [True, 109.5, "109x", "0", "0109", "109\n"]:
            self.track["releases"][0]["versionCodes"] = [invalid]
            with self.assertRaises(ValueError):
                production(self.track, self.bundles)
        self.track["releases"][0].update(status="unknown", versionCodes=["109"])
        with self.assertRaises(ValueError):
            production(self.track, self.bundles)

    def test_restricted_completed_release_is_not_proof(self):
        self.track["releases"][0]["userFraction"] = 0.3
        with self.assertRaises(ValueError):
            production(self.track, self.bundles)

    def test_invalid_digest_rejected(self):
        self.bundles["bundles"][0]["sha256"] = "g" * 64
        with self.assertRaises(ValueError):
            production(self.track, self.bundles)

    def check_report(self, **options):
        env = dict(PLAY_RESULT="success", PLAY_CODE="109", PLAY_DIGEST=V["sha256"],
                   PLAY_COMPLETED="109", PLAY_PARTIAL="")
        env.update(options)
        return assess(DB, env, prior=lambda: None, lookup=Mock(side_effect=OSError))

    def test_full_match(self):
        fields, summary = self.check_report()
        self.assertEqual((fields["state"], fields["mode"]), ("match", "play"))
        for item in (V["sha256"], V["source"], str(V["run"]), "com.kyoutube.app"):
            self.assertIn(item, summary)

    def test_multiple_versions_only_report_limited_match(self):
        for kwargs in [dict(PLAY_PARTIAL="110"), dict(PLAY_COMPLETED="99,109")]:
            fields, summary = self.check_report(**kwargs)
            self.assertEqual(fields["state"], "limited")
            self.assertIn("주의", summary)

    def test_skipped_or_failed_play_ignores_leftover_evidence(self):
        for status in ["skipped", "failure", "cancelled"]:
            fields, summary = self.check_report(PLAY_RESULT=status)
            self.assertEqual((fields["state"], fields["mode"]), ("unknown", "baseline"))
            self.assertIn("미확인", summary)

    def test_mismatched_bundle_cannot_be_confirmed_manually(self):
        fields, summary = self.check_report(PLAY_DIGEST=D, CONFIRMED_CODE="109")
        self.assertEqual((fields["state"], fields["mode"]), ("mismatch", "confirmed"))
        self.assertIn("해시 불일치", summary)

    def test_unmapped_new_version_reports_both_numbers(self):
        fields, summary = self.check_report(PLAY_CODE="110", PLAY_COMPLETED="110")
        self.assertEqual((fields["state"], fields["version"]), ("mismatch", "109"))
        self.assertIn("110", summary)
        self.assertIn("109번", summary)

    def test_incomplete_outputs_are_never_trusted(self):
        for kwargs in [dict(PLAY_COMPLETED="109,110"), dict(PLAY_PARTIAL="110\nbad=1"),
                       dict(PLAY_DIGEST=""), dict(PLAY_CODE="")]:
            fields, summary = self.check_report(**kwargs)
            self.assertEqual(fields["state"], "unknown")
            self.assertNotIn("bad=1", summary)

    def test_wrong_package_in_registry_stops_review(self):
        bad = dict(DB, builds={"109": dict(V, package="invalid")})
        with self.assertRaises(ValueError):
            assess(bad, {}, prior=lambda: None)

    def test_history_source_conflict_stops_review(self):
        with self.assertRaises(ValueError):
            assess(DB, {}, prior=lambda: ("109", A, "previous"))


class ConfirmedSource(unittest.TestCase):
    source = "09dae6616a767adca2eaef24080b73207bf63643"

    def setUp(self):
        # Simulated lookup failures must not annotate the real workflow run.
        silent = unittest.mock.patch("builtins.print")
        silent.start()
        self.addCleanup(silent.stop)

    def report(self, env=None, last=None, registry=REGISTRY):
        lookup = Mock(side_effect=AssertionError("unexpected build lookup"))
        result = assess(registry, env or {}, prior=lambda: last, lookup=lookup)
        lookup.assert_not_called()
        return result

    def test_no_play_selects_the_approved_source_without_bundle_evidence(self):
        self.assertEqual(REGISTRY["baseline"], 111)
        for status in ("skipped", "cancelled", "failure"):
            with self.subTest(status=status):
                fields, summary = self.report({"PLAY_RESULT": status})
                self.assertEqual((fields["version"], fields["source"]), ("111", self.source))
                self.assertEqual((fields["mode"], fields["state"]), ("confirmed", "unknown"))
                self.assertIn("사용자 확인 · 자동 대조 미확인", fields["label"])
                self.assertNotIn("검사 대상 AAB SHA-256", summary)
                self.assertNotIn("제작 기록", summary)

    def test_old_history_and_stale_or_unknown_variable_do_not_downgrade(self):
        for code in ("", "109", "111", "999"):
            fields, _ = self.report({"CONFIRMED_CODE": code}, ("109", V["source"], "play"))
            self.assertEqual((fields["version"], fields["source"]), ("111", self.source))

    def test_history_unavailable_still_uses_confirmed_source(self):
        fields, _ = assess(REGISTRY, {}, prior=Mock(side_effect=OSError))
        self.assertEqual((fields["source"], fields["state"]), (self.source, "unknown"))

    def test_newer_previous_version_takes_precedence(self):
        fields, _ = self.report(last=("112", A, "play"))
        self.assertEqual((fields["version"], fields["mode"], fields["source"]),
                         ("112", "previous", A))

    def test_conflicting_history_for_same_version_stops_review(self):
        with self.assertRaisesRegex(ValueError, "conflicts"):
            self.report(last=("111", A, "previous"))

    def test_repeat_review_does_not_upgrade_confirmation_to_automatic(self):
        fields, _ = self.report(last=("111", self.source, "confirmed"))
        self.assertEqual((fields["mode"], fields["state"]), ("confirmed", "unknown"))

    def test_old_digest_mismatch_remains_visible_on_new_baseline(self):
        fields, summary = self.report(dict(PLAY_RESULT="success", PLAY_CODE="109",
                                           PLAY_COMPLETED="109", PLAY_DIGEST=D))
        self.assertEqual((fields["version"], fields["state"]), ("111", "mismatch"))
        self.assertIn("해시 불일치", summary)

    def test_same_version_number_does_not_verify_the_bundle(self):
        fields, summary = self.report(dict(PLAY_RESULT="success", PLAY_CODE="111",
                                           PLAY_COMPLETED="111", PLAY_DIGEST=D))
        self.assertEqual((fields["source"], fields["state"]), (self.source, "unknown"))
        self.assertIn("버전 번호만 일치", summary)

    def test_older_live_release_is_flagged_even_when_verified(self):
        fields, summary = self.report(dict(PLAY_RESULT="success", PLAY_CODE="109",
                                           PLAY_COMPLETED="109", PLAY_DIGEST=V["sha256"]))
        self.assertEqual((fields["version"], fields["state"]), ("109", "limited"))
        self.assertIn("사용자 확인 기준 111번", summary)

    def test_newer_verified_live_source_wins(self):
        fields, _ = assess(REGISTRY, dict(PLAY_RESULT="success", PLAY_CODE="112",
                                          PLAY_COMPLETED="112", PLAY_DIGEST=D),
                           prior=lambda: None, lookup=lambda code, digest: A)
        self.assertEqual((fields["version"], fields["mode"], fields["state"]),
                         ("112", "play", "match"))

    def test_unknown_new_version_cannot_be_marked_as_confirmed(self):
        fields, summary = assess(REGISTRY, dict(PLAY_RESULT="success", PLAY_CODE="112",
                                                PLAY_COMPLETED="112", PLAY_DIGEST=D),
                                 prior=lambda: None, lookup=Mock(side_effect=OSError))
        self.assertEqual((fields["version"], fields["state"]), ("111", "mismatch"))
        self.assertIn("112", summary)

    def test_invalid_or_ambiguous_confirmations_are_rejected(self):
        row = REGISTRY["confirmed_sources"]["111"]
        for override in ({"package": "invalid"}, {"source": "09dae66"}, {"sha256": D}):
            with self.assertRaises(ValueError):
                self.report(registry=dict(REGISTRY, confirmed_sources={"111": dict(row, **override)}))
        with self.assertRaises(ValueError):
            self.report(registry=dict(REGISTRY, builds={**REGISTRY["builds"], "111": V}))
        with self.assertRaises(ValueError):
            self.report(registry=dict(REGISTRY, confirmed_sources={}))
