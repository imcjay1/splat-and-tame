#!/usr/bin/env bash
# Static analysis for src/ with luau-lsp (Roblox types) and a Rojo sourcemap. Fails only on real runtime errors.
#
#   tools/analyze.sh          analyse; exit 1 if a real error is found (not counting tools/analyze.baseline)
#   tools/analyze.sh --all    also print every unique diagnostic (strict-mode noise included)
#
# Tools are pinned and downloaded on first use into tools/.cache/analyze/ (git-ignored), from the official GitHub
# releases only. None of these releases publishes a checksum file, so the SHA-256 of each asset is pinned here and
# checked after every download; a mismatch stops the script. Bump a version = update its hash too.
#
# "Real" (fails the run): syntax errors, unknown globals, requires that do not resolve, unknown keys on Roblox
# instances and on module or library tables (typos, wrong method names), argument count mismatches, writes to
# built-in globals, and a client or shared module that reaches for a server-only container. Everything else
# luau-lsp reports in strict mode (optional-nil, union and cast noise) is counted but does not fail the run.
# A false positive that cannot be fixed in code goes in tools/analyze.baseline as "<path>: <message>".
set -euo pipefail

LUAU_LSP_VERSION="1.70.1"
ROJO_VERSION="7.7.1"
DEFS_FILE="globalTypes.None.d.luau" # game scripts run at security level None

SHA_LUAU_LSP_LINUX_X64="1a2ea1ae4f98f8946cefd970a4b54853e11ab4775e6932faa7f60cf920346567"
SHA_LUAU_LSP_MACOS="7d3936e8dec6dc77547abd061d2e950da392562a5f94858b880f23dba50d84cd"
SHA_ROJO_LINUX_X64="00feb4fa0829a1dd72b49df2639da519a352bfe13cadcd83969e2ba2bb5693c4"
SHA_ROJO_MACOS_ARM64="a702659940f6ca061a62df34aa0002ff024aa264efb859007ba890e9524753a4"
SHA_ROJO_MACOS_X64="e69796edea5a0f28d5092e78b901024762b495238fce93c7015289926a9762a2"
SHA_DEFS="9ad75109b8dc9197f6d1726208bfa0b12de47c3a43672a4fa43227f0cec609ee"

SHOW_ALL=0
for arg in "$@"; do
	case "$arg" in
		--all) SHOW_ALL=1 ;;
		-h | --help) sed -n '2,15p' "$0"; exit 0 ;;
		*) echo "analyze: unknown option $arg" >&2; exit 2 ;;
	esac
done

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CACHE="$REPO/tools/.cache/analyze"
mkdir -p "$CACHE"

sha256() {
	if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# fetch <url> <expected sha256> <dest file>
fetch() {
	local url="$1" want="$2" dest="$3" tmp
	tmp="$(mktemp "$CACHE/dl.XXXXXX")"
	echo "analyze: downloading $url" >&2
	curl -fsSL --retry 2 -o "$tmp" "$url"
	local got
	got="$(sha256 "$tmp")"
	if [ "$got" != "$want" ]; then
		rm -f "$tmp"
		echo "analyze: checksum mismatch for $url (got $got, want $want)" >&2
		exit 3
	fi
	mv "$tmp" "$dest"
}

# install <name> <url> <sha> <binary name>: unzips into its own directory; prints the binary path
install_zip() {
	local name="$1" url="$2" want="$3" bin="$4"
	local dir="$CACHE/$name"
	if [ ! -x "$dir/$bin" ]; then
		rm -rf "$dir"
		mkdir -p "$dir"
		fetch "$url" "$want" "$dir/asset.zip"
		unzip -q -o "$dir/asset.zip" -d "$dir"
		rm -f "$dir/asset.zip"
		chmod +x "$dir/$bin"
	fi
	echo "$dir/$bin"
}

OS="$(uname -s)"
ARCH="$(uname -m)"
case "$OS/$ARCH" in
	Linux/x86_64)
		LSP_ASSET="luau-lsp-linux-x86_64.zip"; LSP_SHA="$SHA_LUAU_LSP_LINUX_X64"
		ROJO_ASSET="rojo-$ROJO_VERSION-linux-x86_64.zip"; ROJO_SHA="$SHA_ROJO_LINUX_X64" ;;
	Darwin/arm64)
		LSP_ASSET="luau-lsp-macos.zip"; LSP_SHA="$SHA_LUAU_LSP_MACOS"
		ROJO_ASSET="rojo-$ROJO_VERSION-macos-aarch64.zip"; ROJO_SHA="$SHA_ROJO_MACOS_ARM64" ;;
	Darwin/x86_64)
		LSP_ASSET="luau-lsp-macos.zip"; LSP_SHA="$SHA_LUAU_LSP_MACOS"
		ROJO_ASSET="rojo-$ROJO_VERSION-macos-x86_64.zip"; ROJO_SHA="$SHA_ROJO_MACOS_X64" ;;
	*)
		echo "analyze: no pinned download for $OS/$ARCH; set LUAU_LSP and ROJO to installed binaries" >&2
		LSP_ASSET=""; ROJO_ASSET="" ;;
