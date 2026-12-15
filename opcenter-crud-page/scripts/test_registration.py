"""Test the packaged Screen templates offline. A real UI shell is optional."""
import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
SPEC = HERE.parent / 'assets' / 'TestEquipment.json'
EXAMPLE = json.loads(SPEC.read_text(encoding='utf-8'))
FB = EXAMPLE['functionalBlock']


def check(project, spec, *args, error=None):
    result = subprocess.run([sys.executable, str(HERE/'screen_crud.py'), '--project', str(project),
                             '--spec', str(spec), *args], capture_output=True, text=True)
    if (error is None and result.returncode) or (error and (not result.returncode or error not in result.stderr)):
        raise RuntimeError(result.stdout + result.stderr)


def check_grid_owner(root, config):
    folder = root/config['functionalBlock']/'modules'/config['module']
    screen = config['module']+'Screen'
    controller = (folder/(screen+'-list-ctrl.js')).read_text(encoding='utf-8')
    service = (folder/(screen+'-srv.js')).read_text(encoding='utf-8')
    if sorted(re.findall(r'self\.(\w+)\s*=', service)) != ['create', 'delete', 'getAll', 'update']:
        raise RuntimeError('Service must expose only the four remote calls')
    if re.search(r'\$translate|\$state|\$scope|\$q|\b(?:draft|display|options|verify|ensureWritable|'
                 r'buildParams|detail|readOne|matchesWrite)\s*\(|\.then\(|\bcurrentItem\b', service):
        raise RuntimeError('Page logic found in service')
    if not all(x in service for x in ('backendService.findAll(', 'options: options',
                                       'backendService.invoke(', 'params: params')):
        raise RuntimeError('Remote request must pass through the supplied options or parameters')
    for mode, calls in [('list', {'getAll'}), ('select', {'getAll'}),
                        ('add', {'getAll', 'create'}), ('edit', {'getAll', 'update', 'delete'})]:
        page = (folder/(screen+'-'+mode+'-ctrl.js')).read_text(encoding='utf-8')
        html = (folder/(screen+'-'+mode+'.html')).read_text(encoding='utf-8')
        if (set(re.findall(r'dataService\.(\w+)', page)) != calls or
                'backendService.' in page or 'dataService.' in html):
            raise RuntimeError('Invalid remote calls in '+mode)
        if mode != 'list' and 'function readOne(' not in page:
            raise RuntimeError('Missing local OData lookup in '+mode)
        if mode == 'edit' and 'function ensureWritable(' not in page:
            raise RuntimeError('Missing edit preflight')
        if mode in ('add', 'edit'):
            for token in ('self.currentItem = {', 'function buildParams(', 'function matchesWrite(',
                          'function retry(', 'function readBack('):
                if token not in page:
                    raise RuntimeError('Missing page logic in '+mode+': '+token)
            for field in config['fields']:
                if field['widget'] == 'select':
                    name = field['name']
                    binding = name[0].lower()+name[1:]+'Options'
                    if ('self.'+binding+' =' not in page or
                            'sit-widget-attributes="vm.'+binding+'"' not in html):
                        raise RuntimeError('Missing local select binding: '+mode+' '+name)
    if re.search(r'\b(columns|filters|width|cellTemplate|cellFilter|filterFields|columnDefs|gridConfig|'
                 r'viewerOptions|sortInfo|pagingOptions|serverDataOptions|quickSearchOptions)\b', service):
        raise RuntimeError('Grid configuration belongs only in the list controller')
    if set(re.findall(r'dataService\.(\w+)', controller)) != {'getAll'}:
        raise RuntimeError('The list must use the data service only for OData reads')
    for token in ('initGridOptions()', 'columnDefs: columns', 'sortInfo:', 'pagingOptions:',
                  'quickSearchOptions:', 'onSelectionChangeCallback:', 'dataService.getAll(opt.options)'):
        if token not in controller:
            raise RuntimeError('Missing local grid option: '+token)
    columns = controller.split('var columns = [',1)[1].split('];',1)[0]
    filters = controller.split('filterFields: [',1)[1].split('],',1)[0]
    visible = [f for f in config['fields'] if f.get('width')]
    if re.findall(r"field: '(\w+)'",columns) != [f['name'] for f in visible]:
        raise RuntimeError('Grid columns differ from spec')
    if re.findall(r"field: '(\w+)'",filters) != [f['name'] for f in visible if f['widget']=='text']:
        raise RuntimeError('Grid filters differ from spec')
    for f in visible:
        line = next(x for x in columns.splitlines() if "field: '"+f['name']+"'" in x)
        if ('width: '+str(f['width']) not in line or
            (f['widget']=='select' and 'cellTemplate:' not in line) or
            (f['widget']=='date-time-picker' and 'cellFilter:' not in line)):
            raise RuntimeError('Grid rendering differs from spec: '+f['name'])
    print('PASS remote-only service, page bindings and local ICV configuration:',screen)


