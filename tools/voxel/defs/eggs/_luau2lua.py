"""Luau to Lua 5.3, for the motion filmstrips and for running the pure specs here without Lune.

The filmstrip must be posed by the SAME numbers as the game. Rather than keep a Python copy of the motion module (which
would drift), this small parser turns our Luau into plain Lua, and texlua (already on the build machine) runs it.
It covers the Luau we write: type annotations, export type, compound assignment, if-expressions, continue, `for x in t`,
interpolated strings and casts. Parsing a runtime module with --check is also a syntax check.

    python3 _luau2lua.py --check src/Client/World/Eggs/*.luau      syntax only
    python3 _luau2lua.py --test tests/eggs12_*.spec.luau           transpile (with requires) and run under texlua
"""
from __future__ import annotations

import os
import re
import subprocess
import sys
import tempfile

TOK = re.compile(r"""
  (?P<ws>\s+)
 |(?P<com>--\[(?P<ce>=*)\[.*?\](?P=ce)\]|--[^\n]*)
 |(?P<lstr>\[(?P<se>=*)\[.*?\](?P=se)\])
 |(?P<str>"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|`(?:\\.|[^`\\])*`)
 |(?P<num>0[xX][0-9a-fA-F_]+|0[bB][01_]+|(?:\d[\d_]*\.?[\d_]*|\.\d[\d_]*)(?:[eE][+-]?\d+)?)
 |(?P<name>[A-Za-z_]\w*)
 |(?P<op>\.\.\.|\.\.=|//=|\.\.|::|->|==|~=|<=|>=|//|\+=|-=|\*=|/=|%=|\^=|[-+*/%^\#<>=(){}\[\];:,.?|&@])
""", re.X | re.S)
KW = {"and", "break", "do", "else", "elseif", "end", "false", "for", "function", "if", "in", "local", "nil", "not",
      "or", "repeat", "return", "then", "true", "until", "while"}
BIN = {"or": 1, "and": 2, "<": 3, ">": 3, "<=": 3, ">=": 3, "~=": 3, "==": 3, "..": 4, "+": 5, "-": 5, "*": 6, "/": 6,
       "//": 6, "%": 6, "^": 8}
COMPOUND = {"+=", "-=", "*=", "/=", "%=", "^=", "..=", "//="}


