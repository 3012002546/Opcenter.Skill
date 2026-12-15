"""Work on one Model-Driven screen or content at a time. Python 3.9+, standard library."""
import argparse
import hashlib
import json
import os
import re
import tempfile
from decimal import Decimal
from pathlib import Path

from mdui_checks import summary, validate


def unique(pairs):
    data = {}
    for key, value in pairs:
        if key in data:
            raise ValueError(f"duplicate JSON key: {key}")
        data[key] = value
    return data


def invalid(value):
    raise ValueError(f"invalid JSON value: {value}")


def checked_float(token):
    number = float(token)
    if Decimal(str(number)) != Decimal(token):
        raise ValueError(f"cannot represent this number without loss: {token}")
    return number


decoder = json.JSONDecoder(object_pairs_hook=unique, parse_constant=invalid, parse_float=checked_float)


def decode(raw, name):
    try:
        return decoder.decode(raw.decode("utf-8-sig"))
    except ValueError as exc:
        raise ValueError(f"{name}: {exc}") from exc


def pretty(value):
    return json.dumps(value, ensure_ascii=False, indent=2, allow_nan=False)


def screens(module):
    if not isinstance(module, dict) or not isinstance(module.get("states"), list):
        raise ValueError("expected a module with an ordered states array")
    ids = set()
    for i, page in enumerate(module["states"]):
        key = page.get("id") if isinstance(page, dict) else None
        if not isinstance(key, str) or not key.strip() or key in ids:
            raise ValueError(f"states[{i}]: missing or duplicate id {key!r}")
        ids.add(key)
    return module["states"]


def filename(i, page, module):
    prefix = str(module.get("name", "")).replace(".", "_") + "_"
    short = page["id"].removeprefix("home.").removeprefix(prefix)
    label = re.sub(r"[^A-Za-z0-9_-]+", "-", short).strip("-")[-64:]
    return f"{i+1:03d}-{label or 'screen'}.json"


def content_filename(screen_file, i, key):
    label = re.sub(r"[^A-Za-z0-9_-]+", "-", key).strip("-")[-56:]
    return f"{Path(screen_file).stem}.contents/{i+1:03d}-{label or 'content'}.json"


def content_path(folder, screen_file, name):
    directory = Path(screen_file).stem + ".contents"
    if (not isinstance(name, str) or not name.startswith(directory + "/")
            or not re.fullmatch(r"[\w.-]+\.json", name[len(directory)+1:])
            or (folder / name).resolve() != folder.resolve() / name):
        raise ValueError(f"{screen_file}: expected a local file under {directory}: {name!r}")
    return folder / name


def load_part(path, inputs):
    raw = path.read_bytes()
    if inputs is not None:
        if path in inputs:
            raise ValueError(f"repeated part: {path}")
        inputs[path] = hashlib.sha256(raw).digest()
    return decode(raw, path)


def check_inputs(folder, inputs):
    """Refuse unindexed screens/tabs. Leave locale files and unrelated JSON alone."""
    for path in folder.glob("*.json"):
        if path in inputs or not path.is_file() or path.is_symlink():
            continue
        if re.match(r"^\d{3,}-", path.name):
            raise ValueError(f"unindexed screen: {path.name}")
        try:
            other = decode(path.read_bytes(), path)
        except ValueError:
            continue
        if isinstance(other, dict) and "id" in other and ("contents" in other or "layoutTemplate" in other):
            raise ValueError(f"unindexed screen: {path.name}")
    for path in folder.glob("*.contents/*.json"):
        if path not in inputs:
            raise ValueError(f"unindexed content: {path.relative_to(folder)}")
    for path, expected in inputs.items():
        if hashlib.sha256(path.read_bytes()).digest() != expected:
            raise ValueError(f"input changed during merge: {path}")


def resolve_contents(folder, screen_file, page, inputs=None):
    if not isinstance(page, dict) or not isinstance(page.get("contents"), dict):
        return
    for key, ref in page["contents"].items():
        if not isinstance(ref, dict) or "$contentFile" not in ref:
            continue
        if len(ref) != 1:
            raise ValueError(f"{screen_file}: cannot mix reference and inline fields in {key}")
        path = content_path(folder, screen_file, ref["$contentFile"])
        if not path.is_file():
            raise ValueError(f"{screen_file}: missing file for {key}: {path}")
        content = load_part(path, inputs)
        if (not isinstance(content, dict) or "$contentFile" in content
                or content.get("id") != key):
            raise ValueError(f"{path}: expected content for {key}")
        page["contents"][key] = content


def separate_contents(folder, screen_file, page):
    contents = page.get("contents")
    if not isinstance(contents, dict) or not contents:
        raise ValueError(f"{page['id']}: no contents to split")
    refs = {}
    for i, (key, content) in enumerate(contents.items()):
        if (not isinstance(content, dict) or "$contentFile" in content
                or content.get("id") != key):
            raise ValueError(f"{screen_file}: expected inline content for {key}")
        refs[key] = {"$contentFile": content_filename(screen_file, i, key)}
    (folder / (Path(screen_file).stem + ".contents")).mkdir()
    for key, ref in refs.items():
        path = content_path(folder, screen_file, ref["$contentFile"])
        with path.open("xb") as stream:
            stream.write((pretty(contents[key]) + "\n").encode())
    return dict(page, contents=refs)


