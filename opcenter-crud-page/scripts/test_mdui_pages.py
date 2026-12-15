"""Offline regression. Optional arguments are existing read-only .mdui files."""
import contextlib
import hashlib
import io
import json
import shutil
import sys
import tempfile
from pathlib import Path
from unittest.mock import patch

import mdui_pages as pages
from mdui_pages import assemble, expand, join, listing, read_parts, split

ASSETS = Path(__file__).resolve().parents[1] / 'assets' / 'mdui'


def rejected(fn, *args):
    try:
        fn(*args)
    except (ValueError, FileExistsError):
        return
    raise AssertionError(f"{fn.__name__} did not reject {args}")


def round_trip(source):
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        work = root / 'work'
        out = root / 'result.mdui'
        raw = source.read_bytes()
        original = json.loads(raw)
        split(source, work)
        join(work, out, source)
        assert out.read_bytes() == raw
        rejected(split, source, work)
        rejected(join, work, out, source)
        module, files, _ = read_parts(work)
        assert module == original
        if files:
            index = len(files) // 2
            page = module['states'][index]
            page['title'] = '示例 [ "states" ]'
            (work / files[index]).write_text(json.dumps(page), encoding='utf8')
            changed = root / 'changed.mdui'
            join(work, changed, source)
            assert json.loads(changed.read_bytes()) == module
            rejected(join, work, root / 'stale.mdui', changed)
            if len(files) > 1:
                page['id'] = module['states'][0]['id']
                (work / files[index]).write_text(json.dumps(page), encoding='utf8')
                rejected(join, work, root / 'duplicate.mdui', source)
        assert source.read_bytes() == raw
        return len(files)


def content_round_trip(source):
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        work = root / 'parts'
        raw = source.read_bytes()
        original = json.loads(raw)
        ids = [p['id'] for p in original['states'] if p.get('contents')]
        split(source, work, ids)
        out = root / 'unchanged.mdui'
        join(work, out, source)
        assert out.read_bytes() == raw
        module, files, _ = read_parts(work, resolve=False)
        count = 0
        for page, expected in zip(module['states'], original['states']):
            for key, ref in page.get('contents', {}).items():
                part = work / ref['$contentFile']
                assert json.loads(part.read_bytes()) == expected['contents'][key]
                count += 1
        if ids:
            page = max(module['states'], key=lambda p: len(p.get('contents', {})))
            target = next(p for p in original['states'] if p['id'] == page['id'])
            key = list(page['contents'])[-1]
            part = work / page['contents'][key]['$contentFile']
            target['contents'][key]['title'] = 'changed content'
            part.write_text(json.dumps(target['contents'][key]), encoding='utf8')
            changed = root / 'changed.mdui'
            join(work, changed, source)
            result = json.loads(changed.read_bytes())
            assert result == original
            assert [list(p.get('contents', {})) for p in result['states']] == [
                list(p.get('contents', {})) for p in original['states']]
        assert source.read_bytes() == raw
        return count


def mixed_contents(root):
    source = root / 'tabs.mdui'
    tabs = {'Master': {'id': 'Master', 'query': 'keep spacing'}}
    for i in range(50):
        key = f'Tab{i}'
        tabs[key] = {'id': key, 'query': 'parent.Id', 'actions': [{'id': f'Edit{i}'}]}
    original = {'states': [{'id': 'home.List', 'contents': {'Grid': {'id': 'Grid'}}},
                           {'id': 'home.Details', 'contents': tabs}]}
    raw = b'\xef\xbb\xbf' + json.dumps(original, separators=(',', ':')).encode() + b'\r\n'
    source.write_bytes(raw)
    work = root / 'tabs'
    rejected(split, source, work, ['home.Missing'])
    split(source, work)
    expand(work, 'home.Details')
    rejected(expand, work, 'home.Details')
    module, files, _ = read_parts(work, resolve=False)
    assert module['states'][0] == original['states'][0]
    detail = module['states'][1]
    ref = detail['contents']['Tab28']
    part = work / ref['$contentFile']
    with contextlib.redirect_stdout(io.StringIO()) as log:
        listing(work, 'Tab28', 'home.Details')
    assert log.getvalue().splitlines() == ['Tab28\t' + ref['$contentFile']]
    old = json.dumps(tabs['Tab28'], separators=(',', ':')).encode()
    tabs['Tab28']['query'] = 'modified'
    part.write_text(json.dumps(tabs['Tab28']), encoding='utf8')
    out = root / 'patched.mdui'
    join(work, out, source)
    before, after = raw.split(old)
    assert out.read_bytes().startswith(before) and out.read_bytes().endswith(after)
    assert json.loads(out.read_bytes()) == original
    part.write_text('{"id":"Wrong"}', encoding='utf8')
    rejected(join, work, root / 'wrong.mdui', source)
    for invalid in ['../outside.json', '002-Details.contents/../test.json',
                    '002-Details.contents/missing.json']:
        ref['$contentFile'] = invalid
        (work / files[1]).write_text(json.dumps(detail), encoding='utf8')
        rejected(join, work, root / 'bad-ref.mdui', source)
        assert not (root / 'bad-ref.mdui').exists()


