#!/usr/bin/env python3
"""Follow upstream Crest's stable releases.

    upstream.py latest
        prints the newest stable release of the repository
        .github/fork/upstream.json names: a published vX.Y.Z release, never a
        draft, a prerelease, or upstream's development, nightly, windows and
        engine releases
    upstream.py key-inputs [--output FILE]
        prints, as JSON by release, the inputs of the Chromium engine's and
        the content filter's keys that upstream's newest stable release
        changes, as that release's own key scripts name them, and appends
        them to FILE as changed=<JSON>. It runs upstream's code: the workflow
        runs it in a read-only job of its own
    upstream.py follow [--dry-run]
        when that release is newer than the one upstream.json names, opens or
        updates the one pull request that moves upstream.json to it, from the
        branch upstream/crest-vX.Y.Z, merges the release into that branch, and
        closes the pull requests of older releases. It waits while another
        open pull request moves upstream.json, such as an upgrade made by
        hand, and doesn't open again a release whose pull request a
        maintainer closed while its branch stays. The pull request lists the
        key inputs the release changes from KEY_INPUTS_CHANGED, what
        key-inputs printed; it never runs upstream's code itself.
        --dry-run commits and merges in the checkout and prints the pull
        request, but pushes, opens and closes nothing
    upstream.py merge --pull-request N --branch B
        merges the release upstream.json names into B, the checked-out branch
        of pull request N, and pushes it, or says on the pull request why it
        can't

This script owns .github/fork/upstream.json; Renovate doesn't track it. It
runs git in the current checkout and reaches GitHub through gh, with GH_TOKEN.
GitHub refuses a push with the workflow token when the commits change a file
under .github/workflows, and almost every upstream release does: the pull
request then holds only the upstream.json change and says how to merge the
release by hand, unless the token the workflow passes may update workflows.
Whoever acts on such a pull request is the coordinator, who looks after the
fork's upstream releases; the pull request says so.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
from typing import Callable, Optional

# The checkout to work in: the script's own, unless FORK_UPSTREAM_CHECKOUT names
# another, as when the workflow runs main's copy on a pull request's branch.
REPOSITORY_ROOT = pathlib.Path(os.environ.get("FORK_UPSTREAM_CHECKOUT") or pathlib.Path(__file__).resolve().parents[2])
UPSTREAM_FILE = ".github/fork/upstream.json"
BRANCH_PREFIX = "upstream/crest-"
BASE_BRANCH = "main"
STABLE_TAG = re.compile(r"^v(?P<major>\d+)\.(?P<minor>\d+)\.(?P<patch>\d+)$")
# Upstream's other release lines, which are never what the fork follows.
OTHER_LINES = ("development-", "nightly-", "windows-", "chromium-engine-", "content-filter-")
REPOSITORY_NAME = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
# What GitHub answers a push that changes a workflow file with a token that
# may not: the workflow token never may, and a token needs the workflows
# permission or the workflow scope.
WORKFLOW_PUSH_REFUSED = "to create or update workflow"
# The scripts that say what a Chromium engine's and the content filter's keys
# hash, by file name, wherever a release keeps them.
KEY_SCRIPTS = {"chromium_engine.py": "Chromium engine", "content_filter.py": "content filter"}
# The engine's host profiles, which chromium_engine.py reads to find each
# host's layers.
HOST_PROFILES = "CrestEngines/Chromium/Hosts"
# Where the inputs lie when a release's script can't say: every engine input,
# and more, is under one of these.
BROAD_INPUTS = (
    "CrestEngines/Chromium",
    "CrestContracts/include",
    "CrestCore/native/ContentFilter",
    "Scripts/control-plane",
    ".config/mise",
)
# Run in a release's extracted script folder: imports the key script and
# writes, as JSON to the file it is given, the paths its key hashes for every
# host it knows, and the modules of the release it loaded to compute them,
# which are inputs too. A file, because the script may print what it likes.
READ_INPUTS = """
import importlib.util, json, pathlib, sys
root, script, answer = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3])
sys.path.insert(0, str((root / script).parent))
spec = importlib.util.spec_from_file_location("key_script", root / script)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
paths = [str(script), *getattr(module, "INPUTS", ())]
hosts = getattr(module, "HOST_INPUTS", {})
if callable(getattr(module, "inputs", None)):
    for host in hosts:
        paths += list(module.inputs(host, root))
