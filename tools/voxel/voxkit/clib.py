"""Compile and load the small C helpers in voxkit/csrc once per machine (cached by source size and mtime)."""
from __future__ import annotations

import ctypes
import os
import subprocess
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
_cache: dict[str, object] = {}


def load(name: str):
    """ctypes CDLL for csrc/<name>.c, or None if there is no C compiler (callers fall back to numpy)."""
    if name in _cache:
        return _cache[name]
    src = os.path.join(HERE, "csrc", f"{name}.c")
    cache = os.environ.get("VOXKIT_CACHE", os.path.join(tempfile.gettempdir(), "voxkit"))
    os.makedirs(cache, exist_ok=True)
    so = os.path.join(cache, f"{name}_{int(os.path.getmtime(src))}_{os.path.getsize(src)}.so")
    lib = None
    try:
        if not os.path.exists(so):
            tmp = so + f".{os.getpid()}.tmp"
            subprocess.check_call(["gcc", "-O2", "-shared", "-fPIC", "-o", tmp, src, "-lm"],
                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            os.replace(tmp, so)
        lib = ctypes.CDLL(so)
    except Exception:
        lib = None
    _cache[name] = lib
    return lib
