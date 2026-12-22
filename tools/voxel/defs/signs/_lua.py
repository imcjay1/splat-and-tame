"""A small Luau reader and runner for the PURE modules (no Roblox): enough to pose a sign from the very numbers the
game uses (SignSpec, SignMotion) and to syntax-check a file. Not a Luau implementation: no patterns beyond plain finds,
no coroutines, no metatables. Used by the filmstrips (_film.py); never by the build."""
from __future__ import annotations

import math
import re

TOK = re.compile(r"""(?P<ws>\s+|--\[\[.*?\]\]|--[^\n]*)|(?P<num>0[xX][0-9a-fA-F_]+|\d[\d_]*\.?\d*(?:[eE][+-]?\d+)?|\.\d+(?:[eE][+-]?\d+)?)
|(?P<str>"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|`(?:\\.|[^`\\])*`)|(?P<name>[A-Za-z_]\w*)
|(?P<op>\.\.\.|\.\.=|//=|::|->|==|~=|<=|>=|//|\.\.|\+=|-=|\*=|/=|%=|\^=|[-+*/%^\#<>=(){}\[\];:,.?|&@])""", re.S | re.X)
KW = set("and break do else elseif end false for function if in local nil not or repeat return then true until while".split())


class LuaError(Exception):
    pass


def lex(src):
    out, i, line = [], 0, 1
    while i < len(src):
        m = TOK.match(src, i)
        if not m:
            raise LuaError(f"line {line}: bad character {src[i]!r}")
        k = m.lastgroup
        if k != "ws":
            out.append((("kw" if k == "name" and m.group() in KW else k), m.group(), line))
        line += m.group().count("\n")
        i = m.end()
    out.append(("eof", "", line))
    return out


class Table:
    __slots__ = ("h",)

    def __init__(self, h=None):
        self.h = h if h is not None else {}

    def get(self, k):
        if type(k) is float and k.is_integer():
            k = int(k)
        return self.h.get(k)

    def set(self, k, v):
        if type(k) is float and k.is_integer():
            k = int(k)
        if v is None:
            self.h.pop(k, None)
        else:
            self.h[k] = v

    def len(self):
        n = 0
        while (n + 1) in self.h:
            n += 1
        return n


class Break(Exception):
    pass


class Continue(Exception):
    pass


class Return(Exception):
    def __init__(self, v):
        self.v = v


class Env:
    __slots__ = ("v", "p")

    def __init__(self, p=None):
        self.v, self.p = {}, p

    def find(self, n):
        e = self
        while e is not None:
            if n in e.v:
                return e
            e = e.p
        return None


def truthy(v):
    return v is not None and v is not False


def tostr(v):
    if v is None:
        return "nil"
    if v is True or v is False:
        return "true" if v else "false"
    if isinstance(v, float):
        return str(int(v)) if v.is_integer() and abs(v) < 1e15 else repr(v)
    return str(v)


BIN = {"or": 1, "and": 2, "<": 3, ">": 3, "<=": 3, ">=": 3, "~=": 3, "==": 3, "..": 4, "+": 5, "-": 5, "*": 6, "/": 6,
       "//": 6, "%": 6, "^": 8}