class P:
    def __init__(self, src, name="?"):
        self.name = name
        self.t = []
        i, line = 0, 1
        while i < len(src):
            m = TOK.match(src, i)
            if not m:
                raise SyntaxError(f"{name}:{line}: bad character {src[i]!r}")
            k = m.lastgroup if m.lastgroup not in ("ce", "se") else ("com" if m.group("com") else "lstr")
            s = m.group(0)
            if k not in ("ws", "com"):
                self.t.append(("kw" if k == "name" and s in KW else k, s, line))
            line += s.count("\n")
            i = m.end()
        self.t.append(("eof", "", line))
        self.i = 0
        self.loops = []
        self.n = 0

    # -- tokens
    def err(self, what):
        k, s, l = self.t[self.i]
        raise SyntaxError(f"{self.name}:{l}: {what}, got {s!r}")

    def peek(self, o=0):
        return self.t[min(self.i + o, len(self.t) - 1)][1]

    def kind(self, o=0):
        return self.t[min(self.i + o, len(self.t) - 1)][0]

    def at(self, s):
        return self.peek() == s and self.kind() in ("kw", "op")

    def take(self, s=None):
        if s is not None and not self.at(s):
            self.err(f"expected {s!r}")
        v = self.peek()
        self.i += 1
        return v

    def opt(self, s):
        if self.at(s):
            self.i += 1
            return True
        return False

    def ident(self):
        if self.kind() != "name":
            self.err("expected a name")
        return self.take()

    # -- types (parsed and dropped)
    def type_(self):
        self.opt("|")
        self.opt("&")
        self.simple_type()
        while True:
            if self.opt("?"):
                continue
            if self.opt("|") or self.opt("&"):
                self.simple_type()
                continue
            break

    def simple_type(self):
        k = self.kind()
        if k == "str" or self.at("nil") or self.at("true") or self.at("false"):
            self.take()
        elif self.at("{"):
            self.take()
            while not self.at("}"):
                if self.at("["):
                    self.take()
                    self.type_()
                    self.take("]")
                    self.take(":")
                    self.type_()
                elif self.kind() == "name" and self.peek(1) == ":":
                    self.take()
                    self.take()
                    self.type_()
                else:
                    self.type_()
                if not (self.opt(",") or self.opt(";")):
                    break
            self.take("}")
        elif self.at("(") or self.at("<"):
            if self.opt("<"):
                while not self.opt(">"):
                    self.take()
            self.take("(")
            while not self.at(")"):
                if self.opt("..."):
                    self.type_()
                else:
                    if self.kind() == "name" and self.peek(1) == ":":
                        self.take()
                        self.take()
                    self.type_()
                    self.opt("...")
                if not self.opt(","):
                    break
            self.take(")")
            if self.opt("->"):
                self.ret_type()
        elif self.opt("..."):
            self.type_()
        elif k == "name":
            if self.peek() == "typeof" and self.peek(1) == "(":
                self.take()
                self.take()
                self.expr()
                self.take(")")
                return
            self.take()
            while self.opt("."):
                self.ident()
            if self.opt("<"):
                while True:
                    self.type_()
                    if not self.opt(","):
                        break
                self.take(">")
        else:
            self.err("expected a type")

    def ret_type(self):
        self.opt("...")
        self.type_()

    # -- blocks
    def block(self, *stop):
        out = []
        while not (self.kind() == "eof" or (self.kind() == "kw" and self.peek() in stop)):
            line = self.t[self.i][2]
            s = self.stat()
            if s:
                out.append(s)
            while self.opt(";"):
                pass
            if self.i and self.last_ret:
                break
        return "\n".join(out)

    last_ret = False

    def body(self, *stop):
        s = self.block(*stop)
        self.last_ret = False
        return s

    def loop_body(self, *stop):
        self.n += 1
        lab = f"__cont{self.n}"
        self.loops.append([lab, False])
        b = self.body(*stop)
        lab, used = self.loops.pop()
        return f"do {b}\nend ::{lab}::" if used else b

    def stat(self):
        k, s = self.kind(), self.peek()
        if s == "local" and k == "kw":
            self.take()
            if self.opt("function"):
                n = self.ident()
                return f"local function {n}{self.func()}"
            names = [self.bind()]
            while self.opt(","):
                names.append(self.bind())
            if self.opt("="):
                return f"local {', '.join(names)} = {self.exprs()}"
            return f"local {', '.join(names)}"
        if k == "kw":
            if s == "if":
                self.take()
                o = f"if {self.expr()} then\n"
                self.take("then")
                o += self.body("elseif", "else", "end")
                while self.at("elseif"):
                    self.take()
                    o += f"\nelseif {self.expr()} then\n"
                    self.take("then")
                    o += self.body("elseif", "else", "end")
                if self.opt("else"):
                    o += "\nelse\n" + self.body("end")
                self.take("end")
                return o + "\nend"
            if s == "while":
                self.take()
                c = self.expr()
                self.take("do")
                b = self.loop_body("end")
                self.take("end")
                return f"while {c} do\n{b}\nend"
            if s == "repeat":
                self.take()
                b = self.loop_body("until")
                self.take("until")
                return f"repeat\n{b}\nuntil {self.expr()}"
            if s == "do":
                self.take()
                b = self.body("end")
                self.take("end")
                return f"do\n{b}\nend"
            if s == "for":
                self.take()
                names = [self.bind()]
                if self.opt("="):
                    e = self.exprs()
                    self.take("do")
                    b = self.loop_body("end")
                    self.take("end")
                    return f"for {names[0]} = {e} do\n{b}\nend"
                while self.opt(","):
                    names.append(self.bind())
                self.take("in")
                e = self.exprs()
                self.take("do")
                b = self.loop_body("end")
                self.take("end")
                return f"for {', '.join(names)} in __iter({e}) do\n{b}\nend"
            if s == "function":
                self.take()
                n = self.ident()
                while self.at(".") or self.at(":"):
                    n += self.take() + self.ident()
                return f"function {n}{self.func()}"
            if s == "return":
                self.take()
                e = "" if self.kind() == "eof" or self.peek() in ("end", "else", "elseif", "until", ";") else self.exprs()
                self.opt(";")
                self.last_ret = True
                return f"do return {e} end"
            if s == "break":
                self.take()
                return "break"
            self.err("unexpected keyword")
        if k == "name" and s == "continue" and (self.kind(1) != "op" or self.peek(1) == ";"):
            self.take()
            if not self.loops:
                self.err("continue outside a loop")
            self.loops[-1][1] = True
            return f"goto {self.loops[-1][0]}"
        if k == "name" and s in ("type", "export") and self.kind(1) == "name":
            if s == "export":
                self.take()
            self.take()
            self.ident()
            if self.opt("<"):
                while not self.opt(">"):
                    self.take()
            self.take("=")
            self.type_()
            return ""
        # expression statement or assignment
        e, call = self.suffixed()
        if self.at("=") or self.at(","):
            left = [e]
            while self.opt(","):
                left.append(self.suffixed()[0])
            self.take("=")
            return f"{', '.join(left)} = {self.exprs()}"
        if self.kind() == "op" and self.peek() in COMPOUND:
            op = self.take()[:-1]
            return f"{e} = {e} {op} ({self.expr()})"
        if not call:
            self.err("expected a statement")
        return (";" if e.startswith("(") else "") + e

    def bind(self):
        n = self.ident()
        if self.opt(":"):
            self.type_()
        return n

    def func(self):
        if self.opt("<"):
            while not self.opt(">"):
                self.take()
        self.take("(")
        ps = []
        while not self.at(")"):
            if self.opt("..."):
                ps.append("...")
                if self.opt(":"):
                    self.type_()
            else:
                ps.append(self.bind())
            if not self.opt(","):
                break
        self.take(")")
        if self.opt(":"):
            self.ret_type()
        keep, self.loops = self.loops, []
        b = self.body("end")
        self.loops = keep
        self.take("end")
        return f"({', '.join(ps)})\n{b}\nend"

    # -- expressions
    def exprs(self):
        out = [self.expr()]
        while self.opt(","):
            out.append(self.expr())
        return ", ".join(out)

    def expr(self, lim=0):
        k, s = self.kind(), self.peek()
        if k in ("kw", "op") and s in ("not", "-", "#"):
            self.take()
            e = f"({s} {self.expr(7)})"
        else:
            e = self.simple()
        while self.kind() in ("kw", "op") and self.peek() in BIN and BIN[self.peek()] > lim:
            op = self.take()
            r = self.expr(BIN[op] - (1 if op in ("..", "^") else 0))
            e = f"({e} {op} {r})"
        return e

    def simple(self):
        k, s = self.kind(), self.peek()
        if k == "num":
            self.take()
            s = s.replace("_", "")
            e = str(int(s, 2)) if s[:2] in ("0b", "0B") else s
        elif k == "str" and s[0] == "`":
            self.take()
            e = self.interp(s)
        elif k in ("str", "lstr"):
            self.take()
            e = s
        elif k == "kw" and s in ("nil", "true", "false"):
            e = self.take()
        elif self.at("..."):
            e = self.take()
        elif self.at("{"):
            e = self.table()
        elif self.at("function"):
            self.take()
            e = "function" + self.func()
        elif self.at("if"):
            self.take()
            e = self.if_expr()
        else:
            e = self.suffixed()[0]
        while self.opt("::"):
            self.type_()
        return e

    def if_expr(self):
        # a closure keeps falsy branches right (`a and b or c` would not)
        c = self.expr()
        self.take("then")
        a = self.expr()
        if self.opt("elseif"):
            b = self.if_expr()
        else:
            self.take("else")
            b = self.expr()
        return f"(function() if {c} then return {a} else return {b} end end)()"

    def interp(self, s):
        out, i, lit = [], 1, ""
        while i < len(s) - 1:
            if s[i] == "\\":
                lit += s[i:i + 2]
                i += 2
            elif s[i] == "{":
                j = s.index("}", i)
                out.append('"' + lit.replace('"', '\\"') + '"')
                sub = P(s[i + 1:j], self.name)
                out.append(f"tostring({sub.expr()})")
                lit, i = "", j + 1
            else:
                lit += s[i]
                i += 1
        out.append('"' + lit.replace('"', '\\"') + '"')
        return "(" + " .. ".join(out) + ")"

    def table(self):
        self.take("{")
        out = []
        while not self.at("}"):
            if self.at("["):
                self.take()
                key = self.expr()
                self.take("]")
                self.take("=")
                out.append(f"[{key}] = {self.expr()}")
            elif self.kind() == "name" and self.peek(1) == "=":
                n = self.take()
                self.take()
                out.append(f"{n} = {self.expr()}")
            else:
                out.append(self.expr())
            if not (self.opt(",") or self.opt(";")):
                break
        self.take("}")
        return "{" + ", ".join(out) + "}"

    def suffixed(self):
        if self.at("("):
            self.take()
            e = f"({self.expr()})"
            self.take(")")
        elif self.kind() == "name":
            e = self.take()
        else:
            self.err("expected an expression")
        call = False
        while True:
            if self.at("."):
                self.take()
                e += "." + self.ident()
                call = False
            elif self.at("["):
                self.take()
                e += f"[{self.expr()}]"
                self.take("]")
                call = False
            elif self.at(":") and self.kind(1) == "name" and (self.peek(2) == "(" or self.kind(2) == "str" or self.peek(2) == "{"):
                self.take()
                e += ":" + self.ident()
                e += self.args()
                call = True
            elif self.at("(") or self.at("{") or (self.kind() in ("str", "lstr")):
                e += self.args()
                call = True
            else:
                return e, call

    def args(self):
        if self.at("("):
            self.take()
            a = "" if self.at(")") else self.exprs()
            self.take(")")
            return f"({a})"
        if self.at("{"):
            return f"({self.table()})"
        return f"({self.take()})"


