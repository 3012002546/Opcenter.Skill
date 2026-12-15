"""Generate or audit an Opcenter AngularJS Screen using bundled templates. Python 3.9+, stdlib only."""
import argparse
import codecs
import json
import os
import re
import shutil
import tempfile
import zipfile
from pathlib import Path
from xml.etree import ElementTree as ET

ASSETS = Path(__file__).resolve().parents[1] / 'assets'
MODES = ('list', 'select', 'add', 'edit')
FILES = ['module.js', 'Screen-srv.js'] + ['Screen-' + m + suffix for m in MODES for suffix in ('-ctrl.js', '.html')]


def need(ok, message):
    if not ok:
        raise ValueError(message)


def read(path):
    return path.read_text(encoding='utf-8-sig')


def dumps(data):
    return json.dumps(data, ensure_ascii=False, indent=4) + '\n'


def property_tag(field, mode):
    name, widget = field['name'], field['widget']
    attrs = []
    if mode == 'select':
        widget = 'label'
    else:
        if widget == 'decimal':
            widget = 'text'
        if widget == 'select':
            attrs.append(f'sit-widget-attributes="vm.{option_binding(name)}"')
        if widget == 'date-time-picker':
            attrs.append('sit-widget-attributes="{\'sit-format\':\'yyyy-MM-dd HH:mm:ss\'}"')
        validation = 'required:' + str(field['required']).lower()
        if widget in ('text', 'textarea'):
            validation += ',maxlength:255'
        attrs += ['sit-validation="{' + validation + '}"', 'sit-read-only="vm.busy || !!vm.pending"']
        if mode == 'edit' and not field.get('reason'):
            attrs.append('ng-if="!vm.disable"')
    attrs = [f'sit-widget="sit-{widget}"', f'sit-value="vm.currentItem.{name}"'] + attrs
    return '        <sit-property ' + '\n                      '.join(attrs) + ">{{'@@KEY@@." + name + "' | translate}}:</sit-property>"


def grid_bindings(fields):
    """Emit editable OP column and filter definitions only in the list controller."""
    columns, filters = [], []
    for f in fields:
        if not f.get('width'):
            continue
        name = f['name']
        label = f"field: '{name}', displayName: $translate.instant(moduleKey + '.{name}')"
        column = label + f", width: {f['width']}"
        if f['widget'] == 'text':
            filters.append("{ " + label + ", widget: 'sit-text', type: 'string' }")
        elif f['widget'] == 'date-time-picker':
            column += ''', cellFilter: "date:'yyyy-MM-dd HH:mm:ss'"'''
        elif f['widget'] == 'select':
            values = json.dumps([choice[0] for choice in f['choices']], ensure_ascii=False)
            column += f", cellTemplate: optionCellTemplate('{name}', {values})"
        columns.append('{ ' + column + ' }')
    return dict(GRID_COLUMNS=',\n                '.join(columns),
                GRID_FILTERS=',\n                    '.join(filters))


def option_binding(name):
    return name[0].lower() + name[1:] + 'Options'