else:
    paths += list(getattr(module, "COMMON_INPUTS", ()))
    for host_paths in hosts.values():
        paths += list(host_paths)
for loaded in list(sys.modules.values()):
    location = getattr(loaded, "__file__", None)
    if location and pathlib.Path(location).resolve().is_relative_to(root):
        paths.append(str(pathlib.Path(location).resolve().relative_to(root)))
answer.write_text(json.dumps(sorted({str(path) for path in paths})))
"""
# What the workflow writes into an upstream pull request's body lies between
# these, so a later run replaces it and keeps what people add around it.
BODY_START = "<!-- fork-upstream:start -->"
BODY_END = "<!-- fork-upstream:end -->"
BOT_NAME = "github-actions[bot]"
BOT_EMAIL = "41898282+github-actions[bot]@users.noreply.github.com"


class UpstreamError(RuntimeError):
    """upstream.json, git or GitHub refused what the script needs."""


# MARK: - Types


@dataclass(frozen=True, order=True)
class Release:
    """A stable upstream release, ordered by its version."""

    version: tuple[int, int, int]
    tag: str

    @classmethod
    def parse(cls, tag: str) -> Optional["Release"]:
        if tag.startswith(OTHER_LINES):
            return None
        match = STABLE_TAG.match(tag)
        if match is None:
            return None
        return cls((int(match["major"]), int(match["minor"]), int(match["patch"])), tag)

    @property
    def branch(self) -> str:
        return f"{BRANCH_PREFIX}{self.tag}"

    @classmethod
    def of_branch(cls, branch: str) -> Optional["Release"]:
        return cls.parse(branch[len(BRANCH_PREFIX) :]) if branch.startswith(BRANCH_PREFIX) else None


@dataclass(frozen=True)
class Upstream:
    """What .github/fork/upstream.json says the fork follows."""

    repository: str
    release: Release

    @classmethod
    def read(cls, path: pathlib.Path = REPOSITORY_ROOT / UPSTREAM_FILE) -> "Upstream":
        return cls.parse(path.read_text(encoding="utf-8"))

    @classmethod
    def parse(cls, text: str) -> "Upstream":
        try:
            document = json.loads(text)
        except json.JSONDecodeError as error:
            raise UpstreamError(f"{UPSTREAM_FILE}: {error}") from error
        repository = document.get("repository", "")
        release = Release.parse(document.get("release", ""))
        if not REPOSITORY_NAME.match(repository):
            raise UpstreamError(f"{UPSTREAM_FILE}: {repository!r} is not owner/name")
        if release is None:
            raise UpstreamError(f"{UPSTREAM_FILE}: {document.get('release')!r} is not a vX.Y.Z release")
        return cls(repository, release)

    def moved_to(self, release: Release) -> "Upstream":
        return Upstream(self.repository, release)

    def write(self, path: pathlib.Path = REPOSITORY_ROOT / UPSTREAM_FILE) -> None:
        document = {"repository": self.repository, "release": self.release.tag}
        path.write_text(json.dumps(document, indent=2) + "\n", encoding="utf-8")

    @property
    def url(self) -> str:
        return f"https://github.com/{self.repository}"

    def release_link(self, release: Release) -> str:
        return f"[{release.tag}]({self.url}/releases/tag/{release.tag})"


@dataclass(frozen=True)
class PullRequest:
    """A pull request of this repository."""

    number: int
    branch: str

    @property
    def release(self) -> Optional[Release]:
        """The release a pull request this script opened follows; None for any other."""
        return Release.of_branch(self.branch)

    def moves(self) -> bool:
        """Whether the pull request changes upstream.json: its head names another release than its merge base.

        A pull request opened before main moved to a newer release still holds the older one, and
        that is no move. HEAD is main when this runs.
        """
        ref = f"refs/fork-upstream/pull/{self.number}"
        git("fetch", "--no-tags", "origin", f"+refs/pull/{self.number}/head:{ref}")
        base = git("merge-base", "HEAD", ref, check=False).stdout.strip()
        if not base:
            return False
        return upstream_at(ref) != upstream_at(base)


def upstream_at(treeish: str) -> Optional[str]:
    """upstream.json's release as a tree names it, its raw text when it doesn't parse, or None without it."""
    shown = git("show", f"{treeish}:{UPSTREAM_FILE}", check=False)
    if shown.returncode != 0:
        return None
    try:
        return Upstream.parse(shown.stdout).release.tag
    except UpstreamError:
        return shown.stdout


# MARK: - Merge outcomes


class MergeOutcome:
    """What merging a release into a branch came to. Each outcome says it in the pull request."""

    needs_coordinator = False

    def status(self, upstream: Upstream, release: Release, branch: str) -> str:
        raise NotImplementedError


@dataclass(frozen=True)
class Merged(MergeOutcome):
    commit: str

    def status(self, upstream: Upstream, release: Release, branch: str) -> str:
        return f"The branch merges {upstream.repository} `{release.tag}` as `{self.commit}`."


@dataclass(frozen=True)
class AlreadyHeld(MergeOutcome):
    def status(self, upstream: Upstream, release: Release, branch: str) -> str:
        return f"The branch already holds {upstream.repository} `{release.tag}`."


@dataclass(frozen=True)
class Conflicted(MergeOutcome):
    files: tuple[str, ...]
    needs_coordinator = True

    def status(self, upstream: Upstream, release: Release, branch: str) -> str:
        listing = "\n".join(f"- `{name}`" for name in self.files)
        return (
            f"Merging {upstream.repository} `{release.tag}` conflicts in:\n\n{listing}\n\n"
            + hand_merge(upstream, release, branch, "resolving the conflicts and keeping both sides, ")
        )


@dataclass(frozen=True)
class WorkflowsRefused(MergeOutcome):
    files: tuple[str, ...]
    needs_coordinator = True

    def status(self, upstream: Upstream, release: Release, branch: str) -> str:
        listing = "\n".join(f"- `{name}`" for name in self.files)
        return (
            f"`{release.tag}` merges cleanly, but it changes these workflows, and GitHub doesn't let "
            f"the workflow token push a change to a workflow:\n\n{listing}\n\n"
            + hand_merge(upstream, release, branch, "")
        )


def hand_merge(upstream: Upstream, release: Release, branch: str, resolve: str) -> str:
    return (
        "The coordinator, who looks after the fork's upstream releases, merges it on this branch by hand, "
        + resolve
        + "and pushes it:\n\n```sh\n"
        + f"git fetch --no-tags {upstream.url}.git refs/tags/{release.tag}:refs/upstream/{release.tag}\n"
        + f"git switch {branch} && git pull --ff-only\n"
        + f'git merge --no-ff --signoff -m "Merge upstream Crest {release.tag}" refs/upstream/{release.tag}\n'
        + "git push\n```"
    )


# MARK: - Git and GitHub


def run(*arguments: str, check: bool = True) -> subprocess.CompletedProcess[str]:
    result = subprocess.run(arguments, cwd=REPOSITORY_ROOT, capture_output=True, text=True)
    if check and result.returncode != 0:
        raise UpstreamError(f"{' '.join(arguments)} failed: {result.stderr.strip() or result.stdout.strip()}")
    return result


def git(*arguments: str, check: bool = True) -> subprocess.CompletedProcess[str]:
    return run("git", *arguments, check=check)


def gh(*arguments: str) -> str:
    return run("gh", *arguments).stdout


def stable_releases(repository: str) -> list[Release]:
    pages = gh(
        "api",
        "--paginate",
        f"repos/{repository}/releases?per_page=100",
        "--jq",
        ".[] | select(.draft == false and .prerelease == false) | .tag_name",
    )
    return sorted(release for tag in pages.split() if (release := Release.parse(tag)) is not None)


def open_pull_requests() -> list[PullRequest]:
    listing = json.loads(
        gh("pr", "list", "--state", "open", "--base", BASE_BRANCH, "--limit", "200", "--json", "number,headRefName")
    )
    return [PullRequest(item["number"], item["headRefName"]) for item in listing]


def pull_request_body(number: int) -> str:
    return json.loads(gh("pr", "view", str(number), "--json", "body"))["body"] or ""


def kept_around(body: str, generated: str) -> str:
    """The body with the workflow's text between its markers replaced, and everything else kept."""
    start, end = body.find(BODY_START), body.find(BODY_END)
    if start < 0 or end < start:
        return generated + ("\n\n" + body if body.strip() else "")
    return body[:start] + generated + body[end + len(BODY_END) :]