PRELUDE = r"""
local __mods, __cache = {}, {}
local function __iter(a, b, c)
  if type(a) == "table" then
    local mt = getmetatable(a)
    if mt and mt.__iter then return mt.__iter(a) end
    -- Luau walks the array part in order first; pairs() in Lua 5.3 does too for a plain array
    return next, a, nil
  end
  return a, b, c
end
unpack = table.unpack
loadstring = load
function math.clamp(v, a, b) return v < a and a or (v > b and b or v) end
function math.sign(v) return v > 0 and 1 or (v < 0 and -1 or 0) end
function math.round(v) return v >= 0 and math.floor(v + 0.5) or math.ceil(v - 0.5) end
function math.pow(a, b) return a ^ b end
math.atan2 = math.atan
math.log10 = math.log10 or function(x) return math.log(x, 10) end
function table.clone(t) local o = {} for k, v in pairs(t) do o[k] = v end return setmetatable(o, getmetatable(t)) end
function table.find(t, v, i) for k = i or 1, #t do if t[k] == v then return k end end return nil end
function table.clear(t) for k in pairs(t) do t[k] = nil end end
function table.create(n, v) local o = {} if v ~= nil then for i = 1, n do o[i] = v end end return o end
function table.freeze(t) return t end
function table.isfrozen() return false end
function string.split(s, sep) local o, i = {}, 1 while true do local a, b = string.find(s, sep, i, true) if not a then o[#o+1] = string.sub(s, i) return o end o[#o+1] = string.sub(s, i, a - 1) i = b + 1 end end
bit32 = bit32 or { band = function(a, b) return a & b end, bor = function(a, b) return a | b end, bxor = function(a, b) return a ~ b end, rshift = function(a, n) return a >> n end, lshift = function(a, n) return (a << n) & 0xFFFFFFFF end, extract = function(v, f, w) return (v >> f) & ((1 << (w or 1)) - 1) end }
typeof = type
warn = print
os.clock = os.clock
-- Luau has one number type: "3", never "3.0"
do local ts = tostring
  function tostring(v) if math.type(v) == "float" and v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end return ts(v) end
  local fmt = string.format
  function string.format(f, ...) local a = table.pack(...) local i = 0
    for spec in string.gmatch(string.gsub(f, "%%%%", ""), "%%[-+ #0-9.]*(%a)") do i = i + 1
      if (spec == "d" or spec == "x" or spec == "X") and math.type(a[i]) == "float" then a[i] = math.floor(a[i]) end
      if spec == "s" then a[i] = tostring(a[i]) end end
    return fmt(f, table.unpack(a, 1, a.n)) end
end
local function __req(k) if __cache[k] == nil then local f = __mods[k] if not f then error("no module " .. tostring(k)) end __cache[k] = f() end return __cache[k] end
local __fs = { readFile = function(p) local f = assert(io.open(p, "rb")) local s = f:read("a") f:close() return s end,
  readDir = function(p) local o = {} for f in lfs.dir(p) do if f ~= "." and f ~= ".." then o[#o + 1] = f end end table.sort(o) return o end,
  isDir = function(p) return lfs.attributes(p, "mode") == "directory" end,
  isFile = function(p) local f = io.open(p, "rb") if f then f:close() return true end return false end }
local function __json(s)
  local i = 1
  local val
  local function ws() i = string.find(s, "[^ \n\r\t]", i) or #s + 1 end
  local function str()
    local o, j = {}, i + 1
    while true do
      local k = string.find(s, '["\\]', j)
      o[#o + 1] = string.sub(s, j, k - 1)
      if string.sub(s, k, k) == '"' then i = k + 1 return table.concat(o) end
      local e = string.sub(s, k + 1, k + 1)
      if e == "u" then o[#o + 1] = utf8.char(tonumber(string.sub(s, k + 2, k + 5), 16)) j = k + 6
      else o[#o + 1] = ({ n = "\n", t = "\t", r = "\r", b = "\b", f = "\f" })[e] or e j = k + 2 end
    end
  end
  val = function()
    ws()
    local c = string.sub(s, i, i)
    if c == '"' then return str() end
    if c == "{" or c == "[" then
      local o, n, close = {}, 0, c == "{" and "}" or "]"
      i = i + 1 ws()
      if string.sub(s, i, i) == close then i = i + 1 return o end
      while true do
        if c == "{" then ws() local k = str() ws() i = i + 1 o[k] = val() else n = n + 1 o[n] = val() end
        ws()
        local d = string.sub(s, i, i) i = i + 1
        if d == close then return o end
      end
    end
    if string.sub(s, i, i + 3) == "true" then i = i + 4 return true end
    if string.sub(s, i, i + 4) == "false" then i = i + 5 return false end
    if string.sub(s, i, i + 3) == "null" then i = i + 4 return nil end
    local a, b = string.find(s, "^-?[0-9.eE+-]+", i)
    i = b + 1
    return tonumber(string.sub(s, a, b))
  end
  return val()
end
local __serde = { decode = function(kind, s) assert(kind == "json") return __json(s) end }
"""


