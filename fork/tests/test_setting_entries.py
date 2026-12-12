import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SETTINGS = ROOT / 'engine/dm/games/settings.tsv'
SEMICOLON_NOTES = {'DM_PSO_MTL4', 'DM_FRAMEGEN', 'DM_VIEWPORT_X', 'DM_VIEWPORT_Y', 'DM_KBD_PLAYER'}


def rows():
    for line in SETTINGS.read_text(encoding='utf-8').splitlines():
        if line and not line.startswith('#'):
            yield line.split('\t')


@unittest.skipUnless(SETTINGS.is_file(), 'needs engine/ (python3 tools/engine.py sync)')
class SettingEntries(unittest.TestCase):
    def test_every_setting_has_its_mac_texts(self):
        en = json.loads((ROOT / 'frontend/l10n/en.json').read_text(encoding='utf-8'))
        for c in rows():
            if len(c) <= 6:
                continue
            self.assertEqual(en.get(f'launch.set.{c[0]}'), c[6], c[0])
            if len(c) > 7 and c[7] and c[0] not in SEMICOLON_NOTES:
                self.assertEqual(en.get(f'launch.set.{c[0]}.note'), c[7], c[0])
            if c[1] == 'choice' and c[2] != 'languages':
                for pair in c[2].split(','):
                    value, label = pair.split('?', 1)[0].split('=', 1)
                    self.assertEqual(en.get(f'launch.opt.{c[0]}.{value}'), label, c[0])

    def test_every_setting_has_its_symbol(self):
        swift = (ROOT / 'engine/dm/ios/Sources/LauncherRow.swift').read_text(encoding='utf-8')
        table = swift[swift.index('enum Symbols {'):]
        symbols = set(re.findall(r'"(DM_[A-Z0-9_]+)": "[a-z0-9.]+"', table[:table.index('\n}\n')]))
        self.assertEqual(sorted({c[0] for c in rows()} ^ symbols), [])


if __name__ == '__main__':
    unittest.main()