def merge_checks(root):
    work = root / "review"
    shutil.copytree(ASSETS / "list-detail", work)
    detail = work / "GroupDetails.json"
    item = work / "GroupDetails.contents" / "003-Items.json"
    group = work / "GroupList.json"
    original = json.loads(group.read_bytes())
    out = root / "candidate.mdui"

    def fail(path, mutate, message):
        raw = path.read_bytes()
        obj = json.loads(raw)
        mutate(obj)
        path.write_text(json.dumps(obj), encoding="utf8")
        try:
            join(work, out)
        except ValueError as exc:
            assert message in str(exc), str(exc)
        else:
            raise AssertionError(message)
        assert not out.exists()
        path.write_bytes(raw)

    fail(item, lambda c: c.pop("id"), "expected content")
    fail(item, lambda c: c["actions"][0].update(id=c["actions"][1]["id"]), "duplicate action")
    fail(item, lambda c: c.update(query="contents['Missing'].selectedItem.Id"), "unknown content")
    fail(item, lambda c: c.update(ghost={"$contentFile": "stray.json"}), "unresolved")
    fail(item, lambda c: c["blueprintSettings"]["tileConfig"].update(propertyFields=["Name"]),
         "propertyFields")
    fail(item, lambda c: c["actions"][0]["behavior"]["onExit"].update(
        refreshAndSelectContents=[{"content": "OldTab"}]), "unknown refresh")
    fail(detail, lambda p: p.update(activeContent="Missing"), "unknown activeContent")
    fail(detail, lambda p: p.update(id="home.Demo_Catalog_Entries_Renamed"), "missing local")
    fail(detail, lambda p: p.update(urlPrefix=original["urlPrefix"]), "duplicate urlPrefix")
    fail(detail, lambda p: p["contents"].pop("Items"), "unindexed content")
    fail(group, lambda p: p["contents"]["Master"].update(master=False), "one master")
    fail(group, lambda p: p["contents"]["Master"].update(id="Wrong"), "content id")
    fail(work / "module.json", lambda d: d["module"]["states"].remove("GroupList.json"),
         "unindexed screen")
    extra = item.with_name("NewTab.json")
    extra.write_bytes(b'{"id":"NewTab","actions":[]}')
    rejected(join, work, out)
    assert not out.exists()

    # Add a tab and reorder. A later edit must invalidate an approved preview.
    screen = json.loads(detail.read_bytes())
    refs = screen["contents"]
    screen["contents"] = {"Master": refs["Master"],
                          "NewTab": {"$contentFile": "GroupDetails.contents/NewTab.json"},
                          "Items": refs["Items"], "Overview": refs["Overview"]}
    detail.write_text(json.dumps(screen), encoding="utf8")
    preview, _ = assemble(work, None)
    digest = hashlib.sha256(preview).hexdigest()
    extra.write_bytes(b'{"id":"NewTab","title":"Revised"}')
    rejected(join, work, out, None, digest)
    assert not out.exists()

    # Simulate a concurrent edit after assembly, before the final write.
    real_check = pages.check_inputs
    def simulate_change(folder, inputs):
        real_check(folder, inputs)
        extra.write_bytes(b'{"id":"NewTab","title":"Changed again"}')
    with patch.object(pages, "check_inputs", simulate_change):
        rejected(join, work, out)
    assert not out.exists()
    preview, _ = assemble(work, None)
    join(work, out, expected=hashlib.sha256(preview).hexdigest())
    assert out.read_bytes() == preview
    assert list(json.loads(preview)["states"][1]["contents"]) == list(screen["contents"])
    assert b"$contentFile" not in preview and b"sourceSha256" not in preview

    # Intentional removal and page reorder preserve original BOM and newlines.
    base = root / "base.mdui"
    base.write_bytes(b'\xef\xbb\xbf' + preview.replace(b'\n', b'\r\n'))
    reordered = root / "reordered"
    split(base, reordered)
    index = reordered / "module.json"
    data = json.loads(index.read_bytes())
    data["module"]["states"].reverse()
    data["module"]["title"] = "Changed"
    index.write_text(json.dumps(data), encoding="utf8")
    path = reordered / data["module"]["states"][0]
    state = json.loads(path.read_bytes())
    del state["contents"]["NewTab"]
    path.write_text(json.dumps(state), encoding="utf8")
    with contextlib.redirect_stdout(io.StringIO()) as log:
        result, _ = assemble(reordered, base)
    assert "order changed" in log.getvalue() and "NewTab" in log.getvalue()
    assert result.startswith(b'\xef\xbb\xbf') and result.endswith(b'\r\n')
    assert json.loads(result)["states"][0] == state


