#!/usr/bin/env python3
#MISE description="CI: list the Mac appcasts a release still needs, or check a generated one keeps the others' items"
#MISE hide=true
#MISE raw_args=true
"""Check Mac appcast freshness and preserve unrelated Sparkle items."""

from __future__ import annotations

import argparse
import pathlib
import sys
from urllib.parse import urlsplit
import xml.etree.ElementTree as ET

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2] / "lib"))
from crest_version import Version  # noqa: E402
from release_appcasts import (  # noqa: E402
    MAC_FEEDS, appcasts, plan_publication, read_items, reservations_at, validate_generation)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--updates-ref", required=True)
    parser.add_argument("--channel", choices=MAC_FEEDS, required=True)
    parser.add_argument("--build", required=True, type=int)
    parser.add_argument("--url", required=True)
    parser.add_argument("--version", required=True, type=Version.parse)
    parser.add_argument("--source-sha", required=True)
    parser.add_argument("--generated", type=pathlib.Path)
    args = parser.parse_args()
    try:
        tag = pathlib.PurePosixPath(urlsplit(args.url).path).parent.name
        reserved_for = reservations_at(args.updates_ref).get(args.build)
        if args.build < 1 or (reserved_for is not None and reserved_for != tag):
            raise ValueError(f"Sparkle build {args.build} is incompatible with the reservation for {tag}")
        feeds = appcasts(args.updates_ref)
        if args.generated is not None:
            if args.generated.name not in MAC_FEEDS[args.channel]:
                raise ValueError(f"Unexpected generated appcast {args.generated.name}")
            validate_generation(feeds[args.generated.name], read_items(args.generated.read_bytes()),
                                args.channel, args.build, args.url, args.version)
        else:
            for filename in plan_publication(feeds, args.channel, args.build, args.url, args.version, args.source_sha):
                print(filename)
    except (ValueError, ET.ParseError) as error:
        parser.exit(1, f"error: {error}\n")


if __name__ == "__main__":
    main()
