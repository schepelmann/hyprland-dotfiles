#!/usr/bin/env python3
"""Print Thunderbird calendar events for a date range as JSON, for the
Quickshell calendar popup (CalendarPopup.qml).

    thunderbird-events.py 2026-01-01 2027-01-15
    → {"2026-11-05": [{"title", "time", "allDay", "color", "calendar"}, ...], ...}

Reads the profile's calendar-data/{cache,local}.sqlite. Thunderbird holds an
exclusive lock on them, so they are copied (with their WAL) to a temp dir
first. Only calendars that are enabled and have "Offline Support" on (or are
local) have events on disk. Repeat rules are expanded here (no dateutil):
FREQ DAILY/WEEKLY/MONTHLY/YEARLY with INTERVAL, COUNT, UNTIL, BYDAY,
BYMONTHDAY, plus EXDATE and moved/changed single occurrences.
"""
import calendar
import configparser
import json
import os
import re
import shutil
import sqlite3
import sys
import tempfile
from datetime import date, datetime, timedelta, timezone

ALLDAY = 8  # cal_events.flags bit
WEEKDAYS = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]


def profile_dir():
    root = os.path.expanduser("~/.thunderbird")
    ini = configparser.ConfigParser()
    ini.read(os.path.join(root, "profiles.ini"))
    # The install section names the profile Thunderbird actually uses.
    for s in ini.sections():
        if s.startswith("Install") and ini[s].get("Default"):
            return os.path.join(root, ini[s]["Default"])
    for s in ini.sections():
        if ini[s].get("Default") == "1" and ini[s].get("Path"):
            p = ini[s]["Path"]
            return p if ini[s].get("IsRelative") == "0" else os.path.join(root, p)
    sys.exit("no Thunderbird profile found")


def calendars(profile):
    """{cal_id: {name, color}} for enabled calendars, from prefs.js."""
    cals = {}
    pat = re.compile(r'user_pref\("calendar\.registry\.([^.]+)\.([\w.-]+)", (.*)\);')
    with open(os.path.join(profile, "prefs.js"), encoding="utf-8") as f:
        for line in f:
            m = pat.match(line)
            if m:
                cals.setdefault(m[1], {})[m[2]] = json.loads(m[3])
    return {
        cid: {"name": c.get("name", ""), "color": c.get("color", "#89b4fa")}
        for cid, c in cals.items()
        if not c.get("disabled", False)
    }


def to_local(us, tz):
    """PRTime (µs) → naive local wall-clock datetime."""
    if tz == "floating":  # stored as if it were UTC
        return datetime(1970, 1, 1) + timedelta(microseconds=us)
    return datetime.fromtimestamp(us / 1e6)


def parse_ical_time(v):
    v = v.split(":")[-1].strip()
    if "T" not in v:
        return datetime.strptime(v, "%Y%m%d") + timedelta(days=1, microseconds=-1)
    d = datetime.strptime(v.rstrip("Z"), "%Y%m%dT%H%M%S")
    if v.endswith("Z"):
        d = d.replace(tzinfo=timezone.utc).astimezone().replace(tzinfo=None)
    return d


def add_months(d, n):
    y, m = divmod(d.month - 1 + n, 12)
    return y + d.year, m + 1


def nth_weekday(y, m, wd, n):
    """n-th (1-based, negative from the end) weekday wd of a month, or None."""
    days = [d for d in range(1, calendar.monthrange(y, m)[1] + 1) if date(y, m, d).weekday() == wd]
    try:
        return days[n - 1] if n > 0 else days[n]
    except IndexError:
        return None


def candidates(start, rule):
    """Yield occurrence starts (ascending, unbounded) for an RRULE dict."""
    freq, iv = rule["FREQ"], int(rule.get("INTERVAL", 1))
    t = start.time()
    byday = [(int(x[:-2] or 0), WEEKDAYS.index(x[-2:])) for x in rule.get("BYDAY", "").split(",") if x]
    bymd = [int(x) for x in rule.get("BYMONTHDAY", "").split(",") if x]
    i = 0
    while True:
        if freq == "DAILY":
            yield start + timedelta(days=i * iv)
        elif freq == "WEEKLY":
            week = start.date() - timedelta(days=start.weekday()) + timedelta(weeks=i * iv)
            for wd in sorted(w for _, w in byday) or [start.weekday()]:
                yield datetime.combine(week + timedelta(days=wd), t)
        elif freq in ("MONTHLY", "YEARLY"):
            if freq == "MONTHLY":
                months = [add_months(start, i * iv)]
            else:
                y = start.year + i * iv
                months = [(y, int(m)) for m in rule.get("BYMONTH", str(start.month)).split(",")]
            for y, m in months:
                last = calendar.monthrange(y, m)[1]
                if byday:
                    days = [nth_weekday(y, m, wd, n or 1) for n, wd in byday] if any(n for n, _ in byday) else \
                        [d for d in range(1, last + 1) if date(y, m, d).weekday() in {w for _, w in byday}]
                else:
                    days = [d if d > 0 else last + d + 1 for d in bymd] or [start.day]
                for d in sorted(d for d in days if d and 1 <= d <= last):
                    yield datetime.combine(date(y, m, d), t)
        else:
            yield start
            return
        i += 1