class Parser:
    def __init__(self, src, name="?"):
        self.t, self.i, self.name = lex(src), 0, name

    # ---- helpers
    def pk(self, n=0):
        return self.t[self.i + n]

    def at(self, v):
        k, s, _ = self.t[self.i]
        return s == v and k in ("kw", "op")

    def ok(self, v):
        if self.at(v):
            self.i += 1
            return True
        return False

    def need(self, v):
        if not self.ok(v):
            self.err(f"expected {v!r}, got {self.pk()[1]!r}")

    def err(self, m):
        raise LuaError(f"{self.name}:{self.pk()[2]}: {m}")

    def ident(self):
        k, s, _ = self.pk()
        if k != "name":
            self.err(f"expected a name, got {s!r}")
        self.i += 1
        return s

    # ---- types (skipped)
    def type_(self):
        self.ok("|"); self.ok("&")
        self.type1()
        while True:
            if self.ok("?"):
                continue
            if self.ok("|") or self.ok("&"):
                self.type1()
                continue
            break

    def type1(self):
        k, s, _ = self.pk()
        if k == "str" or s in ("nil", "true", "false"):
            self.i += 1
        elif s == "{":
            self.i += 1
            while not self.at("}"):
                if self.ok("["):
                    self.type_(); self.need("]"); self.need(":"); self.type_()
                elif self.pk()[0] == "name" and self.pk(1)[1] == ":":
                    self.i += 2; self.type_()
                else:
                    self.type_()
                if not (self.ok(",") or self.ok(";")):
                    break
            self.need("}")
        elif s == "(":
            self.typepack()
            if self.ok("->"):
                self.rettype()
        elif s == "...":
            self.i += 1; self.type_()
        elif k == "name":
            self.i += 1
            if s == "typeof" and self.ok("("):
                self.expr(); self.need(")")
                return
            while self.ok("."):
                self.ident()
            if self.at("<"):
                self.i += 1
                while not self.at(">"):
                    self.type_()
                    if not self.ok(","):
                        break
                self.need(">")
            if self.at("..."):
                self.i += 1
        else:
            self.err(f"bad type at {s!r}")

    def typepack(self):
        self.need("(")
        while not self.at(")"):
            if self.pk()[0] == "name" and self.pk(1)[1] == ":":
                self.i += 2
            self.type_()
            if not self.ok(","):
                break
        self.need(")")

    def rettype(self):
        if self.at("("):
            self.typepack()
            if self.ok("->"):
                self.rettype()
            while self.ok("?"):
                pass
            if self.ok("|"):
                self.type_()
        else:
            self.type_()

    # ---- statements
    def block(self, *ends):
        out = []
        while not (self.pk()[0] == "eof" or any(self.at(e) for e in ends)):
            s = self.stat()
            if s:
                out.append(s)
        return out

    def chunk(self):
        b = self.block()
        if self.pk()[0] != "eof":
            self.err("unexpected " + self.pk()[1])
        return b

    def func(self):
        if self.at("<"):
            while not self.ok(">"):
                self.i += 1
        self.need("(")
        ps, va = [], False
        while not self.at(")"):
            if self.ok("..."):
                va = True
            else:
                ps.append(self.ident())
            if self.ok(":"):
                self.type_()
            if not self.ok(","):
                break
        self.need(")")
        if self.ok(":"):
            self.rettype()
        b = self.block("end")
        self.need("end")
        return ("func", ps, va, b)

    def stat(self):
        k, s, line = self.pk()
        if self.ok(";"):
            return None
        if k == "name" and s in ("type", "export") and self.pk(1)[0] == "name":
            if s == "export":
                self.i += 1
            self.i += 1
            self.ident()
            if self.at("<"):
                while not self.ok(">"):
                    self.i += 1
            self.need("="); self.type_()
            return None
        if k == "name" and s == "continue" and self.pk(1)[1] in ("end", "elseif", "else", ";") or (k == "name" and s == "continue" and self.pk(1)[2] > line):
            self.i += 1
            return ("continue",)
        if k == "kw":
            if self.ok("local"):
                if self.ok("function"):
                    n = self.ident()
                    return ("localf", n, self.func())
                ns = []
                while True:
                    ns.append(self.ident())
                    if self.ok(":"):
                        self.type_()
                    if not self.ok(","):
                        break
                es = self.exprs() if self.ok("=") else []
                return ("local", ns, es)
            if self.ok("function"):
                tgt = ("name", self.ident())
                me = False
                while self.at(".") or self.at(":"):
                    me = self.at(":")
                    self.i += 1
                    tgt = ("idx", tgt, ("k", self.ident()))
                f = self.func()
                if me:
                    f = ("func", ["self"] + f[1], f[2], f[3])
                return ("assign", [tgt], [f])
            if self.ok("if"):
                cl = [(self.expr(), (self.need("then"), self.block("elseif", "else", "end"))[1])]
                el = None
                while True:
                    if self.ok("elseif"):
                        c = self.expr(); self.need("then")
                        cl.append((c, self.block("elseif", "else", "end")))
                    elif self.ok("else"):
                        el = self.block("end")
                    else:
                        self.need("end")
                        return ("if", cl, el)
            if self.ok("while"):
                c = self.expr(); self.need("do"); b = self.block("end"); self.need("end")
                return ("while", c, b)
            if self.ok("repeat"):
                b = self.block("until"); self.need("until")
                return ("repeat", b, self.expr())
            if self.ok("do"):
                b = self.block("end"); self.need("end")
                return ("do", b)
            if self.ok("for"):
                ns = [self.ident()]
                if self.ok(":"):
                    self.type_()
                if self.ok("="):
                    a = self.exprs(); self.need("do"); b = self.block("end"); self.need("end")
                    return ("fornum", ns[0], a, b)
                while self.ok(","):
                    ns.append(self.ident())
                    if self.ok(":"):
                        self.type_()
                self.need("in")
                es = self.exprs(); self.need("do"); b = self.block("end"); self.need("end")
                return ("forin", ns, es, b)
            if self.ok("return"):
                if self.pk()[0] == "eof" or self.at("end") or self.at("else") or self.at("elseif") or self.at("until") or self.at(";"):
                    self.ok(";")
                    return ("return", [])
                r = ("return", self.exprs()); self.ok(";")
                return r
            if self.ok("break"):
                return ("break",)
            self.err(f"unexpected {s!r}")
        e = self.suffixed()
        for op in ("+=", "-=", "*=", "/=", "//=", "%=", "^=", "..="):
            if self.ok(op):
                return ("assign", [e], [("bin", op[:-1], e, self.expr())])
        if self.at("=") or self.at(","):
            ts = [e]
            while self.ok(","):
                ts.append(self.suffixed())
            self.need("=")
            return ("assign", ts, self.exprs())
        if e[0] not in ("call", "meth"):
            self.err("statement is not a call or an assignment")
        return ("expr", e)

    def exprs(self):
        out = [self.expr()]
        while self.ok(","):
            out.append(self.expr())
        return out

    def expr(self, lim=0):
        k, s, _ = self.pk()
        if s in ("not", "-", "#") and k in ("kw", "op"):
            self.i += 1
            left = ("un", s, self.expr(7))
        else:
            left = self.simple()
        while True:
            if self.ok("::"):
                self.type_()
                continue
            k, op, _ = self.pk()
            if k not in ("kw", "op") or op not in BIN or BIN[op] <= lim:
                return left
            self.i += 1
            p = BIN[op]
            left = ("bin", op, left, self.expr(p - 1 if op in ("^", "..") else p))

    def simple(self):
        k, s, _ = self.pk()
        if k == "num":
            self.i += 1
            s = s.replace("_", "")
            v = int(s, 16) if s[:2].lower() == "0x" else float(s)
            return ("k", v)
        if k == "str":
            self.i += 1
            return ("k", bytes(s[1:-1], "utf8").decode("unicode_escape") if "\\" in s else s[1:-1])
        if k == "kw":
            if s in ("nil", "true", "false"):
                self.i += 1
                return ("k", {"nil": None, "true": True, "false": False}[s])
            if self.ok("function"):
                return self.func()
            if self.ok("if"):
                c = self.expr(); self.need("then"); a = self.expr()
                cl = [(c, a)]
                while self.ok("elseif"):
                    c = self.expr(); self.need("then"); cl.append((c, self.expr()))
                self.need("else")
                return ("ife", cl, self.expr())
        if s == "{":
            return self.table()
        if s == "...":
            self.i += 1
            return ("va",)
        return self.suffixed()

    def table(self):
        self.need("{")
        arr, kv = [], []
        while not self.at("}"):
            if self.ok("["):
                a = self.expr(); self.need("]"); self.need("="); kv.append((a, self.expr()))
            elif self.pk()[0] == "name" and self.pk(1)[1] == "=" and self.pk(1)[0] == "op":
                n = self.ident(); self.need("="); kv.append((("k", n), self.expr()))
            else:
                arr.append(self.expr())
            if not (self.ok(",") or self.ok(";")):
                break
        self.need("}")
        return ("table", arr, kv)

    def suffixed(self):
        if self.ok("("):
            e = ("par", self.expr()); self.need(")")
        else:
            e = ("name", self.ident())
        while True:
            if self.ok("."):
                k, s, _ = self.pk()
                if k not in ("name", "kw"):
                    self.err("name expected after '.'")
                self.i += 1
                e = ("idx", e, ("k", s))
            elif self.ok("["):
                e = ("idx", e, self.expr()); self.need("]")
            elif self.at(":") and self.pk(1)[0] == "name" and self.pk(2)[1] in ("(", "{") or (self.at(":") and self.pk(2)[0] == "str"):
                self.i += 1
                n = self.ident()
                e = ("meth", e, n, self.args())
            elif self.at("(") or self.at("{") or self.pk()[0] == "str":
                e = ("call", e, self.args())
            elif self.at("::") and False:
                pass
            else:
                return e

    def args(self):
        if self.at("{"):
            return [self.table()]
        if self.pk()[0] == "str":
            return [self.simple()]
        self.need("(")
        a = [] if self.at(")") else self.exprs()
        self.need(")")
        return a


