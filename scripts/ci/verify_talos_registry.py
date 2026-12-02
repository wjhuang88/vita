#!/usr/bin/env python3
"""Fail closed if the resolved Talos graph drifts from the approved registry release."""
import json
import sys
from pathlib import Path

VERSION = "0.11.2"
SOURCE = "registry+https://github.com/rust-lang/crates.io-index"
DIRECT = {"talos-runtime", "talos-provider", "talos-config"}


def verify(metadata):
    packages = metadata["packages"]
    root = metadata["resolve"]["root"]
    direct_ids = next(node["dependencies"] for node in metadata["resolve"]["nodes"]
                      if node["id"] == root)
    talos = [package for package in packages if package["name"].startswith("talos-")]
    found = {p["name"] for p in talos if p["id"] in direct_ids}
    if found != DIRECT:
        raise ValueError(f"unexpected direct Talos dependency set: {sorted(found)}")
    for p in talos:
        if p["source"] != SOURCE or p["version"] != VERSION:
            raise ValueError(f"unapproved Talos package {p['name']}: {p['version']} {p['source']}")
    if len(talos) != len({p["name"] for p in talos}):
        raise ValueError("multiple resolved versions of a Talos package")
    print(f"VITA_TALOS_REGISTRY_OK version={VERSION} crates={len(talos)}")


if __name__ == "__main__":
    verify(json.loads(Path(sys.argv[1]).read_text(encoding="utf-8")))
