"""Extract declared Opcenter Project Studio contracts. Uses the Python standard library."""

import argparse
import json
from collections import Counter, defaultdict
from dataclasses import dataclass, field
import os
from pathlib import Path
import re
from urllib.parse import quote
import xml.etree.ElementTree as ET


KINDS = {"ENTITY": "DataModel", "COMMAND": "Commands", "PARAMETERTYPE": "Types"}
LABELS = {"ENTITY": "实体", "COMMAND": "Command", "PARAMETERTYPE": "参数类型"}
KINDS.update({"FACET": "DataModel", "ENUM": "Types", "READING FUNCTION": "ReadingFunctions"})
LABELS.update({"FACET": "实体扩展", "ENUM": "枚举", "READING FUNCTION": "读取函数"})
PRIMITIVES = {
    "string", "tinyint", "smallint", "int", "bigint", "decimal",
    "bool", "datetime", "guid", "blob", "timespan",
}
IDENT = r"[A-Za-z_]\w*"
QUALIFIED = rf"{IDENT}(?:\.{IDENT})*"
FIELD = re.compile(rf"({IDENT})\s+AS\s+((?:list of )?({QUALIFIED})(?:\(\d+,\s*\d+\))?)", re.I)


@dataclass(frozen=True)
class Location:
    path: Path
    line: int

    def link(self, report, label=None):
        source = self.path.resolve()
        if source.drive.casefold() == report.drive.casefold():
            path = Path(os.path.relpath(source, report.parent)).as_posix()
        else:
            path = source.as_posix()
        return f"[{label or f'{self.path.name} L{self.line}'}]({quote(path, safe='/:')}#L{self.line})"


@dataclass
class Member:
    name: str
    dtype: str
    target: str
    section: str
    attributes: str
    notes: str
    loc: Location


@dataclass
class Definition:
    model: str
    kind: str
    name: str
    attributes: str
    notes: str
    loc: Location
    fields: list = field(default_factory=list)
    indexes: list = field(default_factory=list)
    base_type: str = ""

    @property
    def full(self):
        return f"{self.model}.{KINDS[self.kind]}.{self.name}"


@dataclass
class Entry:
    name: str
    kind: str
    method: str
    target: str
    loc: Location


@dataclass
class Model:
    base: str
    name: str
    is_app: bool
    package_kind: str
    domain: str
    definitions: list = field(default_factory=list)
    entries: list = field(default_factory=list)
    bindings: list = field(default_factory=list)
    handlers: dict = field(default_factory=dict)
    refs: dict = field(default_factory=dict)
    versions: dict = field(default_factory=dict)


def read_model(root, is_app):
    kind = "Pom" if is_app else "Library"
    candidates = []
    for config in sorted(root.resolve().rglob("Project.config")):
        if config.parent.name != "Model":
            continue
        project = ET.parse(config).find("./Project")
        allowed = {"pom", "pomextension"} if is_app else {"library"}
        if project is not None and project.findtext("ProjectKind", "").strip().lower() in allowed:
            candidates.append((config, project))
    if len(candidates) != 1:
        raise ValueError(f"{root}: expected one {kind} model, found {len(candidates)}")
    config, project = candidates[0]
    parts = [project.findtext(key, "").strip() for key in ("Prefix", "Domain", "Name")]
    if not all(parts):
        raise ValueError(f"{config}: missing model identity")
    kinds = {"library": "FBLibrary", "pom": "FBApp", "pomextension": "FBExtAp"}
    model = Model(".".join(parts), parts[-1], is_app,
                  kinds[project.findtext("ProjectKind").strip().lower()], parts[1])
    for ref in [project, *ET.parse(config).findall("./References/Project")]:
        ref_base = ".".join(ref.findtext(key, "").strip() for key in ("Prefix", "Domain", "Name"))
        model.refs[ref.findtext("Guid", "").strip().lower()] = ref_base
        model.versions[ref_base] = ref.findtext("Version", "").strip()
    indexes = []
    for folder in ("DataModel", "Type", "Command", "Alias", "ReadingFunction", "Event"):
        for path in sorted((config.parent / folder).rglob("*.ul")):
            parse_file(path, model, indexes)
    entities = {d.name: d for d in model.definitions if d.kind == "ENTITY"}
    for name, columns, loc in indexes:
        entity = entities.get(name)
        if entity is None or not columns or set(columns) - {m.name for m in entity.fields}:
            raise ValueError(f"{loc.path}:{loc.line}: unresolved index on {name}")
        entity.indexes.append((columns, loc))
    # The model project and the handler projects are siblings in a package.
    model.handlers = scan_handlers(config.parents[2], model.name)
    return model


