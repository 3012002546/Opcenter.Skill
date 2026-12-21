"""Check DbInit structure, TSK_MS keys and optionally a complete Configuration_RF delivery."""

import argparse
from collections import Counter
from pathlib import Path
import xml.etree.ElementTree as ET


def required(node, *names):
    for name in names:
        if not node.get(name, "").strip():
            raise ValueError(f"{node.tag}: missing {name}")


def children(node, tag):
    for child in node:
        if child.tag != tag:
            raise ValueError(f"{node.tag}: unexpected child {child.tag}, expected {tag}")
        yield child


def check_properties(node):
    seen = set()
    for prop in children(node, "Property"):
        required(prop, "name", "kind")
        name = prop.get("name")
        if name in seen:
            raise ValueError(f"{node.tag}: duplicate property {name}")
        seen.add(name)
        kind = prop.get("kind")
        if kind == "Plain":
            if "value" not in prop.attrib or len(prop):
                raise ValueError(f"{name}: Plain requires value and no children")
            continue
        if "value" in prop.attrib:
            raise ValueError(f"{name}: {kind} cannot have a scalar value")
        if kind == "Complex":
            check_properties(prop)
            continue
        if kind not in {"SingleReferenceToParent", "ManyToManyReference"}:
            raise ValueError(f"{name}: unsupported property kind {kind}")
        keys = list(children(prop, "LogicalKey"))
        if kind == "SingleReferenceToParent" and len(keys) != 1:
            raise ValueError(f"{name}: expected one LogicalKey")
        for key in keys:
            required(key, "entityType")
            if not len(key):
                raise ValueError(f"{name}: empty LogicalKey")
            check_properties(key)


TASK_DEFINITION = "Siemens.SimaticIT.MasterData.TSK_MS.MSModel.DataModel.TaskDefinition"
CONFIG_MODEL = "Siemens.OpcenterEX.ReferenceData.Configuration_RF.RFModel.DataModel."
DOMAIN = "ConfigurationAppDomain"
KEY = "ConfigurationKey"
VALUE = "ConfigurationKeyMultiValue"
CONFIG_TYPES = {CONFIG_MODEL + name for name in (DOMAIN, KEY, VALUE)}


def key_value(node, name, context="task"):
    prop = node.find(f"Property[@name='{name}']")
    if prop is None or prop.get("kind") != "Plain" or prop.get("value", "").strip() in ("", "NULL"):
        raise ValueError(f"missing {context} key {name}")
    return prop.get("value")


def task_key(entity):
    entity_type = entity.get("type")
    if entity_type == TASK_DEFINITION:
        return key_value(entity, "NId"), key_value(entity, "Revision")
    if entity_type == TASK_DEFINITION + "Parameter":
        parent = entity.find("Property[@name='TaskDefinition'][@kind='SingleReferenceToParent']/LogicalKey")
        if parent is None or parent.get("entityType") != TASK_DEFINITION:
            raise ValueError("expected TaskDefinition parent key of type " + TASK_DEFINITION)
        return key_value(parent, "NId"), key_value(parent, "Revision"), key_value(entity, "NId")
    return None


def config_parent(node, name):
    parent = node.find(f"Property[@name='{name}'][@kind='SingleReferenceToParent']/LogicalKey")
    if parent is None or parent.get("entityType") != CONFIG_MODEL + name:
        raise ValueError(f"expected {name} parent key of type {CONFIG_MODEL + name}")
    return parent


def collect_config(entity, config, location):
    kind = entity.get("type").removeprefix(CONFIG_MODEL)
    nid = key_value(entity, "NId", kind)
    parent = None
    multi = False
    identity = (kind, nid)
    if kind == KEY:
        domain = key_value(config_parent(entity, DOMAIN), "NId", DOMAIN)
        identity = (KEY, domain, nid)
        parent = (DOMAIN, domain)
        flag = entity.find("Property[@name='IsMultiValue'][@kind='Plain']")
        multi = flag is not None and flag.get("value").lower() == "true"
    elif kind == VALUE:
        key = config_parent(entity, KEY)
        domain = key_value(config_parent(key, DOMAIN), "NId", DOMAIN)
        parent = (KEY, domain, key_value(key, "NId", KEY))
    if identity in config:
        raise ValueError(f"duplicate configuration key {identity}, first at {config[identity][0]}")
    config[identity] = location, parent, multi


def check_config(config):
    if not config:
        raise ValueError("no Configuration_RF entities found")
    for identity, (location, parent, _) in config.items():
        if parent is None:
            continue
        if parent not in config:
            raise ValueError(f"{location}: {identity} missing parent {parent}")
        if identity[0] == VALUE and not config[parent][2]:
            raise ValueError(f"{location}: {identity} requires IsMultiValue=true on {parent}")


def inspect(path, keys=None, config=None):
    if keys is None:
        keys = {}
    root = ET.parse(path).getroot()
    if root.tag != "Sections":
        raise ValueError("expected Sections root")
    counts = Counter()
    for number, section in enumerate(children(root, "Section"), 1):
        # Project Studio creates empty sections before any seed data is supplied.
        if len(section):
            required(section, "implementationName", "engineeringLevel", "domainName")
        for index, entity in enumerate(children(section, "Entity"), 1):
            required(entity, "type")
            try:
                check_properties(entity)
                location = f"{path} Section {number}, entity {index}"
                if config is not None and entity.get("type") in CONFIG_TYPES:
                    collect_config(entity, config, location)
                key = task_key(entity)
                if key:
                    if key in keys:
                        raise ValueError(f"duplicate task key {key}, first at {keys[key]}")
                    keys[key] = location
            except ValueError as error:
                raise ValueError(f"{section.get('implementationName')}, entity {index} ({entity.get('type')}): {error}") from error
            counts[entity.get("type")] += 1
    return counts


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("file", type=Path)
    parser.add_argument("--include", type=Path, action="append", default=[],
                        help="Additional DbInit file from the same delivery (repeatable)")
    parser.add_argument("--require-task-parents", action="store_true",
                        help="Fail if a task parameter references a definition outside the supplied files")
    parser.add_argument("--check-configuration", action="store_true",
                        help="Check the sample Configuration_RF keys and require parents in the supplied files")
    args = parser.parse_args()
    counts = Counter()
    keys = {}
    config = {} if args.check_configuration else None
    for path in [args.file, *args.include]:
        try:
            counts.update(inspect(path, keys, config))
        except (OSError, ET.ParseError, ValueError) as error:
            parser.exit(1, f"{path}: {error}\n")
    if config is not None:
        try:
            check_config(config)
        except ValueError as error:
            parser.exit(1, f"{error}\n")
    external = {key[:2] for key in keys if len(key) == 3 and key[:2] not in keys}
    for nid, revision in sorted(external):
        print(f"Unresolved TaskDefinition: NId={nid}, Revision={revision}")
    if external and args.require_task_parents:
        parser.exit(1, "Missing TaskDefinition in supplied files\n")
    print(f"XML structure OK: {sum(counts.values())} entities, {len(counts)} types")
    for name, count in sorted(counts.items()):
        print(f"{count:5}  {name}")


if __name__ == "__main__":
    main()
