"""Scratch files for the SFX audio tools live in the repo's gitignored tmp/, never /tmp.

Python's tempfile defaults to /tmp, so a scratch call that names no `dir=` lands there. struktured's
standing rule is no /tmp. Before this existed, audit_variant_levels' self-check had left 136 folders
in /tmp, one per run, and three other audio tools decoded their .wav scratch there as well.

`scratch_dir()` is the directory to pass as `dir=`. `without_system_tmp()` points tempfile's default
at a directory that does not exist, so a scratch call that forgot `dir=` raises at once instead of
writing to /tmp. Each tool's self-check runs inside it, which is what keeps the rule from drifting.
"""

import contextlib
import tempfile
from pathlib import Path

REPO_TMP = Path(__file__).resolve().parent.parent / "tmp"
_TRIPWIRE = REPO_TMP / "_scratch_named_no_dir_"


def scratch_dir() -> str:
    """The repo's tmp/, created if absent. Pass it as `dir=` to every tempfile call."""
    REPO_TMP.mkdir(exist_ok=True)
    return str(REPO_TMP)


@contextlib.contextmanager
def without_system_tmp():
    """Inside this block a tempfile call without `dir=` raises FileNotFoundError naming the tripwire."""
    old = tempfile.tempdir
    tempfile.tempdir = str(_TRIPWIRE)
    try:
        yield
    finally:
        tempfile.tempdir = old


def run_selftest(body) -> int:
    """Run a tool's self-check with the tripwire armed, and name a scratch file that went to /tmp."""
    try:
        with without_system_tmp():
            return body()
    except FileNotFoundError as e:
        if _TRIPWIRE.name not in str(e):
            raise
        print("  FAIL  a scratch file was made with no dir=, so outside the self-check it lands in "
              "/tmp, not the repo's tmp/: %s" % e)
        return 1