def arith(op, a, b):
    if op == "+":
        return a + b
    if op == "-":
        return a - b
    if op == "*":
        return a * b
    if op == "/":
        return a / b if b else (math.nan if a == 0 else math.copysign(math.inf, a))
    if op == "%":
        return a - math.floor(a / b) * b
    if op == "//":
        return math.floor(a / b)
    if op == "^":
        r = a ** b
        return math.nan if isinstance(r, complex) else r
    if op == "==":
        return a == b and type(a) is not bool or (a is b)
    if op == "~=":
        return not arith("==", a, b)
    if op == "<":
        return a < b
    if op == ">":
        return a > b
    if op == "<=":
        return a <= b
    if op == ">=":
        return a >= b
    if op == "..":
        return tostr(a) + tostr(b)


def multi(es, env):
    out = []
    for i, e in enumerate(es):
        if i == len(es) - 1 and e[0] in ("call", "meth", "va"):
            out += ev_multi(e, env)
        else:
            out.append(ev(e, env))
    return out


def callf(f, args):
    if not callable(f):
        raise LuaError(f"attempt to call {tostr(f)}")
    r = f(*args)
    return r if isinstance(r, list) else [r]


def ev_multi(e, env):
    if e[0] == "va":
        return list(env.find("...").v["..."])
    if e[0] == "call":
        f = ev(e[1], env)
        if f is None:
            raise LuaError(f"attempt to call nil {e[1]}")
        return callf(f, multi(e[2], env))
    o = ev(e[1], env)
    return callf(index(o, e[2]), [o] + multi(e[3], env))


