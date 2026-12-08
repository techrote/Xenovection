#!/usr/bin/env python3
"""Check qualification source/dispatch/custody consistency without Godot.

Read the current declarations; do not execute the packager or PowerShell. This
recognizes their deliberately small literal forms and rejects unsupported forms
instead of silently omitting a gate. It is not a general PowerShell parser.
"""
from __future__ import annotations

import argparse
import ast
import hashlib
import json
from pathlib import Path, PurePosixPath
import re


# The independent phenomenon verifier historically has a narrower mandatory
# custody scope than the complete inherited application suite. Keep those
# explicit exceptions; a newly dispatched script must opt into custody.
# App-local renderer tests are recognized from their real staging paths below.
LEGACY_CUSTODY_EXCEPTIONS = frozenset({
    'test_core.gd', 'test_integration.gd', 'test_matter.gd', 'test_synth.gd',
    'test_ecology.gd', 'test_compositions.gd', 'test_matter_optics.gd',
    'test_convergence_ecology.gd', 'test_convergence.gd', 'test_soak.gd',
    'export_source_bits.gd', 'gui_material_probe.gd', 'gui_spatial_ecology_probe.gd',
    'gui_convergence_probe.gd', 'gui_synth_probe.gd', 'gui_input_probe.gd',
    'gui_ecology_probe.gd', 'verify_captures.gd',
})


class DeclarationError(ValueError):
    pass


def one(items, description):
    if len(items) != 1:
        raise DeclarationError('Expected one ' + description + '; found ' + str(len(items)))
    return items[0]


def literal_assignment(tree, name):
    nodes = [node for node in ast.walk(tree) if isinstance(node, ast.Assign)
             and any(isinstance(target, ast.Name) and target.id == name for target in node.targets)]
    return ast.literal_eval(one(nodes, name + ' assignment').value)


def powershell_strings(value):
    """Only comma-separated literal single/double quoted strings and comments."""
    tokens = []
    position = 0
    pattern = re.compile(r'''\s+|\#[^\n]*|,|'((?:[^']|'')*)'|"([^"`$]*)"''')
    while position < len(value):
        match = pattern.match(value, position)
        if match is None:
            raise DeclarationError('Unsupported PowerShell literal near ' + repr(value[position:position + 60]))
        if match.group(1) is not None:
            tokens.append(match.group(1).replace("''", "'"))
        elif match.group(2) is not None:
            tokens.append(match.group(2))
        position = match.end()
    return tokens


def array_for_variable(source, variable):
    pattern = r'foreach\s*\(\s*\$' + re.escape(variable) + r'\s+in\s+@\((.*?)\)\s*\)\s*\{'
    body = one(re.findall(pattern, source, re.DOTALL), 'literal foreach for $' + variable)
    return powershell_strings(body)


def extracted_dispatches(source):
    dispatches = set()
    expressions = re.findall(r'-ScriptName\s+(.+?)(?=\s+-[A-Za-z]|\r?$)', source, re.MULTILINE)
    if not expressions:
        raise DeclarationError('No extracted ScriptName dispatches found')
    for expression in expressions:
        expression = expression.strip()
        if expression.startswith(("'", '"')):
            dispatches.add(one(powershell_strings(expression), 'literal ScriptName'))
        elif re.fullmatch(r'\$\w+', expression):
            dispatches.update(array_for_variable(source, expression[1:]))
        else:
            match = re.fullmatch(r"\(\s*('(?:[^']|'')*')\s*\+\s*\$(\w+)\s*\+\s*('(?:[^']|'')*')\s*\)", expression)
            if match is None:
                raise DeclarationError('Unsupported ScriptName expression: ' + expression)
            prefix, suffix = powershell_strings(match[1])[0], powershell_strings(match[3])[0]
            dispatches.update(prefix + item + suffix for item in array_for_variable(source, match[2]))
    return dispatches