def render_controller(source, mode, c):
    """Expand shared code at generation time; the four screens keep independent state."""
    def partial(name):
        return read(ASSETS / 'partials' / (name + '.js.tpl')).rstrip()

    add = mode == 'add'
    edit = mode == 'edit'
    key = c['search']
    fields = c['fields']
    read_one = partial('read-one')
    match_id = 'String(rows[0].Id).toLowerCase() === String(key.Id).toLowerCase()'
    if add:
        lookup = """            } else if (!key.Id && key.@@SEARCH@@) {
                filter = "@@SEARCH@@ eq '" + encodeURIComponent(key.@@SEARCH@@.replace(/'/g, "''")) + "'";"""
        read_one = read_one.replace('@@KEY_LOOKUP@@', lookup)
        match_id = f'key.Id ? {match_id} : rows[0].{key} === key.{key}'
    else:
        read_one = read_one.replace('@@KEY_LOOKUP@@\n', '')
    source = source.replace('@@READ_ONE@@', read_one.replace('@@KEY_MATCH@@', match_id))
    drafts, options, params, display = [], [], [], []
    for f in fields:
        n, kind = f['name'], f['widget']
        required = 'true' if f['required'] else 'false'
        ref = 'row.' + n
        initial = 'null' if add else ref
        label = ref
        if n == c['reason']:
            drafts.append(n + ": ''")
            params.append(n + ': reason')
            continue
        if kind == 'select':
            attrs = 'self.' + option_binding(n)
            values = [v for v, _, _ in f['choices']]
            choices = ["{ id: '%d', value: %s, name: text('%sOption%d') }" %
                       (i, json.dumps(v, ensure_ascii=False), n, i) for i, v in enumerate(values)]
            options.append(attrs + ' = selectOptions([\n                ' +
                           ',\n                '.join(choices) + '\n            ]);')
            if edit or n == c['enabled']:
                initial = f"selectedOption({attrs}, {'true' if add else ref})"
            mapped = f'optionValue({attrs}, item.{n}, {required})'
            label = f"optionLabel({ref}, {json.dumps(values, ensure_ascii=False)}, '{n}')"
        elif kind == 'date-time-picker':
            if edit:
                initial = f'{ref} == null ? null : inputDate({ref})'
            original = ', original.' + n if edit else ''
            mapped = f'dateValue(item.{n}, {required}{original})'
        elif kind == 'decimal':
            if edit:
                initial = f'{ref} == null ? null : String({ref})'
            mapped = f'decimalValue(item.{n}, {required})'
        elif kind == 'numeric':
            mapped = f'integerValue(item.{n}, {required})'
        else:
            mapped = f'textValue(item.{n}, {required})'
        drafts.append(f'{n}: {initial}')
        params.append(f'{n}: {mapped}')
        display.append(f'{n}: {label}')
    if mode == 'select':
        return source.replace('@@DISPLAY_FIELDS@@', ',\n                    '.join(display))

    kinds = {f['widget'] for f in fields}
    helpers = [partial(k) for k in ('numeric', 'decimal', 'date-time-picker') if k in kinds]
    if edit and 'date-time-picker' in kinds:
        helpers.append("""        function inputDate(value) {
            var date = new Date(value);
            if (isNaN(date.getTime())) { throw new Error(text('ReadError')); }
            return date;
        }""")
    form = partial('form').replace('@@TYPE_HELPERS@@', '\n' + '\n\n'.join(helpers)).rstrip()
    form = form.replace('@@WIDGET_OPTIONS@@', '\n            '.join(options))
    save = partial('save')
    save = save.replace('@@WRITE_COMMAND@@', 'dataService.create(params)' if add else
                        'self.disable ? dataService.delete(params) : dataService.update(params)')
    save = save.replace('@@ID_MISMATCH@@', '' if add else ' ||\n                    String(data.Id).toLowerCase() !== String(params.Id).toLowerCase()')
    save = save.replace('@@RETRY_KEY@@', f'{key}: params.{key}' if add else 'Id: params.Id')
    return (source.replace('@@FORM@@', form).replace('@@SAVE@@', save)
            .replace('@@DRAFT_FIELDS@@', (',\n' + ' ' * (20 if edit else 16)).join(drafts))
            .replace('@@PARAM_FIELDS@@', ',\n                '.join(params)))