def index(o, k):
    if isinstance(o, Table):
        return o.get(k)
    if isinstance(o, str):
        return STRING.get(k)
    raise LuaError(f"attempt to index {tostr(o)} with {tostr(k)}")


def ev(e, env):
    t = e[0]
    if t == "k":
        return e[1]
    if t == "name":
        s = env.find(e[1])
        if s is None:
            raise LuaError(f"unknown global {e[1]}")
        return s.v[e[1]]
    if t == "idx":
        return index(ev(e[1], env), ev(e[2], env))
    if t == "bin":
        op = e[1]
        if op == "and":
            a = ev(e[2], env)
            return ev(e[3], env) if truthy(a) else a
        if op == "or":
            a = ev(e[2], env)
            return a if truthy(a) else ev(e[3], env)
        a, b = ev(e[2], env), ev(e[3], env)
        try:
            return arith(op, a, b)
        except TypeError:
            raise LuaError(f"bad operands for {op}: {tostr(a)}, {tostr(b)}")
    if t == "un":
        v = ev(e[2], env)
        return (not truthy(v)) if e[1] == "not" else (-v if e[1] == "-" else (v.len() if isinstance(v, Table) else len(v)))
    if t in ("call", "meth", "va"):
        r = ev_multi(e, env)
        return r[0] if r else None
    if t == "par":
        return ev(e[1], env)
    if t == "ife":
        for c, a in e[1]:
            if truthy(ev(c, env)):
                return ev(a, env)
        return ev(e[2], env)
    if t == "table":
        tb = Table()
        for i, v in enumerate(multi(e[1], env)):
            tb.set(i + 1, v)
        for k, v in e[2]:
            tb.set(ev(k, env), ev(v, env))
        return tb
    if t == "func":
        _, ps, va, body = e

        def f(*args):
            en = Env(env)
            for i, p in enumerate(ps):
                en.v[p] = args[i] if i < len(args) else None
            if va:
                en.v["..."] = args[len(ps):]
            try:
                run(body, en)
            except Return as r:
                return r.v
            return []
        return f
    raise LuaError(t)


