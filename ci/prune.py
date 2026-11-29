#!/usr/bin/env python3
"""Prune old image versions from GHCR without breaking rollback targets.

What is kept:
  * `stable`, always
  * `stable-YYYYMMDD` for KEEP_DAYS (default 90, the brief requires >= 30)
  * `dev-<branch>` test images for DEV_DAYS (default 14)
  * every per-arch image and cosign signature that a kept tag points to
  * anything newer than GRACE_DAYS (default 2), so in-flight builds are safe

Everything else (old dated tags, per-arch staging tags nobody references,
orphaned signatures) is deleted.

Dry run by default. Pass --delete to really delete.

Needs: `gh` (GH_TOKEN with packages:write) and `skopeo`.
"""
import datetime as dt
import json
import os
import re
import subprocess
import sys

OWNER = os.environ.get("OWNER", "linuxhint")
PACKAGE = os.environ.get("PACKAGE", "linuxhint-os")
KEEP_DAYS = int(os.environ.get("KEEP_DAYS", "90"))
DEV_DAYS = int(os.environ.get("DEV_DAYS", "14"))
GRACE_DAYS = int(os.environ.get("GRACE_DAYS", "2"))
DELETE = "--delete" in sys.argv

API = f"/users/{OWNER}/packages/container/{PACKAGE}/versions"
IMAGE = f"ghcr.io/{OWNER}/{PACKAGE}"
NOW = dt.datetime.now(dt.timezone.utc)

STAGING = re.compile(r"-[0-9a-f]{7}-(amd64|arm64|unsigned)$")
DATED = re.compile(r"^stable-(\d{8})$")
SIGNATURE = re.compile(r"^sha256-([0-9a-f]{64})\.(sig|att|sbom)$")


def age_days(version):
    created = dt.datetime.fromisoformat(version["created_at"].replace("Z", "+00:00"))
    return (NOW - created).days


def tag_keeps(tag, version):
    """True when this tag alone is a reason to keep the version."""
    if tag == "stable":
        return True
    match = DATED.match(tag)
    if match:
        day = dt.datetime.strptime(match.group(1), "%Y%m%d").replace(tzinfo=dt.timezone.utc)
        return (NOW - day).days <= KEEP_DAYS
    if SIGNATURE.match(tag) or STAGING.search(tag):
        return False  # kept only when something kept points at them
    if tag.startswith("dev-"):
        return age_days(version) <= DEV_DAYS
    return True  # unknown tag: a human made it, leave it alone


def children(digest):
    """Digests of the per-arch images inside a multi-arch manifest."""
    result = subprocess.run(
        ["skopeo", "inspect", "--raw", f"docker://{IMAGE}@{digest}"],
        capture_output=True, text=True, check=False,
    )
    if result.returncode != 0:
        # Cannot read it: be safe and abort instead of guessing.
        sys.exit(f"Could not inspect {digest}: {result.stderr.strip()}")
    manifest = json.loads(result.stdout)
    return [m["digest"] for m in manifest.get("manifests", [])]


def main():
    raw = subprocess.run(
        ["gh", "api", "--paginate", "--slurp", f"{API}?per_page=100"],
        capture_output=True, text=True, check=True,
    ).stdout
    versions = [v for page in json.loads(raw) for v in page]
    by_digest = {v["name"]: v for v in versions}
    print(f"{len(versions)} versions in {IMAGE}")

    keep = set()
    for version in versions:
        tags = version["metadata"]["container"]["tags"]
        if any(tag_keeps(tag, version) for tag in tags) or age_days(version) <= GRACE_DAYS:
            keep.add(version["name"])

    # Everything a kept manifest points to must stay, or pulls break.
    for digest in list(keep):
        for child in children(digest):
            keep.add(child)

    # Signatures of kept images stay too.
    for version in versions:
        for tag in version["metadata"]["container"]["tags"]:
            match = SIGNATURE.match(tag)
            if match and f"sha256:{match.group(1)}" in keep:
                keep.add(version["name"])

    doomed = [v for v in versions if v["name"] not in keep]
    for version in sorted(versions, key=lambda v: v["created_at"]):
        tags = ",".join(version["metadata"]["container"]["tags"]) or "(untagged)"
        verdict = "delete" if version["name"] not in keep else "keep  "
        print(f"  {verdict}  {version['created_at'][:10]}  {version['name'][:19]}  {tags}")

    missing = [d for d in keep if d not in by_digest]
    if missing:
        print(f"note: {len(missing)} kept digest(s) not listed as versions (fine for nested indexes)")

    print(f"\nkeep {len(versions) - len(doomed)}, delete {len(doomed)}")
    if not DELETE:
        print("Dry run. Nothing deleted. Pass --delete to delete.")
        return
    for version in doomed:
        subprocess.run(["gh", "api", "-X", "DELETE", f"{API}/{version['id']}"], check=True)
    print(f"Deleted {len(doomed)} version(s).")


if __name__ == "__main__":
    main()