def split(source, folder, contents=()):
    raw = source.read_bytes()
    module = decode(raw, source)
    pages = screens(module)
    missing = set(contents) - {p["id"] for p in pages}
    if missing:
        raise ValueError(f"unknown screen ids: {sorted(missing)}")
    files = [filename(i, page, module) for i, page in enumerate(pages)]
    module["states"] = files
    index = {"sourceSha256": hashlib.sha256(raw).hexdigest(), "module": module}
    folder.mkdir(parents=True, exist_ok=False)
    for name, page in zip(files, pages):
        if page["id"] in contents:
            page = separate_contents(folder, name, page)
        (folder / name).write_bytes((pretty(page) + "\n").encode())
    (folder / "module.json").write_bytes((pretty(index) + "\n").encode())
    print(f"{len(files)} screens -> {folder / 'module.json'}")


def read_parts(folder, *, resolve=True, inputs=None):
    index_path = folder / "module.json"
    index = load_part(index_path, inputs)
    if "sourceSha256" in index and not re.fullmatch(r"[0-9a-f]{64}", str(index["sourceSha256"])):
        raise ValueError("invalid sourceSha256")
    module = index["module"]
    files = module["states"]
    if not isinstance(files, list):
        raise ValueError("module.states must list screen files in order")
    pages = []
    for name in files:
        if (not isinstance(name, str) or not re.fullmatch(r"[\w.-]+\.json", name)
                or (folder / name).resolve().parent != folder.resolve()):
            raise ValueError(f"expected a local screen filename: {name!r}")
        page = load_part(folder / name, inputs)
        if resolve:
            resolve_contents(folder, name, page, inputs)
        pages.append(page)
    module["states"] = pages
    screens(module)
    return module, files, index.get("sourceSha256")


def expand(folder, screen_id):
    """Opt in after splitting or copying an inline template."""
    module, files, _ = read_parts(folder, resolve=False)
    for name, page in zip(files, module["states"]):
        if page["id"] == screen_id:
            reduced = separate_contents(folder, name, page)
            path = folder / name
            temp = path.with_suffix(".json.new")
            with temp.open("xb") as stream:
                stream.write((pretty(reduced) + "\n").encode())
            temp.replace(path)
            print(f"{len(reduced['contents'])} contents -> {path}")
            return
    raise ValueError(f"unknown screen id: {screen_id}")


def listing(source, match, contents=None):
    if source.is_dir():
        module, files, _ = read_parts(source, resolve=False)
    else:
        module = decode(source.read_bytes(), source)
        files = [filename(i, page, module) for i, page in enumerate(screens(module))]
    for name, page in zip(files, module["states"]):
        blocks = page.get("contents") or {}
        if contents is not None:
            if page["id"] != contents:
                continue
            for key, block in blocks.items():
                if "$contentFile" in block:
                    info = block["$contentFile"]
                else:
                    info = f"inline {len(pretty(block).encode())} B"
                row = f"{key}\t{info}"
                if match.casefold() in row.casefold():
                    print(row)
            return
        row = (f"{name}\t{page['id']}\t{page.get('layoutTemplate', '')}"
               f"\t{page.get('title', '')}\t{len(blocks)} contents")
        if match.casefold() in row.casefold():
            print(row)
    if contents is not None:
        raise ValueError(f"unknown screen id: {contents}")


def skip(text, pos):
    return re.compile(r"\s*").match(text, pos).end()


def members(text, start):
    """Locate direct JSON object values, skipping nested objects and quoted strings."""
    pos = skip(text, start + 1)
    while text[pos] != "}":
        key, pos = decoder.raw_decode(text, pos)
        pos = skip(text, skip(text, pos) + 1)
        yield key, pos
        _, end = decoder.raw_decode(text, pos)
        pos = skip(text, end)
        if text[pos] == ",":
            pos = skip(text, pos + 1)


def page_spans(text):
    start = next(i for k, i in members(text, text.index("{")) if k == "states")
    pos = skip(text, start + 1)
    while text[pos] != "]":
        _, end = decoder.raw_decode(text, pos)
        yield pos, end
        pos = skip(text, end)
        if text[pos] == ",":
            pos = skip(text, pos + 1)


def edits(text, start, end, old, new):
    if pretty(old) == pretty(new):
        return
    # When only individual tabs change, leave sibling formatting intact.
    before, after = old.get("contents"), new.get("contents")
    if (isinstance(before, dict) and isinstance(after, dict) and list(before) == list(after)
            and list(old) == list(new)
            and all(pretty(old[k]) == pretty(new[k]) for k in old if k != "contents")):
        offset = next(i for k, i in members(text, start) if k == "contents")
        for key, pos in members(text, offset):
            if pretty(before[key]) != pretty(after[key]):
                _, stop = decoder.raw_decode(text, pos)
                yield pos, stop, after[key]
    else:
        yield start, end, new