def scan_handlers(package, model_name):
    handlers = defaultdict(list)
    for project in sorted(package.glob("*Handler")):
        for path in sorted((project / model_name).rglob("*.cs")):
            source = path.read_text(encoding="utf-8-sig")
            # Ignore commented-out calls but preserve newlines for source links.
            source = re.sub(r'//[^\n]*|/\*[\s\S]*?\*/|@"(?:[^"]|"")*"|"(?:\\.|[^"\\])*"',
                            lambda m: " " + "\n" * m[0].count("\n"), source)
            marks = list(re.finditer(r"\[HandlerEntryPoint(?:Attribute)?\]", source))
            for i, mark in enumerate(marks):
                body = source[mark.end():marks[i+1].start() if i+1 < len(marks) else len(source)]
                signature = re.search(r"(\w+)\s*\([^;{}]*?\)\s*\{", body)
                if not signature:
                    continue
                method = signature[1]
                loc = Location(path, 1 + source.count("\n", 0, mark.end() + signature.start(1)))
                # Limit call matches to the entry method, excluding other class methods.
                depth = 1
                end = signature.end()
                while depth and end < len(body):
                    depth += (body[end] == "{") - (body[end] == "}")
                    end += 1
                calls = sorted(set(re.findall(r"\bCallCommand\s*<\s*([\w.:]+)", body[signature.end():end])))
                handlers[path.stem].append((method, loc, calls))
    return handlers


def parse_file(path, model, indexes):
    current = index = None
    section = ""
    ref_guid = ""
    attrs, notes = [], []
    for line_no, raw in enumerate(path.read_text(encoding="utf-8-sig").splitlines(), 1):
        s = raw.strip()
        loc = Location(path, line_no)
        if not s or s.startswith("VERSION "):
            continue
        if s.startswith("//"):
            notes.append(s.lstrip("/").strip())
            continue
        if s.startswith("[") and s.endswith("]"):
            if match := re.match(r"\[@GuidRef\(([^,]+),", s):
                ref_guid = match[1].lower()
            if not s.startswith("[@"):
                attrs.append(s[1:-1])
            continue
        attr, note = " · ".join(attrs), " ".join(notes)
        attrs.clear()
        notes.clear()
        declaration = re.fullmatch(rf"(ENTITY|COMMAND|PARAMETERTYPE|ENUM|READING FUNCTION|FACET)\s+({IDENT})(?:\s+EXTENDS\s+({QUALIFIED}))?", s)
        binding = re.fullmatch(rf"(EVENTHANDLER|PRECHECK|POSTCOMMAND)\s+({IDENT})\s+(?:LINKED TO|OF)\s+({QUALIFIED})", s)
        link = re.fullmatch(rf"ENTITYLINK\s+({IDENT})\s+TO\s+({QUALIFIED})", s)
        publish = re.fullmatch(rf"PUBLISH COMMAND\s+({QUALIFIED})\s+AS\s+({IDENT})", s)
        index_on = re.fullmatch(rf"INDEX\s+ON\s+({IDENT})", s)
        if declaration:
            kind, name, parent = declaration.groups()
            current = Definition(model.base, kind, name, attr, note, loc)
            if parent:
                prefix = model.refs.get(ref_guid)
                current.base_type = f"{prefix}.DataModel.{parent}" if prefix and "." not in parent else parent
            model.definitions.append(current)
            index, section = None, ""
            if model.is_app and kind in ("ENTITY", "COMMAND", "READING FUNCTION"):
                model.entries.append(Entry(name, kind, "App 自有", current.full, loc))
        elif binding:
            kind, name, target = binding.groups()
            model.bindings.append((kind, name, target, attr, loc))
            current = index = None
        elif link or publish:
            if link:
                name, target = link.groups()
                model.entries.append(Entry(name, "ENTITY", "ENTITYLINK", target, loc))
            else:
                target, name = publish.groups()
                model.entries.append(Entry(name, "COMMAND", "PUBLISH COMMAND", target, loc))
            current = index = None
        elif index_on:
            index = []
            indexes.append((index_on[1], index, loc))
            current = None
        elif index is not None and re.fullmatch(IDENT, s):
            index.append(s)
        elif current and s in ("WITH", "RESPONSE", "INPUT", "OUTPUT"):
            section = s
        elif current and current.kind == "ENUM" and (literal := re.fullmatch(rf"({IDENT})\s+AS\s+(-?\d+)", s)):
            current.fields.append(Member(literal[1], literal[2], "", "ENUM", attr, note, loc))
        elif current and section and (member := FIELD.fullmatch(s)):
            name, dtype, target = member.groups()
            current.fields.append(Member(name, dtype, target, section, attr, note, loc))
        else:
            raise ValueError(f"{path}:{line_no}: unsupported declaration: {s}")
        ref_guid = ""