def assign(tgt, v, env):
    if tgt[0] == "name":
        s = env.find(tgt[1])
        if s is None:
            raise LuaError(f"assignment to global {tgt[1]}")
        s.v[tgt[1]] = v
    elif tgt[0] == "idx":
        o = ev(tgt[1], env)
        if not isinstance(o, Table):
            raise LuaError(f"attempt to set a field on {tostr(o)}")
        o.set(ev(tgt[2], env), v)
    else:
        raise LuaError("bad assignment")


def loop(body, env):
    try:
        run(body, env)
    except Continue:
        pass


def run(body, env):
    for s in body:
        t = s[0]
        if t == "local":
            vs = multi(s[2], env)
            for i, n in enumerate(s[1]):
                env.v[n] = vs[i] if i < len(vs) else None
        elif t == "localf":
            env.v[s[1]] = None
            env.v[s[1]] = ev(s[2], env)
        elif t == "assign":
            vs = multi(s[2], env)
            for i, x in enumerate(s[1]):
                assign(x, vs[i] if i < len(vs) else None, env)
        elif t == "expr":
            ev_multi(s[1], env)
        elif t == "if":
            for c, b in s[1]:
                if truthy(ev(c, env)):
                    run(b, Env(env))
                    break
            else:
                if s[2]:
                    run(s[2], Env(env))
        elif t == "return":
            raise Return(multi(s[1], env))
        elif t == "fornum":
            a = [ev(x, env) for x in s[2]]
            st = a[2] if len(a) > 2 else 1
            x = a[0]
            try:
                while (x <= a[1]) if st > 0 else (x >= a[1]):
                    en = Env(env); en.v[s[1]] = x
                    loop(s[3], en)
                    x += st
            except Break:
                pass
        elif t == "forin":
            vs = multi(s[2], env)
            o = vs[0]
            if isinstance(o, Table):
                n = o.len()
                keys = list(range(1, n + 1)) + [k for k in o.h if not (type(k) is int and 1 <= k <= n)]
                it = ((k, o.h[k]) for k in keys if k in o.h)
            else:
                raise LuaError("for in over a non-table")
            try:
                for kv in it:
                    en = Env(env)
                    for i, nm in enumerate(s[1]):
                        en.v[nm] = kv[i] if i < 2 else None
                    loop(s[3], en)
            except Break:
                pass
        elif t == "while":
            try:
                while truthy(ev(s[1], env)):
                    loop(s[2], Env(env))
            except Break:
                pass
        elif t == "repeat":
            try:
                while True:
                    en = Env(env)
                    loop(s[1], en)
                    if truthy(ev(s[2], en)):
                        break
            except Break:
                pass
        elif t == "do":
            run(s[1], Env(env))
        elif t == "break":
            raise Break()
        elif t == "continue":
            raise Continue()


def T(**k):
    return Table(dict(k))


def _err(m=None, lvl=None):
    raise LuaError(tostr(m) if not isinstance(m, Table) else "error object")


def _pcall(f, *a):
    try:
        return [True] + callf(f, a)
    except (LuaError, RecursionError) as ex:
        return [False, str(ex)]


def _fmt(f, *a):
    a = list(a)

    def one(m):
        c = m.group()
        if c == "%%":
            return "%"
        v = a.pop(0)
        if c[-1] == "s":
            return c % tostr(v)
        return c % (int(v) if c[-1] in "dxX" else v)
    return re.sub(r"%[-+ 0#]*\d*(?:\.\d+)?[a-zA-Z%]", one, f)