def generate(c):
    fb, mod = c['functionalBlock'], c['module']
    full = fb + '.' + mod
    key = full.replace('.', '_')
    screen = mod + 'Screen'
    state = c.get('state', 'home.' + key + '_' + screen)
    need(re.fullmatch(r'home\.[A-Za-z_]\w*', state), 'Invalid state id')
    need(re.fullmatch(r'[\w:-]*', c['version']['prefix']), 'Unsafe timestamp prefix')
    fields = c['fields']
    names = [f['name'] for f in fields]
    ids = [*fb.split('.'), mod, c['appName'], c['entity'], *c['commands'].values(),
           c['version']['field'], c['version']['parameter'], *names, *c['labels']]
    for name in ids:
        need(re.fullmatch('[A-Za-z_][A-Za-z0-9_]*', name) and name not in ('__proto__', 'constructor', 'prototype'), f'Invalid identifier {name}')
    need(len(set(n.lower() for n in names)) == len(names), 'Duplicate fields')
    need(not {n.lower() for n in names}.intersection({'id', c['version']['field'].lower(), c['version']['parameter'].lower()}), 'System/version field in business inputs')
    by_name = {f['name']: f for f in fields}
    need(by_name[c['search']]['widget'] == 'text' and by_name[c['search']]['required'], 'Expected required text key')
    need(by_name[c['reason']]['widget'] == 'textarea' and by_name[c['reason']]['required'], 'Expected required reason')
    need(set(c['commands']) == {'create','update','delete'} and len(set(c['commands'].values())) == 3,
         'Expected three write commands')
    required_labels={'Title','Add','Edit','View','Delete','Cancel','Save','Close','Retry','Search','Confirm',
                     'Invalid','ReadError','Stale','Unknown','Pending','Success','Check'}
    need(required_labels <= c['labels'].keys(), 'Missing control labels: '+str(required_labels-c['labels'].keys()))
    need(by_name[c['search']].get('width',0)>0, 'The search key must be visible')
    labels = dict(c['labels'])
    for f in fields:
        n = f['name']
        need(f['widget'] in ('textarea', 'text', 'numeric', 'decimal', 'date-time-picker', 'select'), f'Unsupported widget {n}')
        need(type(f['required']) is bool and type(f.get('width', 1)) is int, 'Invalid field settings')
        need(n not in labels, f'Duplicate resource {n}')
        labels[n] = [f['zh'], f['en']]
        values = []
        if f['widget'] == 'select':
            for i, (value, zh, en) in enumerate(f['choices']):
                need(type(value) is bool or (isinstance(value, str) and re.fullmatch(r'[\w.-]+', value)), 'Unsafe option')
                need(value not in values, 'Duplicate option')
                values.append(value)
                labels[n + 'Option' + str(i)] = [zh, en]
            need(values, 'Empty select')
        if n == c['enabled']:
            need(set(values) == {True, False} and f['required'], 'Expected a boolean enable flag')
    need(c['enabled'] in names and len({c['reason'], c['enabled'], c['search']}) == 3, 'Missing field mapping')
    need(all(len(v) == 2 and all(isinstance(s, str) and s.strip() for s in v) for v in labels.values()), 'Missing translation')
    folder = fb + '/modules/' + mod
    tokens = dict(KEY=key, MODULE=full, SCREEN=screen, SERVICEBASE=full+'.'+screen,
                  SERVICE=full+'.'+screen+'.service', STATE=state, URL=state[5:], FOLDER=folder,
                  SEARCH=c['search'], ENABLED=c['enabled'], REASON=c['reason'], APP=c['appName'],
                  ENTITY=c['entity'], VERSION=c['version']['field'], EXPECTED=c['version']['parameter'],
                  PREFIX=c['version']['prefix'],
                  **{k.upper(): c['commands'][k] for k in ('create','update','delete')})
    outputs = {}
    for file in FILES:
        source = read(ASSETS / 'screen' / (file + '.tpl'))
        if file == 'Screen-list-ctrl.js':
            tokens.update(grid_bindings(fields))
        elif file.endswith('-ctrl.js'):
            source = render_controller(source, file.split('-')[1], c)
        if file.endswith('.html'):
            mode = file.split('-')[1].split('.')[0]
            tokens['PROPERTIES'] = '\n'.join(property_tag(dict(f, reason=f['name'] == c['reason']), mode)
                for f in fields if mode != 'select' or f['name'] != c['reason'])
            source = source.replace('@@PROPERTIES@@', tokens['PROPERTIES'])
        source = re.sub(r'@@(\w+)@@', lambda m: tokens[m[1]], source)
        outputs[folder + '/' + file.replace('Screen', screen, 1)] = source
    outputs[fb + '/modules/' + full + '.json'] = dumps(dict(name=full, type='standard', title=mod,
        header=key+'.Title', icon='fa-folder', functionalBlock=fb, dependencies=[],
        states=[dict(id=state, title=screen, header=key+'.Title', securable=True, roles=[])], manifestVersion='01.01.00'))
    for i, language in enumerate(('zh-CN','en-US')):
        outputs[fb+'/resources/'+full+'.'+language+'.json'] = dumps({key: {k:v[i] for k,v in labels.items()}})
    return outputs, full, key, state


def insert(text, pattern, value, label, after=False):
    matches = list(re.finditer(pattern, text, re.I | re.M))
    need(len(matches) == 1, 'Cannot locate unique ' + label)
    at = matches[0].end() if after else matches[0].start()
    return text[:at] + value + text[at:]