def remote_branch_exists(branch: str) -> bool:
    return git("ls-remote", "--exit-code", "--heads", "origin", branch, check=False).returncode == 0


def configure_identity() -> None:
    """Commit as the workflow's bot, for this process's git commands only, leaving the checkout's config alone."""
    for role in ("AUTHOR", "COMMITTER"):
        os.environ[f"GIT_{role}_NAME"] = BOT_NAME
        os.environ[f"GIT_{role}_EMAIL"] = BOT_EMAIL


def fetch_release(upstream: Upstream, release: Release) -> str:
    ref = f"refs/upstream/{release.tag}"
    git("fetch", "--no-tags", f"{upstream.url}.git", f"+refs/tags/{release.tag}:{ref}")
    return ref


def merge_release(upstream: Upstream, release: Release) -> MergeOutcome:
    """Merge the release into HEAD; a conflicting merge is aborted and leaves HEAD as it was."""
    ref = fetch_release(upstream, release)
    if git("merge-base", "--is-ancestor", ref, "HEAD", check=False).returncode == 0:
        return AlreadyHeld()
    merge = git("merge", "--no-ff", "--signoff", "-m", f"Merge upstream Crest {release.tag}", ref, check=False)
    if merge.returncode != 0:
        conflicts = tuple(git("diff", "--name-only", "--diff-filter=U").stdout.split())
        git("merge", "--abort")
        if not conflicts:
            raise UpstreamError(f"merging {release.tag} failed: {merge.stderr.strip() or merge.stdout.strip()}")
        return Conflicted(conflicts)
    return Merged(git("rev-parse", "--short", "HEAD").stdout.strip())


