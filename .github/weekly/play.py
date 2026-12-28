"""Read the live production snapshot in a disposable edit. Never commit it."""
import json
import os
import re
import urllib.request

PACKAGE = "com.kyoutube.app"
ROOT = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}/edits"


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def request(method, suffix):
    req = urllib.request.Request(ROOT + suffix, method=method,
        data=b"{}" if method == "POST" else None,
        headers={"Authorization": "Bearer " + os.environ["PLAY_TOKEN"],
                 "Content-Type": "application/json"})
    with urllib.request.build_opener(NoRedirect).open(req, timeout=15) as response:
        return json.loads(response.read() or b"{}")


def version(value):
    if not re.fullmatch(r"[1-9][0-9]{0,9}", str(value)):
        raise ValueError("Invalid version code")
    return int(value)


def snapshot(track, bundles):
    if track["track"] != "production":
        raise ValueError("Wrong track")
    completed = set()
    partial = set()
    for release in track["releases"]:
        status = release["status"]
        if status == "draft":
            continue
        if status not in {"completed", "inProgress", "halted"}:
            raise ValueError("Unexpected release status")
        codes = {version(v) for v in release["versionCodes"]}
        if not codes:
            raise ValueError("Empty release")
        if status == "completed":
            if release.get("userFraction") is not None or release.get("countryTargeting"):
                raise ValueError("Restricted release")
            completed.update(codes)
        else:
            partial.update(codes)
    if not completed:
        raise ValueError("No completed production release")
    code = max(completed)
    matches = [b for b in bundles["bundles"] if version(b["versionCode"]) == code]
    if len(matches) != 1 or not re.fullmatch(r"[a-fA-F0-9]{64}", matches[0].get("sha256") or ""):
        raise ValueError("Missing or ambiguous AAB hash")
    # A completed release can retain several version codes. Check only the
    # highest completed code, and never claim that every install was tested.
    return str(code), matches[0]["sha256"].lower(), sorted(completed), sorted(partial)


def production(track, bundles):
    return snapshot(track, bundles)[:2]


def query(call=request, select=production):
    # This must use an identity dedicated to the weekly check. Creating an
    # edit invalidates other pending edits owned by that same identity.
    edit = call("POST", "")["id"]
    if not re.fullmatch(r"[A-Za-z0-9_-]+", edit):
        raise ValueError("Invalid edit ID")
    path = "/" + edit
    try:
        return select(call("GET", path + "/tracks/production"),
                      call("GET", path + "/bundles"))
    finally:
        call("DELETE", path)


if __name__ == "__main__":
    try:
        code, digest, completed, partial = query(select=snapshot)
    except Exception as exc:
        print("::warning::Play production unverified (" + type(exc).__name__ + ")")
        raise SystemExit(1)
    with open(os.environ["GITHUB_OUTPUT"], "a") as output:
        print("code=" + code, "digest=" + digest,
              "completed=" + ",".join(map(str, completed)),
              "partial=" + ",".join(map(str, partial)), sep="\n", file=output)
