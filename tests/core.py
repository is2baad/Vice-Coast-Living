# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Out-of-game tests for VCL Core (core/vcl_core.luau). Requires the lupa package.

Bank and save are simulated: nothing here proves the behaviour in the game.
"""
import sys
from pathlib import Path

try:
    from lupa import luajit21 as backend
except ImportError:
    import lupa as backend

ROOT = Path(__file__).resolve().parent.parent
SOURCE = (ROOT / "core" / "vcl_core.luau").read_text(encoding="utf-8")
CATALOG = (ROOT / "core" / "vcl_catalog.luau").read_text(encoding="utf-8")

HARNESS = r'''
local Core = (loadstring or load)(SOURCE, "vcl_core")()
T = { Core = Core }
function T.world(money, payload)
    local w = { money = money, cap = 1000000, busy = 0, gen = 0, payload = payload, saves = 0,
                fail_save = 0, logs = {}, results = {}, read_error = nil, zero_debit = false,
                debits = 0, credits = 0, clock = function() return 7 end, boom = {} }
    w.bank = {
        balance = function() if w.busy > 0 then return -1 end return w.money end,
        room = function() if w.busy > 0 then return -1 end return w.cap - w.money end,
        debit = function(n)
            if w.busy > 0 then w.busy = w.busy - 1 return -1 end
            if w.zero_debit or w.money < n then return 0 end
            if w.boom.debit then error('bank is down') end
            w.money = w.money - n w.debits = w.debits + 1 return n end,
        credit = function(n)
            if w.busy > 0 then w.busy = w.busy - 1 return -1 end
            local fit = math.min(n, w.cap - w.money)
            w.money = w.money + fit w.credits = w.credits + 1 return fit end,
    }
    w.store = {
        load = function() if w.gen == nil then return nil, nil, "unavailable" end return w.gen, w.payload, w.read_error end,
        save = function(gen, text)
            if w.fail_save > 0 then w.fail_save = w.fail_save - 1 return false end
            if gen ~= w.gen then return false end
            assert(#text <= 4096, "block too long")
            w.payload, w.saves = text, w.saves + 1 return true end,
    }
    return w
end
function T.core(w, catalog)
    return Core.new({ catalog = catalog or T.catalog, store = w.store, bank = w.bank,
        clock = function() return w.clock() end,
        log = function(s) if w.boom.log then error('log is down') end w.logs[#w.logs + 1] = s end,
        on_result = function(r) w.results[#w.results + 1] = r if w.boom.result then error('display is down') end end })
end
function T.run(c, n) for _ = 1, n or 5 do c:sync() end return c.result end
T.catalog = {
    { id = "a", name = "Apartment A", price = 1000, entry = { x = 1, y = 2, z = 3 } },
    { id = "b", name = "Apartment B", price = 2500 },
}
'''

lua = backend.LuaRuntime(unpack_returned_tuples=True)
lua.globals().SOURCE = SOURCE
lua.execute(HARNESS)
T = lua.globals().T
passed = []


def test(fn):
    fn()
    passed.append(fn.__name__)
    return fn


def fresh(money=5000, payload=None):
    w = T.world(money, payload)
    c = T.core(w)
    assert c.sync(c) is True
    return w, c


@test
def project_catalog_is_valid():
    cat = lua.execute(CATALOG)
    ok, errors, _ = T.Core.check_catalog(cat)
    assert ok, list(errors.values())


@test
def project_catalog_publishes_original_door_ids():
    w, c = fresh()
    c2 = T.core(w, lua.execute(CATALOG))
    assert c2.sync(c2) is True
    rows = [r for r in c2.access(c2).values() if r.id == "capri.villa"]
    doors = sorted(r.door for r in rows)
    assert len(doors) == 12 and len(set(doors)) == 12
    assert "40e6500e46dcabe2" in doors and "bd6d0756f5094ce1" in doors     # front double door
    assert all(r.owned is False for r in rows)
    built = [r for r in c2.access(c2).values() if r.id == "borough.apt1"]
    assert len(built) == 1 and built[0].door is None       # built room: no original door


@test
def invalid_catalog_is_reported():
    bad = lua.eval('{ {id="A b", name="x", price=1}, {id="k", name="", price=0}, {id="k", name="y", price=2.5} }')
    ok, errors, _ = T.Core.check_catalog(bad)
    assert not ok and len(errors) >= 4


@test
def purchase_succeeds_and_is_saved():
    w, c = fresh()
    assert tuple(c.buy(c, "a")) == (True, "queued")
    r = T.run(c)
    assert r.ok and r.code == "ok" and w.money == 4000
    assert c.owns(c, "a") and not c.owns(c, "b")
    assert "P|a|1000|7|0" in w.payload and "X|" not in w.payload
    # read back by a new Core: same state
    c2 = T.core(w)
    c2.sync(c2)
    assert c2.owns(c2, "a") and list(c2.owned(c2).values()) == ["a"]


@test
def immediate_refusals():
    w, c = fresh()
    assert tuple(c.buy(c, "zzz")) == (False, "unknown")
    c.buy(c, "a")
    assert tuple(c.buy(c, "b")) == (False, "busy")
    T.run(c)
    assert tuple(c.buy(c, "a")) == (False, "owned")
    assert tuple(c.sell(c, "b")) == (False, "not_owned")


@test
def insufficient_money_changes_nothing():
    w, c = fresh(money=400)
    c.buy(c, "a")
    r = T.run(c)
    assert not r.ok and r.code == "insufficient" and r.detail == 600
    assert w.money == 400 and not c.owns(c, "a") and w.payload is None


@test
def debit_refused_by_the_bank():
    w, c = fresh()
    w.zero_debit = True  # the displayed balance is enough, but BuckMe alone is not
    c.buy(c, "a")
    r = T.run(c)
    assert r.code == "insufficient" and w.money == 5000 and not c.owns(c, "a")
    assert "X|" not in w.payload


@test
def bank_busy_then_free():
    w, c = fresh()
    c.buy(c, "a")
    c.sync(c)          # balance read, purchase recorded as started
    w.busy = 3         # three "not now" refusals
    r = T.run(c, 6)
    assert r.ok and w.money == 4000


@test
def bank_busy_for_too_long():
    w, c = fresh()
    w.busy = 10 ** 6
    c.buy(c, "a")
    r = T.run(c, T.Core.TRIES + 3)
    assert not r.ok and r.code == "bank_busy" and not c.owns(c, "a")


@test
def save_fails_before_debit():
    w, c = fresh()
    w.fail_save = 1
    c.buy(c, "a")
    r = T.run(c)
    assert r.code == "save_failed" and w.money == 5000 and not c.owns(c, "a")


@test
def failed_save_after_debit_is_retried():
    w, c = fresh()
    c.buy(c, "a")
    c.sync(c)
    w.fail_save = 1
    r = T.run(c, 4)
    assert r.ok and c.owns(c, "a") and w.debits == 1      # paid, ours, not written yet
    T.run(c, T.Core.RETRY + 2)                          # retried after a delay, not on every tick
    assert "P|a|1000" in w.payload and "X|" not in w.payload and w.debits == 1


@test
def resale():
    w, c = fresh()
    c.buy(c, "b")
    T.run(c)
    assert c.resale_price(c, "b") == 2000
    c.sell(c, "b")
    r = T.run(c)
    assert r.ok and r.detail == 2000 and w.money == 4500 and not c.owns(c, "b")
    assert "P|b" not in w.payload and "L|S|b|2000|7" in w.payload


@test
def resale_with_full_bank():
    w, c = fresh()
    c.buy(c, "b")
    T.run(c)
    w.cap = w.money + 100
    c.sell(c, "b")
    r = T.run(c)
    assert not r.ok and r.code == "bank_full" and c.owns(c, "b")


@test
def interrupted_purchase_found_paid():
    # game stopped after the debit: the balance went down by the price
    w, c = fresh(money=4000, payload="VCL|1|3\nX|a|1000|5000")
    assert c.owns(c, "a") and "X|" not in w.payload and "L|R|a|1000" in w.payload


@test
def interrupted_purchase_not_paid():
    w, c = fresh(money=5000, payload="VCL|1|3\nX|a|1000|5000")
    assert not c.owns(c, "a") and "X|" not in w.payload


@test
def loading_another_save():
    w, c = fresh()
    c.buy(c, "a")
    T.run(c)
    w.gen, w.payload, w.money = 1, None, 5000   # the player loads an older save
    c.sync(c)
    assert not c.owns(c, "a")
    w.gen, w.payload = 2, "VCL|1|9\nP|b|2500|4|1"
    c.sync(c)
    assert c.owns(c, "b") and list(c.listings(c).values())[1].locked is True


@test
def loading_during_a_purchase():
    w, c = fresh()
    c.buy(c, "a")
    w.gen, w.payload = 1, None
    r = T.run(c, 2)
    assert not r.ok and r.code == "reloaded" and w.money == 5000 and w.payload is None


@test
def newer_schema_is_read_only():
    w = T.world(5000, "VCL|9|1\nP|a|1|1|0")
    c = T.core(w)
    assert c.sync(c) is False and c.readonly
    assert tuple(c.buy(c, "a")) == (False, "readonly")
    T.run(c)
    assert w.payload == "VCL|9|1\nP|a|1|1|0" and w.saves == 0


@test
def unreadable_save_is_never_overwritten():
    w = T.world(5000, None)
    w.read_error = "not_read"
    c = T.core(w)
    assert c.sync(c) is False
    assert tuple(c.buy(c, "a")) == (False, "not_ready")
    T.run(c)
    assert w.saves == 0
    w.read_error = None
    assert c.sync(c) is True


@test
def save_unavailable():
    w = T.world(5000, None)
    w.gen = None
    c = T.core(w)
    assert c.sync(c) is False and c.why == "unavailable"


@test
def unknown_lines_are_kept():
    w, c = fresh(payload="VCL|1|2\nP|a|1000|1|0\nZ|future|42")
    c.buy(c, "b")
    T.run(c)
    assert "Z|future|42" in w.payload and "P|a|1000|1|0" in w.payload and "P|b|2500|7|0" in w.payload


@test
def corrupted_text_is_refused():
    w = T.world(5000, "anything at all")
    c = T.core(w)
    assert c.sync(c) is False and c.readonly and c.why == "bad_header"
    assert w.saves == 0


@test
def size_limited_to_4096_bytes():
    many = lua.eval('(function() local t={} for i=1,400 do t[i]={id="prop-"..i,name="x",price=10} end return t end)()')
    w = T.world(10 ** 6, None)
    c = T.core(w, many)
    c.sync(c)
    owned = 0
    for i in range(1, 401):
        if not c.buy(c, "prop-%d" % i)[0]:
            break
        r = T.run(c, 3)
        if not r.ok:
            break
        owned += 1
    assert len(w.payload) <= 4096
    c2 = T.core(w, many)
    c2.sync(c2)
    assert len(list(c2.owned(c2).values())) >= 150   # what is saved can be read back


@test
def property_removed_from_catalog_can_still_be_sold():
    w, c = fresh(payload="VCL|1|2\nP|old|800|1|0")
    rows = list(c.listings(c).values())
    assert rows[-1].id == "old" and rows[-1].retired
    c.sell(c, "old")
    assert T.run(c).ok and w.money == 5800          # the whole price back


@test
def lock():
    w, c = fresh()
    c.buy(c, "a")
    T.run(c)
    assert tuple(c.set_locked(c, "a", True)) == (True, "ok") and "P|a|1000|7|1" in w.payload
    assert tuple(c.set_locked(c, "b", True)) == (False, "not_owned")


@test
def broken_clock_single_debit():
    # The in-game defect of 23/12/2026: os.time missing, the clock raised an error after the debit
    # and the purchase was debited again on every tick. A single debit, and the property is recorded.
    w, c = fresh(money=2000000)
    w.clock = lua.eval('function() local o = nil return o.time() end')
    c.buy(c, "a")
    r = T.run(c, 40)
    assert r.ok and w.debits == 1 and w.money == 1999000 and c.owns(c, "a")
    assert "P|a|1000|0|0" in w.payload


@test
def broken_log_and_display_single_debit():
    w, c = fresh(money=2000000)
    w.cap = 5000000
    w.boom.log = True
    w.boom.result = True
    c.buy(c, "a")
    T.run(c, 40)
    assert w.debits == 1 and c.owns(c, "a") and w.money == 1999000
    c.sell(c, "a")
    T.run(c, 40)
    assert w.credits == 1 and not c.owns(c, "a") and w.money == 1999800


@test
def broken_bank_nothing_moves():
    w, c = fresh()
    w.boom.debit = True
    c.buy(c, "a")
    r = T.run(c, T.Core.TRIES + 5)
    assert not r.ok and r.code == "bank_busy" and w.money == 5000 and not c.owns(c, "a")


@test
def internal_error_after_debit_never_a_second_debit():
    w, c = fresh(money=2000000)
    lua.globals().victim = c
    lua.execute("rawset(victim, '_own', function() error('internal fault') end)")
    c.buy(c, "a")
    r = T.run(c, 40)
    assert w.debits == 1 and w.money == 1999000
    assert not r.ok and r.code == "internal_error"
    assert "X|a|1000|2000000" in w.payload      # the purchase stays recorded as "started"
    lua.execute("rawset(victim, '_own', nil)")
    c2 = T.core(w)                               # on the next load, the balance decides: paid
    c2.sync(c2)
    assert c2.owns(c2, "a") and w.debits == 1


@test
def access_published_for_doors():
    w, c = fresh()
    rows = list(c.access(c).values())
    assert len(rows) == 1 and rows[0].id == "a" and rows[0].owned is False and rows[0].x == 1   # "b" has no entry
    c.buy(c, "a")
    T.run(c)
    assert list(c.access(c).values())[0].owned is True


# ---------------------------------------------------------------------------------------------
# Phase 2 (23/12/2026): regression tests for the ten situations requested by the project owner.
# Rule checked everywhere: never duplicated money, never a silent loss, never an inconsistent property.

def total(w, c, prices={"a": 1000, "b": 2500}):
    """Money + price paid for the owned properties: must never increase."""
    return w.money + sum(prices[i] for i in c.owned(c).values())


@test
def double_purchase_confirmation_single_debit():
    w, c = fresh()
    assert tuple(c.buy(c, "a")) == (True, "queued")
    assert tuple(c.buy(c, "a")) == (False, "busy")       # second press during the operation
    T.run(c)
    assert tuple(c.buy(c, "a")) == (False, "owned")      # second press afterwards
    T.run(c, 20)
    assert w.debits == 1 and w.money == 4000 and len(w.results) == 1


@test
def double_resale_confirmation_single_payout():
    w, c = fresh()
    c.buy(c, "b")
    T.run(c)
    assert tuple(c.sell(c, "b")) == (True, "queued")
    assert tuple(c.sell(c, "b")) == (False, "busy")
    T.run(c)
    assert tuple(c.sell(c, "b")) == (False, "not_owned")
    T.run(c, 20)
    assert w.credits == 1 and w.money == 4500


@test
def balance_just_enough_and_just_short():
    w, c = fresh(money=1000)
    c.buy(c, "a")
    assert T.run(c).ok and w.money == 0
    w, c = fresh(money=999)
    c.buy(c, "a")
    r = T.run(c)
    assert r.code == "insufficient" and r.detail == 1 and w.money == 999 and w.debits == 0 and w.payload is None


@test
def cap_reached_exactly_and_one_dollar_short():
    w, c = fresh()
    c.buy(c, "b")
    T.run(c)
    w.cap = w.money + 2000                               # exactly the room needed
    c.sell(c, "b")
    assert T.run(c).ok and w.money == w.cap
    w, c = fresh()
    c.buy(c, "b")
    T.run(c)
    w.cap = w.money + 1999
    c.sell(c, "b")
    r = T.run(c)
    assert r.code == "bank_full" and r.detail == 1 and c.owns(c, "b") and w.credits == 0
    assert "Y|" not in w.payload


@test
def resale_save_fails_before_payout():
    w, c = fresh()
    c.buy(c, "b")
    T.run(c)
    w.fail_save = 1
    c.sell(c, "b")
    r = T.run(c)
    assert r.code == "save_failed" and w.credits == 0 and c.owns(c, "b") and w.money == 2500


@test
def resale_failed_save_after_payout():
    w, c = fresh()
    c.buy(c, "b")
    T.run(c)
    c.sell(c, "b")
    c.sync(c)                                            # "Y" intent written
    assert "Y|b|2000|2500" in w.payload
    w.fail_save = 1
    r = T.run(c, 2)
    assert r.ok and w.credits == 1 and not c.owns(c, "b")
    assert "Y|b|2000|2500" in w.payload                  # on disk: still "started"
    T.run(c, T.Core.RETRY + 2)
    assert "Y|" not in w.payload and "P|b" not in w.payload and w.credits == 1


@test
def resale_interrupted_after_payout_is_found_on_load():
    # The game stops between the payout and the write: on load, the balance went up, the property goes.
    w, c = fresh(money=4500, payload="VCL|1|5\nP|b|2500|7|0\nY|b|2000|2500")
    assert not c.owns(c, "b") and "Y|" not in w.payload and "L|V|b|2000" in w.payload and w.credits == 0
    assert total(w, c) == 4500


@test
def resale_interrupted_before_payout_property_stays():
    w, c = fresh(money=2500, payload="VCL|1|5\nP|b|2500|7|0\nY|b|2000|2500")
    assert c.owns(c, "b") and "Y|" not in w.payload and w.credits == 0
    assert tuple(c.sell(c, "b")) == (True, "queued")     # and it can still be sold


@test
def partial_payout_taken_back_sale_cancelled():
    w, c = fresh()
    c.buy(c, "b")
    T.run(c)
    c.sell(c, "b")
    c.sync(c)                                            # check done: there was enough room
    w.cap = w.money + 500                                # then the room runs out before the payout
    r = T.run(c)
    assert not r.ok and r.code == "bank_full" and r.detail == 1500
    assert c.owns(c, "b") and w.money == 2500 and "Y|" not in w.payload
    assert any("PARTIAL" in l for l in w.logs.values())


@test
def partial_payout_not_taken_back_sold_and_announced():
    w, c = fresh()
    c.buy(c, "b")
    T.run(c)
    c.sell(c, "b")
    c.sync(c)
    w.cap = w.money + 500
    w.zero_debit = True                                  # taking it back fails
    r = T.run(c)
    assert r.ok and r.code == "partial" and r.detail == 500 and not c.owns(c, "b") and w.money == 3000
    assert w.credits == 1                                 # never the property AND the money, never two payouts


@test
def internal_error_after_payout_never_a_second_payout():
    w, c = fresh()
    c.buy(c, "b")
    T.run(c)
    lua.globals().victim = c
    lua.execute("rawset(victim, '_note', function() error('internal fault') end)")
    c.sell(c, "b")
    T.run(c, 40)
    assert w.credits == 1 and w.money == 4500
    lua.execute("rawset(victim, '_note', nil)")
    c2 = T.core(w)                                       # next load: the balance decides, sold
    c2.sync(c2)
    T.run(c2)
    assert not c2.owns(c2, "b") and w.credits == 1 and w.money == 4500


@test
def broken_recovery_no_endless_loop():
    w = T.world(4000, "VCL|1|3\nX|a|1000|5000")
    c = T.core(w)
    lua.globals().victim = c
    lua.execute("rawset(victim, '_own', function() error('internal fault') end)")
    T.run(c, 200)
    errors = [l for l in w.logs.values() if "INTERNAL_ERROR|recover" in l]
    assert len(errors) == T.Core.RECOVER, len(errors)
    assert "X|a|1000|5000" in w.payload and w.debits == 0 and w.credits == 0
    assert tuple(c.buy(c, "b")) == (False, "busy")       # until this is settled, nothing else


@test
def vise_outage_during_a_purchase_paid_but_not_yet_written():
    w, c = fresh()
    c.buy(c, "a")
    c.sync(c)
    w.fail_save = 1
    T.run(c, 2)                                          # paid, in memory only
    gen, w.gen = w.gen, None                             # VISE no longer answers
    assert c.sync(c) is False and tuple(c.buy(c, "b")) == (False, "not_ready")
    w.gen = gen                                          # VISE is back, same save
    T.run(c, T.Core.RETRY + 3)
    assert c.owns(c, "a") and w.debits == 1 and w.money == 4000
    assert "P|a|1000" in w.payload and "L|B|a|1000" in w.payload and "L|R" not in w.payload


@test
def vise_outage_during_a_pending_operation():
    w, c = fresh()
    w.busy = 5                                           # bank busy
    c.buy(c, "a")
    c.sync(c)
    gen, w.gen = w.gen, None
    T.run(c, 3)
    w.gen, w.busy = gen, 0
    r = T.run(c, 5)
    assert r.ok and w.debits == 1 and w.money == 4000 and c.owns(c, "a")


@test
def earlier_save_money_and_property_come_back_together():
    w, c = fresh()
    before_payload, before_money = w.payload, w.money
    c.buy(c, "a")
    T.run(c)
    after_payload = w.payload
    w.gen, w.payload, w.money = 1, before_payload, before_money      # save from before the purchase
    T.run(c)
    assert not c.owns(c, "a") and total(w, c) == 5000
    w.gen, w.payload, w.money = 2, after_payload, 4000               # save from after the purchase
    T.run(c)
    assert c.owns(c, "a") and total(w, c) == 5000


@test
def missing_data_means_new_game():
    for empty in (None, ""):
        w, c = fresh(payload=empty)
        assert c.ready and len(list(c.owned(c).values())) == 0 and w.saves == 0
        c.buy(c, "a")
        assert T.run(c).ok


@test
def corrupted_data_never_overwritten_never_an_error():
    bad = ["anything at all", "VCL", "VCL|x|y", "VCL|1|-4", "VCL|1|1e999", "VCL|0|1", "VCL|1.5|2", "\x00\x01\x02", "P|a|1000|7|0"]
    for text in bad:
        w = T.world(5000, text)
        c = T.core(w)
        assert c.sync(c) is False and c.readonly, text
        assert tuple(c.buy(c, "a")) == (False, "readonly")
        T.run(c, 10)
        assert w.payload == text and w.saves == 0 and w.debits == 0, text


@test
def damaged_lines_kept_and_reported():
    text = "VCL|1|4\nP|a|thousand|7|0\nP|A B|10|1|0\nX|a\nY|b|-5|0\nL|??|a|1|1\nP|b|2500|3|1"
    w, c = fresh(payload=text)
    assert c.owns(c, "b") and not c.owns(c, "a")
    assert any("LOAD_WARN|unknown_lines=5" in l for l in w.logs.values())
    c.set_locked(c, "b", False)
    for line in ("P|a|thousand|7|0", "P|A B|10|1|0", "X|a", "Y|b|-5|0", "L|??|a|1|1"):
        assert line in w.payload, line                   # nothing is thrown away


@test
def without_per_save_storage_nothing_is_sold():
    ports = (ROOT / "core" / "vcl_ports.luau").read_text(encoding="utf-8")
    pack = (ROOT / "core" / "vcl_pack.luau").read_text(encoding="utf-8")
    lua.globals().PORTS = ports
    lua.globals().PACK = pack
    lua.execute('package.preload["vcl_pack"] = (loadstring or load)(PACK, "pack")')
    lua.globals().NEARBY = (ROOT / "core" / "vcl_nearby.luau").read_text(encoding="utf-8")
    lua.execute('package.preload["vcl_nearby"] = (loadstring or load)(NEARBY, "nearby")')
    store = lua.eval('(function() vise = { gameui = {}, storage = { get = function() error("forbidden") end, set = function() error("forbidden") end } } '
                     'local P = (loadstring or load)(PORTS, "ports")() return P.store("x") end)()')
    assert store.kind == "none"
    w = T.world(5000, None)
    w.store = store
    c = T.core(w)
    assert c.sync(c) is False and c.why == "unavailable"
    assert tuple(c.buy(c, "a")) == (False, "not_ready") and w.debits == 0


@test
def random_sequence_of_operations_never_creates_money():
    import random
    rng = random.Random(20261223)
    for round_ in range(60):
        w, c = fresh(money=rng.choice([0, 900, 1000, 2600, 5000]))
        w.cap = rng.choice([3000, 5000, 1000000])
        start = total(w, c)
        for _ in range(40):
            op = rng.randrange(8)
            if op == 0: c.buy(c, rng.choice(["a", "b"]))
            elif op == 1: c.sell(c, rng.choice(["a", "b"]))
            elif op == 2: w.fail_save = rng.randrange(3)
            elif op == 3: w.busy = rng.randrange(4)
            elif op == 4: c.set_locked(c, rng.choice(["a", "b"]), rng.random() < .5)
            elif op == 5:
                c = T.core(w)                            # game restart on the written save
            T.run(c, rng.randrange(1, 4))
            assert total(w, c) <= start, (round_, total(w, c), start)
        w.fail_save, w.busy = 0, 0
        T.run(c, T.Core.RETRY + T.Core.TRIES + 5)
        c2 = T.core(w)
        T.run(c2, 5)
        assert sorted(c2.owned(c2).values()) == sorted(c.owned(c).values()), round_   # disk = memory
        assert "X|" not in w.payload and "Y|" not in w.payload if w.payload else True
        assert total(w, c2) <= start


# ---------------------------------------------------------------------------------------------
# Phase 3 (23/12/2026): several independent properties.

MULTI = """{
  { id = "a", name = "Apartment A", description = "Two rooms facing the courtyard.", price = 1000, resale = 700,
    entry = { x = 1, y = 2, z = 3 }, doors = { { x = 1, y = 2, z = 3 }, { x = 20, y = 2, z = 3 } },
    parking = { { x = 5, y = 5, z = 0, heading = 90 } } },
  { id = "b", name = "Apartment B", price = 2500, entry = { x = 100, y = 2, z = 3 } },
  { id = "c", name = "Villa C", price = 4000, entry = { x = 200, y = 2, z = 3 }, parking = { { x = 201, y = 9, z = 0 }, { x = 204, y = 9, z = 0 } } },
}"""


def multi(money=20000, payload=None):
    w = T.world(money, payload)
    c = T.core(w, lua.eval(MULTI))
    assert c.catalog_ok, list(c.catalog_errors.values())
    assert c.sync(c) is True
    return w, c


def row(c, i):
    return [r for r in c.listings(c).values() if r.id == i][0]


@test
def full_listing_of_a_property():
    w, c = multi()
    a = row(c, "a")
    assert a.description == "Two rooms facing the courtyard." and a.doors == 2 and a.parking == 1 and a.price == 1000
    assert row(c, "b").doors == 1 and row(c, "b").parking == 0 and row(c, "c").parking == 2
    assert len(list(c.access(c).values())) == 4            # one row per door: 2 + 1 + 1


@test
def invalid_catalog_listings_are_reported():
    bad = lua.eval('{ {id="a", name="A", price=10, resale=11}, {id="b", name="B", price=10, description=5}, '
                   '{id="c", name="C", price=10, doors={ {x=1,y=1} }}, {id="d", name="D", price=10, parking="no"}, '
                   '{id="e", name="E", price=10, entry={x=0,y=0,z=0}}, {id="f", name="F", price=10, entry={x=1,y=1,z=0}} }')
    ok, errors, _ = T.Core.check_catalog(bad)
    text = " / ".join(errors.values())
    assert not ok and "resale" in text and "description" in text and "doors 1" in text and "parking" in text
    assert "door closer than 3 m to a door of e" in text   # two properties, two doors at the same place


@test
def buying_a_property_does_not_touch_the_others():
    w, c = multi()
    c.buy(c, "b")
    T.run(c)
    assert sorted(c.owned(c).values()) == ["b"] and w.money == 17500
    assert not row(c, "a").owned and not row(c, "c").owned
    c.buy(c, "a")
    T.run(c)
    c.buy(c, "c")
    T.run(c)
    assert list(c.owned(c).values()) == ["b", "a", "c"] and w.money == 12500 and w.debits == 3
    for i in ("a", "b", "c"):
        assert ("P|%s|" % i) in w.payload


@test
def lock_per_property():
    w, c = multi()
    for i in ("a", "b", "c"):
        c.buy(c, i)
        T.run(c)
    c.set_locked(c, "b", True)
    state = {r.id: (r.owned, r.locked) for r in c.access(c).values()}
    assert state == {"a": (True, False), "b": (True, True), "c": (True, False)}
    c2 = T.core(w, lua.eval(MULTI))
    c2.sync(c2)
    assert row(c2, "b").locked and not row(c2, "a").locked and not row(c2, "c").locked


@test
def selling_a_property_does_not_touch_the_others():
    w, c = multi()
    for i in ("a", "b", "c"):
        c.buy(c, i)
        T.run(c)
    c.set_locked(c, "c", True)
    c.set_data(c, "a", "plan", "lounge=3x4")
    c.set_data(c, "c", "plan", "pool=1")
    c.sell(c, "b")
    T.run(c)
    assert list(c.owned(c).values()) == ["a", "c"] and row(c, "c").locked
    assert c.get_data(c, "a", "plan") == "lounge=3x4" and c.get_data(c, "c", "plan") == "pool=1"
    assert w.money == 20000 - 7500 + 2000                 # b: 80% of the price paid


@test
def resale_price_fixed_or_proportional_never_more_than_paid():
    w, c = multi()
    c.buy(c, "a")
    T.run(c)
    assert c.resale_price(c, "a") == 700                  # fixed price from the listing
    c.buy(c, "b")
    T.run(c)
    assert c.resale_price(c, "b") == 2000                 # 80% of the price paid
    # the listing changes after the purchase (price and resale raised): the resale never exceeds the price paid
    c.index["a"].resale = 5000
    assert c.resale_price(c, "a") == 1000
    lua.globals().victim = c
    lua.execute("victim.resale = 3")
    assert c.resale_price(c, "b") == 2500


@test
def layout_data_independent_and_persistent():
    w, c = multi()
    assert tuple(c.set_data(c, "a", "plan", "x")) == (False, "not_owned")
    c.buy(c, "a")
    T.run(c)
    c.buy(c, "c")
    T.run(c)
    assert tuple(c.set_data(c, "a", "plan", "lounge=3x4|kitchen=2x2")) == (True, "ok")   # "|" allowed in the value
    assert tuple(c.set_data(c, "a", "light", "warm")) == (True, "ok")
    assert tuple(c.set_data(c, "c", "plan", "pool=1")) == (True, "ok")
    assert tuple(c.set_data(c, "a", "Plan!", "x")) == (False, "bad_key")
    assert tuple(c.set_data(c, "a", "plan", "two\nlines")) == (False, "bad_value")
    assert tuple(c.set_data(c, "a", "plan", "x" * 513)) == (False, "bad_value")
    c2 = T.core(w, lua.eval(MULTI))
    c2.sync(c2)
    assert c2.get_data(c2, "a", "plan") == "lounge=3x4|kitchen=2x2" and c2.get_data(c2, "c", "plan") == "pool=1"
    assert list(c2.data_keys(c2, "a").values()) == ["light", "plan"] and c2.get_data(c2, "b", "plan") is None
    c2.set_data(c2, "a", "light", None)                   # delete a key
    assert list(c2.data_keys(c2, "a").values()) == ["plan"] and "D|a|light" not in w.payload
    c2.sell(c2, "a")
    T.run(c2)
    assert "D|a|" not in w.payload and "D|c|plan|pool=1" in w.payload
    c2.buy(c2, "a")                                        # bought again: the old layout does not come back
    T.run(c2)
    assert c2.get_data(c2, "a", "plan") is None


@test
def oversized_data_refused_without_breaking_anything():
    w, c = multi()
    c.buy(c, "a")
    T.run(c)
    done = 0
    for i in range(20):
        ok, code = c.set_data(c, "a", "k%d" % i, "v" * 400)
        if not ok:
            assert code == "too_large"
            break
        done += 1
    assert 5 < done < 12, done
    assert len(w.payload) <= 4096 and c.owns(c, "a")
    c2 = T.core(w, lua.eval(MULTI))                        # everything that was accepted can be read back
    c2.sync(c2)
    assert len(list(c2.data_keys(c2, "a").values())) == done
    c2.buy(c2, "b")                                        # and buying is still possible
    assert T.run(c2).ok and "P|b|" in w.payload


@test
def orphan_data_is_dropped():
    w, c = multi(payload="VCL|1|4\nP|a|1000|7|0\nD|a|plan|ok\nD|b|plan|ghost")
    assert c.get_data(c, "a", "plan") == "ok" and c.get_data(c, "b", "plan") is None
    c.set_locked(c, "a", True)
    assert "D|b|" not in w.payload and "D|a|plan|ok" in w.payload


@test
def parking_only_for_owned_properties():
    w, c = multi()
    assert len(list(c.parking(c).values())) == 0
    c.buy(c, "c")
    T.run(c)
    slots = list(c.parking(c).values())
    assert [(s.id, s.slot) for s in slots] == [("c", 1), ("c", 2)]
    c.buy(c, "a")
    T.run(c)
    assert len(list(c.parking(c).values())) == 3 and list(c.parking(c).values())[0].heading == 90


@test
def twenty_properties_in_one_save():
    entries = ", ".join('{ id = "lot.%02d", name = "Lot %d", price = %d, entry = { x = %d, y = 0, z = 0 } }' % (i, i, 1000 + i, i * 10) for i in range(20))
    w = T.world(1000000, None)
    c = T.core(w, lua.eval("{" + entries + "}"))
    assert c.catalog_ok and c.sync(c) is True
    for i in range(20):
        c.buy(c, "lot.%02d" % i)
        assert T.run(c).ok
        c.set_data(c, "lot.%02d" % i, "plan", "room=%d" % i)
    assert len(w.payload) <= 4096 and w.debits == 20
    c2 = T.core(w, lua.eval("{" + entries + "}"))
    c2.sync(c2)
    assert len(list(c2.owned(c2).values())) == 20 and c2.get_data(c2, "lot.07", "plan") == "room=7"
    c2.sell(c2, "lot.07")
    T.run(c2)
    assert len(list(c2.owned(c2).values())) == 19 and c2.get_data(c2, "lot.08", "plan") == "room=8"


@test
def room_choices_travel_with_the_save_game():
    w, c = fresh()
    rows = [dict(r) for r in c.access(c).values()]
    assert rows and all(r.get("room") is None for r in rows)
    assert tuple(c.set_data(c, "a", "room", "w2c1l3k0")) == (False, "not_owned")
    c.buy(c, "a")
    T.run(c)
    assert tuple(c.set_data(c, "a", "room", "w2c1l3k0")) == (True, "ok")
    rows = [dict(r) for r in c.access(c).values()]
    assert [r.get("room") for r in rows if r["id"] == "a"] and all(r.get("room") == "w2c1l3k0" for r in rows if r["id"] == "a")
    assert all(r.get("room") is None for r in rows if r["id"] != "a")
    w2, c2 = fresh(payload=w.payload)                      # the same save game, loaded again
    assert all(r.get("room") == "w2c1l3k0" for r in [dict(r) for r in c2.access(c2).values()] if r["id"] == "a")
    w3, c3 = fresh()                                       # another save game: nothing carried over
    assert all(r.get("room") is None for r in [dict(r) for r in c3.access(c3).values()])


@test
def old_save_without_data_read_back_as_is():
    # a save written before phase 3 (a single property, no D line) is read back unchanged
    w, c = multi(payload="VCL|1|18\nP|a|1000|0|1\nL|B|a|1000|0")
    assert c.owns(c, "a") and row(c, "a").locked and w.saves == 0


print("OK", len(passed), "tests:", ", ".join(passed))
