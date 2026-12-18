#!/usr/bin/env python3 -I
"""Converts rivalcfg's device profiles and device tests into JSON for SteelSeriesKit.

Usage: scripts/import-rivalcfg.py <path to rivalcfg checkout>

The rivalcfg sources are only parsed (with `ast`), never imported or run.
Writes:
  SteelSeriesKit/Sources/SteelSeriesKit/Resources/rivalcfg-devices.json
  SteelSeriesKit/Tests/SteelSeriesKitTests/Resources/rivalcfg-tests.json
"""
import ast, json, re, sys
from pathlib import Path

SRC = Path(sys.argv[1])
ROOT = Path(__file__).resolve().parent.parent
REPORT_TYPES = {"HID_REPORT_TYPE_OUTPUT": 2, "HID_REPORT_TYPE_FEATURE": 3}


class Skip:
    """A value we can't or won't convert (e.g. a lambda)."""


def module_constants(path):
    tree = ast.parse(path.read_text())
    consts = {}
    for node in tree.body:
        if isinstance(node, ast.Assign) and len(node.targets) == 1 and isinstance(node.targets[0], ast.Name):
            consts[node.targets[0].id] = node.value
    return tree, consts


def evaluate(node, consts):
    if isinstance(node, ast.Constant):
        return node.value
    if isinstance(node, (ast.List, ast.Tuple)):
        out = []
        for e in node.elts:
            if isinstance(e, ast.Starred):
                out.extend(evaluate(e.value, consts))
            else:
                out.append(evaluate(e, consts))
        return out
    if isinstance(node, ast.Dict):
        return [[evaluate(k, consts), evaluate(v, consts)] for k, v in zip(node.keys, node.values)]
    if isinstance(node, ast.Name):
        return evaluate(consts[node.id], consts)
    if isinstance(node, ast.Attribute):
        if node.attr in REPORT_TYPES:
            return REPORT_TYPES[node.attr]
        if node.attr == "choices" and isinstance(node.value, ast.Name):
            _, dpi_consts = module_constants(SRC / "rivalcfg/devices/dpi" / f"{node.value.id}.py")
            return evaluate(dpi_consts["choices"], dpi_consts)
    if isinstance(node, ast.UnaryOp) and isinstance(node.op, ast.USub):
        return -evaluate(node.operand, consts)
    if isinstance(node, ast.BinOp):
        l, r = evaluate(node.left, consts), evaluate(node.right, consts)
        ops = {ast.BitOr: lambda a, b: a | b, ast.Add: lambda a, b: a + b, ast.LShift: lambda a, b: a << b,
               ast.Mult: lambda a, b: a * b}
        return ops[type(node.op)](l, r)
    if isinstance(node, ast.Lambda):
        return Skip()
    # Profiles built from another one: `other.profile["settings"]`, and the wireless variants'
    # `{name: _patch_command(info) for ... in other.profile["settings"].items()}` and
    # `_patch_command(other.profile["save_command"])`, which set the wireless flag on the
    # first command byte.
    if isinstance(node, ast.Subscript) and isinstance(node.value, ast.Attribute) and node.value.attr == "profile":
        return ("ref", node.value.value.id, node.slice.value)
    if isinstance(node, ast.DictComp):
        ref = evaluate(node.generators[0].iter.func.value, consts)
        return ("patch", ref, consts["_WIRELESS_FLAG"].value, consts["_READBACK_LENGTH"].value)
    if isinstance(node, ast.Call) and getattr(node.func, "id", "") == "_patch_command":
        return ("patch", evaluate(node.args[0], consts), consts["_WIRELESS_FLAG"].value, consts["_READBACK_LENGTH"].value)
    raise ValueError(f"unsupported node {ast.dump(node)}")


def as_object(pairs):
    """Turns a converted dict (list of pairs) into a JSON object, dropping skipped values."""
    out = {}
    for k, v in pairs:
        if isinstance(v, Skip):
            continue
        out[k] = v
    return out


# Settings whose values are dicts keyed by something meaningful keep the ordered pair list.
PAIR_KEYS = {"choices", "output_choices", "buttons"}


def convert_setting(pairs):
    out = {}
    for k, v in pairs:
        if isinstance(v, Skip):
            continue
        if isinstance(v, list) and v and all(isinstance(p, list) and len(p) == 2 for p in v) and k not in PAIR_KEYS and k in ("rgbgradient_header", "rgbgradientv2_header"):
            v = as_object(v)
        out[k] = v
    return out


raw = {}
for path in sorted((SRC / "rivalcfg/devices").glob("*.py")):
    if path.name == "__init__.py":
        continue
    tree, consts = module_constants(path)
    if "profile" in consts:
        raw[path.stem] = as_object(evaluate(consts["profile"], consts))


def patch_command(pairs_or_obj, flag, readback):
    obj = dict(pairs_or_obj) if isinstance(pairs_or_obj, list) else dict(pairs_or_obj)
    obj["command"] = [obj["command"][0] | flag] + list(obj["command"][1:])
    obj["readback_length"] = readback
    return obj


def resolve(value):
    if isinstance(value, tuple) and value[0] == "ref":
        return resolve(raw[value[1]][value[2]])
    if isinstance(value, tuple) and value[0] == "patch":
        base = resolve(value[1])
        if isinstance(base, list) and base and isinstance(base[0], list) and isinstance(base[0][1], list) and base[0][1] and isinstance(base[0][1][0], list):
            # a settings pair list
            return [[name, list(patch_command(as_object(info), value[2], value[3]).items())] for name, info in base]
        return patch_command(base if isinstance(base, dict) else as_object(base), value[2], value[3])
    return value