def push(branch: str) -> Optional[str]:
    """Push HEAD to the branch; returns GitHub's refusal when the token may not update workflows."""
    result = git("push", "origin", f"HEAD:refs/heads/{branch}", check=False)
    if result.returncode == 0:
        return None
    if WORKFLOW_PUSH_REFUSED in result.stderr:
        return result.stderr.strip()
    raise UpstreamError(f"pushing {branch} failed: {result.stderr.strip()}")


def changed_workflows() -> tuple[str, ...]:
    return tuple(git("diff", "--name-only", "HEAD^1", "HEAD", "--", ".github/workflows").stdout.split())


def push_merge(branch: str, outcome: MergeOutcome, pushes_base: bool) -> MergeOutcome:
    """Push a merged branch; when GitHub refuses the workflows it changes, push it without the merge."""
    if not isinstance(outcome, Merged):
        if pushes_base:
            push(branch)
        return outcome
    if push(branch) is None:
        return outcome
    refused = WorkflowsRefused(changed_workflows())
    git("reset", "--hard", "HEAD^1")
    if pushes_base:
        push(branch)
    return refused


@dataclass(frozen=True)
class KeyInputs:
    """The paths a prebuilt artifact's key hashes in one release, as the release's own script computes them."""

    artifact: str
    paths: tuple[str, ...]

    @classmethod
    def at(cls, treeish: str) -> list["KeyInputs"]:
        """Each key script a release holds, run in a copy of its folder; the broad inputs where one fails."""
        files = git("ls-tree", "-r", "--name-only", treeish).stdout.split()
        found = []
        for name, artifact in KEY_SCRIPTS.items():
            for script in (path for path in files if pathlib.PurePosixPath(path).name == name):
                found.append(cls(artifact, cls.computed(treeish, script, files) or BROAD_INPUTS))
        return found

    @staticmethod
    def computed(treeish: str, script: str, files: list[str]) -> tuple[str, ...]:
        folder = str(pathlib.PurePosixPath(script).parent)
        wanted = [folder] + ([HOST_PROFILES] if any(path.startswith(HOST_PROFILES + "/") for path in files) else [])
        with tempfile.TemporaryDirectory() as root, tempfile.TemporaryDirectory() as answers:
            answer = pathlib.Path(answers) / "inputs.json"
            archive = subprocess.run(
                ["git", "archive", "--format=tar", treeish, *wanted], cwd=REPOSITORY_ROOT, capture_output=True
            )
            if archive.returncode != 0:
                return ()
            if subprocess.run(["tar", "-x", "-C", root], input=archive.stdout, capture_output=True).returncode != 0:
                return ()
            result = subprocess.run(
                [sys.executable, "-c", READ_INPUTS, root, script, str(answer)],
                cwd=root,
                capture_output=True,
                text=True,
                env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": root, "LANG": "C.UTF-8"},
            )
            try:
                listed = json.loads(answer.read_text(encoding="utf-8")) if result.returncode == 0 else None
            except (OSError, ValueError):
                listed = None
        if not isinstance(listed, list) or not all(isinstance(path, str) for path in listed):
            print(f"::notice::{treeish}:{script} couldn't list its inputs: {result.stderr.strip()[-300:]}")
            return ()
        return tuple(listed)

    def changed(self, names: list[str]) -> list[str]:
        return [path for path in self.paths if any(name == path or name.startswith(path + "/") for name in names)]


