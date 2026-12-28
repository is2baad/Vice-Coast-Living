# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Records what the Python programs of VCL 0.1.0 (tests/original, unchanged copies) answer, for the C# service to be compared with.

  python tests/make_vectors.py       writes tests/vectors/rules.json and tests/vectors/talk.json

Everything happens in a temporary folder and on a free port of this computer. The game is never looked for: whether it "runs" is set here."""
import base64, http.client, json, os, random, sys, tempfile, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
os.environ.pop("VCL_STORAGE", None); os.environ.pop("VCL_BACKUPS", None); os.environ.pop("VCL_OBJECTS", None)
sys.dont_write_bytecode = True
sys.path[:0] = [os.path.join(HERE, "original", "studio"), os.path.join(HERE, "original", "tools")]
import serve, studio_bridge as bridge  # noqa: E402

rnd = random.Random(20261227)


class Clock:
    """The clock of the recorded conversation: one second later at each request, so that names and dates can be compared exactly."""
    now = 0
    time, sleep = staticmethod(time.time), staticmethod(time.sleep)

    @staticmethod
    def strftime(form):
        return time.strftime(form, time.gmtime(1798329600 + Clock.now))          # 27 December 2026, 00:00:00


bridge.time = Clock


def base(**k):
    p = {"format": "vcl-project", "version": 2, "property": {"id": "test.flat", "name": "Test"}, "frame": {"x": 1.5, "y": -2, "z": 0, "heading": 0.698},
         "zones": [{"kind": "interior", "x": 0, "y": 3.25, "hx": 4, "hy": 3, "angle": 0, "zmin": -0.3, "zmax": 2.8}], "floors": [{"name": "Level 1", "z": 0, "height": 2.8}],
         "models": ["prop_sofa_01", "prop_lamp"], "items": [[1, 1.25, 2, 0, 90, 0], [2, -0.1, 3.333333, 0.75, 359.9, 3]], "walls": [[-2, 3, 2, 3, 0, "a", 1.6, 0.9]]}
    p.update(k)
    return {k: v for k, v in p.items() if v != "GONE"}


def projects():
    """Texts, so that what JSON itself allows or refuses is part of the test."""
    out = [base()]
    nan = float("inf")
    for key, values in {
        "format": ["x", None, "GONE", 1], "version": [0, 1, 1.0, 1.5, 2, 2.0, 3, True, "2", "GONE", None, 10 ** 30],
        "property": ["GONE", None, [], {}, {"id": ""}, {"id": 4}, {"id": "a" * 80}, {"id": "a" * 81}, {"id": "a\n"}, {"id": "\u00e9\U0001F3E0"}, {"id": "a", "name": None}, {"id": "a", "name": 3},
                     {"id": "a", "name": "\U0001F3E0" * 80}, {"id": "a", "name": "\U0001F3E0" * 81}, {"id": "a", "name": "\ud800"}, {"id": "a", "name": "\x7f"}],
        "frame": ["GONE", None, {}, [], {"x": "1"}, {"x": None}, {"x": True}, {"x": 1e7}, {"x": 9999999.5}, {"heading": -3}],
        "finish": ["GONE", None, [], {}, [1], {"walls": "white"}, {"walls": 3}, {"w" * 41: "x"}, {"windows": "x" * 2001}, "", 0, False],
        "zones": ["GONE", None, {}, [], [{}], [[1]], "x", [{"x": 0, "y": 0, "hx": 1, "hy": 1, "zmin": 0, "zmax": 1}], [{"x": 0, "y": 0, "hx": 1, "hy": 1, "zmin": 0, "zmax": 1, "angle": None, "kind": None}],
                  [{"x": 0, "y": 0, "hx": 1, "hy": 1, "zmin": 0, "zmax": 1, "angle": "a"}], [{"x": 0, "y": 0, "hx": 1, "hy": 1, "zmin": 0, "zmax": 1, "kind": "k" * 21}],
                  [{"x": 0, "y": 0, "hx": 1, "hy": 1, "zmin": 0, "zmax": 1, "angle": 12.3456789}] * 16, [{"x": 0, "y": 0, "hx": 1, "hy": 1, "zmin": 0, "zmax": 1}] * 17],
        "floors": ["GONE", None, {}, [], [{"z": 0}], [{"z": 0, "height": 0, "name": ""}], [{"z": "0"}], [{"z": 1.5, "name": "A, B; C"}], [{"z": 1, "name": "12"}], [{"z": 0, "name": 7}], [{"z": 0, "height": "x"}], [{"z": 0}] * 17],
        "natives": ["GONE", None, {}, [], [["0x1", 1, 2, 3]], [["0x1", 1, 2, 3, 4]], [["0012", 1, 2, 3, 4, "name", [0, 0, 0, 1, 1, 1]]], [["0x1", 1, 2]], [[1, 1, 2, 3, 4]], [["0x1", 1, 2, "3", 4]], [["a", 1, 2, 3, 4]] * 201],
        "doors": ["GONE", None, {}, [], [[1, 2, "wood", 0]], [[1, "x" * 41]], [[True]], [[1] * 9], [[]], [[1.25, "a,b;c"]], [[None]]],
        "walls": ["GONE", None, {}, [], [[0, 0, 1, 1, 0]], [[0, 0, 1, 1, 0, "a"]], [[0, 0, 1, 1, 0, "a", 1]], [[0, 0, 1, 1, 0, "a", 1, 2]], [[0, 0, 1, 1, 0, 3]], [[0, 0, 1, 1, 0, "abcde"]], [[0, 0, 1, 1, True, "a"]],
                  [[0, 0, 1e7, 1, 0, "a"]], [[0, 0, 1, 1, 0, ""]], [[0, 0, 1, 1, 0, "a"]] * 60, [[0, 0, 1, 1, 0, "a"]] * 61, [[0, 0, 1, 1, 0, "a;b"]], "x"],
        "models": ["GONE", None, {}, [], ["a b"], [""], ["a" * 81], ["\u00e9"], [3], ["ok_1", "Ok2"], ["m"] * 401],
        "items": ["GONE", None, {}, [], [[1, 1, 2, 0]], [[1, 1, 2, 0, 90]], [[1.0, 1, 2, 0, 90]], [[1.5, 1, 2, 0, 90]], [[0, 1, 2, 0, 90]], [[3, 1, 2, 0, 90]], [[True, 1, 2, 0, 90]], [["1", 1, 2, 0, 90]],
                  [[1, 1, 2, 0, 90, 64]], [[1, 1, 2, 0, 90, -1]], [[1, 1, 2, 0, 90, 1.0]], [[1, 1, 2, 0, 90, True]], [[1, 1e7, 2, 0, 90]], [[1, None, 2, 0, 90]], [[1, 1, 2, 0, 90, 0, "extra", None, 1.23456789]],
                  [{"0": 1}], [[1, 1, 2, 0, 90]] * 400, [[1, 1, 2, 0, 90]] * 401, [[1, -0.0, 0.0078125, 1e-7, 0.1 + 0.2, 0]], [[1, 1234567.123456789, 2.5e-05, -0.0000005, 5e-324, 63]]],
        "meta": ["GONE", None, {}, [], {"note": "\u00e9" * 400}, {"note": "x" * 1985}, {"note": "x" * 1986}, {"note": "x" * 1987}, {"note": "x" * 1988}, {"note": "x" * 1989}, {"note": "x" * 1990}, {"a": [1, 2.0, True, None], "b": {"c": "d"}}, "text"],
        "entry": [[1.5, 0]], "rooms": [[["Salon \u00e9", 1, 2]]], "packed": [1, 0, 2],
    }.items():
        out += [base(**{key: v}) for v in values]
    out.append(base(meta={"a": nan}))
    out += [None, [], "x", 3, {}]
    texts = [json.dumps(p) for p in out]
    texts = [t.replace("Infinity", "1e999") for t in texts]
    return texts


def numbers():
    got = [0.0, -0.0, 1.0, 0.1, 0.1 + 0.2, 1e16, 1e15, 123456789012345680.0, 1e-4, 1e-5, 0.00012345, 5e-324, 1.7976931348623157e308, 100.0, 1e22, 2 ** 53 + 0.0, 0.0078125, 0.0234375, 0.0000005, 9999999.9999995]
    got += [rnd.uniform(-20, 20) for _ in range(400)] + [rnd.uniform(-1, 1) * 10 ** rnd.randint(-12, 20) for _ in range(400)] + [rnd.randint(-10 ** 6, 10 ** 6) / 128 for _ in range(200)]
    return [[repr(v), bridge._cell(v)] for v in got]


def rules():
    checked = []
    for text in projects():
        p = json.loads(text)
        why = bridge.check(p)
        row = {"text": text, "why": why}
        if why is None:
            row["rev"] = bridge.revision(p)
            row["closed"] = json.dumps(bridge.close_project(p), ensure_ascii=False, separators=(",", ":"))
            back = bridge.open_project(json.loads(row["closed"]))
            row["opened"] = json.dumps(back, ensure_ascii=False, separators=(",", ":"))
            row["again"] = bridge.revision(back)
        checked.append(row)
    cells = ["1", "01", "-0", "1.50", " 2 ", "+3", ".5", "5.", "1e3", "1E-3", "nan", "inf", "-inf", "infinity", "a", "0x10", "1e999", "-", ".", "e5", "1 2", "--1", "123456789012345678901234567890"]
    opened = [json.dumps(bridge.open_project({"packed": m, "items": ";".join(cells), "models": "a,,b", "zones": "interior,1,2,3;;x", "floors": f, "natives": n, "doors": "", "walls": "1,2,3,4,0,a"}), ensure_ascii=False)
              for m in (1, 1.0, 2, "1") for f in ("0,2.8,Level 1", "0,2.8", "1,2,3;4,5,6") for n in ("0012,1,2", ",")]
    packed = [{"in": json.dumps({"packed": m, "items": ";".join(cells), "models": "a,,b", "zones": "interior,1,2,3;;x", "floors": f, "natives": n, "doors": "", "walls": "1,2,3,4,0,a"})}
              for m in (1, 1.0, 2, "1") for f in ("0,2.8,Level 1", "0,2.8", "1,2,3;4,5,6") for n in ("0012,1,2", ",")]
    for row, out in zip(packed, opened):
        row["out"] = out
    bad = ["", " ", "{", "[1,]", "{\"a\":1,}", "{\"a\" 1}", "{a:1}", "NaN", "[Infinity]", "[-Infinity]", "01", "[01]", "1.", "[1.]", ".5", "-", "[+1]", "\"\t\"", "\"\\x\"", "\"\\u12g4\"", "\"abc", "nul", "[1 2]", "1 2", "\ufeff{}", "[" * 100000 + "]" * 100000]
    good = [" 1 ", "-0", "-0.0", "1E5", "1e-7", "\"\\u00e9\\ud83c\\udfe0\\ud800\"", "{\"b\":1,\"a\":2,\"b\":3}", "[]", "{}", "[[],{}]", "\"\\/\\b\\f\\n\\r\\t\"", "\"\x7f\"", "123456789012345678901234567890", "{\"\uffff\":1,\"\U0001F3E0\":2,\"z\":3}"]
    for t in bad:
        try:
            bridge.read_json(t)
            raise AssertionError("Python takes " + t[:40])
        except ValueError:
            pass
    return {"checked": checked, "numbers": numbers(), "packed": packed, "bad": bad,
            "good": [[t, json.dumps(json.loads(t), ensure_ascii=True, sort_keys=True, separators=(",", ":"))] for t in good]}


def talk():
    """A conversation with the real server: each step sets something or asks something, and the answer and the file are kept."""
    steps = []
    with tempfile.TemporaryDirectory() as d:
        serve.STORAGE = path = os.path.join(d, "vcl.json")
        serve.BACKUPS = os.path.join(d, "kept")
        run = ["closed"]
        serve.running = lambda: {"closed": False, "running": True, "unknown": "unknown"}[run[0]]
        server = serve.make(0); port = server.server_address[1]
        threading.Thread(target=server.serve_forever, daemon=True).start()
        origin = "http://127.0.0.1:%d" % port

        def disk():
            if not os.path.exists(path):
                return None
            with open(path, "rb") as f:
                return base64.b64encode(f.read()).decode()

        def put(data):
            raw = data if isinstance(data, bytes) else json.dumps(data, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
            with open(path, "wb") as f:
                f.write(raw)
            steps.append({"file": base64.b64encode(raw).decode()})

        def state(s):
            run[0] = s; steps.append({"game": s})

        def ask(method, where, body=None, raw=None, headers=None, pick=None):
            h = {"Content-Type": "application/json", "X-VCL-Studio": "1", "Origin": origin} if headers is None else dict(headers)
            send = raw if raw is not None else None if body is None else json.dumps(body).encode()
            Clock.now += 1
            c = http.client.HTTPConnection("127.0.0.1", port, timeout=20)
            c.request(method, where, body=send, headers=h if method == "POST" else {})
            r = c.getresponse(); text = r.read().decode("utf-8", "replace"); c.close()
            answer = json.loads(text) if r.getheader("Content-Type", "").startswith("application/json") else None
            steps.append({"method": method, "path": where, "body": None if send is None else base64.b64encode(send).decode(), "headers": {k: v.replace(origin, "ORIGIN") for k, v in h.items()} if method == "POST" else {},
                          "status": r.status, "answer": answer, "disk": disk()})
            return r.status, answer

        P = base(); site = sorted(k for k, b in serve.known_buildings().items() if any("," in t.split("/")[1] for t in b["layouts"]))[0]
        layouts = [t for t in serve.known_buildings()[site]["layouts"] if "," in t.split("/")[1]]
        for w in ("/api/game", "/api/backups", "/api/buildings", "/api/remote"):
            ask("GET", w)                                             # no file yet
        ask("POST", "/api/game", P)                                   # the first send makes the file
        put({"vcl_studio": {"outbox": {"test.flat": P, "bad": {"format": "x"}, "z\u00e9": base(property={"id": "z\u00e9"})}, "inbox": {}}, "other": {"kept": [1, 2.50, "\u00e9"]}, "player": "mine"})
        ask("GET", "/api/game")
        rev = bridge.revision(json.loads(json.dumps(P)))
        for h in ({}, {"Content-Type": "application/json", "Origin": origin}, {"Content-Type": "text/plain", "X-VCL-Studio": "1", "Origin": origin},
                  {"Content-Type": "application/json", "X-VCL-Studio": "1", "Origin": "http://example.com"}, {"Content-Type": "Application/JSON; charset=utf-8", "X-VCL-Studio": "1", "Origin": origin}):
            ask("POST", "/api/game", P, headers=h)
        for m, w in (("POST", "/"), ("POST", "/api/game?x=1"), ("POST", "/api/none"), ("PUT", "/api/game"), ("DELETE", "/api/game"), ("POST", "/api/game/")):
            ask(m, w, {"a": 1})
        for raw in (b"{", b"\xff\xfe", b"[]", b"3", b"null", b"\"x\"", b"{\"a\":NaN}", b"\xef\xbb\xbf{}", b"{\"project\":null}", b"{\"project\":{}}", b"{\"format\":\"x\",\"project\":{}}"):
            for w in ("/api/game", "/api/restore", "/api/buildings", "/api/remote"):
                ask("POST", w, raw=raw)
        for s in ("running", "unknown"):
            state(s)
            for w, b in (("/api/game", P), ("/api/restore", {"id": "x"}), ("/api/buildings", {"building": site, "layout": layouts[0]}), ("/api/remote", {"target": "remote.1", "size": "800x600"})):
                ask("POST", w, b)
            ask("GET", "/api/game"); ask("GET", "/api/buildings"); ask("GET", "/api/remote")
        state("closed")
        second = base(items=[[1, 3, 4, 0, 180, 0], [1, 5.125, 5, 0, 0, 1]])
        ask("POST", "/api/game", {"project": second, "base": rev}); ask("GET", "/api/backups")
        ask("POST", "/api/game", {"project": second, "base": rev})
        ask("POST", "/api/game", {"project": base(items=[]), "base": "0000000000000000"}); ask("POST", "/api/game", {"project": base(items=[]), "base": "0000000000000000", "force": 1})
        ask("POST", "/api/game", {"project": base(items=[]), "base": 7}); ask("POST", "/api/game", {"project": base(items={}, models={}), "base": "0000000000000000", "force": True})
        ask("GET", "/api/backups"); ask("GET", "/api/game")
        for bad in ("..%2Fvcl", "nothing", "", "a%20b", "%2e%2e"):
            ask("GET", "/api/backups?id=" + bad)
        for i in range(13):
            ask("POST", "/api/game", base(items=[[1, i, 0, 0, 0, 0]]))
        ask("GET", "/api/backups")
        ask("POST", "/api/game", base(items=[[1, i % 7 + 0.123456, i / 7, 0, i, 0] for i in range(400)], property={"id": "big.one", "name": "Big"}))
        ask("POST", "/api/game", base(items=[[1, i % 7 + 0.123456, i / 7 + 100000, i / 9 + 100000, i / 3, 0] for i in range(400)], property={"id": "big.two", "name": "Big"}))       # past a limit of VISE
        # layouts
        for t in (layouts[0], layouts[0], "1/1:1,1:1/-100", "1/99:1/", "1/1:99/", "1/0:1/", "1/1:0/", "2/1:1/", "1//", "1/1:1/\n", " 1/1:1/", "1/1:1,2:1/", "1/1:1/-100", "1/1:1,2:1/-1,-2", "1/1:1,2:1/-1.5", "1/" + "1:1," * 40 + "1:1/", 7, "",
                  "1/1:c-540_55_480,2:c-300_120_350/", "1/1:c-300_300_400,2:1/-100", "1/1:c-300_300_400/-100", "1/1:c-3.0_300_400/", "1/1:C-300_300_400/", "1/" + "9" * 100 + ":1/", None, None):
            ask("POST", "/api/buildings", {"building": site, "layout": t})
        for b in ({"building": "nowhere", "layout": layouts[0]}, {"layout": layouts[0]}, {"building": 3}, {"building": "A b", "layout": None}):
            ask("POST", "/api/buildings", b)
        long = "1/" + ",".join(["1:1"] * 29) + "/-1"
        put({"vcl_buildings": {site: "1/1:1/", "Bad Id": "1/1:1/", "x": 7}, "vcl_buildings_status": {site: "applied|1/1:1/", "o.k": "refused|no_fit|" + long, "gone": "unknown|", "Bad Id": "applied|x", "x": "done|1", "y": 7, "z": "applied|" + "1" * 200},
             "vcl_site_methods": {"tower_a": "remote|2", "tower_b": "unsupported|0", "tower_c": "flying|1", "Bad Id": "remote|1", "tower_d": 3, "e": "remote|1\n"}})
        ask("GET", "/api/buildings"); ask("POST", "/api/buildings", {"building": "x", "layout": None}); ask("POST", "/api/buildings", {"building": site, "layout": None})
        # homes at doors
        ask("POST", "/api/remote", {"target": "remote.1", "size": "800x600"}); ask("POST", "/api/remote", {"target": site + "@1", "size": "800x600"})
        homes = {"remote.1": "800x650|0|-|Private home 1", "remote.2": "1200x1000|1|" + site + "|Loft 2", "remote.x": "800x600|0|-|x", "remote.3": "800|0|-|x", "remote.4": 7, "remote.5": "800x650|0|-|", "remote.999": "300x300|1|-|n"}
        for trial in (False, True):
            t = "_trial" if trial else ""
            put({"vcl_trial": {"on": trial}, "vcl_remote_homes" + t: {"mode": "trial" if trial else "real", "homes": homes},
                 "vcl_remote_orders_status" + t: {"remote.1": "applied|800x650", site + "@1": "refused|too_close|900x700", "remote.2": "flying|x", "Bad": "applied|1", site + "@5": "applied|1"},
                 "vcl_remote" + t: {"format": 1, "homes": [{"n": 1, "x": 10.5, "y": -3, "z": 2}, {"n": 2, "x": "10", "y": 1, "z": 2}, {"n": "5", "x": 1, "y": 1, "z": 1}, {"n": 999, "x": 1e6, "y": 0, "z": 0}, 7]},
                 "vcl_remote_orders" + t: {"mode": "other", "orders": {"remote.1": "600x600"}}, "vcl_studio" + t: {"inbox": {site + "@3": 1, "remote.7": 1, "z": 1}}})
            ask("GET", "/api/remote"); ask("GET", "/api/game")
            for target, size in (("remote.1", "1010x800"), ("remote.1", "200x800"), ("remote.1", "800x2550"), ("remote.1", 800), ("remote.9", "800x600"), ("remote.2", "800x600"), ("Remote.1", "800x600"), (site + "@5", "800x600"), (site + "@0", "800x600"),
                                 (site, "800x600"), ("nowhere.at.all@1", "800x600"), (None, "800x600"), ("remote.1", ""), ("remote.1", "1000x800"), ("remote.1", "1000x800"), (site + "@1", "900x700"), (site + "@1", None), (site + "@3", None), ("remote.1", None), ("remote.1", None)):
                ask("POST", "/api/remote", {"target": target, "size": size})
            plan = base(property={"id": site + "@2", "name": "T3"})
            for size, p in (("1000x800", plan), ("1000x850", plan), ("1000x800", base()), ("1000x800", {"format": "nope"}), ("1000x800", None), (None, plan)):
                ask("POST", "/api/remote", {"target": site + "@2", "size": size, "project": p})
            ask("POST", "/api/remote", {"target": "remote.5", "size": "600x600", "project": base(property={"id": "remote.5", "name": ""})})
            ask("GET", "/api/remote")
        # a file that is damaged, or full
        for raw in (b"", b"{\"a\":", b"[]", b"3", b"{\"a\":NaN}", b"\xff", b"\xef\xbb\xbf{}", b"{\"vcl_studio\":[],\"vcl_remote_homes\":3,\"vcl_buildings\":[]}"):
            put(raw)
            for w in ("/api/game", "/api/buildings", "/api/remote"):
                ask("GET", w)
            ask("POST", "/api/game", P); ask("POST", "/api/buildings", {"building": site, "layout": layouts[0]}); ask("POST", "/api/remote", {"target": "remote.1", "size": "800x600"})
        put({"full": ["x" * 16000] * 4}); ask("POST", "/api/game", P)
        put({"long": "x" * 16385}); ask("POST", "/api/game", P)
        put({"many": list(range(1024))}); ask("POST", "/api/game", P)
        put({"many": list(range(1023)), "e": "\u00e9\U0001F3E0"}); ask("POST", "/api/game", P)
        put({"vcl_studio": {"inbox": {"half": base(zones=[{"x": 1}])}}}); ask("POST", "/api/game", P)
        server.shutdown(); server.server_close()
    return {"site": site, "steps": steps}


if __name__ == "__main__":
    out = os.path.join(HERE, "vectors"); os.makedirs(out, exist_ok=True)
    for name, value in (("rules", rules()), ("talk", talk())):
        with open(os.path.join(out, name + ".json"), "w", encoding="ascii", newline="\n") as f:
            json.dump(value, f, ensure_ascii=True, separators=(",", ":"))
        print(name, os.path.getsize(os.path.join(out, name + ".json")), "bytes", len(value.get("steps", value.get("checked", []))), "cases")
