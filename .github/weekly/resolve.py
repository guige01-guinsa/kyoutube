"""Select a production source without executing any release-branch code."""
import json
import os
import re
import urllib.request
from pathlib import Path

REPO = "guige01-guinsa/kyoutube"
GUARD = ".github/workflows/internal-track-release-guard.yml"
API = "https://api.github.com/repos/" + REPO
SHA = r"[0-9a-f]{40}"
HASH = r"[0-9a-f]{64}"
VERSION = r"[1-9][0-9]{0,9}"


def github(path, *, log=False):
    req = urllib.request.Request(API + path)
    # The log endpoint redirects to a short-lived download. Do not forward auth.
    req.add_unredirected_header("Authorization", "Bearer " + os.environ["GH_TOKEN"])
    with urllib.request.urlopen(req, timeout=15) as response:
        if log:
            return response.read(8_000_000).decode("utf-8", "replace")
        return json.load(response)


def discover(code, digest, get=github):
    # Same one-shot, signed AAB workflow as versions 107-109. Match the
    # verified AAB hash in the job log, never the digest of its zip wrapper.
    found = set()
    for page in range(1, 4):
        runs = get("/actions/workflows/internal-track-release-guard.yml/runs"
                   f"?event=push&status=success&per_page=50&page={page}")["workflow_runs"]
        for run in runs:
            match = re.fullmatch(r"meta/lite-aab-([a-f0-9]{7,40})-" + code, run["head_branch"] or "")
            if not match or run["path"] != GUARD or run["conclusion"] != "success":
                continue
            commit = get("/commits/" + run["head_sha"])
            if len(commit["parents"]) != 1 or [f["filename"] for f in commit["files"]] != [GUARD]:
                continue
            source = commit["parents"][0]["sha"]
            if not re.fullmatch(SHA, source) or not source.startswith(match[1]):
                continue
            jobs = get(f"/actions/runs/{int(run['id'])}/jobs")["jobs"]
            for job in jobs:
                if job["name"] != "release_guard" or job["conclusion"] != "success":
                    continue
                log = get(f"/actions/jobs/{int(job['id'])}/logs", log=True)
                hashes = re.findall(r"(?m)^\S+Z Verified [^\r\n]*com\.kyoutube\.app \S+\+"
                                    + code + r" SHA256 ([0-9a-fA-F]{64})\s*$", log)
                if [h.lower() for h in hashes] == [digest] and source in log:
                    found.add(source)
        if len(runs) < 50:
            break
    if len(found) != 1:
        raise ValueError("No unique match for Play bundle")
    return found.pop()


def previous(get=github):
    # Only the same scheduled workflow on main can supply a previous target.
    runs = get("/actions/workflows/weekly-quality-review.yml/runs"
               "?event=schedule&branch=main&status=completed&per_page=10")["workflow_runs"]
    for run in runs:
        if run["event"] != "schedule" or run["head_branch"] != "main":
            continue
        jobs = get(f"/actions/runs/{int(run['id'])}/jobs")["jobs"]
        for job in jobs:
            match = re.fullmatch(r"review (play|confirmed|previous) (" + VERSION + ") (" + SHA + ")",
                                 job["name"])
            if match and any(s["name"] == "Verify approved source" and s["conclusion"] == "success"
                             for s in job.get("steps", [])):
                return match[2], match[3], match[1]
    return None


def choose(registry, code="", digest="", confirmed="", prior=previous, lookup=discover):
    builds = registry["builds"]
    if code or digest:
        try:
            if not re.fullmatch(VERSION, code) or not re.fullmatch(HASH, digest):
                raise ValueError("Invalid Play evidence")
            if code in builds:
                if builds[code]["sha256"] != digest:
                    raise ValueError("AAB mismatch")
                source = builds[code]["source"]
            else:
                source = lookup(code, digest)
            if not re.fullmatch(SHA, source):
                raise ValueError("Invalid source")
            return code, source, "play"
        except Exception as exc:
            print(f"::warning::Play {code if code.isdigit() else '?'} source unverified ({type(exc).__name__})")
    try:
        last = prior()
    except Exception as exc:
        print(f"::warning::Review history unavailable ({type(exc).__name__})")
        last = None
    manual = confirmed or str(registry.get("confirmed") or "")
    if manual and manual not in builds:
        print("::warning::Missing release record for confirmed version")
    if manual in builds and (not last or int(manual) >= int(last[0])):
        return manual, builds[manual]["source"], "confirmed"
    if last:
        return last[0], last[1], "previous"
    key = str(registry["baseline"])
    return key, builds[key]["source"], "baseline"


if __name__ == "__main__":
    registry = json.loads(Path(__file__).with_name("releases.json").read_text())
    version, source, mode = choose(registry, os.getenv("PLAY_CODE", ""),
                                   os.getenv("PLAY_DIGEST", ""), os.getenv("CONFIRMED_CODE", ""))
    if not re.fullmatch(VERSION, version) or not re.fullmatch(SHA, source):
        raise SystemExit("Invalid target")
    label = {"play": "Google Play 전체 출시 및 AAB 일치",
             "confirmed": "출시 확인 기록 기준 · 현재 Play 상태 미확인",
             "previous": "직전 확인본 유지 · 현재 Play 상태 미확인",
             "baseline": "임시 기준 · 정식 출시 여부 미확인"}[mode]
    summary = f"검사 대상 {version}번 / {source} / {label}"
    print(summary if mode == "play" else "::warning::" + summary)
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as output:
        print(summary, file=output)
    with open(os.environ["GITHUB_OUTPUT"], "a") as output:
        print(f"version={version}\nsource={source}\nmode={mode}\nlabel={label}", file=output)