def cell(value):
    return str(value).replace("|", r"\|").replace("\n", " ")


def row(*values):
    return "| " + " | ".join(cell(v) for v in values) + " |"


def table(lines, *headers):
    lines.extend(["", row(*headers), row(*(["---"] * len(headers)))])


def field_target(d, m, definitions):
    if not m.target:
        return None
    if "." in m.target:
        return m.target
    if m.target.lower() in PRIMITIVES:
        return None
    candidates = [f"{d.model}.{scope}.{m.target}" for scope in ("Types", "DataModel")]
    found = [c for c in candidates if c in definitions]
    if len(found) == 1:
        return found[0]
    raise ValueError(f"{m.loc.path}:{m.loc.line}: unqualified type {m.target} has no unique definition")


def snapshot_types(path, models, definitions, requested):
    """Resolve only referenced external types with matching declared model versions."""
    if not path:
        return {}
    data = json.loads(path.read_text(encoding="utf-8-sig"))
    app = models[-1]
    if data.get("AppFullName") != app.base or data.get("AppVersion") != app.versions[app.base]:
        raise ValueError(f"{path}: snapshot App or project version differs from source")
    versions = {r["FunctionalBlockFullName"]: r.get("ProjectVersion") for r in data.get("References", [])}
    types = {t["FullInfo"]: t for t in data.get("MetaDataTypes", [])
             if t.get("ArtifactType") in ("ParameterType", "Enum", "ValueType")}
    resolved = {}
    pending = list(requested)
    while pending:
        full = pending.pop()
        if full in resolved or full in definitions or full not in types:
            continue
        base = full.rsplit(".", 2)[0]
        if any(base == model.base for model in models):
            continue
        expected = {m.versions[base] for m in models if base in m.versions}
        if not versions.get(base) or expected != {versions[base]}:
            continue
        t = types[full]
        resolved[full] = (t, versions[base])
        pending.extend(m["Type"] for m in (t.get("Members") or []) if m.get("Type"))
    return resolved


