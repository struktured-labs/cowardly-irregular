"""Scratch files for the SFX audio tools live in the repo's gitignored tmp/, never /tmp.

Python's tempfile defaults to /tmp, so a scratch call that names no `dir=` lands there. struktured's
standing rule is no /tmp. Before this existed, audit_variant_levels' self-check had left 136 folders
in /tmp, one per run, and three other audio tools decoded their .wav scratch there as well.

`scratch_dir()` is the directory to pass as `dir=`. `without_system_tmp()` points tempfile's default
at a directory that does not exist, so a scratch call that forgot `dir=` raises at once instead of
writing to /tmp. Each tool's self-check runs inside it, which is what keeps the rule from drifting.
"""

import contextlib
import shutil
import tempfile
from pathlib import Path

REPO_TMP = Path(__file__).resolve().parent.parent / "tmp"
_TRIPWIRE = REPO_TMP / "_scratch_named_no_dir_"


def scratch_dir() -> str:
    """The repo's tmp/, created if absent. Pass it as `dir=` to every tempfile call."""
    REPO_TMP.mkdir(exist_ok=True)
    return str(REPO_TMP)


@contextlib.contextmanager
def scratch_file(name: str):
    """A path called `name` in a fresh folder under the repo's tmp/. The folder goes on exit, even on error."""
    d = tempfile.mkdtemp(dir=scratch_dir())
    try:
        yield Path(d) / name
    finally:
        shutil.rmtree(d, ignore_errors=True)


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


def _selftest() -> int:
    """`python3 tools/repo_scratch.py --selftest`: scratch_file lands in tmp/ and leaves nothing behind."""
    import subprocess
    import sys
    ok = True

    def chk(name, cond):
        nonlocal ok
        ok &= bool(cond)
        print(("  ok    " if cond else "  FAIL  ") + name)

    with scratch_file("probe.wav") as p:
        p.write_bytes(b"x")
        chk("a scratch file is made under the repo's tmp/, not /tmp", REPO_TMP in p.parents)
    chk("its folder is gone once the block ends", not p.parent.exists())
    try:
        with scratch_file("probe.wav") as q:
            q.write_bytes(b"x")
            raise RuntimeError("planted")
    except RuntimeError:
        pass
    chk("its folder is gone when the block raises (a failed ffmpeg used to leave the wav)", not q.parent.exists())
    ## A real cue generator, end to end: under the tripwire a scratch call without dir= raises here.
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import gen_scene_cues
    made, real = [], tempfile.mkdtemp
    tempfile.mkdtemp = lambda *a, **k: made.append(real(*a, **k)) or made[-1]
    try:
        with scratch_file("out.ogg") as out:
            with without_system_tmp():
                gen_scene_cues.write("scene_tiny_crown_lands", str(out))
            chk("gen_scene_cues renders a cue through scratch_file", out.stat().st_size > 0)
    finally:
        tempfile.mkdtemp = real
    left = [d for d in made if Path(d).exists()]
    chk("every folder the render made is gone afterwards: %s" % left, made and not left)
    import gen_chiptune_sfx
    made.clear()
    tempfile.mkdtemp = lambda *a, **k: made.append(real(*a, **k)) or made[-1]
    argv = sys.argv
    try:
        with scratch_file("chip.ogg") as out:
            sys.argv = ["gen_chiptune_sfx.py", "advance_flourish_2", str(out)]
            with without_system_tmp():
                gen_chiptune_sfx.main()
            chk("gen_chiptune_sfx renders a cue with no system temp", out.stat().st_size > 0)
    finally:
        sys.argv, tempfile.mkdtemp = argv, real
    left = [d for d in made if Path(d).exists()]
    chk("its scratch folder is gone afterwards: %s" % left, made and not left)
    return 0 if ok else 1


if __name__ == "__main__":
    import sys
    if sys.argv[1:] == ["--selftest"]:
        sys.exit(run_selftest(_selftest))
    print("usage: python3 tools/repo_scratch.py --selftest", file=sys.stderr)
    sys.exit(2)