def key_inputs_changed(upstream: Upstream, old: Release, new: Release) -> dict[str, list[str]]:
    """The inputs of each prebuilt artifact's key that changed between two releases, by artifact."""
    old_ref = fetch_release(upstream, old)
    new_ref = fetch_release(upstream, new)
    names = git("diff", "--name-only", old_ref, new_ref).stdout.split()
    changed: dict[str, list[str]] = {}
    for inputs in (*KeyInputs.at(old_ref), *KeyInputs.at(new_ref)):
        for path in inputs.changed(names):
            changed.setdefault(inputs.artifact, [])
            if path not in changed[inputs.artifact]:
                changed[inputs.artifact].append(path)
    return changed


# MARK: - Follow


class Follow:
    """Keeps the one pull request that moves the fork to upstream's newest stable release."""

    def __init__(
        self, dry_run: bool, token_starts_workflows: bool, key_inputs: Optional[dict[str, dict[str, list[str]]]]
    ) -> None:
        self.dry_run = dry_run
        self.token_starts_workflows = token_starts_workflows
        # The key inputs each release changes, by its tag, as `key-inputs` reported them.
        self.key_inputs = key_inputs

    def run(self) -> int:
        current = Upstream.read()
        releases = stable_releases(current.repository)
        if not releases:
            raise UpstreamError(f"{current.repository} has no stable vX.Y.Z release")
        newest = releases[-1]
        pulls = open_pull_requests()
        if newest <= current.release:
            print(f"main follows {current.repository} {current.release.tag}, its newest stable release.")
            followed = f"`main` already follows `{current.release.tag}`."
            self.close(pulls, lambda release: release <= current.release, followed)
            return 0
        others = [pull for pull in pulls if pull.release is None and pull.moves()]
        if others:
            numbers = ", ".join(f"#{pull.number}" for pull in others)
            print(f"::notice::{numbers} already moves {UPSTREAM_FILE}; leaving {newest.tag} to it.")
            return 0
        mine = next((pull for pull in pulls if pull.branch == newest.branch), None)
        if mine is None and self.declined(newest):
            print(
                f"::notice::A maintainer closed the pull request for {newest.tag}; "
                f"delete the branch {newest.branch} to have it opened again."
            )
            return 0
        outcome, number = self.follow(current, newest, mine)
        superseded = f"Superseded by #{number}, which follows `{newest.tag}`."
        self.close(pulls, lambda release: release < newest, superseded)
        if outcome.needs_coordinator:
            print(f"::warning::{newest.tag} needs the coordinator to merge it; see #{number}")
        return 0

    def declined(self, release: Release) -> bool:
        """Whether a maintainer closed the release's pull request and kept its branch, as a no."""
        if not remote_branch_exists(release.branch):
            return False
        listing = json.loads(gh("pr", "list", "--state", "closed", "--head", release.branch, "--json", "number,state"))
        return any(item["state"] == "CLOSED" for item in listing)

    def follow(self, current: Upstream, release: Release, mine: Optional[PullRequest]) -> tuple[MergeOutcome, str]:
        configure_identity()
        branch = release.branch
        existing = remote_branch_exists(branch)
        if existing:
            git("fetch", "--no-tags", "origin", f"+refs/heads/{branch}:refs/remotes/origin/{branch}")
            git("switch", "--force-create", branch, f"origin/{branch}")
        else:
            git("switch", "--force-create", branch)
            current.moved_to(release).write()
            git("add", UPSTREAM_FILE)
            git("commit", "--signoff", "-m", f"Follow upstream Crest {release.tag}")
        outcome = merge_release(current, release)
        if self.dry_run:
            print(f"Would push {branch} and open or update its pull request with:\n")
            print(self.body(current, release, outcome, branch))
            return outcome, "(dry run)"
        outcome = push_merge(branch, outcome, pushes_base=not existing)
        generated = self.body(current, release, outcome, branch)
        text = generated if mine is None else kept_around(pull_request_body(mine.number), generated)
        with tempfile.NamedTemporaryFile("w", suffix=".md", dir=os.environ.get("RUNNER_TEMP"), delete=False) as body:
            body.write(text)
        if mine is None:
            url = gh(
                "pr", "create", "--base", BASE_BRANCH, "--head", branch,
                "--title", f"Follow upstream Crest {release.tag}", "--body-file", body.name,
            ).strip()
            number = url.rsplit("/", 1)[-1]
            print(f"Opened {url}")
        else:
            number = str(mine.number)
            gh("pr", "edit", number, "--body-file", body.name)
            print(f"Updated #{number}")
        os.unlink(body.name)
        return outcome, number

    @staticmethod
    def engine_line(changed: dict[str, list[str]]) -> str:
        if not changed:
            return "Upstream changed no input of the Chromium engine's or the content filter's key in this release."
        return (
            "Upstream changed inputs of the prebuilt artifacts in this release: "
            + "; ".join(
                f"the {artifact}'s " + ", ".join(f"`{path}`" for path in paths) for artifact, paths in changed.items()
            )
            + ". Before merging, publish each one whose key moves, for each host it moves on, as AGENTS.md "
            "describes."
        )

    def close(self, pulls: list[PullRequest], stale: Callable[[Release], bool], reason: str) -> None:
        """Close the open pull requests of releases the fork no longer needs, keeping their branches."""
        for pull in pulls:
            if pull.release is None or not stale(pull.release):
                continue
            if self.dry_run:
                print(f"Would close #{pull.number}: {reason}")
                continue
            gh("pr", "close", str(pull.number), "--comment", f"{reason} Its branch stays.")
            print(f"Closed #{pull.number}")

    def body(self, current: Upstream, release: Release, outcome: MergeOutcome, branch: str) -> str:
        changed = self.key_inputs.get(release.tag) if self.key_inputs is not None else None
        if changed is None:
            engine_line = (
                "The workflow didn't list which inputs of the Chromium engine's and the content filter's keys "
                f"this release changes: compare `{current.release.tag}` and `{release.tag}` under "
                + ", ".join(f"`{root}`" for root in BROAD_INPUTS)
                + " before merging, as AGENTS.md describes."
            )
        else:
            engine_line = self.engine_line(changed)
        trigger_line = (
            "Fork CI and the reviews run on this pull request as usual."
            if self.token_starts_workflows
            else "The Fork upstream workflow opened and pushed this pull request with the workflow token, "
            "which starts no workflows: the coordinator closes and reopens it to run Fork CI and the reviews."
        )
        return BODY_START + "\n\n" + "\n\n".join(
            (
                f"Upstream Crest released {current.release_link(release)}. This moves `{UPSTREAM_FILE}` "
                f"from `{current.release.tag}` to `{release.tag}` and merges the release into this branch.",
                outcome.status(current, release, branch),
                engine_line,
                trigger_line,
                "Merge it with a merge commit, never a squash, so the fork keeps upstream's history and "
                "later releases merge without replaying it.",
                f"The Fork upstream workflow owns `{UPSTREAM_FILE}`; Renovate doesn't track it. The workflow "
                "checks upstream's stable releases every day, keeps this one pull request on the newest, and "
                "closes those of older releases. It rewrites only the text between its markers, so what the "
                "coordinator adds above or below them stays.",
            )
        ) + "\n\n" + BODY_END


