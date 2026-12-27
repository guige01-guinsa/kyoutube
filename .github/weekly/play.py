"""Read the live production snapshot in a disposable edit. Never commit it."""
import json
import os
import re
import urllib.request

ROOT = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.kyoutube.app/edits"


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


def production(track, bundles):
    if track["track"] != "production":
        raise ValueError("Wrong track")
    codes = {int(code) for release in track["releases"]
             if release["status"] == "completed" for code in release["versionCodes"]}
    if not codes or min(codes) < 1:
        raise ValueError("No completed production release")
    code = max(codes)
    hashes = [b["sha256"].lower() for b in bundles["bundles"]
              if int(b["versionCode"]) == code]
    if len(hashes) != 1 or not re.fullmatch("[a-f0-9]{64}", hashes[0]):
        raise ValueError("Missing or ambiguous AAB hash")
    return str(code), hashes[0]


def query(call=request):
    # This must use an identity dedicated to the weekly check. Creating an
    # edit invalidates other pending edits owned by that same identity.
    edit = call("POST", "")["id"]
    if not re.fullmatch(r"[A-Za-z0-9_-]+", edit):
        raise ValueError("Invalid edit ID")
    path = "/" + edit
    try:
        return production(call("GET", path + "/tracks/production"),
                          call("GET", path + "/bundles"))
    finally:
        call("DELETE", path)


if __name__ == "__main__":
    try:
        version, digest = query()
    except Exception as exc:
        print("::warning::Play production unverified (" + type(exc).__name__ + ")")
        raise SystemExit(1)
    with open(os.environ["GITHUB_OUTPUT"], "a") as output:
        print("code=" + version, "digest=" + digest, sep="\n", file=output)
