"""Static checks for standard Opcenter Model-Driven manifests. No network access."""
import json
import re
from collections import Counter

CONTENT_EXPR = re.compile(
    r"""\bcontents(?:\.([A-Za-z_]\w*)|\[\s*['"]([^'"]+)['"]\s*\])"""
)
ACTIVE_EXPR = re.compile(r"""\bactiveContent\s*[!=]={1,2}\s*['"]([^'"]+)['"]""")


def nodes(value):
    yield value
    if isinstance(value, dict):
        for item in value.values():
            yield from nodes(item)
    elif isinstance(value, list):
        for item in value:
            yield from nodes(item)


def checks(module, known_ids):
    ids = {s["id"] for s in module["states"]}
    prefix = "home." + str(module.get("name", "")).replace(".", "_") + "_"
    routes = set()
    for page in module["states"]:
        sid = page["id"]
        route = page.get("urlPrefix")
        if route:
            if route in routes:
                yield f"duplicate urlPrefix {route}"
            routes.add(route)
        blocks = page.get("contents", {})
        if not isinstance(blocks, dict):
            yield f"{sid}: contents must be an object"
            continue
        if page.get("layoutTemplate") in ("singleEntity", "masterDetails"):
            if sum(isinstance(b, dict) and b.get("master") is True for b in blocks.values()) != 1:
                yield f"{sid}: expected exactly one master"
        active = page.get("activeContent")
        if active and active not in blocks:
            yield f"{sid}: unknown activeContent {active}"
        action_ids = set()
        for key, block in blocks.items():
            where = f"{sid}/{key}"
            if not isinstance(block, dict) or not key or block.get("id") != key:
                yield f"{where}: content id must match its key"
                continue
            actions = block.get("actions", [])
            if not isinstance(actions, list):
                yield f"{where}: actions must be an array"
                continue
            for action in actions:
                aid = action.get("id") if isinstance(action, dict) else None
                if not isinstance(aid, str) or not aid.strip():
                    yield f"{where}: missing action id"
                elif aid in action_ids:
                    yield f"{sid}: duplicate action id {aid}"
                else:
                    action_ids.add(aid)
            for obj in nodes(block):
                if not isinstance(obj, dict):
                    continue
                tile = obj.get("tileConfig")
                if isinstance(tile, dict) and "propertyFields" in tile:
                    fields = tile["propertyFields"]
                    if not isinstance(fields, list) or any(not isinstance(x, dict) for x in fields):
                        yield f"{where}: tileConfig.propertyFields must be an array of objects"
                for name in ("query", "expression"):
                    expr = obj.get(name)
                    if isinstance(expr, str):
                        refs = [a or b for a, b in CONTENT_EXPR.findall(expr)]
                        for target in refs + ACTIVE_EXPR.findall(expr):
                            if target not in blocks:
                                yield f"{where}: unknown content {target} in {name}"
                for ref in obj.get("refreshAndSelectContents") or []:
                    target = ref.get("content") if isinstance(ref, dict) else ref
                    if isinstance(target, str) and target and target not in blocks:
                        yield f"{where}: unknown refresh content {target}"
                if obj.get("type") != "drill-down":
                    continue
                targets = [obj.get("destination")]
                targets += [s.get("name") for s in obj.get("destinationScreens") or []
                            if isinstance(s, dict)]
                for target in targets:
                    if not isinstance(target, str) or not target:
                        continue
                    full = "home." + target.removeprefix("home.")
                    # Other modules are resolved by the target application.
                    if (full.startswith(prefix) or full in known_ids) and full not in ids:
                        yield f"{where}: missing local drill-down target {full}"


def validate(module, original):
    if any(isinstance(obj, dict) and "$contentFile" in obj for obj in nodes(module)):
        raise ValueError("unresolved $contentFile in assembled module")
    known = {s["id"] for s in original["states"]} if original else set()
    previous = Counter(checks(original, known)) if original else Counter()
    current = Counter(checks(module, known))
    problems = current - previous
    if problems:
        raise ValueError(f"{sum(problems.values())} new issue(s): " + " | ".join(list(problems)[:6]))
    if current:
        print(f"WARNING: {sum(current.values())} pre-existing finding(s): " +
              " | ".join(list(current)[:3]))


def sequence_changes(label, before, after):
    old, new = set(before), set(after)
    added, removed = sorted(new - old), sorted(old - new)
    if added:
        print(f"+ {label}: {', '.join(added[:10])} ({len(added)})")
    if removed:
        print(f"- {label}: {', '.join(removed[:10])} ({len(removed)})")
    if [x for x in before if x in new] != [x for x in after if x in old]:
        print(f"~ {label}: order changed")


def changed(old, new):
    # Dict equality ignores order and considers True equal to 1.
    return json.dumps(old, ensure_ascii=False) != json.dumps(new, ensure_ascii=False)


def summary(module, original):
    pages = {s["id"]: s for s in module["states"]}
    total = sum(len(p.get("contents", {})) for p in pages.values())
    print(f"{len(pages)} screens, {total} contents")
    if not original:
        return
    previous = {s["id"]: s for s in original["states"]}
    sequence_changes("screens", previous, pages)
    if changed(dict(original, states=None), dict(module, states=None)):
        print("~ module metadata")
    for sid, page in pages.items():
        if sid not in previous:
            continue
        old = previous[sid]
        if changed(dict(old, contents=None), dict(page, contents=None)):
            print(f"~ {sid}: screen metadata")
        before, after = old.get("contents", {}), page.get("contents", {})
        sequence_changes(sid, before, after)
        for key, block in after.items():
            if key in before and changed(before[key], block):
                print(f"~ {sid}/{key}")
                sequence_changes(f"{sid}/{key} actions",
                                 [a["id"] for a in before[key].get("actions", []) if isinstance(a, dict) and a.get("id")],
                                 [a["id"] for a in block.get("actions", []) if isinstance(a, dict) and a.get("id")])