def check_detail_toolbar(source, key, parent, search, sort, groups):
    detail = json.loads(source.read_bytes())['states'][-1]['contents'][key]
    assert not detail['master'] and detail['multiplicity'] == 'many'
    assert detail['query'] == '$filter=' + parent + " eq {{contents['Master'].selectedItem.Id}}"
    settings = detail['blueprintSettings']
    assert settings['viewMode'] == 'g' and settings['viewOptions'] == 'gm'
    assert settings['filterBarOptions'] == 'sqg' and not settings['filterEnabled']
    assert settings['serverSidePagination'] and settings['enablePaging']
    assert settings['defaultSortingField'] == sort and settings['sortingDirection'] == 'asc'
    columns = {column['field'] for column in settings['gridConfig']['columnDefs']}
    props = {prop['name']: prop for prop in detail['properties']}
    assert {name for name, prop in props.items() if prop.get('sortable')} == columns
    assert {name for name, prop in props.items() if prop.get('searchable')} == {search}
    assert {name for name, prop in props.items() if prop.get('groupable')} == groups
    assert groups | {sort, search} <= columns and props[search]['type'] == 'String'
    tile = settings['tileConfig']
    assert tile['titleField'] == search and tile['propertyFields']
    for field in tile['propertyFields']:
        assert field['field'] in columns and field['displayName'] == props[field['field']]['label']
    content_round_trip(source)


def run():
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        mixed_contents(root)
        merge_checks(root)
        for name in ('single', 'specifications', 'list-detail'):
            output = root / (name + '.mdui')
            join(ASSETS / name, output)
            round_trip(output)
        check_detail_toolbar(root / 'specifications.mdui', 'SpecificationLines', 'MaterialId',
                             'SpecName01', 'SpecName01', {'SpecName01', 'SpecName02'})
        check_detail_toolbar(output, 'Items', 'Group_Id', 'NId', 'SortOrder', {'ValueType'})
        data = json.loads(output.read_bytes())
        first, second = data['states']
        grid = first['contents']['Master']['blueprintSettings']['gridConfig']
        cmd = grid['commands'][0]
        assert 'home.' + cmd['destination'] == second['id']
        assert cmd['drillDownParams'] == {'Id': 'tileContent.Id'}
        assert list(second['contents']) == ['Master', 'Overview', 'Items']
        assert sum(len(v['actions']) for v in second['contents'].values()) == 6
        with contextlib.redirect_stdout(io.StringIO()) as log:
            listing(output, 'GroupDetails')
        assert 'GroupDetails' in log.getvalue() and 'GroupList' not in log.getvalue()
        # New screens are selected only by the ordered index, never directory order.
        work = root / 'multi'
        split(output, work)
        index = work / 'module.json'
        manifest = json.loads(index.read_bytes())
        for i in range(30):
            name = f'Child{i}.json'
            child = dict(second, id=f'home.Demo_Catalog_Entries_Child{i}',
                         urlPrefix=f'Demo_Catalog_Entries_Child{i}', title=f'Child {i}')
            (work / name).write_text(json.dumps(child), encoding='utf8')
            manifest['module']['states'].append(name)
            data['states'].append(child)
        index.write_text(json.dumps(manifest), encoding='utf8')
        (work / 'unrelated.json').write_text('not a screen', encoding='utf8')
        many = root / 'many.mdui'
        join(work, many, output)
        assert json.loads(many.read_bytes()) == data
        assert round_trip(many) == 32
        sample = root / 'sample.mdui'
        sample.write_bytes(b'\xef\xbb\xbf' + b'{"extra":{"states":[]}, "states":[\r\n'
                           b'  {"id":"home.A","custom":"} ] \\""},\r\n  {"id":"home.B"}\r\n]}\r\n')
        round_trip(sample)
        bad = root / 'bad.mdui'
        bad.write_bytes(b'{"states":[],"states":[]}')
        rejected(split, bad, root / 'bad')
        index = root / 'module.json'
        index.write_bytes(b'{"module":{"states":["../outside.json"]}}')
        rejected(join, root, root / 'unsafe.mdui')
        assert not (root / 'unsafe.mdui').exists()
    return (sum(round_trip(Path(path)) for path in sys.argv[1:]),
            sum(content_round_trip(Path(path)) for path in sys.argv[1:]))


if __name__ == '__main__':
    with contextlib.redirect_stdout(io.StringIO()):
        count, contents = run()
    print(f"PASS templates, detail toolbars, navigation, split/join, mixed pages, 50 tabs, safeguards. "
          f"Additional modules: {len(sys.argv)-1}, screens: {count}, contents: {contents}")