def render(models, report, metadata=None):
    definitions = {}
    anchors = {}
    sources = {model.base: model for model in models}
    version_notes = []
    for model in models:
        for base, expected in model.versions.items():
            if base == model.base or base not in sources:
                continue
            actual = sources[base].versions[base]
            if not expected or not actual:
                version_notes.append(f"{model.name} → {base} 缺少版本，需核对")
            elif expected != actual:
                raise ValueError(f"{model.name} references {base} {expected}, supplied source {actual}")
    for model in models:
        for d in model.definitions:
            if d.full in definitions:
                raise ValueError(f"Duplicate source definition: {d.full}")
            definitions[d.full] = d
            anchors[d.full] = f"def-{len(anchors) + 1}"
    app = models[-1]
    entries = sorted(app.entries, key=lambda e: (e.kind, e.name))
    if len({(e.kind, e.name) for e in entries}) != len(entries):
        raise ValueError(f"{app.name}: duplicate App entry of the same kind")
    missing = defaultdict(list)
    for e in entries:
        if e.target not in definitions:
            missing[e.target].append((f"{e.method} {e.name}", e.loc))
    field_targets = {}
    for model in models:
        for kind, name, target, _, loc in model.bindings:
            if target not in definitions:
                missing[target].append((f"{kind} {name}", loc))
    for d in definitions.values():
        if d.base_type and d.base_type not in definitions:
            missing[d.base_type].append((f"{d.name} EXTENDS", d.loc))
        for m in d.fields:
            target = field_target(d, m, definitions)
            field_targets[m.loc] = target
            if target and target not in definitions:
                missing[target].append((f"{d.name}.{m.name}", m.loc))
    snapshot = snapshot_types(metadata, models, definitions, missing)
    for full in sorted(snapshot):
        missing.pop(full, None)
        anchors[full] = f"snapshot-{len(anchors) + 1}"
        for member in snapshot[full][0].get("Members") or []:
            target = member.get("Type") or ""
            if ".Types." in target and target not in snapshot and target not in definitions:
                missing[target].append((f"{full}.{member['Name']}", Location(metadata, 1)))
    missing_ids = {name: f"missing-{i}" for i, name in enumerate(sorted(missing), 1)}

    lines = [f"# {app.name} 实体、Command 与 App 入口", "",
             "**项目事实：** 下表按输入工程的 Project Studio 源模型统计。定义保留显式声明的字段和约束，入口按 App 名称登记。",
             "", "[App 入口](#entries) · [未解析引用](#unresolved) · [实体](#entities) · [Command](#commands) · [参数类型](#types)"]
    host = app.domain if app.package_kind == "FBExtAp" else "—"
    lines.extend(["", f"PackageKind = `{app.package_kind}` · HostApp = `{host}` · ServiceAppName = `{app.domain}`",
                  "服务短名从 POM 的 Domain 推定。调用前核对服务配置和目标环境 $metadata。扩展仅列本次输入 POM 的声明，宿主原有入口另查。",
                  "仅核对同时提供的模型与显式引用版本。发布包版本、环境订阅和部署结果待验证。", *version_notes, ""])
    table(lines, "来源模型全名 SourceModel", "PackageKind", "SourceVersion", *(LABELS[k] for k in KINDS), "处理绑定")
    for model in models:
        counts = Counter(d.kind for d in model.definitions)
        lines.append(row(f"`{model.base}`", model.package_kind, model.versions[model.base] or "未知",
                         *(counts[k] for k in KINDS), len(model.bindings)))
    methods = Counter((e.method, e.kind) for e in entries)
    lines.extend(["", f"App 实体入口 {sum(e.kind == 'ENTITY' for e in entries)} 个（自有 {methods['App 自有', 'ENTITY']}，链接 {methods['ENTITYLINK', 'ENTITY']}）；"
                  f"Command 入口 {sum(e.kind == 'COMMAND' for e in entries)} 个（自有 {methods['App 自有', 'COMMAND']}，发布 {methods['PUBLISH COMMAND', 'COMMAND']}）。",
                  f"未解析目标共 {len(missing)} 个，涉及 {sum(map(len, missing.values()))} 处引用。",
                  "", "### 引用来源分布"])
    table(lines, "来源模型", "实体链接", "发布命令", "已匹配定义 / 引用入口")
    by_source = defaultdict(list)
    for e in entries:
        if e.method != "App 自有":
            by_source[e.target.rsplit(".", 2)[0]].append(e)
    for source, refs in sorted(by_source.items()):
        lines.append(row(f"`{source}`", sum(e.kind == "ENTITY" for e in refs),
                         sum(e.kind == "COMMAND" for e in refs), f"{sum(e.target in definitions for e in refs)} / {len(refs)}"))

    def target_link(target, label):
        anchor = anchors.get(target) or missing_ids[target]
        return f"[`{label}`](#{anchor})"

    lines.extend(["", '<a id="entries"></a>', "", "## App 入口"])
    for kind in ("ENTITY", "COMMAND", "READING FUNCTION"):
        lines.extend(["", f"### {LABELS[kind]}入口"])
        table(lines, "ServiceAppName", "公开名 PublishedName", "声明方式", "来源全名", "来源版本", "源码")
        for e in entries:
            if e.kind == kind:
                base = e.target.rsplit(".", 2)[0]
                source = sources.get(base)
                version = source.versions[base] if source else app.versions.get(base)
                lines.append(row(app.domain, f"`{e.name}`", e.method, target_link(e.target, e.target),
                                 version or "未知", e.loc.link(report)))

    lines.extend(["", '<a id="unresolved"></a>', "", "## 未解析引用", "",
                  "**当前证据限制：** 以下目标未解析。平台事件只索引绑定，需另核事件契约及运行订阅。其他目标按来源和版本补齐。" if missing else "本次输入中可识别的引用均已匹配。"])
    if missing:
        table(lines, "来源全名", "引用位置")
    for target, anchor in missing_ids.items():
        uses = "、".join(loc.link(report, name) for name, loc in missing[target])
        lines.append(row(f'<a id="{anchor}"></a>`{target}`', uses))

    if snapshot:
        lines.extend(["", "## 外部系统类型（版本匹配的元数据快照）", "",
                      Location(metadata, 1).link(report, metadata.name)])
        for full, (t, version) in sorted(snapshot.items()):
            lines.extend(["", f'<a id="{anchors[full]}"></a>', "", f"### {full}", "",
                          f"{t['ArtifactType']} · 来源模型版本 {version}"])
            table(lines, "成员", "类型", "集合", "枚举值")
            for m in t.get("Members") or []:
                lines.append(row(m.get("Name"), m.get("Type") or "—",
                                 m.get("IsCollection") if m.get("IsCollection") is not None else "未声明",
                                 m.get("Value") if m.get("Value") is not None else "—"))

    lines.extend(["", "## 事件及命令钩子"])
    table(lines, "所属模型", "类型", "处理名称", "绑定事件 / 目标 Command", "属性", "声明")
    for model in models:
        for kind, name, target, attrs, loc in model.bindings:
            lines.append(row(model.name, kind, name, target_link(target, target), attrs, loc.link(report)))
    lines.extend(["", "## C# Handler 入口及直接调用", "",
                  "按模型和实现文件列出标有 HandlerEntryPoint 的方法。调用列保留方法体内可静态识别的 CallCommand 泛型实参。"])
    table(lines, "模型", "实现文件", "方法", "直接调用")
    for model in models:
        for stem, handlers in sorted(model.handlers.items()):
            for method, loc, calls in handlers:
                lines.append(row(model.name, stem, loc.link(report, method), ", ".join(calls) or "—"))

    sections = {"ENTITY": "entities", "COMMAND": "commands", "PARAMETERTYPE": "types",
                "FACET": "facets", "ENUM": "enums", "READING FUNCTION": "reading-functions"}
    for kind, anchor in sections.items():
        lines.extend(["", f'<a id="{anchor}"></a>', "", f"## {LABELS[kind]}定义"])
        for model in models:
            lines.extend(["", f"### {model.name}"])
            for d in sorted((d for d in model.definitions if d.kind == kind), key=lambda d: d.name):
                lines.extend(["", f'<a id="{anchors[d.full]}"></a>', "", f"#### {d.name}", "",
                              f"`{d.full}` · {d.loc.link(report)}"])
                if d.attributes or d.notes:
                    lines.extend(["", " · ".join(filter(None, (d.attributes, d.notes)))])
                if d.base_type:
                    lines.extend(["", "扩展实体 " + target_link(d.base_type, d.base_type)])
                if kind in ("COMMAND", "READING FUNCTION"):
                    implementations = model.handlers.get(d.name + "Handler", [])
                    if implementations:
                        lines.extend(["", "实现入口 " + "、".join(loc.link(report, name) for name, loc, _ in implementations)])
                if d.indexes:
                    for columns, loc in d.indexes:
                        lines.extend(["", f"索引字段（声明顺序） {', '.join(columns)} · {loc.link(report)}"])
                if d.fields:
                    table(lines, "位置", "名称", "类型", "显式约束 / 注释", "行")
                for m in d.fields:
                    target = field_targets[m.loc]
                    dtype = target_link(target, m.dtype) if target else f"`{m.dtype}`"
                    section = {"INPUT": "输入", "OUTPUT": "输出", "ENUM": "枚举值", "RESPONSE": "响应"}.get(
                        m.section, "入参" if kind == "COMMAND" else "字段")
                    lines.append(row(section, m.name, dtype, " · ".join(filter(None, (m.attributes, m.notes))) or "—",
                                     m.loc.link(report, str(m.loc.line))))
                if kind == "COMMAND" and not any(m.section == "RESPONSE" for m in d.fields):
                    lines.extend(["", "源码未声明响应字段。"])
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app", type=Path, required=True)
    parser.add_argument("--library", type=Path, action="append", default=[])
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--metadata", type=Path, help="Optional versioned App Remote.metadata snapshot")
    args = parser.parse_args()
    if args.out.suffix.lower() != ".md":
        parser.error("--out must be a Markdown file")
    try:
        models = [read_model(path, False) for path in args.library]
        models.append(read_model(args.app, True))
        content = render(models, args.out.resolve(), args.metadata.resolve() if args.metadata else None)
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(content, encoding="utf-8")
    except (OSError, ValueError, ET.ParseError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
