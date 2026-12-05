#!/usr/bin/env python3
"""The fork's edits to files NX2Apple owns, kept as rules instead of as hand edits.

Every rule names a file, the text upstream has and the text this fork wants. `apply` turns upstream's text into ours and is
a no-op on a file that already has ours, so it can run after every merge. `check` fails when a file still has upstream's
text or when a rule matches neither text (upstream rewrote the line: the rule needs a look). The daily sync resolves a
merge conflict in a file these rules cover by taking upstream's side and applying the rules again (fork/sync.py).

  python3 fork/rewrite.py apply [PATH...]
  python3 fork/rewrite.py check
  python3 fork/rewrite.py files
  python3 fork/rewrite.py version            the fork's version, upstream's appVersion plus the revision in fork.json
  python3 fork/rewrite.py upstream-version   upstream's appVersion as the tree has it
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FORK = json.loads((ROOT / 'fork/fork.json').read_text(encoding='utf-8'))
UPSTREAM = FORK['upstream']
REPO = FORK['repository']
APP = FORK['app_name']
BUNDLE = FORK['bundle_id']
UPSTREAM_BUNDLE = 'org.nxnative.NSPortBuilder'
UPSTREAM_KEY = 'PVCqIahW5HtyZPq76zTSFBa+lK2bB2dKWScyb/4R3tY='
KEY = FORK['public_key']
APP_VERSION_FILE = 'frontend/Sources/NXModel/AppUpdateStore.swift'
APP_VERSION = re.compile(r'(static let appVersion = ")(\d+\.\d+\.\d+)(?:\.\d+)?(")')


class Stale(Exception):
    pass


class Replace:
    def __init__(self, path, old, new, every=False):
        self.path, self.old, self.new, self.every = path, old, new, every

    def apply(self, text):
        n = text.count(self.old)
        if n == 0:
            if self.new in text:
                return text
            raise Stale(f'{self.path}: neither the upstream text nor ours is there: {self.old!r}')
        if n > 1 and not self.every:
            raise Stale(f'{self.path}: the upstream text is there {n} times, the rule expects one: {self.old!r}')
        return text.replace(self.old, self.new)


class Version:
    path = APP_VERSION_FILE

    def apply(self, text):
        if not APP_VERSION.search(text):
            raise Stale(f'{self.path}: no appVersion line')
        return APP_VERSION.sub(lambda m: f'{m.group(1)}{m.group(2)}.{FORK["revision"]}{m.group(3)}', text, count=1)


class QtVersion:
    path = 'frontend-qt/nspb_qt/app_update.py'
    LINE = re.compile(r"^(APP_VERSION = ')(\d+\.\d+\.\d+)(?:\.\d+)?(')", re.M)

    def apply(self, text):
        if not self.LINE.search(text):
            raise Stale(f'{self.path}: no APP_VERSION line')
        return self.LINE.sub(lambda m: f'{m.group(1)}{m.group(2)}.{FORK["revision"]}{m.group(3)}', text, count=1)


class SeriesTail:
    path = 'patches/series'

    def apply(self, text):
        lines = [l for l in text.splitlines() if l.strip() not in FORK['patches']]
        return '\n'.join(lines + FORK['patches']) + '\n'


class Intro:
    path = 'README.md'
    START, END = '<!-- nx2apple-online -->\n', '<!-- /nx2apple-online -->\n'

    def apply(self, text):
        block = self.START + (ROOT / 'fork/readme-intro.md').read_text(encoding='utf-8') + self.END + '\n'
        if text.startswith(self.START) and self.END in text:
            text = text.split(self.END, 1)[1].lstrip('\n')
        return block + text


def r(path, old, new, every=False):
    return Replace(path, old, new, every)


GITHUB = f'https://github.com/{UPSTREAM}'
OURS = f'https://github.com/{REPO}'
TESTS_NAMING_THE_REPOSITORY = [
    'frontend/Tests/NX2AppleTests/EngineUpdaterTests.swift',
    'frontend/Tests/NX2AppleTests/ReleaseNotesTests.swift',
    'frontend/Tests/NXCoreTests/UninstallTests.swift',
    'frontend/Tests/NXModelTests/EngineSyncStoreTests.swift',
    'tools/tests/test_release_manifest.py',
]
ZIP_STEP = 'ditto -c -k --keepParent "$APP" NX2Apple-macOS-arm64.zip'

RULES = [
    Version(),
    QtVersion(),
    r('frontend-qt/nspb_qt/app_update.py', f"'https://api.github.com/repos/{UPSTREAM}/releases/latest'", f"'https://api.github.com/repos/{REPO}/releases/latest'"),
    r('frontend-qt/nspb_qt/app_update.py', f"'{GITHUB}/releases/latest'", f"'{OURS}/releases/latest'"),
    r('frontend/Sources/NXCore/ReleaseSource.swift', f'init(repository: String = "{UPSTREAM}")', f'init(repository: String = "{REPO}")'),
    r('frontend/Sources/NXCore/ReleaseNotes.swift', f'static let repository = "{UPSTREAM}"', f'static let repository = "{REPO}"'),
    r('frontend/Sources/NXCore/EngineUpdater.swift', f'"{GITHUB}/releases/download/"', f'"{OURS}/releases/download/"'),
    r('frontend/Sources/NXCore/EngineManifest.swift', f'static let publicKey = "{UPSTREAM_KEY}"', f'static let publicKey = "{KEY}"'),
    r('frontend/engine-signing.pub', f'\n{UPSTREAM_KEY}\n', f'\n{KEY}\n'),
    r('frontend/Sources/NXModel/RepoStore.swift', f'"{GITHUB}.git"', f'"{OURS}.git"'),
    r('frontend/Sources/NXLauncher/ToolsCard.swift', f'Link("github.com/{UPSTREAM}"', f'Link("github.com/{REPO}"'),
    r('frontend/Sources/NXLauncher/UpdateSheet.swift', f'"{GITHUB}/releases/tag/', f'"{OURS}/releases/tag/', every=True),
    r('frontend/Sources/NXCore/Uninstall.swift', f'origin.contains("{UPSTREAM}")', f'origin.contains("{REPO}")'),
    r('frontend-ios/Shell/App/ShellApp.swift', f'"{GITHUB}/releases"', f'"{OURS}/releases"'),
    r('.github/workflows/build-mac-app.yml', f"static let publicKey = \"{UPSTREAM_KEY[:23]}'", f"static let publicKey = \"{KEY[:23]}'"),
    r('.github/workflows/build-mac-app.yml', f'<key>CFBundleIdentifier</key><string>{UPSTREAM_BUNDLE}</string>',
      f'<key>CFBundleIdentifier</key><string>{BUNDLE}</string>'),
    r('.github/workflows/build-mac-app.yml', '<key>CFBundleName</key><string>NX2Apple</string>', f'<key>CFBundleName</key><string>{APP}</string>'),
    r('.github/workflows/build-mac-app.yml', '<key>CFBundleDisplayName</key><string>NX2Apple</string>', f'<key>CFBundleDisplayName</key><string>{APP}</string>'),
    r('.github/workflows/build-mac-app.yml', ZIP_STEP,
      f'rm -rf fork-zip && mkdir fork-zip && ditto "$APP" "fork-zip/{APP}.app" && (cd fork-zip && ditto -c -k --keepParent "{APP}.app" ../NX2Apple-macOS-arm64.zip)'),
    r('.github/workflows/build-mac-app.yml', '--title "NX2Apple $VERSION release candidate $RC"', f'--title "{APP} $VERSION release candidate $RC"', every=True),
    r('tools/try-pr', f'REPO=${{NX2APPLE_REPO:-{UPSTREAM}}}', f'REPO=${{NX2APPLE_REPO:-{REPO}}}'),
    r('tools/try-pr', 'app="$dir/NX2Apple.app"', f'app="$dir/{APP}.app"'),
    r('tools/try-pr', 'die "the zip has no NX2Apple.app"', f'die "the zip has no {APP}.app"'),
    r('tools/try-pr', UPSTREAM_BUNDLE, BUNDLE, every=True),
    r('tools/try-local', UPSTREAM_BUNDLE, BUNDLE, every=True),
    r('tools/try-local', '<key>CFBundleName</key><string>NX2Apple</string>', f'<key>CFBundleName</key><string>{APP}</string>'),
    r('tools/try-local', '<key>CFBundleDisplayName</key><string>NX2Apple</string>', f'<key>CFBundleDisplayName</key><string>{APP}</string>'),
    r('tools/release_manifest.py', f"GITHUB_REPO = '{UPSTREAM}'", f"GITHUB_REPO = '{REPO}'"),
    r('tools/release_notes.py', f"DEFAULT_REPO = '{UPSTREAM}'", f"DEFAULT_REPO = '{REPO}'"),
    r('.github/ISSUE_TEMPLATE/config.yml', f'url: {GITHUB}#readme', f'url: {OURS}#readme'),
    *[r(path, GITHUB, OURS, every=True) for path in TESTS_NAMING_THE_REPOSITORY],
    SeriesTail(),
    Intro(),
]


def paths(rules=RULES):
    return sorted({rule.path for rule in rules})


def run(rules, only=None, write=True):
    """Apply the rules (to `only`'s files when given). Returns (changed paths, stale messages)."""
    changed, stale = [], []
    for path in paths(rules):
        if only is not None and path not in only:
            continue
        f = ROOT / path
        if not f.is_file():
            stale.append(f'{path}: the file is gone')
            continue
        before = f.read_text(encoding='utf-8')
        text = before
        for rule in rules:
            if rule.path != path:
                continue
            try:
                text = rule.apply(text)
            except Stale as e:
                stale.append(str(e))
        if text != before:
            changed.append(path)
            if write:
                f.write_text(text, encoding='utf-8')
    return changed, stale


def upstream_version(text=None):
    text = text if text is not None else (ROOT / APP_VERSION_FILE).read_text(encoding='utf-8')
    m = APP_VERSION.search(text)
    return m.group(2) if m else None


def main(argv):
    cmd = argv[0] if argv else ''
    if cmd == 'apply':
        changed, stale = run(RULES, only=set(argv[1:]) or None)
        for p in changed:
            print(f'rewrote {p}')
        for s in stale:
            print(f'stale rule: {s}', file=sys.stderr)
        return 1 if stale else 0
    if cmd == 'check':
        changed, stale = run(RULES, write=False)
        for p in changed:
            print(f'{p} still has upstream text: run python3 fork/rewrite.py apply', file=sys.stderr)
        for s in stale:
            print(f'stale rule: {s}', file=sys.stderr)
        return 1 if changed or stale else 0
    if cmd == 'files':
        print('\n'.join(paths()))
        return 0
    if cmd == 'version':
        print(f'{upstream_version()}.{FORK["revision"]}')
        return 0
    if cmd == 'upstream-version':
        print(upstream_version())
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