def register(root, project, outputs, c, full, key, state):
    fb = c['functionalBlock']
    need((root / fb / 'module.js').is_file(), 'Missing functional block module.js')
    resources = fb + '/resources/resources.json'
    original = read(root/resources) if (root/resources).is_file() else '{}'
    data = json.loads(original)
    need(isinstance(data,dict) and data.get(key,full) == full, 'Resource map conflict')
    outputs[resources] = original if key in data else dumps(dict(data, **{key:full}))
    xml = read(project)
    tree = ET.fromstring(xml)
    registered = {}
    final_section = False
    for group in tree:
        tag = group.tag.split('}')[-1]
        if tag == 'ProjectExtensions' or (tag == 'Import' and group.get('Project','').lower().endswith('.targets')):
            final_section = True
        if tag != 'ItemGroup':
            continue
        for node in group:
            path = node.get('Include','').replace('\\','/').lower()
            if not path:
                continue
            visible = (node.get('Visible') or node.findtext('{*}Visible','true')).strip().lower()
            active = (node.tag.split('}')[-1] == 'Content' and visible == 'true' and
                      not group.get('Condition') and not node.get('Condition') and not final_section)
            registered.setdefault(path, []).append(active)
    lines = []
    for rel in [fb+'/module.js', *outputs]:
        existing = registered.get(rel.lower(), [])
        need(not existing or existing == [True],
             'Duplicate or conditional Content, hidden, wrong type or after final imports: '+rel)
        if not existing:
            lines.append('    <Content Include="' + rel.replace('/', '\\') + '" />')
    if lines:
        # Keep new project items above the Web/Siemens targets and ProjectExtensions.
        # Ignore commented examples without round-tripping or reformatting the project.
        masked = re.sub(r'<!--[\s\S]*?-->',lambda m: re.sub(r'[^\n]', ' ',m[0]),xml)
        anchor = re.search(r'''(?im)^[ \t]*(?:<Import\b[^>]*\bProject\s*=\s*["'][^"']*\.targets["']|<ProjectExtensions\b|</Project\s*>)''', masked)
        need(anchor, 'Cannot find a safe project item insertion point')
        xml = xml[:anchor.start()] + '  <ItemGroup>\n'+'\n'.join(lines)+'\n  </ItemGroup>\n' + xml[anchor.start():]
    ET.fromstring(xml)
    js = [fb+'/module.js']+[r for r in outputs if r.endswith('.js')]
    for shell in ('default.html','default-debug.html'):
        source = read(root/shell)
        def active_html(text):
            return re.sub(r'<!--[\s\S]*?-->',lambda m:' '*len(m[0]),text)
        for rel in js:
            pattern = r"""<script\b[^>]*\bsrc\s*=\s*["'](?:\./)?""" + re.escape(rel) + r"""["']"""
            count = len(re.findall(pattern, active_html(source), re.I))
            need(count <= 1, f'Duplicate {rel} in {shell}')
            if not count:
                source = insert(source, r'</body\s*>', '    <script src="'+rel+'"></script>\n', shell)
        positions = [active_html(source).index(rel) for rel in js]
        need(positions[0] < positions[1] < min(positions[2:]), 'Load module.js before screen scripts')
        outputs[shell] = source
    app = read(root/'app.js')
    anchor = r"""angular\.module\(\s*['"]siemens\.simaticit\.app['"]\s*,\s*\["""
    hit = re.search(anchor,app)
    need(hit and ']' in app[hit.end():], 'Check app.js dependency array')
    deps = app[hit.end():app.index(']',hit.end())]
    for module in (fb,full):
        if not re.search(r"""['"]"""+re.escape(module)+r"""['"]""",deps):
            app = insert(app,anchor,"\n        '"+module+"',",'app dependencies',True)
    outputs['app.js'] = app
    config = read(root/'config.js')
    menu = r"""['"]menu['"]\s*:\s*\["""
    item = dict(id=state,title=c['labels']['Title'][0],icon='fa-folder',display=True,securable=True)
    match = re.search(menu,config)
    need(match, 'Unknown config.js menu format')
    ids = re.findall(r"""['"]id['"]\s*:\s*['"]"""+re.escape(state)+r"""['"]""",config[match.end():])
    need(len(ids) <= 1, 'Duplicate menu entry')
    if not ids:
        value=json.dumps(item,ensure_ascii=False)
        if config[match.end():].lstrip().startswith('['):
            config=insert(config,r"""\{\s*['"]id['"]\s*:\s*['"]home['"]""",value+',\n            ','home menu group')
        else:
            comma = '' if config[match.end():].lstrip().startswith(']') else ','
            config = insert(config,menu,'\n    '+value+comma,'menu',True)
    # Skip the commented sample in a blank OP shell.
    urls=r"""^[ \t]*['"]applicationServiceUrls['"]\s*:\s*\{"""
    url_match=re.search(urls,config,re.M)
    endpoint=c.get('serviceUrl')
    block=config[url_match.end():].split('}',1)[0] if url_match else ''
    existing=re.search(r"""['"]"""+re.escape(c['appName'])+r"""['"]\s*:\s*['"]([^'"]+)['"]""",block)
    if endpoint:
        need(re.fullmatch(r'/[A-Za-z0-9._/-]+', endpoint) and not endpoint.startswith('//') and '..' not in endpoint,
             'Use a verified same-origin OData service path')
        entry=json.dumps(c['appName'])+': '+json.dumps(endpoint)
        if existing:
            need(existing[1].rstrip('/') == endpoint.rstrip('/'), 'Existing endpoint differs, review serviceUrl')
        elif url_match:
            config=insert(config,urls,'\n    '+entry+(',' if block.strip() else ''),'service URLs',True)
        else:
            config=insert(config,r"""^[ \t]*['"]languages['"]\s*:""",'    "applicationServiceUrls": {'+entry+'},\n','languages')
    elif not existing:
        need(c.get('runtimeProvidesUrl') is True, 'Specify serviceUrl or verify host resolution and set runtimeProvidesUrl')
    outputs['config.js'] = config
    outputs[project.name] = xml