def _find(s, p, i=1, plain=None):
    if not truthy(plain) and re.search(r"[%^$()\[\].*+?-]", p):
        raise LuaError("only plain finds here")
    j = s.find(p, int(i or 1) - 1)
    return [None] if j < 0 else [j + 1, j + len(p)]


def _sub(s, i, j=-1):
    n = len(s)
    i, j = int(i), int(j if j is not None else -1)
    i = max(n + i + 1, 1) if i < 0 else max(i, 1)
    j = n + j + 1 if j < 0 else min(j, n)
    return s[i - 1:j] if i <= j else ""


def _insert(t, *a):
    if len(a) == 1:
        t.set(t.len() + 1, a[0])
    else:
        for k in range(t.len(), int(a[0]) - 1, -1):
            t.set(k + 1, t.get(k))
        t.set(a[0], a[1])
    return []


def _tfind(t, v):
    for i in range(1, t.len() + 1):
        if t.get(i) == v:
            return i
    return None


def _num(v, *_):
    try:
        return float(v)
    except (TypeError, ValueError):
        return None


STRING = {"format": _fmt, "find": _find, "sub": _sub, "upper": lambda s: s.upper(), "lower": lambda s: s.lower(), "rep": lambda s, n: s * int(n),
          "len": len, "byte": lambda s, i=1: ord(s[int(i) - 1])}


def globals_():
    e = Env()
    m = {k: getattr(math, k) for k in ("sin", "cos", "tan", "atan2", "exp", "sqrt", "asin", "acos", "atan", "log")}
    m.update(floor=math.floor, ceil=math.ceil, abs=abs, pi=math.pi, huge=math.inf, rad=math.radians, deg=math.degrees,
             min=min, max=max, clamp=lambda v, a, b: a if v < a else b if v > b else v, sign=lambda v: (v > 0) - (v < 0),
             round=lambda v: math.floor(v + 0.5) if v >= 0 else -math.floor(-v + 0.5), fmod=math.fmod)
    e.v.update(math=Table(m), string=Table(dict(STRING)),
               table=T(insert=_insert, find=_tfind, concat=lambda t, s="": s.join(tostr(t.get(i)) for i in range(1, t.len() + 1)),
                       clear=lambda t: t.h.clear() or [], freeze=lambda t: t, clone=lambda t: Table(dict(t.h)),
                       sort=lambda t, f=None: _sort(t, f)),
               pairs=lambda t: [t], ipairs=lambda t: [t], tostring=tostr, tonumber=_num, error=_err, pcall=_pcall, print=lambda *a: print(*map(tostr, a)) or [],
               type=lambda v: "nil" if v is None else "boolean" if isinstance(v, bool) else "number" if isinstance(v, (int, float)) else
               "string" if isinstance(v, str) else "table" if isinstance(v, Table) else "function",
               select=lambda n, *a: len(a) if n == "#" else list(a[int(n) - 1:]), assert_=None)
    e.v["assert"] = lambda v, m=None, *a: v if truthy(v) else _err(m or "assertion failed")
    return e


def _sort(t, f):
    import functools
    v = [t.get(i) for i in range(1, t.len() + 1)]
    if f is None:
        v.sort()
    else:
        v.sort(key=functools.cmp_to_key(lambda a, b: -1 if truthy(callf(f, [a, b])[0]) else (1 if truthy(callf(f, [b, a])[0]) else 0)))
    for i, x in enumerate(v):
        t.set(i + 1, x)
    return []


def check(path):
    Parser(open(path, encoding="utf8").read(), path).chunk()


def load(path, extra=None, require=None):
    """Runs a pure module and returns its value (a Table)."""
    env = globals_()
    env.v.update(extra or {})
    if require:
        env.v["require"] = require
    body = Parser(open(path, encoding="utf8").read(), path).chunk()
    try:
        run(body, Env(env))
    except Return as r:
        return r.v[0] if r.v else None
    return None


def to_py(v):
    if isinstance(v, Table):
        n = v.len()
        if n and n == len(v.h):
            return [to_py(v.get(i)) for i in range(1, n + 1)]
        return {k: to_py(x) for k, x in v.h.items()}
    return v