esac

LUAU_LSP="${LUAU_LSP:-}"
ROJO="${ROJO:-}"
if [ -z "$LUAU_LSP" ]; then
	[ -n "$LSP_ASSET" ] || exit 2
	LUAU_LSP="$(install_zip "luau-lsp-$LUAU_LSP_VERSION" "https://github.com/JohnnyMorganz/luau-lsp/releases/download/$LUAU_LSP_VERSION/$LSP_ASSET" "$LSP_SHA" luau-lsp)"
fi
if [ -z "$ROJO" ]; then
	[ -n "$ROJO_ASSET" ] || exit 2
	ROJO="$(install_zip "rojo-$ROJO_VERSION" "https://github.com/rojo-rbx/rojo/releases/download/v$ROJO_VERSION/$ROJO_ASSET" "$ROJO_SHA" rojo)"
fi
DEFS="$CACHE/defs-$LUAU_LSP_VERSION/$DEFS_FILE"
if [ ! -f "$DEFS" ]; then
	mkdir -p "$(dirname "$DEFS")"
	fetch "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/$LUAU_LSP_VERSION/scripts/$DEFS_FILE" "$SHA_DEFS" "$DEFS"
fi

# Sourcemap from default.project.json. Paths that are not in git (the licensed creature pack) become empty Folders
# so `rojo sourcemap` does not stop on them; file paths are rewritten relative to the repo root for luau-lsp.
PROJECT="$CACHE/analyze.project.json"
SOURCEMAP="$CACHE/sourcemap.json"
python3 -I - "$REPO" "$CACHE" "$PROJECT" <<'PY'
import json, os, sys
repo, cache, out = sys.argv[1], sys.argv[2], sys.argv[3]
proj = json.load(open(os.path.join(repo, "default.project.json")))
def walk(node):
    for key, child in list(node.items()):
        if key.startswith("$") or not isinstance(child, dict):
            continue
        if "$path" in child:
            full = os.path.join(repo, child["$path"])
            if not os.path.exists(full):
                node[key] = {"$className": "Folder"}
                continue
            child["$path"] = os.path.relpath(full, cache)
        walk(child)
walk(proj["tree"])
proj["globIgnorePaths"] = [os.path.relpath(os.path.join(repo, g), cache) for g in proj.get("globIgnorePaths", [])]
json.dump(proj, open(out, "w"), indent=1)
PY
"$ROJO" sourcemap "$PROJECT" --output "$SOURCEMAP" >/dev/null
python3 -I - "$REPO" "$CACHE" "$SOURCEMAP" <<'PY'
import json, os, sys
repo, cache, path = sys.argv[1], sys.argv[2], sys.argv[3]
sm = json.load(open(path))
def fix(node):
    node["filePaths"] = [os.path.relpath(os.path.normpath(os.path.join(cache, p)), repo) for p in node.get("filePaths", [])]
    for c in node.get("children", []):
        fix(c)
fix(sm)
json.dump(sm, open(path, "w"))
PY

RAW="$CACHE/analyze.raw.txt"
set +e
(cd "$REPO" && "$LUAU_LSP" analyze --platform=roblox --sourcemap="$SOURCEMAP" --definitions=@roblox="$DEFS" --formatter=plain src) >"$RAW" 2>&1
LSP_STATUS=$?
set -e