# MARK: - Key inputs


def report_key_inputs(output: Optional[str]) -> int:
    """List the key inputs upstream's newest stable release changes against upstream.json's.

    This runs the release's key scripts, which are upstream's code, so the workflow runs it in a job
    of its own with a read-only token and no stored credential, and hands the result to `follow`.
    """
    current = Upstream.read()
    releases = stable_releases(current.repository)
    report: dict[str, dict[str, list[str]]] = {}
    if releases and releases[-1] > current.release:
        newest = releases[-1]
        report[newest.tag] = key_inputs_changed(current, current.release, newest)
    text = json.dumps(report, separators=(",", ":"))
    if output:
        with open(output, "a", encoding="utf-8") as stream:
            stream.write(f"changed={text}\n")
    print(text)
    return 0


# MARK: - Pull request merge


def merge_pull_request(number: str, branch: str) -> int:
    """Merge the release a pull request moves upstream.json to into its checked-out branch."""
    upstream = Upstream.read()
    configure_identity()
    outcome = push_merge(branch, merge_release(upstream, upstream.release), pushes_base=False)
    message = outcome.status(upstream, upstream.release, branch)
    if isinstance(outcome, AlreadyHeld):
        print(message)
        return 0
    if not outcome.needs_coordinator:
        message += (
            "\n\nThe coordinator closes and reopens this pull request to run Fork CI and the reviews on the "
            "merge, and merges it with a merge commit, not a squash."
        )
    gh("pr", "comment", number, "--body", message)
    print(message)
    return 1 if outcome.needs_coordinator else 0


# MARK: - Command line


def parse_arguments() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("latest")
    key_inputs = commands.add_parser("key-inputs")
    key_inputs.add_argument("--output", help="the file to append changed=<JSON> to, such as $GITHUB_OUTPUT")
    follow = commands.add_parser("follow")
    follow.add_argument("--dry-run", action="store_true")
    merge = commands.add_parser("merge")
    merge.add_argument("--pull-request", required=True)
    merge.add_argument("--branch", required=True)
    return parser.parse_args()


def main() -> int:
    arguments = parse_arguments()
    try:
        if arguments.command == "latest":
            upstream = Upstream.read()
            print(stable_releases(upstream.repository)[-1].tag)
            return 0
        if arguments.command == "key-inputs":
            return report_key_inputs(arguments.output)
        if arguments.command == "follow":
            starts = os.environ.get("TOKEN_STARTS_WORKFLOWS") == "true"
            reported = os.environ.get("KEY_INPUTS_CHANGED")
            return Follow(arguments.dry_run, starts, json.loads(reported) if reported else None).run()
        return merge_pull_request(arguments.pull_request, arguments.branch)
    except UpstreamError as error:
        print(f"::error::{error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