def audit(root: Path) -> dict:
    root = root.resolve()
    errors = []
    hashes = {}

    def read(name):
        raw = (root / name).read_bytes()
        hashes[name] = hashlib.sha256(raw).hexdigest()
        return raw.decode('utf-8')

    def missing(code, names, description):
        if names:
            errors.append({'code': code, 'scripts': sorted(names), 'description': description})

    def resolve_path(node):
        if isinstance(node, ast.Name) and node.id in {'root', 'app'}:
            return root if node.id == 'root' else root / 'app'
        if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Div) and isinstance(node.right, ast.Constant) and isinstance(node.right.value, str):
            path = resolve_path(node.left) / node.right.value
            path.resolve().relative_to(root)
            return path
        raise DeclarationError('Unsupported packager source path expression')

    def source_path(value):
        if value.startswith('res://'):
            return 'app/' + value.removeprefix('res://')
        if value.startswith('../'):
            return (root / 'app' / value).resolve().relative_to(root).as_posix()
        return value

    scopes = {}
    try:
        packager = ast.parse(read('tools/package_evaluator.py'))
        verifier = ast.parse(read('tools/verify_phenomena_package.py'))
        windows = read('tools/windows_evaluator.ps1')
        bootstrap = read('app/qualification_bootstrap.gd')
        allowed_body = one(re.findall(r'const\s+ALLOWED_SCRIPTS\s*:=\s*(\[.*?\])', bootstrap, re.DOTALL), 'bootstrap allowlist')
        allowed_values = ast.literal_eval(allowed_body)
        if not isinstance(allowed_values, list) or not all(isinstance(x, str) for x in allowed_values):
            raise DeclarationError('Bootstrap scripts must be a literal string list')
        allowed = set(allowed_values)
        missing('duplicate_allowlist', {name for name in allowed if allowed_values.count(name) > 1}, 'Bootstrap identities must be unique')
        required = set(literal_assignment(verifier, 'REQUIRED_QUALIFICATION'))
        drivers = set(literal_assignment(packager, 'QUALIFICATION_DRIVERS'))

        assignments = [node for node in ast.walk(packager) if isinstance(node, ast.Assign)
                       and any(isinstance(target, ast.Name) and target.id == 'scripts' for target in node.targets)]
        expression = one(assignments, 'packaged scripts assignment').value
        if not (isinstance(expression, ast.BinOp) and isinstance(expression.op, ast.Add)
                and isinstance(expression.left, ast.Call) and isinstance(expression.left.func, ast.Name)
                and expression.left.func.id == 'sorted' and len(expression.left.args) == 1
                and isinstance(expression.right, (ast.List, ast.Tuple))):
            raise DeclarationError('Unsupported staged scripts expression')
        glob = expression.left.args[0]
        if not (isinstance(glob, ast.Call) and isinstance(glob.func, ast.Attribute) and glob.func.attr == 'glob'
                and len(glob.args) == 1 and isinstance(glob.args[0], ast.Constant) and isinstance(glob.args[0].value, str)):
            raise DeclarationError('Unsupported staged script glob')
        staged_paths = sorted(resolve_path(glob.func.value).glob(glob.args[0].value))
        staged_paths += [resolve_path(node) for node in expression.right.elts]
        staged = {}
        for path in staged_paths:
            relative = path.relative_to(root).as_posix()
            if path.name in staged:
                missing('staging_collision', {path.name}, 'Two source paths would overwrite the same packaged script')
            staged[path.name] = relative
        missing('missing_staged_file', {name for name, path in staged.items() if not (root / path).is_file()}, 'Every declared staged source must exist')

        preflight_nodes = [node.iter for node in ast.walk(packager) if isinstance(node, ast.For)
                           and isinstance(node.target, ast.Name) and node.target.id == 'test'
                           and isinstance(node.iter, (ast.Tuple, ast.List))]
        preflight_values = ast.literal_eval(one(preflight_nodes, 'ordinary package preflight list'))
        preflight = {PurePosixPath(value).name: source_path(value) for value in preflight_values}
        source_body = one(re.findall(r'\$Tests\s*=\s*\[ordered\]\s*@\{(.*?)^\s*\}', windows, re.MULTILINE | re.DOTALL), 'Windows source contract map')
        entry = re.compile(r"'([^']+)'\s*=\s*(?:\(Join-Path\s+\$RepoRoot\s+'([^']+)'\)|'([^']+)')")
        rows = entry.findall(source_body)
        remainder = re.sub(r'\#[^\n]*|\s+', '', entry.sub('', source_body))
        if remainder or not rows:
            raise DeclarationError('Unsupported Windows source contract entry: ' + remainder[:80])
        source_contracts = {PurePosixPath(joined or literal).name: source_path(joined or literal) for _, joined, literal in rows}
        if len(source_contracts) != len(rows):
            raise DeclarationError('Windows source contract basenames must be unique')
        extracted_ordinary = set(array_for_variable(windows, 'Script'))
        dispatched = extracted_dispatches(windows)
        for driver in drivers:
            path = 'tests/' + driver
            tree = ast.parse(read(path))
            children = {node.value.removeprefix('--qualification-script=') for node in ast.walk(tree)
                        if isinstance(node, ast.Constant) and isinstance(node.value, str)
                        and node.value.startswith('--qualification-script=')}
            if not children:
                missing('driver_without_dispatch', {driver}, 'An external qualification driver must identify its literal embedded helper')
            dispatched.update(children)

        missing('missing_extracted_contract', set(source_contracts) - extracted_ordinary,
                'Ordinary source contracts must also run from the extracted application')
        missing('missing_preflight_contract', set(source_contracts) - set(preflight),
                'Ordinary source contracts must remain in package preflight')
        missing('missing_bootstrap_dispatch', dispatched - allowed,
                'Every extracted or external-driver dispatch must be explicitly allowlisted')
        missing('missing_staged_dispatch', (allowed | set(preflight) | set(source_contracts)) - set(staged),
                'Allowlisted and source/preflight scripts must have staged source')
        for label, mapping in [('source', source_contracts), ('preflight', preflight)]:
            missing('different_' + label + '_source', {name for name, path in mapping.items() if staged.get(name) != path},
                    'Source and packaged execution must use the same original file')
        renderer_local = {name for name, path in staged.items() if path.startswith('app/')}
        expected_custody = (dispatched - LEGACY_CUSTODY_EXCEPTIONS - renderer_local) | drivers
        missing('missing_required_custody', expected_custody - required,
                'Newly dispatched qualification scripts and external drivers require independent archive custody')
        missing('required_custody_without_source', required - set(staged) - drivers,
                'Every independently required custody entry must have a staged source or packaged driver')

        # Relative inherited/probe helpers keep their separate non-SceneTree
        # scope. They need packaged source, not a new bootstrap entry.
        for name, path in staged.items():
            if not (root / path).is_file():
                continue
            dependencies = re.findall(r'''(?:\bextends\s+|\b(?:preload|load)\s*\(\s*)["']([^"']+\.gd)["']''', read(path))
            relative = {value for value in dependencies if not value.startswith('res://')}
            missing('missing_relative_helper', {name + ' -> ' + dep for dep in relative if dep not in staged},
                    'Relative GDScript helpers must survive flattened qualification staging')
        scopes = {'ordinary_source_contracts': sorted(source_contracts), 'ordinary_extracted_contracts': sorted(extracted_ordinary),
                  'package_preflight': sorted(preflight), 'all_extracted_dispatches': sorted(dispatched),
                  'bootstrap_allowlist': sorted(allowed), 'staged_sources': staged,
                  'required_custody': sorted(required), 'required_by_dispatch': sorted(expected_custody),
                  'external_drivers': sorted(drivers), 'renderer_local': sorted(renderer_local),
                  'legacy_custody_exceptions': sorted(LEGACY_CUSTODY_EXCEPTIONS & dispatched)}
    except (OSError, ValueError, SyntaxError, TypeError, AttributeError) as error:
        errors.append({'code': 'unreadable_declaration', 'scripts': [], 'description': str(error)})
    return {'schema': 'xenovection.qualification-wiring.v1', 'status': 'PASS' if not errors else 'FAIL',
            'errors': errors, 'scopes': scopes, 'source_sha256': hashes,
            'scope': 'Static source/staging/dispatch/custody consistency; no engine run, package verification or Windows qualification claim.'}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument('--output', type=Path, help='Optional machine-readable receipt')
    args = parser.parse_args()
    result = audit(args.root)
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(result, indent=2) + '\n', encoding='utf-8')
    counts = {name: len(value) for name, value in result['scopes'].items()}
    print(json.dumps({'status': result['status'], 'counts': counts, 'errors': result['errors']}))
    return 0 if result['status'] == 'PASS' else 1


if __name__ == '__main__':
    raise SystemExit(main())