python3 -I - "$REPO" "$RAW" "$LSP_STATUS" "$SHOW_ALL" <<'PY'
import os, re, sys
repo, raw_path, lsp_status, show_all = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4] == "1"

# One diagnostic per "<file>[ [game/...]]:<line>:<cols>: (<code>) <Kind>: <message>" line; indented lines continue it.
head = re.compile(r"^(?P<file>[^\s\[][^\[]*?\.luau)(?: \[[^\]]*\])?:(?P<line>\d+):(?P<cols>[\d-]+): \((?P<code>\w+)\) (?P<kind>\w+): (?P<msg>.*)$")
diags, cur = [], None
for line in open(raw_path, errors="replace").read().splitlines():
    m = head.match(line)
    if m:
        f = os.path.relpath(os.path.abspath(os.path.join(repo, m["file"])), repo)
        cur = {"file": f, "line": int(m["line"]), "kind": m["kind"], "msg": m["msg"]}
        diags.append(cur)
    elif cur is not None and line.strip() and not line.startswith("["):
        cur["msg"] += " " + line.strip()  # "but got", "caused by:" and indented type lines
    else:
        cur = None

if lsp_status not in (0, 1) and not diags:
    sys.exit("analyze: luau-lsp failed (exit %d), see %s" % (lsp_status, raw_path))

unique = {}
for d in diags:
    unique.setdefault((d["file"], d["line"], d["kind"], d["msg"]), d)
unique = list(unique.values())

REAL = [
    lambda d: d["kind"] == "SyntaxError",
    lambda d: d["kind"] == "BuiltinGlobalWrite",
    lambda d: d["kind"] == "TypeError" and d["msg"].startswith("Unknown global"),
    lambda d: d["kind"] == "TypeError" and d["msg"].startswith("Unknown require") and "unsupported path" not in d["msg"],
    lambda d: d["kind"] == "TypeError" and re.match(r"Key '[^']+' not found in (external type|table|class)", d["msg"]) is not None,
    lambda d: d["kind"] == "TypeError" and d["msg"].startswith("Argument count mismatch"),
]

# Side check: client and shared code never reaches for a server-only container (it is not replicated).
SERVER_ONLY = re.compile(r'GetService\(\s*"(ServerScriptService|ServerStorage)"\s*\)|\bgame\.(ServerScriptService|ServerStorage)\b')
side = []
for top in ("src/Client", "src/Shared"):
    for dp, _, fs in os.walk(os.path.join(repo, top)):
        for fn in fs:
            if not fn.endswith(".luau"):
                continue
            p = os.path.join(dp, fn)
            src = open(p, errors="replace").read()
            src = re.sub(r"--\[(=*)\[.*?\]\1\]", lambda m: "\n" * m.group(0).count("\n"), src, flags=re.S)
            for i, l in enumerate(src.splitlines(), 1):
                code = l.split("--", 1)[0]
                if SERVER_ONLY.search(code):
                    side.append({"file": os.path.relpath(p, repo), "line": i, "kind": "SideError", "msg": "server-only container used on the client side: " + code.strip()})

base_path = os.path.join(repo, "tools", "analyze.baseline")
baseline = set()
if os.path.exists(base_path):
    for l in open(base_path):
        l = l.strip()
        if l and not l.startswith("#"):
            baseline.add(l)

real, baselined = [], []
for d in unique + side:
    if d["kind"] == "SideError" or any(rule(d) for rule in REAL):
        key = "%s: %s" % (d["file"], d["msg"])
        (baselined if key in baseline else real).append(d)

lints = [d for d in unique if d["kind"] != "TypeError" and d["kind"] != "SyntaxError"]
if show_all:
    for d in sorted(unique, key=lambda d: (d["file"], d["line"])):
        print("%s:%d: %s: %s" % (d["file"], d["line"], d["kind"], d["msg"]))
    print()
print("analyze: %d raw diagnostics, %d unique (%d type, %d lint), %d real, %d baselined" % (
    len(diags), len(unique), len(unique) - len(lints), len(lints), len(real), len(baselined)))
for d in sorted(real, key=lambda d: (d["file"], d["line"])):
    print("REAL %s:%d: %s: %s" % (d["file"], d["line"], d["kind"], d["msg"]))
sys.exit(1 if real else 0)
PY
