#!/usr/bin/env python3
#MISE description="CI: verify a recovered installer's build provenance before signing its update feed"
#MISE hide=true
#MISE raw_args=true
"""Verify a recovered installer's build provenance before signing its update feed."""

import argparse
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2] / "lib"))
from release_attestation import verify_installer  # noqa: E402


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("installer", type=pathlib.Path)
    parser.add_argument("--repository", required=True)
    parser.add_argument("--source-digest", required=True)
    parser.add_argument("--workflow", required=True)
    args = parser.parse_args()
    verify_installer(args.installer, args.repository, args.source_digest, args.workflow)
