"""Select a production source without executing any release-branch code."""
import json
import os
import re
import urllib.request
from pathlib import Path

from play import PACKAGE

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
                evidence = re.findall(
                    r"(?m)^\S+Z Verified simple preview (\S+) \S+\+([0-9]+) "
                    r"SHA256 ([0-9a-fA-F]{64})[ \t]*\r?$", log)
                checkout = re.search(r"(?m)^(?:\S+Z )?" + source + r"\r?$", log)
                if (checkout and len(evidence) == 1 and evidence[0][:2] == (PACKAGE, code)
                        and evidence[0][2].lower() == digest):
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
    # Owner-confirmed sources do not constitute bundle evidence. Do not look up
    # old build logs or infer a digest for these releases.
    confirmed_sources = registry.get("confirmed_sources", {})
    if (code or digest) and code not in confirmed_sources:
        try:
            if not re.fullmatch(VERSION, code) or not re.fullmatch(HASH, digest):
                raise ValueError("Invalid Play evidence")
            if code in builds:
                if builds[code].get("package") != PACKAGE or builds[code]["sha256"] != digest:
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
    records = {**builds, **confirmed_sources}
    key = str(registry["baseline"])
    manual = confirmed or str(registry.get("confirmed") or "")
    if manual and manual not in records:
        print("::warning::Missing release record for confirmed version")
        manual = ""
    if key in confirmed_sources and (not manual or int(key) > int(manual)):
        manual = key
    if manual and (not last or int(manual) >= int(last[0])):
        source = records[manual]["source"]
        if last and last[0] == manual and last[1] != source:
            raise ValueError("Previous source conflicts with confirmed release")
        return manual, source, "confirmed"
    if last:
        return last[0], last[1], "previous"
    return key, builds[key]["source"], "baseline"


LABELS = {
    "play": "Google Play 완료 버전과 제작 기록 대조",
    "confirmed": "사용자 확인 · 자동 대조 미확인",
    "previous": "직전 확인 기록",
    "baseline": "임시 기준",
}


def validate(registry):
    builds = registry["builds"]
    for code, row in builds.items():
        if not (re.fullmatch(VERSION, code) and row.get("package") == PACKAGE
                and re.fullmatch(SHA, row["source"]) and re.fullmatch(HASH, row["sha256"])
                and type(row["run"]) is int and row["run"] > 0):
            raise ValueError("Invalid Android release record")
    confirmed_sources = registry.get("confirmed_sources", {})
    for code, row in confirmed_sources.items():
        if not (re.fullmatch(VERSION, code) and code not in builds
                and set(row) == {"package", "source"} and row["package"] == PACKAGE
                and isinstance(row["source"], str) and re.fullmatch(SHA, row["source"])):
            raise ValueError("Invalid user-confirmed source")
    if str(registry["baseline"]) not in builds.keys() | confirmed_sources.keys():
        raise ValueError("Missing baseline")


def assess(registry, env, prior=previous, lookup=discover):
    validate(registry)
    result = env.get("PLAY_RESULT", "skipped")
    code = env.get("PLAY_CODE", "")
    digest = env.get("PLAY_DIGEST", "")
    completed = env.get("PLAY_COMPLETED", "").split(",")
    partial = env.get("PLAY_PARTIAL", "")
    valid = (result == "success" and re.fullmatch(VERSION, code)
             and re.fullmatch(HASH, digest)
             and all(re.fullmatch(VERSION, v) for v in completed)
             and int(code) == max(map(int, completed))
             and (not partial or all(re.fullmatch(VERSION, v) for v in partial.split(","))))
    target = choose(registry, code if valid else "", digest if valid else "",
                    env.get("CONFIRMED_CODE", ""), prior, lookup)
    version, source, mode = target
    if not re.fullmatch(VERSION, version) or not re.fullmatch(SHA, source):
        raise ValueError("Invalid target")
    row = registry["builds"].get(version)
    confirmed_sources = registry.get("confirmed_sources", {})
    record = row or confirmed_sources.get(version)
    if record and record["source"] != source:
        raise ValueError("Source disagrees with release record")
    if mode == "play":
        state = "match"
        reason = "완료 버전의 AAB와 검사 대상 소스 일치"
        if len(completed) > 1 or partial:
            state = "limited"
            reason = "선택한 완료 버전만 일치 · 다른 배포 버전은 검사 범위 밖"
        if str(registry["baseline"]) in confirmed_sources and int(version) < int(registry["baseline"]):
            state = "limited"
            reason = f"Play 완료 버전이 사용자 확인 기준 {registry['baseline']}번보다 낮아 확인 필요"
    elif not valid:
        state = "unknown"
        reason = {"skipped": "Play 조회 미실행", "failure": "Play 조회 실패",
                  "cancelled": "Play 조회 취소"}.get(result, "Play 증빙 누락 또는 형식 오류")
    elif code in registry["builds"] and registry["builds"][code]["sha256"] != digest:
        state, reason = "mismatch", "같은 버전 코드의 AAB 해시 불일치"
    elif version != code:
        state, reason = "mismatch", "Play 완료 버전과 검사 대상 버전 불일치"
    elif version in confirmed_sources:
        state, reason = "unknown", "Play 완료 버전 번호만 일치"
    else:
        state, reason = "unknown", "Play AAB와 소스를 연결할 제작 증빙 부족"
    label = ("일치" if state == "match" else "주의") + " · " + reason + " · " + LABELS[mode]
    fields = {"version": version, "source": source, "mode": mode, "label": label,
              "state": state, "package": PACKAGE}
    lines = ["## 출시본 대조", label, "", "| 항목 | 결과 |", "|---|---|",
             f"| Android 패키지 | `{PACKAGE}` |",
             f"| Play 완료 버전 | {', '.join(completed) if valid else '미확인'} |",
             f"| 단계적 출시 또는 중단 | {(partial or '없음') if valid else '미확인'} |",
             f"| 검사 대상 | {version}번 · {LABELS[mode]} |",
             f"| 검사 대상 커밋 | `{source}` |",
             f"| Play AAB SHA-256 | {digest if valid else '미확인'} |"]
    if row:
        lines += [f"| 검사 대상 AAB SHA-256 | {row['sha256']} |",
                  f"| 제작 기록 | [실행 {row['run']}](https://github.com/{REPO}/actions/runs/{row['run']}) |"]
    if version in confirmed_sources:
        lines.append("| 소스 선정 근거 | 사용자 정식 출시 확인 · 기존 빌드 파일 재대조 생략 |")
    if state not in {"match", "limited"}:
        lines += ["", "**출시본과의 일치가 확인되지 않았습니다. 소스 검사 결과만 참고하세요.**"]
    return fields, "\n".join(lines)


if __name__ == "__main__":
    registry = json.loads(Path(__file__).with_name("releases.json").read_text())
    fields, summary = assess(registry, os.environ)
    prefix = "" if fields["state"] == "match" else "::warning::"
    print(prefix + "검사 대상 " + fields["version"] + "번 / " + fields["label"])
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as output:
        print(summary, file=output)
    with open(os.environ["GITHUB_OUTPUT"], "a") as output:
        for key, value in fields.items():
            print(f"{key}={value}", file=output)