def occurrences(start, rule_lines, lo, hi):
    rrule, exdates = None, set()
    for line in rule_lines:
        if line.startswith("RRULE"):
            rrule = dict(p.split("=", 1) for p in line.split(":", 1)[1].split(";"))
        elif line.startswith("EXDATE"):
            for v in line.split(":", 1)[1].split(","):
                exdates.add(parse_ical_time(v.strip()).date() if "T" not in v else parse_ical_time(v.strip()))
    if not rrule:
        return [start]
    until = parse_ical_time(rrule["UNTIL"]) if "UNTIL" in rrule else None
    count = int(rrule["COUNT"]) if "COUNT" in rrule else None
    out, n = [], 0
    for occ in candidates(start, rrule):
        if occ < start:
            continue
        if (until and occ > until) or (count is not None and n >= count) or occ > hi:
            break
        n += 1
        if occ >= lo and occ not in exdates and occ.date() not in exdates:
            out.append(occ)
    return out


def snapshot(profile, tmp):
    paths = []
    for name in ("cache.sqlite", "local.sqlite"):
        src = os.path.join(profile, "calendar-data", name)
        if not os.path.exists(src):
            continue
        for suffix in ("", "-wal"):
            if os.path.exists(src + suffix):
                shutil.copy(src + suffix, os.path.join(tmp, name + suffix))
        paths.append(os.path.join(tmp, name))
    return paths


def main():
    lo = datetime.fromisoformat(sys.argv[1])
    hi = datetime.fromisoformat(sys.argv[2])
    profile = profile_dir()
    cals = calendars(profile)
    days = {}

    def add(day, ev):
        days.setdefault(day.isoformat(), []).append(ev)

    with tempfile.TemporaryDirectory(dir=os.environ.get("XDG_RUNTIME_DIR")) as tmp:
        for db in snapshot(profile, tmp):
            con = sqlite3.connect(db)
            rules = {}
            for cid, item, s in con.execute("select cal_id, item_id, icalString from cal_recurrence"):
                rules.setdefault((cid, item), []).append(s.strip())
            rows = con.execute(
                "select cal_id, id, title, event_start, event_end, event_start_tz, event_end_tz,"
                " flags, recurrence_id, recurrence_id_tz, ical_status from cal_events")
            base, overrides = [], {}
            for r in rows:
                if r[0] not in cals:
                    continue
                if r[8] is not None:  # a moved/changed single occurrence
                    overrides.setdefault((r[0], r[1]), {})[to_local(r[8], r[9] or r[5])] = r
                else:
                    base.append(r)

            for cid, iid, title, s, e, stz, etz, flags, _, _, status in base:
                start, end = to_local(s, stz), to_local(e, etz)
                dur = end - start
                ov = overrides.get((cid, iid), {})
                occs = occurrences(start, rules.get((cid, iid), []), lo - dur, hi)
                items = []
                for o in occs:
                    if o in ov:
                        r = ov.pop(o)
                        items.append((r[2], to_local(r[3], r[5]), to_local(r[4], r[6]), r[7], r[10]))
                    else:
                        items.append((title, o, o + dur, flags, status))
                # Overrides moved here from outside the generated window.
                for r in ov.values():
                    items.append((r[2], to_local(r[3], r[5]), to_local(r[4], r[6]), r[7], r[10]))

                for t, os_, oe, fl, st in items:
                    if st == "CANCELLED":
                        continue
                    allday = bool(fl & ALLDAY)
                    ev = {
                        "title": (t or "").strip(),
                        "time": "" if allday else os_.strftime("%H:%M"),
                        "allDay": allday,
                        "color": cals[cid]["color"],
                        "calendar": cals[cid]["name"],
                    }
                    # Every day the event touches (end is exclusive).
                    d = os_.date()
                    last = max(d, (oe - timedelta(microseconds=1)).date())
                    while d <= last:
                        if lo.date() <= d <= hi.date():
                            add(d, ev)
                        d += timedelta(days=1)
            con.close()

    for evs in days.values():
        evs.sort(key=lambda e: (not e["allDay"], e["time"], e["title"]))
    json.dump(days, sys.stdout, ensure_ascii=False)


if __name__ == "__main__":
    main()