devices = []
for key, profile in raw.items():
    profile = {k: resolve(v) for k, v in profile.items()}
    profile["key"] = key
    profile["models"] = [as_object(m) for m in profile["models"]]
    profile["settings"] = [dict(name=name, **convert_setting(info)) for name, info in profile["settings"]]
    for k in ("save_command", "firmware_version", "battery_level"):
        if k in profile and isinstance(profile[k], list):
            profile[k] = as_object(profile[k])
    devices.append(profile)

out = ROOT / "SteelSeriesKit/Sources/SteelSeriesKit/Resources/rivalcfg-devices.json"
out.parent.mkdir(parents=True, exist_ok=True)
out.write_text(json.dumps(devices, indent=1, ensure_ascii=False) + "\n")
print(f"{len(devices)} profiles, {sum(len(d['models']) for d in devices)} product IDs -> {out.relative_to(ROOT)}")

# ---- Tests ----------------------------------------------------------------------------------

def literal(node):
    return ast.literal_eval(node)


def sum_constants(node):
    if isinstance(node, ast.Constant):
        return node.value
    if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Add):
        return sum_constants(node.left) + sum_constants(node.right)
    raise ValueError("not a sum")


tests = []
for path in sorted((SRC / "test/devices/old_specs").glob("test_*.py")):
    tree = ast.parse(path.read_text())
    device_key = None
    for node in ast.walk(tree):
        if isinstance(node, ast.Attribute) and node.attr == "profile" and isinstance(node.value, ast.Name):
            device_key = node.value.id
    for fn in ast.walk(tree):
        if not isinstance(fn, ast.FunctionDef) or not fn.name.startswith("test_"):
            continue
        # The call that triggers the write, e.g. mouse.set_sensitivity(value) or mouse.save()
        calls = [c for c in ast.walk(fn) if isinstance(c, ast.Call) and isinstance(c.func, ast.Attribute)
                 and isinstance(c.func.value, ast.Name) and c.func.value.id == "mouse"]
        if not calls:
            continue
        method = calls[0].func.attr
        params = None
        for dec in fn.decorator_list:
            if isinstance(dec, ast.Call) and getattr(dec.func, "attr", "") == "parametrize":
                names = literal(dec.args[0])
                try:
                    params = (names, literal(dec.args[1]))
                except ValueError:
                    params = None
        if params is None:
            # Unparametrized test: literal call arguments, and the expected bytes are either a
            # literal in the assert or built up in an `expected_hid_report` variable.
            try:
                args = [literal(a) for a in calls[0].args]
            except ValueError:
                continue
            expected = b""
            for stmt in ast.walk(fn):
                if isinstance(stmt, (ast.Assign, ast.AugAssign)):
                    target = stmt.targets[0] if isinstance(stmt, ast.Assign) else stmt.target
                    if getattr(target, "id", "") == "expected_hid_report":
                        value = literal(stmt.value)
                        expected = value if isinstance(stmt, ast.Assign) else expected + value
            if not expected:
                for cmp in [c for c in ast.walk(fn) if isinstance(c, ast.Compare)]:
                    try:
                        value = literal(cmp.comparators[0])
                    except ValueError:
                        continue
                    if isinstance(value, bytes):
                        expected = value
            if expected:
                tests.append(dict(device=device_key, method=method, args=args, expected=expected.hex()))
            continue
        # Tests of padded reports check a prefix and the total length instead of every byte.
        prefix_length = None
        if "startswith" in ast.unparse(fn):
            for cmp in [c for c in ast.walk(fn) if isinstance(c, ast.Compare)]:
                if isinstance(cmp.left, ast.Call) and getattr(cmp.left.func, "id", "") == "len":
                    prefix_length = sum_constants(cmp.comparators[0])
        names, rows = params
        names = [n.strip() for n in names.split(",")]
        for row in rows:
            row = row if isinstance(row, (list, tuple)) else [row]
            values = dict(zip(names, row))
            exp = values.get("expected_hid_report")
            if not isinstance(exp, bytes):
                continue
            args = [values[n] for n in names if n != "expected_hid_report"]
            if isinstance(args, list):
                args = [list(a) if isinstance(a, tuple) else a for a in args]
            case = dict(device=device_key, method=method, args=args, expected=exp.hex())
            if prefix_length:
                case["total_length"] = prefix_length
            tests.append(case)

# New-style spec files: one CLI option per test, followed by the packets (setting, then save).
for path in sorted((SRC / "test/devices/specs").glob("*.txt")):
    current = None
    for line in path.read_text().splitlines():
        line = re.sub("#.*$", "", line).strip()
        if line.startswith("-"):
            opt, _, value = line.partition(" ")
            current = dict(device=path.stem, option=opt, args=[value.strip()] if value.strip() else [], packets=[])
            tests.append(current)
        elif line.startswith("<") and current is not None:
            current["packets"].append(line[1:].replace("|", "").replace(" ", "").lower())
        elif line and current is not None and current["packets"] and re.fullmatch("[0-9A-Fa-f ]+", line):
            current["packets"][-1] += line.replace(" ", "").lower()

out = ROOT / "SteelSeriesKit/Tests/SteelSeriesKitTests/Resources/rivalcfg-tests.json"
out.parent.mkdir(parents=True, exist_ok=True)
out.write_text(json.dumps(tests, indent=1) + "\n")
print(f"{len(tests)} test cases -> {out.relative_to(ROOT)}")