def package_check(archive, root, paths, fb):
    with zipfile.ZipFile(archive) as z:
        for rel in paths:
            if not rel.startswith(fb + '/'):
                continue
            packaged = 'ui/' + rel[len(fb)+1:]
            matches = [f for f in z.infolist() if f.filename.replace('\\','/') == packaged]
            need(len(matches) == 1 and z.read(matches[0]) == (root/rel).read_bytes(), 'Missing or stale '+packaged)


def run(args):
    c = json.loads(read(args.spec))
    outputs, full, key, state = generate(c)
    project = args.project.resolve(strict=True)
    need(project.name.endswith('.UserInterface.csproj'), 'Use the target UserInterface.csproj')
    root = project.parent
    generated = set(outputs)
    register(root,project,outputs,c,full,key,state)
    changes = {}
    for rel, source in outputs.items():
        path = root/rel
        need(root in path.resolve().parents and not path.is_symlink(), 'Outside UI project: '+rel)
        old = path.read_bytes() if path.exists() else None
        if old is not None:
            if read(path) == source:
                continue
            need(rel not in generated, 'Generated file differs. Review manually, no overwrite: '+rel)
            if b'\r\n' in old:
                source = source.replace('\n','\r\n')
        prefix = codecs.BOM_UTF8 if old and old.startswith(codecs.BOM_UTF8) else b''
        changes[path] = (old,prefix+source.encode('utf-8'))
    if args.check or args.zip:
        need(not changes, 'Missing files or registration: '+', '.join(str(p.relative_to(root)) for p in changes))
        if args.zip:
            package_check(args.zip,root,outputs,c['functionalBlock'])
        print('PASS', state, '10 module files, resources, project, scripts and menu', 'ZIP verified' if args.zip else 'ZIP not checked')
        return
    for p in changes:
        print('Update' if p.exists() else 'Create',p.relative_to(root))
    if not args.apply or not changes:
        print('Preview' if changes else 'Unchanged')
        return
    backup = Path(tempfile.mkdtemp(prefix='op-ui-before-',dir=root.parent))
    print('Backup',backup)
    written=[]
    try:
        for path,(old,new) in changes.items():
            path.parent.mkdir(parents=True,exist_ok=True)
            if old is not None:
                target=backup/path.relative_to(root)
                target.parent.mkdir(parents=True,exist_ok=True)
                target.write_bytes(old)
            with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as tmp:
                tmp.write(new)
            try:
                need((path.read_bytes() if path.exists() else None)==old,'Concurrent change: '+str(path))
                if old is None:
                    if os.name == 'nt':
                        os.rename(tmp.name,path)  # Windows refuses an existing destination
                    else:
                        os.link(tmp.name,path)
                else:
                    shutil.copymode(path,tmp.name)
                    os.replace(tmp.name,path)
                written.append(path)
            finally:
                Path(tmp.name).unlink(missing_ok=True)
        args.check=True
        run(args)
    except BaseException:
        for path in reversed(written):
            old,new=changes[path]
            if path.is_file() and path.read_bytes()==new:
                if old is None:
                    path.unlink()
                else:
                    path.write_bytes(old)
        raise


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--project',type=Path,required=True)
    parser.add_argument('--spec',type=Path,required=True)
    mode=parser.add_mutually_exclusive_group()
    mode.add_argument('--apply',action='store_true')
    mode.add_argument('--check',action='store_true')
    parser.add_argument('--zip',type=Path,help='Installer ZIP, implies read-only --check')
    args=parser.parse_args()
    if args.apply and args.zip:
        parser.error('Run --zip after the build')
    try:
        run(args)
    except (OSError,KeyError,ValueError,ET.ParseError,zipfile.BadZipFile) as exc:
        parser.exit(1, f'{exc}\n')
