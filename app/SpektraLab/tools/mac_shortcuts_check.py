#!/usr/bin/env python3
"""Compile the production shortcut registry; exercise ownership, aliases and typing guards.
--negative-controls also requires the same checks to reject deliberate regressions.
"""
from pathlib import Path
import platform
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parent.parent
sdk = subprocess.check_output(['xcrun', '--sdk', 'macosx', '--show-sdk-path'], text=True).strip()
source = (root / 'Sources/Mac/MacShortcuts.swift').read_text()
variants = [('production', source, 0)]
if '--negative-controls' in sys.argv:
    remove = '        entries[owner] = nil\n        order.removeAll { $0 == owner }'
    assert remove in source
    broken = '''        if let removed = entries[owner] {
            for id in order where entries[id]?.specs.contains(where: removed.specs.contains) == true { entries[id] = nil }
        }
        entries[owner] = nil
        order.removeAll { $0 == owner }'''
    variants.append(('broken-unregister-by-key', source.replace(remove, broken), 1))
    modifiers = 'a.input == b.input && a.flags.rawValue == b.flags.rawValue'
    assert modifiers in source
    variants.append(('broken-modifier-identity', source.replace(modifiers, 'a.input == b.input && a.flags.contains(.shift) == b.flags.contains(.shift)')
                     .replace('h.combine(input); h.combine(flags.rawValue)', 'h.combine(input)'), 1))
    # A page's keys with a cover over it.
    cover = 'entry.coverLevel == WindowCovers.shared.stack.count'
    assert cover in source
    variants.append(('broken-cover', source.replace(cover, 'true'), 1))
    # A US layout's ⇧8 is *: read by the bare key alone it reaches nothing.
    shifted = '            add(shifted, flags.subtracting(.shift))\n'
    assert shifted in source
    variants.append(('broken-shifted-reading', source.replace(shifted, ''), 1))
    # ⌘C as a menu item of its own beside Edit's Copy: a field's ⌘C would be the settings' (2026-11-05).
    standard = '        MacKeySpec(input: "c", flags: .command): #selector(NSText.copy(_:)),\n'
    assert standard in source
    variants.append(('broken-copy-not-standard', source.replace(standard, ''), 1))
    # ⇧[ registered only as `[` with ⇧: a US layout's `{` would reach nothing (MASKS-SPEC §8's caution).
    softer = '        case .softer: return [k("[", .shift), k("{", .shift), k("{")]'
    assert softer in source
    variants.append(('broken-shifted-bracket', source.replace(softer, '        case .softer: return [k("[", .shift)]'), 1))
    # ⌥M left as M's alias: the two would be one key.
    alone = '        case .maskAlone: return [k("m", .option), k("µ", .option)]'
    assert alone in source
    variants.append(('broken-option-m', source.replace(alone, '        case .maskAlone: return [k("m")]'), 1))
with tempfile.TemporaryDirectory(prefix='spk-shortcut-check-') as temporary:
    folder = Path(temporary)
    for name, swift, expected in variants:
        implementation = folder / 'MacShortcuts.swift'
        implementation.write_text(swift)
        binary = folder / name
        subprocess.run(['xcrun', 'swiftc', '-target', platform.machine() + '-apple-macos14.0', '-swift-version', '5', '-sdk', sdk, str(implementation),
                        str(root / 'tools/mac_shortcuts_selftest.swift'), '-o', str(binary)], check=True)
        result = subprocess.run([str(binary)], text=True, capture_output=True)
        print(name + ':\n' + result.stdout, flush=True)
        if result.returncode != expected:
            sys.stderr.write(result.stderr)
            raise SystemExit(f'{name}: exit {result.returncode}, expected {expected}')
