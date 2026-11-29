#!/usr/bin/env bash
# Only accept LinuxHint OS images that are signed with our key.
#   * the public key ships in the read-only part of the image
#   * the container policy requires a valid signature for our repository
#   * a boot-time service tells bootc to enforce that policy for OS updates
set -euo pipefail

install -D -m 0644 "${CTX}/cosign.pub" /usr/share/pki/containers/linuxhint-os.pub

# Add our rule to Fedora's existing policy instead of replacing the file, so
# every other registry keeps working exactly as before.
python3 - <<'PY'
import json

import os

# Fedora ships its default policy in /usr/share/containers; a file in
# /etc/containers overrides it. Start from whichever exists.
path = "/etc/containers/policy.json"
source = next(
    (p for p in (path, "/usr/share/containers/policy.json") if os.path.exists(p)),
    None,
)
if source:
    with open(source) as handle:
        policy = json.load(handle)
else:
    policy = {"default": [{"type": "insecureAcceptAnything"}]}
print(f"Base policy: {source or 'none found, starting from accept-all default'}")
os.makedirs(os.path.dirname(path), exist_ok=True)

transports = policy.setdefault("transports", {})

# bootc only enforces signatures when the policy's default is "reject", so
# the default becomes reject and every transport gets an explicit
# "accept anything" rule. The effect for podman, Distrobox and friends is
# unchanged: they can still pull from any registry.
accept = [{"type": "insecureAcceptAnything"}]
policy["default"] = [{"type": "reject"}]
for name in (
    "docker", "docker-daemon", "docker-archive", "containers-storage",
    "oci", "oci-archive", "dir", "tarball", "sif", "atomic",
):
    transports.setdefault(name, {}).setdefault("", accept)

# The one exception: our own OS image must carry a valid signature made
# with the LinuxHint OS key.
transports["docker"]["ghcr.io/linuxhint/linuxhint-os"] = [
    {
        "type": "sigstoreSigned",
        "keyPath": "/usr/share/pki/containers/linuxhint-os.pub",
        "signedIdentity": {"type": "matchRepository"},
    }
]

with open(path, "w") as handle:
    json.dump(policy, handle, indent=4)
    handle.write("\n")
print(json.dumps(policy, indent=4))
PY

chmod 0755 /usr/libexec/linuxhint/enforce-signatures
systemctl enable linuxhint-enforce-signatures.service