def transpile(src, name="?"):
    if src.startswith("\ufeff"):
        src = src[1:]
    p = P(src, name)
    out = p.body()
    if p.kind() != "eof":
        p.err("unexpected")
    return out


def bundle(entry):
    """The entry module and everything it requires by path, as one Lua program."""
    mods, order = {}, []

    def add(path):
        path = os.path.normpath(path)
        if path in mods:
            return
        src = open(path).read()
        mods[path] = None
        base = os.path.dirname(path)

        def rep(m):
            r = m.group("r")
            if r == "@lune/fs":
                return "__fs"
            if r == "@lune/serde":
                return "__serde"
            full = os.path.normpath(os.path.join(base, r))
            for c in (full + ".luau", os.path.join(full, "init.luau"), full + ".lua"):
                if os.path.exists(c):
                    add(c)
                    return f'__req("{os.path.normpath(c)}")'
            return f'__req("{r}")'
        lua = transpile(src, path)
        mods[path] = re.sub(r'\brequire\((\()?"(?P<r>[^"]+)"(?(1)\))\)', rep, lua)
        order.append(path)
    add(entry)
    out = [PRELUDE]
    for p in order:
        out.append(f'__mods["{p}"] = function()\n{mods[p]}\nend')
    return "\n".join(out), os.path.normpath(entry)


def run(entry, tail):
    code, key = bundle(entry)
    with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False) as f:
        f.write(code + f'\nlocal M = __req("{key}")\n' + tail)
    r = subprocess.run(["texlua", f.name], capture_output=True, text=True)
    if r.returncode or r.stderr:
        sys.stderr.write((r.stderr or r.stdout)[-3000:] + f"\n(lua kept at {f.name})\n")
    else:
        os.unlink(f.name)
    return r


if __name__ == "__main__":
    mode, files = sys.argv[1], sys.argv[2:]
    bad = 0
    for f in files:
        try:
            if mode == "--check":
                transpile(open(f).read(), f)
                print("ok   ", f)
            else:
                r = run(f, 'print(string.format("%d passed, %d failed", M.passed, M.failed)) for _, x in ipairs(M.failures) do print("  FAIL " .. x) end')
                print(f, r.stdout.strip())
                bad += ("0 failed" not in r.stdout)
        except SyntaxError as e:
            bad += 1
            print("ERROR", e)
    sys.exit(1 if bad else 0)