def portable_test(parent, shell):
    generic = HERE.parent/'assets/crud.example.json'
    config = json.loads(generic.read_text(encoding='utf-8'))
    fb = config['functionalBlock']
    root = parent/'CatalogApp.UserInterface'
    (root/fb).mkdir(parents=True)
    (root/fb/'module.js').write_text(f"angular.module('{fb}', []);", encoding='utf-8')
    for name, text in shell.items():
        (root/name).write_text(text, encoding='utf-8')
    project = root/'CatalogApp.UserInterface.csproj'
    project.write_text('<Project>\n</Project>', encoding='utf-8')
    check(project,generic,'--apply')
    check(project,generic,'--check')
    check_grid_owner(root,config)
    folder = root/fb/'modules'/config['module']
    files = list(folder.iterdir())
    if len(files) != 10:
        raise RuntimeError('Expected exactly ten Screen files')
    combined = '\n'.join(f.read_text(encoding='utf-8') for f in root.rglob('*') if f.is_file())
    if any(value in combined for value in ('@@', EXAMPLE['entity'], EXAMPLE['appName'], EXAMPLE['enabled'],
                                            EXAMPLE['version']['parameter'], '设备台账')):
        raise RuntimeError('Reference project or placeholder leaked into generated code')
    for value in [fb,config['entity'],config['version']['parameter'],config['serviceUrl'],
                  *config['commands'].values(),*(field['name'] for field in config['fields']),
                  'sit-item-collection-viewer','sit-property-grid','serverDataOptions','backendService.findAll']:
        if value not in combined:
            raise RuntimeError('Missing generated binding: '+value)
    if shutil.which('node'):
        for js in root.rglob('*.js'):
            subprocess.run(['node','--check',str(js)],check=True)
    print('PASS independent example, isolated host, ten templates, OP controls, OData and custom bindings')


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('shell', nargs='?', type=Path, help='Optional clean Project Studio UserInterface directory')
    source = parser.parse_args().shell
    with tempfile.TemporaryDirectory(prefix='op-registration-') as folder:
        shell = {
            'app.js': "angular.module('siemens.simaticit.app', ['ui.router']);\n",
            'config.js': "var config = {\n    'languages': ['zh-CN','en-US'],\n    'menu': []\n};\n",
            'default.html': '<html><body>\n</body></html>\n',
            'default-debug.html': '<html><body>\n</body></html>\n'
        }
        portable_test(Path(folder),shell)
        root = Path(folder)/'Example.UserInterface'
        (root/FB).mkdir(parents=True)
        (root/FB/'module.js').write_text(f"angular.module('{FB}', []);", encoding='utf-8')
        for name in ['app.js', 'config.js', 'default.html', 'default-debug.html']:
            if source:
                shutil.copyfile(source/name, root/name)
            else:
                (root/name).write_text(shell[name],encoding='utf-8')
        project = root/'Example.UserInterface.csproj'
        project.write_text('<Project xmlns="http://schemas.microsoft.com/developer/msbuild/2003">\n'
                           '  <Import Project="Base.props" />\n'
                           '  <!-- <Import Project="disabled.targets" /> -->\n'
                           '  <Import Project="Siemens.SimaticIt.UI.targets" />\n'
                           '  <ProjectExtensions />\n</Project>', encoding='utf-8')
        before = project.read_bytes()
        check(project,SPEC)
        if before != project.read_bytes() or (root/FB/'modules').exists():
            raise RuntimeError('Preview wrote project files')
        check(project,SPEC,'--check',error='Missing files')
        check(project,SPEC,'--apply')
        check_grid_owner(root,json.loads(SPEC.read_text(encoding='utf-8')))
        xml = project.read_text(encoding='utf-8')
        check(project,SPEC,'--apply')
        if project.read_text(encoding='utf-8') != xml:
            raise RuntimeError('Not idempotent')
        anchor = next(line for line in xml.splitlines() if 'Screen-select.html' in line)
        if not xml.index('Base.props') < xml.index(anchor) < xml.index('Siemens.SimaticIt.UI.targets'):
            raise RuntimeError('Content outside the normal project item section')
        late = xml.replace(anchor,'').replace('</Project>', '<ItemGroup>'+anchor+'</ItemGroup></Project>')
        hidden = xml.replace(anchor,anchor.replace('/>', '><Visible>false</Visible></Content>'))
        wrong = xml.replace(anchor,anchor.replace('<Content ', '<None '))
        for bad in (late,hidden,wrong):
            project.write_text(bad,encoding='utf-8')
            check(project,SPEC,'--check',error='Duplicate or conditional')
        project.write_text(xml.replace(anchor,anchor+'\n'+anchor),encoding='utf-8')
        check(project,SPEC,'--check',error='Duplicate or conditional')
        project.write_text(xml.replace(anchor,''),encoding='utf-8')
        check(project,SPEC,'--check',error='Missing files')
        check(project,SPEC,'--apply')
        if shutil.which('node'):
            for file in ('app.js','config.js'):
                subprocess.run(['node','--check',str(root/file)],check=True)
        else:
            print('SKIP Node.js syntax checks (node not installed)')
        zip_path = Path(folder)/'fixture.zip'
        for stale in (False,True):
            with zipfile.ZipFile(zip_path,'w') as z:
                for f in (root/FB).rglob('*'):
                    if f.is_file():
                        bad = stale and f.name.endswith('Screen-edit.html')
                        z.writestr('ui/'+f.relative_to(root/FB).as_posix(), b'old' if bad else f.read_bytes())
            check(project,SPEC,'--zip',str(zip_path),error='Missing or stale' if stale else None)
        custom = root/FB/'modules/TestEquipment/TestEquipmentScreen-edit.html'
        custom.write_text('manual edit',encoding='utf-8')
        check(project,SPEC,'--apply',error='no overwrite')
        if custom.read_text(encoding='utf-8') != 'manual edit':
            raise RuntimeError('Manual edits lost')
        print('PASS preview, registration, repeat, missing, duplicate, hidden, late or wrong item type, valid and stale ZIP, manual edits')


if __name__ == '__main__':
    run()