def load_base(base, digest, inputs):
    if not digest:
        if base:
            raise ValueError("--base requires a split workspace")
        return None, None
    if not base:
        raise ValueError("pass --base with the original .mdui")
    raw = base.read_bytes()
    if hashlib.sha256(raw).hexdigest() != digest:
        raise ValueError("source changed since split; split the current file again")
    inputs[base] = bytes.fromhex(digest)
    original = decode(raw, base)
    screens(original)
    return original, raw


def render(module, original, raw):
    if original is None:
        return (pretty(module) + "\n").encode()
    pages = screens(original)
    updated = module["states"]
    text = raw.decode("utf-8")
    newline = "\r\n" if "\r\n" in text else "\n"
    # Keep all untouched bytes for in-place screen edits, including BOM and line endings.
    if (list(original) != list(module) or len(pages) != len(updated)
            or any(pretty(original[k]) != pretty(module[k]) for k in original if k != "states")):
        start = text.index("{")
        end = text.rindex("}") + 1
        return (text[:start] + pretty(module).replace("\n", newline) + text[end:]).encode()
    parts, cursor = [], 0
    for (start, end), old, new in zip(page_spans(text), pages, updated):
        for pos, stop, value in edits(text, start, end, old, new):
            prefix = text[text.rfind("\n", 0, pos) + 1:pos]
            indent = re.match(r"[ \t]*", prefix).group()
            parts.extend([text[cursor:pos], pretty(value).replace("\n", newline + indent)])
            cursor = stop
    return ("".join(parts) + text[cursor:]).encode()


def assemble(folder, base):
    inputs = {}
    module, _, digest = read_parts(folder, inputs=inputs)
    original, raw = load_base(base, digest, inputs)
    validate(module, original)
    data = render(module, original, raw)
    if pretty(decode(data, "assembled module")) != pretty(module):
        raise ValueError("round-trip check failed")
    check_inputs(folder, inputs)
    summary(module, original)
    print(f"SHA256 {hashlib.sha256(data).hexdigest()}")
    return data, inputs


def join(folder, output, base=None, expected=None):
    if output.suffix.lower() != ".mdui":
        raise ValueError("expected a new .mdui output path")
    data, inputs = assemble(folder, base)
    if expected is not None and hashlib.sha256(data).hexdigest() != expected.lower():
        raise ValueError("result differs from preview; check the workspace again")
    # Publish only a verified, complete file. Never replace an existing output.
    stream = tempfile.NamedTemporaryFile(dir=output.parent, delete=False)
    staged = Path(stream.name)
    try:
        with stream:
            stream.write(data)
        if staged.read_bytes() != data:
            raise ValueError("staged file verification failed")
        check_inputs(folder, inputs)
        if os.name == "nt":
            os.rename(staged, output)
            staged = None
        else:
            os.link(staged, output)
    finally:
        if staged is not None:
            staged.unlink(missing_ok=True)
    print(f"Created {output}")


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    actions = cli.add_subparsers(dest="action", required=True)
    ls = actions.add_parser("list", help="show screen or content summaries only")
    ls.add_argument("source", type=Path)
    ls.add_argument("--match", default="")
    ls.add_argument("--contents", metavar="SCREEN_ID", help="list contents of one screen")
    sp = actions.add_parser("split", help="extract each states[] element into a new folder")
    sp.add_argument("source", type=Path)
    sp.add_argument("folder", type=Path)
    sp.add_argument("--contents", metavar="SCREEN_ID", action="append", default=[],
                    help="split contents for this exact screen id; repeat for more screens")
    ex = actions.add_parser("expand", help="split one inline screen in an existing workspace")
    ex.add_argument("folder", type=Path)
    ex.add_argument("screen_id")
    check = actions.add_parser("check", help="validate and preview the exact merge without writing")
    check.add_argument("folder", type=Path)
    check.add_argument("--base", type=Path)
    merge = actions.add_parser("join", help="assemble a new standard .mdui")
    merge.add_argument("folder", type=Path)
    merge.add_argument("output", type=Path)
    merge.add_argument("--base", type=Path)
    merge.add_argument("--expect-sha256", help="require the exact result reported by check")
    args = cli.parse_args()
    try:
        if args.action == "list":
            listing(args.source, args.match, args.contents)
        elif args.action == "split":
            split(args.source, args.folder, args.contents)
        elif args.action == "expand":
            expand(args.folder, args.screen_id)
        elif args.action == "check":
            assemble(args.folder, args.base)
        else:
            join(args.folder, args.output, args.base, args.expect_sha256)
    except (ValueError, OSError, KeyError, TypeError) as exc:
        cli.error(str(exc))


if __name__ == "__main__":
    main()
