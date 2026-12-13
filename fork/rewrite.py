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
UPSTREAM_BUNDLE = 'org.nxnative.NSPortBuilder'
UPSTREAM_KEY = 'PVCqIahW5HtyZPq76zTSFBa+lK2bB2dKWScyb/4R3tY='
APP_VERSION_FILE = 'frontend/Sources/NXModel/AppUpdateStore.swift'
APP_VERSION = re.compile(r'(static let appVersion = ")(\d+\.\d+\.\d+)(?:\.\d+)?(")')


class Stale(Exception):
    pass


class Replace:
    def __init__(self, path, old, new, every=False):
        self.path, self.old, self.new, self.every = path, old, new, every

    def apply(self, text):
        if self.old in self.new and self.new in text:
            return text
        n = text.count(self.old)
        if n == 0:
            if self.new in text:
                return text
            raise Stale(f'{self.path}: neither the upstream text nor ours is there: {self.old!r}')
        if n > 1 and not self.every:
            raise Stale(f'{self.path}: the upstream text is there {n} times, the rule expects one: {self.old!r}')
        return text.replace(self.old, self.new)


GENERIC_LINES = ('.frame(', '.padding(', '.font(', '.foregroundStyle(')   # layout any view may repeat


def duplicated_lines(path, text, rules):
    """Lines the rules add that the file has more often than the rules write them. When a rule's output keeps upstream's
    text and the output changes, apply finds upstream's text again and adds the new output beside the old one (two Friends
    buttons and two Friends sheets once): that is an error to fix by hand, not a state to keep."""
    expected = {}
    for rule in rules:
        if rule.path != path or not isinstance(rule, Replace) or rule.every:
            continue
        for line in rule.new.splitlines():
            if len(line.strip()) >= 40 and line not in rule.old and not line.strip().startswith(GENERIC_LINES):
                expected[line] = expected.get(line, 0) + 1
    if not path.endswith('.swift'):
        return []   # workflows repeat their step guards on purpose
    upstream = [rule.old for rule in rules if rule.path == path and isinstance(rule, Replace)]
    lines = text.splitlines()
    # A line upstream has too (in some rule's upstream text) may repeat: the count says nothing about the fork then.
    return [line for line, n in expected.items() if lines.count(line) > n and not any(line.strip() in old for old in upstream)]


class Version:
    path = APP_VERSION_FILE

    def __init__(self, revision):
        self.revision = revision

    def apply(self, text):
        if not APP_VERSION.search(text):
            raise Stale(f'{self.path}: no appVersion line')
        return APP_VERSION.sub(lambda m: f'{m.group(1)}{m.group(2)}.{self.revision}{m.group(3)}', text, count=1)


class QtVersion:
    path = 'frontend-qt/nspb_qt/app_update.py'
    LINE = re.compile(r"^(APP_VERSION = ')(\d+\.\d+\.\d+)(?:\.\d+)?(')", re.M)

    def __init__(self, revision):
        self.revision = revision

    def apply(self, text):
        if not self.LINE.search(text):
            raise Stale(f'{self.path}: no APP_VERSION line')
        return self.LINE.sub(lambda m: f'{m.group(1)}{m.group(2)}.{self.revision}{m.group(3)}', text, count=1)


class SeriesTail:
    path = 'patches/series'

    def __init__(self, patches):
        self.patches = patches

    def apply(self, text):
        lines = [l for l in text.splitlines() if l.strip() not in self.patches]
        return '\n'.join(lines + self.patches) + '\n'


class Rows:

    def __init__(self, path, source):
        self.path, self.source = path, source

    def apply(self, text):
        ours = [l for l in (ROOT / self.source).read_text(encoding='utf-8').splitlines() if l.strip()]
        keys = {l.split('\t', 1)[0] for l in ours}
        kept = [l for l in text.splitlines() if l.split('\t', 1)[0] not in keys]
        return '\n'.join(kept + ours) + '\n'


class Copy:

    def __init__(self, path, source):
        self.path, self.source = path, source

    def apply_bytes(self, data):
        return (ROOT / self.source).read_bytes()


class Gone:

    def __init__(self, path):
        self.path = path


class Texts:

    def __init__(self, code):
        self.code, self.path = code, f'frontend/l10n/{code}.json'

    def apply(self, text):
        return dump_texts(fork_texts(self.code, json.loads(text)))


class ShellCatalog:

    def __init__(self, target):
        self.target, self.path = target, f'frontend-ios/Sources/{target}/Resources/Localizable.xcstrings'

    def apply(self, text):
        sys.path.insert(0, str(ROOT / 'tools'))
        import l10n_shell_catalogs as catalogs
        languages = {f.stem: {k: v for k, v in fork_texts(f.stem, json.loads(f.read_text(encoding='utf-8'))).items() if k != '_language'}
                     for f in sorted((ROOT / 'frontend/l10n').glob('*.json'))}
        try:
            return catalogs.render(catalogs.build(languages, catalogs.prefixes(self.target)))
        except SystemExit as e:
            raise Stale(f'{self.path}: {e}')

FORK_TEXTS = ('online.', 'ios.ui.online.')

APP_WORD = re.compile(r'(?<![A-Za-z0-9])NX2Apple(?![A-Za-z0-9-]| Online)')


def our_name(text):
    return APP_WORD.sub(load()['app_name'], text)


class NamedLiterals:
    LITERAL = re.compile(r'((?:ShellStrings\.text|hostText)\(")((?:[^"\\]|\\.)*)(")')

    def __init__(self, path):
        self.path = path

    def apply(self, text):
        return self.LITERAL.sub(lambda m: m.group(1) + our_name(m.group(2)) + m.group(3), text)


def named_literal_files():
    files = []
    for base in ('frontend-ios/Sources', 'frontend-ios/Tests'):
        for f in sorted((ROOT / base).rglob('*.swift')):
            if f.name != 'LauncherTests.swift' and NamedLiterals.LITERAL.search(f.read_text(encoding='utf-8')) and \
                    any(APP_WORD.search(m.group(2)) or 'NX2Apple Online' in m.group(2) for m in NamedLiterals.LITERAL.finditer(f.read_text(encoding='utf-8'))):
                files.append(f.relative_to(ROOT).as_posix())
    return files


def fork_texts(code, texts):
    ours = ROOT / f'fork/l10n/{code}.json'
    texts = {k: our_name(v) if isinstance(v, str) and not k.startswith('_') else v for k, v in texts.items()}
    if not ours.is_file():
        return texts
    kept = {k: v for k, v in texts.items() if not k.startswith(FORK_TEXTS)}
    return {**kept, **json.loads(ours.read_text(encoding='utf-8'))}


def dump_texts(texts):
    return json.dumps(texts, indent=2, ensure_ascii=False, sort_keys=True) + '\n'


def r(path, old, new, every=False):
    return Replace(path, old, new, every)

UPSTREAM_SHELL_ID = 'org.nxnative.shell'
UPSTREAM_SHELL_ROOT = '/Library/Application Support/NX2Apple/shell'
TESTS_NAMING_THE_SHELL = [
    'frontend/Tests/NX2AppleTests/BuildRecorderTests.swift',
    'frontend/Tests/NX2AppleTests/DeviceFrameworkLibraryTests.swift',
    'frontend/Tests/NX2AppleTests/GameDeletionTests.swift',
    'frontend/Tests/NX2AppleTests/MultiEngineLibraryTests.swift',
    'frontend/Tests/NX2AppleTests/ShellExportCaptureTests.swift',
    'frontend/Tests/NX2AppleTests/ShellExportTests.swift',
    'frontend/Tests/NX2AppleTests/ShellInstallTests.swift',
    'frontend/Tests/NX2AppleTests/ShellReceiptResignTests.swift',
    'frontend/Tests/NX2AppleTests/SignatureTests.swift',
    'frontend/Tests/NX2AppleTests/SingleGameTeamBundleIDTests.swift',
    'frontend/Tests/NXCoreTests/AmiiboLibraryTests.swift',
    'frontend/Tests/NXCoreTests/DeviceFrameworkSyncTests.swift',
    'frontend/Tests/NXCoreTests/DeviceToolsRunnerTests.swift',
    'frontend/Tests/NXCoreTests/ShellRootMigrationTests.swift',
    'frontend/Tests/NXCoreTests/ShellRootMoveTests.swift',
    'frontend/Tests/NXModelTests/BuildStoreTests.swift',
    'frontend/Tests/NXModelTests/DeviceStoreFrameworksTests.swift',
    'frontend/Tests/NXModelTests/FrameworkExportBannerTests.swift',
    'frontend/Tests/NXModelTests/TransferModeAndDraftIsolationTests.swift',
    'frontend-qt/tests/test_amiibo.py',
    'frontend-qt/tests/test_batch_refresh_and_img_guide.py',
    'frontend-qt/tests/test_build_failure_hints.py',
    'frontend-qt/tests/test_pr_b2_regressions.py',
    'frontend-qt/tests/test_swift_parity.py',
    'frontend-qt/tests/test_win_shell_export.py',
]
TESTS_NAMING_THE_SHELL_ROOT = [
    'frontend/Tests/NX2AppleTests/ShellInstallTests.swift',
    'frontend/Tests/NXModelTests/FastRefreshStoreTests.swift',
    'frontend/Tests/NXModelTests/BuildStoreProcessAndStopTests.swift',
    'frontend/Tests/NXModelTests/BuildStoreTests.swift',
    'frontend/Tests/NXCoreTests/ShellRootMoveTests.swift',
    'frontend/Tests/NXCoreTests/PreflightAndProgressCoreTests.swift',
    'frontend/Tests/NXCoreTests/ShellRootMigrationTests.swift',
]
TESTS_NAMING_THE_REPOSITORY = [
    'frontend/Tests/NX2AppleTests/EngineUpdaterTests.swift',
    'frontend/Tests/NX2AppleTests/ReleaseNotesTests.swift',
    'frontend/Tests/NXCoreTests/UninstallTests.swift',
    'frontend/Tests/NXModelTests/EngineSyncStoreTests.swift',
    'tools/tests/test_release_manifest.py',
]
ZIP_STEP = 'ditto -c -k --keepParent "$APP" NX2Apple-macOS-arm64.zip'
P2P_CACHE = ('      - name: Burrow\'s cache\n'
             '{cond}'
             '        uses: actions/cache@v5\n'
             '        with:\n'
             '          path: |\n'
             '            ~/.cargo/registry\n'
             '            burrow/target\n'
             "          key: burrow-{profile}-${{{{ runner.os }}}}-${{{{ hashFiles('fork/fork.json') }}}}\n")
P2P_STEP = (P2P_CACHE.format(profile='release', cond="        if: ${{ !startsWith(github.ref, 'refs/tags/') }}\n")
            + '      - name: Burrow and nxroomserver (fork/packages.sh)\n        run: fork/packages.sh\n')
P2P_STEP_CI = (P2P_CACHE.format(profile='ci', cond='')
               + '      - name: Burrow and nxroomserver (fork/packages.sh)\n        env:\n          BURROW_PROFILE: ci\n        run: fork/packages.sh\n')
P2P_FRAMEWORK = ('          mkdir -p "{app}/Contents/Frameworks" && ditto {build}/release/BurrowFFI.framework "{app}/Contents/Frameworks/BurrowFFI.framework"'
                 ' && ditto {build}/release/RoomServerFFI.framework "{app}/Contents/Frameworks/RoomServerFFI.framework"'
                 ' && install_name_tool -add_rpath @executable_path/../Frameworks "{app}/Contents/MacOS/NSPortBuilder"\n')
SYNC_PUSH_SKIP = "    if: github.actor != 'nx2apple-online-sync[bot]' || github.ref != 'refs/heads/main'\n"
QUESTIONS = """  - name: Questions and ideas
    url: {github}/discussions
    about: Ask how something works in Q&A, or suggest and talk over an idea in Ideas. Bugs stay as issues, with the forms here.
"""
FORK_QUESTIONS = """  - name: Questions and ideas about NX2Apple
    url: {github}/discussions
    about: NX2Apple's discussions, for how the launcher works and ideas for it. This fork has no discussions of its own.
"""
ALSO_UPSTREAM = """  - type: dropdown
    id: upstream
    attributes:
      label: Does it happen in plain NX2Apple too?
      description: NX2Apple Online is NX2Apple with online play. A problem plain NX2Apple has too is fixed there, report it at {github}/issues.
      options:
        - Only in NX2Apple Online
        - I have not tried plain NX2Apple
    validations:
      required: true
"""
AGENTS_FIRST = '\n\n- **Install the git hooks first.**'
AGENTS_QUICK = "- **The fork's quick checks.** Before a change to `fork/l10n`, `fork/rewrite.py` or `patches/` goes into a PR, run `fork/precheck.sh` (Linux, seconds). A string nothing uses, a semicolon or a word left in English fails the macOS jobs much later otherwise. The friends and rooms library is Burrow (Lumysia/burrow) and the in-room game server is nxroomserver (Lumysia/nxroomserver); `fork/packages.sh` fetches each into its own folder at the tag `fork/fork.json` pins and builds them: change them there, release, then move the pin.\n" + "- **No comments in the fork's code** (`fork/`, `online/`, `frontend/Sources/NXOnline`, the iPhone shell's `Online*` files, `fork-sync.yml` and `fork-checks.yml`). Names and structure explain it. Keep one only when the code cannot be understood without it, or a file header must carry it (licence, tool directive, shebang). Never add a comment that restates a line, narrates a change or describes the setup. What a reader needs beyond the code goes in `fork/README.md`, `fork/p2p.md` or, for the online code, `fork/online.md`. Upstream's files keep their own style.\n" + '- **Our code stays clean, whatever upstream does.** Livia: "以后我们写代码要注意，无论上游代码多么糟糕多么垃圾，我们要保证我们自己写的代码干净优雅" (however bad upstream\'s code is, the code we write stays clean and elegant). Upstream touch points go through `fork/rewrite.py` rules or a small adapter, so upstream\'s style never leaks into ours. Each piece of state has one source of truth, and views only read it (online state lives in OnlineKit). No silent early returns: an exit that does nothing says why (online code logs it with `OnlineLog.note`). Online UI changes come with a flow test.\n' '- **Online screens follow [fork/design.md](fork/design.md)**: the design system upstream has, Apple guidelines and the fork layout rules, on the Mac and iOS alike.\n' '- **Fix the shared cause, once.** Before fixing a bug, search this project\'s issues, PRs and history for similar ones and read how upstream handles the same thing. A bug that was fixed before gets its shared cause removed (often one value worked out in two places), the old patch with it, never a second patch.\n'
AGENTS_FORK = ('- **This repository is a fork.** It is {repo}, NX2Apple ({upstream}) with online play. Read [fork/README.md](fork/README.md) '
               'first. A change to a line of a file upstream owns is a rule in `fork/rewrite.py`, never a hand edit.\n'
               '- **main is upstream\'s newest final release.** Livia: "我们的main以后就是上游的最新的release的那个" (main\'s upstream part is '
               'always upstream\'s newest final release). The `Fork sync` workflow brings a new final release in as a pull request; '
               'between releases, a cherry-pick from upstream is a rare exception for a problem we have, listed with its reason in '
               '[fork/README.md](fork/README.md), and it drops out when the next final release includes it. From 1.5.5 on this holds exactly.\n')


UPSTREAM_PLAYERS_MENU = (
    '        if !games.isEmpty || players.count > 1 {\n'
    '            ToolbarItem(placement: .primaryAction) {\n'
    '                Menu {\n'
    '                    ForEach(players) { profile in\n'
    '                        let name = profile.name.isEmpty ? ShellStrings.text("Player 1") : profile.name\n'
    '                        Button {\n'
    '                            if !fromSystemEcho { actions.onSelectPlayer(profile.slot) }\n'
    '                        } label: {\n'
    '                            if profile.slot == activePlayerSlot {\n'
    '                                Label(name, systemImage: "checkmark")\n'
    '                            } else {\n'
    '                                Text(name)\n'
    '                            }\n'
    '                        }\n'
    '                    }\n'
    '                    Divider()\n'
    '                    Button {\n'
    '                        if !fromSystemEcho { openPlayers() }\n'
    '                    } label: {\n'
    '                        Label(ShellStrings.text("Manage players…"), systemImage: "person.2")\n'
    '                    }\n'
    '                } label: {\n'
    '                    if players.count > 1 || activePlayerSlot != 1 {\n'
    '                        Label(activePlayerDisplayName, systemImage: "person.crop.circle")\n'
    '                            .labelStyle(.titleAndIcon)\n'
    '                    } else {\n'
    '                        Label(ShellStrings.text("Players"), systemImage: "person.crop.circle")\n'
    '                    }\n'
    '                }\n'
    '                .accessibilityLabel(ShellStrings.text("Players") + ", " + activePlayerDisplayName)\n'
    '                .accessibilityIdentifier("players.picker")\n'
    '                .shellTarget("lib.players", radius: 22) { openPlayers() }\n'
    '                .modifier(ToolbarFocusRegistration(targets: targets, target: "lib.players", action: openPlayers))\n'
    '                .disabled(menuPresented).accessibilityHidden(menuPresented)\n'
    '            }\n'
    '            ToolbarSpacer(.fixed, placement: .primaryAction)\n'
    '        }\n'
)
PROFILE_BUTTON = (
    '        ToolbarItem(placement: .primaryAction) {\n'
    '            Button { if !fromSystemEcho { profileOpen = true } } label: {\n'
    '                ProfileToolbarLabel(id: players.first { $0.slot == activePlayerSlot }?.id ?? ShellPlayerProfile.defaultID, name: activePlayerDisplayName)\n'
    '            }\n'
    '            .accessibilityIdentifier("players.picker")\n'
    '            .shellTarget("lib.players", radius: 22) { profileOpen = true }\n'
    '            .modifier(ToolbarFocusRegistration(targets: targets, target: "lib.players", action: { profileOpen = true }))\n'
    '            .disabled(menuPresented).accessibilityHidden(menuPresented)\n'
    '        }\n'
    '        ToolbarSpacer(.fixed, placement: .primaryAction)\n'
)


def ios_profile_rules():
    """Profiles on the iPhone and iPad (ShellUI ProfileSwitch, ProfileSwitcherView): the players button becomes the round
    profile button (the Friends rule puts it in the toolbar), the players screen becomes the switcher, whose pages B and
    the toolbar's Back step through, the shell's players follow OnlineProfiles, and the shell settings ask who plays."""
    lib = 'frontend-ios/Sources/ShellUI/LibraryView.swift'
    actions = 'frontend-ios/Sources/ShellUI/LibraryView+Actions.swift'
    navigation = 'frontend-ios/Sources/ShellUI/LibraryView+Navigation.swift'
    settings = 'frontend-ios/Sources/ShellUI/ShellSettingsView.swift'
    host = 'frontend-ios/Sources/ShellHost/ShellHostModel.swift'
    players = '            items.append(.init(title: "Players", symbol: "person.crop.circle", id: "players.picker", target: "lib.players", placement: .actions, action: openPlayers))\n'
    pushed = '            let pushed = settingsOpen || controllersOpen || shellSettingsOpen || activityLogOpen'
    closing = '.init(title: "Close", symbol: "xmark", id: "players.close", target: "ply.close", placement: .close, action: closePlayers)'
    disappear = '        .onDisappear { targets.values.removeAll(); targets.libraryValues.removeAll() }\n'
    host_start = '        players = shellSettings.players\n        activePlayerSlot = shellSettings.activePlayerSlot\n        reload(afterClaim: true)\n'
    return [
        r(lib, '    @State var playersOpen: Bool = false\n',
          '    @State var playersOpen: Bool = false\n    @ObservedObject var profileSwitch = ProfileSwitch.shared\n'),
        r(lib, '        if !games.isEmpty || players.count > 1 {\n' + players + '        }\n',
          players[4:].replace('action: openPlayers', 'action: { profileOpen = true }')),
        r(lib, f'            return [{closing}]\n',
          '            return [.init(title: profileSwitch.page == .pick ? "Close" : "Back", symbol: profileSwitch.page == .pick ? "xmark" : "chevron.left", '
          'id: "players.close", target: "ply.close", placement: .close, action: closePlayers)]\n'),
        r(lib, pushed + '\n', pushed + ' || profileSwitch.page != .pick\n'),
        r(lib, disappear, disappear +
          '        .onChange(of: profileSwitch.askNow, initial: true) { _, ask in if ask { profileSwitch.askNow = false; openPlayers() } }\n'
          '        .onChange(of: profileSwitch.focusRequest) { _, id in if let id { profileSwitch.focusRequest = nil; focus.id = id; focusRefresh &+= 1 } }\n'),
        r(actions, '        retention.reset()\n        playersOpen = true\n        focus.id = "ply.close"\n',
          '        retention.reset()\n        profileSwitch.reset()\n        playersOpen = true\n        focus.id = "ply.close"\n'),
        r(actions, '    func closePlayers() {\n        guard !fromSystemEcho else { return }\n',
          '    func closePlayers() {\n        guard !fromSystemEcho else { return }\n        if profileSwitch.back() { return }\n'),
        r(navigation, '        ShellPlayersView(\n', '        ProfileSwitcherView(\n'),
        r(navigation, '                                      onOpenActivityLog: { shellSettingsOpen = false; openActivityLog() },\n'
          '                                      onOpenPlayers: { openPlayers() },\n',
          '                                      onOpenActivityLog: { shellSettingsOpen = false; openActivityLog() },\n'),
        r(navigation, '            onRemove: { guardedActions.onRemovePlayer($0) },\n            onModalPresentedChange: { childModalPresented = $0 }\n',
          '            onRemove: { guardedActions.onRemovePlayer($0) },\n'
          '            onClose: closePlayers,\n'
          '            onOpenFriends: { handOffMenu { friendsOpen = true } },\n'
          '            onOpenProfile: { handOffMenu { profileOpen = true } },\n'
          '            onModalPresentedChange: { childModalPresented = $0 }\n'),
        r(navigation, '            playersScreen\n                .navigationTitle(ShellStrings.text("Players"))\n',
          '            playersScreen\n                .navigationTitle(profileSwitch.title)\n'),
        r(navigation, '        if playersOpen && !playersPushedAsSecondary { return ShellStrings.text("Players") }\n',
          '        if playersOpen && !playersPushedAsSecondary { return profileSwitch.title }\n'),
        r(lib, '    var activePlayerDisplayName: String {\n'
          '        let current = players.first(where: { $0.slot == activePlayerSlot }) ?? players.first\n'
          '        guard let current, !current.name.isEmpty else { return ShellStrings.text("Player 1") }\n'
          '        return current.name\n'
          '    }\n',
          '    var activePlayerDisplayName: String { profileSwitch.name(of: players.first(where: { $0.slot == activePlayerSlot }) ?? players.first) }\n'),
        r(host, host_start, '        ProfileSwitch.shared.start(settings: shellSettings, defaultName: hostText("Player 1"))'
          ' { [weak self] slot, name in self?.renamePlayer(slot: slot, to: name) ?? false }\n' + host_start),
        r(host, '        activePlayerSlot = shellSettings.activePlayerSlot\n        shellChoices = Self.choices(of: shellSettings)\n',
          '        activePlayerSlot = shellSettings.activePlayerSlot\n'
          '        ProfileSwitch.shared.follow(players: players, activeSlot: activePlayerSlot, defaultName: hostText("Player 1"))\n'
          '        shellChoices = Self.choices(of: shellSettings)\n'),
    ]


def flaky_wait_rules():
    """Launcher tests that checked async work after a fixed run-loop wait, which a busy CI runner loses: they poll with
    spinUntil (frontend/Tests/NX2AppleTests/SpinUntil.swift) instead, and a test's own LauncherStores never asks devicectl."""
    stores = 'frontend/Sources/NX2Apple/LauncherStores.swift'
    imgs = 'frontend/Tests/NX2AppleTests/BatchRefreshAndImgGuideTests.swift'
    saves = 'frontend/Tests/NX2AppleTests/SaveUnificationTests.swift'
    sticky = 'frontend/Tests/NX2AppleTests/LauncherUIPolishTests.swift'
    sticks = 'frontend/Tests/NX2AppleTests/SettingsNavigationTests.swift'
    watcher = 'frontend/Tests/NXCoreTests/LibraryFolderWatcherTests.swift'
    pull = 'pad.frames["imgGuide", default: []].contains { $0.id == "imgGuide.pull" }'
    return [
        r(stores, '        let devices = DeviceStore(runner: runner, xcrun: xcrun, defaults: defaults)\n',
          '        // A test passes its own defaults, and its device scan finds nothing at once instead of asking devicectl,\n'
          '        // so a sheet that scans when it appears cannot race the devices the test sets.\n'
          '        let realScan = defaults === UserDefaults.standard\n'
          '        let devices: DeviceStore\n'
          '        if realScan {\n'
          '            devices = DeviceStore(runner: runner, xcrun: xcrun, defaults: defaults)\n'
          '        } else {\n'
          '            devices = DeviceStore(runner: runner, xcrun: xcrun, defaults: defaults, listDevices: { _ in [] }, readTeams: { [] })\n'
          '        }\n'),
        r(imgs, '        guideWindow.orderFront(nil)\n        RunLoop.main.run(until: Date().addingTimeInterval(0.15))\n        guideHost.layoutSubtreeIfNeeded()\n',
          '        guideWindow.orderFront(nil)\n'
          f'        spinUntil {{ guideHost.layoutSubtreeIfNeeded(); return !{pull} }}\n'),
        r(imgs, '        stores.deviceStore.installDevice = "UDID-1"\n        RunLoop.main.run(until: Date().addingTimeInterval(0.15))\n        guideHost.layoutSubtreeIfNeeded()\n',
          '        stores.deviceStore.installDevice = "UDID-1"\n'
          f'        spinUntil {{ guideHost.layoutSubtreeIfNeeded(); return {pull} }}\n'),
        r(saves, '            RunLoop.main.run(until: Date().addingTimeInterval(0.45))\n            host.layoutSubtreeIfNeeded()\n',
          '            spinUntil {\n'
          '                host.layoutSubtreeIfNeeded()\n'
          '                let ids = Set(focus.frames[scope, default: []].map(\\.id))\n'
          '                return ["saves.toDevice", "saves.toMac", "saves.refresh"].allSatisfy(ids.contains)\n'
          '            }\n'),
        r(sticky, '        coordinator.restore("settings.general")\n        RunLoop.main.run(until: Date().addingTimeInterval(0.05))\n',
          '        coordinator.restore("settings.general")\n        spinUntil { pinnedStates.last != nil }\n'),
        r(sticky, '        coordinator.restore("settings.controls")\n        RunLoop.main.run(until: Date().addingTimeInterval(0.05))\n',
          '        coordinator.restore("settings.controls")\n        spinUntil { scroll.contentView.bounds.origin.y == 28 }\n'),
        r(sticky, '        NotificationCenter.default.post(name: NSView.boundsDidChangeNotification, object: scroll.contentView)\n'
                  '        RunLoop.main.run(until: Date().addingTimeInterval(0.05))\n        XCTAssertEqual(pinnedStates.last, true)\n',
          '        NotificationCenter.default.post(name: NSView.boundsDidChangeNotification, object: scroll.contentView)\n'
          '        spinUntil { pinnedStates.last == true }\n        XCTAssertEqual(pinnedStates.last, true)\n'),
        r(sticky, '        coordinator.restore("settings.tools")\n        RunLoop.main.run(until: Date().addingTimeInterval(0.05))\n',
          '        coordinator.restore("settings.tools")\n        spinUntil { scroll.contentView.bounds.origin.y == 132 }\n'),
        r(sticks,
          '            aim("sticks.custom", focus); pad.perform(.a); settle()\n'
          '            XCTAssertTrue(stores.sticks.settings.custom)\n'
          '            aim("sticks.left", focus); pad.perform(.right); settle()\n'
          '            XCTAssertEqual(stores.sticks.settings.left, StickDeadzoneSettings().left + 1)\n'
          '            let frame = try XCTUnwrap(focus.frames["main"]?.first { $0.id == "sticks.left" }?.frame)\n',
          '            func stick() -> CGRect? { focus.frames["main"]?.first { $0.id == "sticks.left" }?.frame }\n'
          '            aim("sticks.custom", focus); pad.perform(.a)\n'
          '            spinUntil { stick() != nil }\n'
          '            XCTAssertTrue(stores.sticks.settings.custom)\n'
          '            aim("sticks.left", focus); pad.perform(.right)\n'
          '            XCTAssertEqual(stores.sticks.settings.left, StickDeadzoneSettings().left + 1)\n'
          '            spinUntil { stick().map { $0.minY >= 64 && $0.maxY <= window.contentView!.bounds.height } ?? false }\n'
          '            let frame = try XCTUnwrap(stick())\n'),
        r(sticks,
          '            aim("sticks.custom", focus); pad.perform(.a); settle()\n'
          '            XCTAssertFalse(focus.frames["main", default: []].contains { $0.id == "sticks.left" })\n',
          '            aim("sticks.custom", focus); pad.perform(.a)\n'
          '            spinUntil { stick() == nil }\n'
          '            XCTAssertNil(stick())\n'),
        r(watcher,
          '        watcher.update(paths: [root.path])\n'
          '        RunLoop.current.run(until: Date().addingTimeInterval(0.3))\n',
          '        watcher.update(paths: [root.path])\n'
          '        try Data([0]).write(to: root.appendingPathComponent("ready.txt"))\n'
          '        var seen = 0, quietSince = Date()\n'
          '        let settleDeadline = Date().addingTimeInterval(10)\n'
          '        while Date() < settleDeadline {\n'
          '            RunLoop.current.run(until: Date().addingTimeInterval(0.05))\n'
          '            lock.lock()\n'
          '            let count = callbackCount\n'
          '            lock.unlock()\n'
          '            if count != seen { seen = count; quietSince = Date() }\n'
          '            else if seen > 0, Date().timeIntervalSince(quietSince) >= 1 { break }\n'
          '        }\n'),
    ]

def profile_rules():
    """Profiles (NXOnline ProfileSync, ProfileButton): the launcher's players follow OnlineProfiles, one round profile button
    takes the place of upstream's player menu in the top bar and joins console mode's top bar, and console mode hands the
    controller to the profile switcher while it is open."""
    stores = 'frontend/Sources/NX2Apple/LauncherStores.swift'
    header = 'frontend/Sources/NX2Apple/LauncherView+Header.swift'
    home = 'frontend/Sources/NX2Apple/ConsoleHomeView.swift'
    console = 'frontend/Sources/NX2Apple/ConsoleView.swift'
    settings = ('                .padTarget("top.settings", scope: "main", focusColor: page == .settings ? LauncherPalette.segmentSelectedText : nil, '
                'activate: { page = .settings })\n')
    slider = '        if editingOption != nil, input == .back || input == .activate { editingOption = nil; return }   // A or B lets a slider go\n'
    return [
        r(stores, 'import Combine\nimport NXCore\nimport NXModel\n', 'import Combine\nimport NXCore\nimport NXModel\nimport NXOnline\n'),
        r(stores, '        wirePanels()\n    }\n',
          '        wirePanels()\n'
          '        if defaults === UserDefaults.standard { ProfileSync.shared.attach(players, localizer: localizer) }\n'
          '    }\n'),
        r(header, '                PlayerPicker(players: stores.players, compact: searching)   // whose saves Play uses (PlayerPicker.swift)\n'
                  '                searchField\n',
          '                searchField\n'),
        r(header, settings, settings + '                ProfileButton(.header, players: stores.players, localizer: loc)\n'),
        r(home, 'import SwiftUI\nimport NXCore\nimport NXLauncher\n', 'import SwiftUI\nimport NXCore\nimport NXLauncher\nimport NXOnline\n'),
        r(home, '            barButton("line.3.horizontal", id: "console.menuButton", label: t("console.menu")) { driver.openMenu() }\n',
          '            barButton("line.3.horizontal", id: "console.menuButton", label: t("console.menu")) { driver.openMenu() }\n'
          '            ProfileButton(.console)\n'),
        r(console, 'import Combine\nimport NXCore\nimport NXLauncher\n', 'import Combine\nimport NXCore\nimport NXLauncher\nimport NXOnline\n'),
        r(console, slider,
          slider +
          '        if ProfileSync.shared.switcherOpen {\n'
          '            pad.show(default: pad.focused)\n'
          '            switch input {\n'
          '            case .back: ProfileSync.shared.back()\n'
          '            case .activate: pad.activate()\n'
          '            case .left: pad.horizontal(-1)\n'
          '            case .right: pad.horizontal(1)\n'
          '            case .up: pad.move(dx: 0, dy: -1)\n'
          '            case .down: pad.move(dx: 0, dy: 1)\n'
          '            default: break\n'
          '            }\n'
          '            return\n'
          '        }\n'),
    ]


def cloud_save_name_rules():
    """Saves sync by who plays (engine patch 9013): the game names its cloud file from DM_SAVE_SYNC_USERS, so every check before
    and after a start finds the file through the same value (OnlineKit SaveSyncUsers, NXOnline CloudSaveFile)."""
    sync = 'frontend/Sources/NXCore/CloudSaveSync.swift'
    gate = 'frontend/Sources/NX2Apple/CloudSaveGate.swift'
    card = 'frontend/Sources/NX2Apple/CloudSavesCard.swift'
    console = 'frontend/Sources/NX2Apple/ConsoleCloudSaves.swift'
    desktop = 'frontend/Sources/NX2Apple/LiveConsoleDriver+Desktop.swift'
    shell = 'frontend-ios/Sources/ShellHost/CloudSaveSyncCheck.swift'
    model = 'frontend-ios/Sources/ShellHost/ShellHostModel.swift'
    inputs = 'frontend-ios/Sources/ShellUI/ShellInputs.swift'
    detail = 'frontend-ios/Sources/ShellUI/GameDetailView.swift'
    return [
        r(card, '                        folderRow(setting)\n',
          '                        folderRow(setting)\n'
          '                        if let folder = setting.folder, SaveEngines.forApp(game.appPath, titleID: game.titleID) is DmSaveEngine {\n'
          '                            CloudUserIDToggle(folder: URL(fileURLWithPath: folder), titleID: game.titleID,\n'
          '                                              title: loc.t("ios.ui.online.sharedID"), note: loc.t("ios.ui.online.sharedIDNote"))\n'
          '                                .padding(.horizontal, 18)\n'
          '                        }\n'),
        r(inputs, '    public var cloudSaves: String?\n', '    public var cloudSaves: String?\n    public var cloudFolder: URL?\n'),
        r(inputs, 'cloudSaves: String? = nil, cloudNote:', 'cloudSaves: String? = nil, cloudFolder: URL? = nil, cloudNote:'),
        r(inputs, '        self.cloudSaves = cloudSaves\n', '        self.cloudSaves = cloudSaves\n        self.cloudFolder = cloudFolder\n'),
        r(model, '        var cloud: String?\n', '        var cloud: String?\n        var cloudFolder: URL?\n'),
        r(model, 'case .own(let url): cloud = url.lastPathComponent', 'case .own(let url): cloudFolder = url; cloud = url.lastPathComponent'),
        r(model, 'cloudSaves: cloud, cloudNote: cloudNote', 'cloudSaves: cloud, cloudFolder: cloudFolder, cloudNote: cloudNote'),
        r(detail, 'import SwiftUI\n', 'import OnlineKit\nimport SwiftUI\n'),
        r(detail, '            .id("set.cloud")\n',
          '            .id("set.cloud")\n'
          '            if let folder = detail.cloudFolder {\n'
          '                SharedUserIDToggle(folder: folder, titleID: detail.id,\n'
          '                                   title: ShellStrings.text("Same user ID on every device"),\n'
          '                                   note: ShellStrings.text("If two of your devices join the same room, the game sees them as one player."))\n'
          '            }\n'),
        r(sync, '    package static func saveFile(folder: String, titleID: String, slot: Int = 1) -> String {\n'
                '        let id = titleID.uppercased()\n'
                '        let name = AccountUsersRegistry.cloudArchiveName(slot: slot)\n'
                '        return (folder as NSString).lastPathComponent.uppercased() == id ? folder + "/" + name : folder + "/" + id + "/" + name\n'
                '    }\n',
          '    package static func saveFile(folder: String, titleID: String, slot: Int = 1, name: String? = nil) -> String {\n'
          '        titleFolder(folder: folder, titleID: titleID) + "/" + (name ?? AccountUsersRegistry.cloudArchiveName(slot: slot))\n'
          '    }\n\n'
          '    package static func titleFolder(folder: String, titleID: String) -> String {\n'
          '        let id = titleID.uppercased()\n'
          '        return (folder as NSString).lastPathComponent.uppercased() == id ? folder : folder + "/" + id\n'
          '    }\n'),
        r(gate, 'import Foundation\nimport NXCore\n', 'import Foundation\nimport NXCore\nimport NXOnline\n'),
        r(sync, '    package static func check(folder: String, titleID: String, slot: Int = 1, fm: FileManager = .default) -> FolderCheck {\n',
          '    package static func check(folder: String, titleID: String, slot: Int = 1, name: String? = nil, fm: FileManager = .default) -> FolderCheck {\n'),
        r(sync, '        let file = saveFile(folder: folder, titleID: titleID, slot: slot)\n        guard fm.fileExists(atPath: file) else { return .noSave }\n',
          '        let file = saveFile(folder: folder, titleID: titleID, slot: slot, name: name)\n        guard fm.fileExists(atPath: file) else { return .noSave }\n'),
        r(card, '        let check = preview?.check ?? setting.folder.map { CloudSaveSync.check(folder: $0, titleID: game.titleID, slot: activeSlot) }\n',
          '        let check = preview?.check ?? setting.folder.map {\n'
          '            CloudSaveSync.check(folder: $0, titleID: game.titleID, slot: activeSlot,\n'
          '                                name: CloudSaveFile.name(folder: $0, titleID: game.titleID, slot: activeSlot, app: game.appPath,\n'
          '                                                         environment: CloudSaveFile.nextStart))\n'
          '        }\n'),
        r(console, 'import NXLauncher\n', 'import NXLauncher\nimport NXOnline\n'),
        r(console, '        var appPath: String\n    }\n', '        var appPath: String\n        var launch: [String: String] = [:]\n    }\n'),
        r(console, '            .map { Input(id: $0.id.uuidString, title: $0.name, titleID: $0.titleID, appPath: $0.appPath) }\n',
          '            .map { Input(id: $0.id.uuidString, title: $0.name, titleID: $0.titleID, appPath: $0.appPath, launch: CloudSaveFile.nextStart) }\n'),
        r(console, '        inputs.map { row(id: $0.id, title: $0.title, saves: GameCloudSaves(titleID: $0.titleID, appPath: $0.appPath)) }\n',
          '        inputs.map { row(id: $0.id, title: $0.title, saves: GameCloudSaves(titleID: $0.titleID, appPath: $0.appPath), launch: $0.launch) }\n'),
        r(console, '    static func row(id: String, title: String, saves: GameCloudSaves) -> ConsoleSaveRow {\n',
          '    static func row(id: String, title: String, saves: GameCloudSaves, launch: [String: String] = [:]) -> ConsoleSaveRow {\n'),
        r(console, '        let check = CloudSaveSync.check(folder: folder, titleID: saves.titleID)\n',
          '        let check = CloudSaveSync.check(folder: folder, titleID: saves.titleID,\n'
          '                                        name: CloudSaveFile.name(folder: folder, titleID: saves.titleID, slot: 1, app: saves.appPath, environment: launch))\n'),
        r(desktop, 'import NXCore\nimport NXModel\n', 'import NXCore\nimport NXModel\nimport NXOnline\n'),
        r(desktop, '            ? ConsoleCloudSaves.row(id: gameID, title: game.name, saves: GameCloudSaves(titleID: game.titleID, appPath: game.appPath)) : nil\n',
          '            ? ConsoleCloudSaves.row(id: gameID, title: game.name, saves: GameCloudSaves(titleID: game.titleID, appPath: game.appPath),\n'
          '                                    launch: CloudSaveFile.nextStart) : nil\n'),
        r(gate, '            guard let folder = CloudSaveSync.folder(for: environment[engine.syncKey]) else { return nil }\n'
                '            let save = environment[engine.saveKey].map { URL(fileURLWithPath: $0) } ?? mac.save\n'
                '            start = CloudSaveStart(titleID: game.titleID, gameName: game.name,\n'
                '                                   cloudFile: URL(fileURLWithPath: CloudSaveSync.saveFile(folder: folder, titleID: game.titleID)),\n',
          '            guard let folder = CloudSaveSync.folder(for: environment[engine.syncKey]),\n'
          '                  let cloudFile = CloudSaveFile.path(folder: folder, titleID: game.titleID, slot: 1, environment: environment) else { return nil }\n'
          '            let save = environment[engine.saveKey].map { URL(fileURLWithPath: $0) } ?? mac.save\n'
          '            start = CloudSaveStart(titleID: game.titleID, gameName: game.name,\n'
          '                                   cloudFile: URL(fileURLWithPath: cloudFile),\n'),
        r(gate, '            start = CloudSaveStart(titleID: game.titleID, gameName: game.name,\n'
                '                                   cloudFile: URL(fileURLWithPath: CloudSaveSync.saveFile(folder: folder, titleID: game.titleID, slot: slot)),\n',
          '            guard let cloudFile = CloudSaveFile.path(folder: folder, titleID: game.titleID, slot: slot,\n'
          '                                                     environment: engine is DmSaveEngine ? environment : [:]) else { return nil }\n'
          '            start = CloudSaveStart(titleID: game.titleID, gameName: game.name,\n'
          '                                   cloudFile: URL(fileURLWithPath: cloudFile),\n'),
        r(card, 'import NXLauncher\n', 'import NXLauncher\nimport NXOnline\n'),
        r(card, '        let cloudFile = URL(fileURLWithPath: CloudSaveSync.saveFile(folder: folder, titleID: game.titleID, slot: slot))\n',
          '        guard let cloudPath = CloudSaveFile.path(folder: folder, titleID: game.titleID, slot: slot,\n'
          '                                                 environment: isDm ? CloudSaveFile.nextStart : [:]) else { return nil }\n'
          '        let cloudFile = URL(fileURLWithPath: cloudPath)\n'),
        r(shell, 'import Foundation\nimport ShellUI\n', 'import Foundation\nimport OnlineKit\nimport ShellUI\n'),
        r(shell, '    public static func cloudFileURL(folder: URL, titleID: String, slot: Int = 1) -> URL {\n'
                 '        let upper = titleID.uppercased()\n'
                 '        let fileName = ShellPlayerValidation.cloudArchiveName(slot: slot)\n'
                 '        if folder.lastPathComponent.caseInsensitiveCompare(upper) == .orderedSame {\n'
                 '            return folder.appendingPathComponent(fileName, isDirectory: false)\n'
                 '        }\n'
                 '        return folder.appendingPathComponent(upper, isDirectory: true)\n'
                 '            .appendingPathComponent(fileName, isDirectory: false)\n'
                 '    }\n',
          '    public static func cloudFileURL(folder: URL, titleID: String, slot: Int = 1, syncUsers: String? = nil) -> URL {\n'
          '        let upper = titleID.uppercased()\n'
          '        let dir = folder.lastPathComponent.caseInsensitiveCompare(upper) == .orderedSame ? folder : folder.appendingPathComponent(upper, isDirectory: true)\n'
          '        let fileName = SaveSyncUsers.fileName(slot: slot, value: syncUsers, slotName: ShellPlayerValidation.cloudArchiveName(slot: slot), in: dir)\n'
          '        return dir.appendingPathComponent(fileName ?? ShellPlayerValidation.cloudArchiveName(slot: slot), isDirectory: false)\n'
          '    }\n'),
        r(shell, '                               slot: Int = 1,\n                               downloadTimeout: TimeInterval = 4.0,\n',
          '                               slot: Int = 1,\n                               syncUsers: String? = nil,\n                               downloadTimeout: TimeInterval = 4.0,\n'),
        r(shell, '        let cloudFile = cloudFileURL(folder: cloudFolder, titleID: titleID, slot: slot)\n',
          '        let cloudFile = cloudFileURL(folder: cloudFolder, titleID: titleID, slot: slot, syncUsers: syncUsers)\n'),
        r(model, '        if let cloudFolder = cloud {\n            let report = await Task.detached(priority: .userInitiated) {\n'
                 '                CloudSaveSyncCheck.inspect(cloudFolder: cloudFolder, titleID: id, appFolder: gameAppFolder, slot: effectivePlayerSlot)\n',
          '        game.online = await ShellOnlineLaunch.environment(titleID: id)\n'
          '        if let cloudFolder = cloud {\n            let syncUsers = game.online[SaveSyncUsers.key]\n'
          '            let report = await Task.detached(priority: .userInitiated) {\n'
          '                CloudSaveSyncCheck.inspect(cloudFolder: cloudFolder, titleID: id, appFolder: gameAppFolder, slot: effectivePlayerSlot, syncUsers: syncUsers)\n'),
    ]


def amiibo_folder_rules():
    """The in-game amiibo menus list the folder the launcher keeps the game's dumps in, named at launch (DM_AMIIBO_DIR, patch 9034)."""
    start = 'frontend/Sources/NX2Apple/GameStart.swift'
    plan = 'frontend-ios/Sources/ShellHost/EngineLaunchPlan.swift'
    return [
        r(start, '        if !NxkitLaunch.isNxkit(app: game.appPath) {\n            environment.merge(MacMenuText.environment(lang: lang)) { $1 }\n',
          '        if !NxkitLaunch.isNxkit(app: game.appPath) {\n            environment.merge(MacMenuText.environment(lang: lang)) { $1 }\n'
          '            environment["DM_AMIIBO_DIR"] = AmiiboFiles.macFolder(titleID: game.titleID,\n'
          '                                                                      support: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]).path\n'),
        r(plan, '        env["DM_SAVE"] = save.path\n',
          '        env["DM_SAVE"] = save.path\n        env["DM_AMIIBO_DIR"] = gdir.appendingPathComponent("amiibo", isDirectory: true).path\n'),
    ]



def cloud_save_container_rules():
    """Cloud saves on by default: every game syncs through the app's own iCloud container until the player chooses another folder
    (OnlineKit CloudSaveContainer, fork/online.md). The Mac launcher reaches it in iCloud Drive as the standard
    folder of SaveLocations, the iPhone app through its entitlement, which build_shell.sh adds when the signing profile carries one."""
    locations = 'frontend/Sources/NXCore/SaveLocation.swift'
    card = 'frontend/Sources/NX2Apple/GlobalSavesCard.swift'
    model = 'frontend-ios/Sources/ShellHost/ShellHostModel.swift'
    shell = 'frontend-ios/Shell/build_shell.sh'
    return [
        r(locations, "    /// The cloud setting that counts: this game's override, else what the game already has (`own`, from CloudSaveSync.resolve), else the global setup.\n",
          '    /// The cloud folder every game uses while nothing sets one (the fork\'s iCloud container, NXOnline CloudSaveDefault).\n'
          '    package static var standardCloudFolder: () -> String? = { nil }\n\n'
          '    /// The folder the setup for every game gives: its folder while on, the standard one while it was never set up, nil once turned off.\n'
          '    package static func globalCloudFolder(_ global: SaveGlobalSettings) -> String? {\n'
          '        if global.cloudOn, let folder = global.cloudFolder, !folder.isEmpty { return folder }\n'
          '        return global.cloudFolder == nil ? standardCloudFolder() : nil\n'
          '    }\n\n'
          "    /// The cloud setting that counts: this game's override, else what the game already has (`own`, from CloudSaveSync.resolve), else the global setup.\n"),
        r(locations, '        return EffectiveCloud(folder: nil, source: .standard)\n    }\n',
          '        return EffectiveCloud(folder: global.cloudFolder == nil ? standardCloudFolder() : nil, source: .standard)\n    }\n'),
        r(locations, "    /// The cloud folder (`DM_SAVE_SYNC`) is only written when the global setup, an override or the game's own setting decides.\n",
          "    /// The cloud folder (`DM_SAVE_SYNC`) is written when the global setup, an override or the game's own setting decides, or the standard folder is there.\n"),
        r(locations, '        if cloud.source == .global || cloud.source == .game { env[engine.syncKey] = cloud.folder ?? "0" }\n',
          '        if cloud.source == .global || cloud.source == .game || cloud.isOn { env[engine.syncKey] = cloud.folder ?? "0" }\n'),
        r(card, '    private var global: SaveGlobalSettings { settings.global }\n',
          '    private var global: SaveGlobalSettings { settings.global }\n'
          '    private var cloudOn: Bool { SaveLocations.globalCloudFolder(global) != nil }\n'),
        r(card, 'dot: global.cloudOn ? LauncherPalette.ready : LauncherPalette.unbuilt) {', 'dot: cloudOn ? LauncherPalette.ready : LauncherPalette.unbuilt) {'),
        r(card, 'Button(loc.t(global.cloudOn ? "cloud.turnOff" : "savesloc.useICloud")) { toggleCloud() }',
          'Button(loc.t(cloudOn ? "cloud.turnOff" : "savesloc.useICloud")) { toggleCloud() }'),
        r(card, '        guard global.cloudOn, let folder = global.cloudFolder else { return loc.t("cloud.off") }\n',
          '        guard let folder = SaveLocations.globalCloudFolder(global) else { return loc.t("cloud.off") }\n'),
        r(card, '        if value.cloudOn { value.cloudOn = false }\n',
          '        if cloudOn { value.cloudFolder = SaveLocations.globalCloudFolder(value); value.cloudOn = false }\n'),
        r('frontend/Sources/NX2Apple/NX2AppleApp.swift', '    @MainActor static var deferTermination: () -> Bool = { false }\n',
          '    @MainActor static var deferTermination: () -> Bool = { false }\n\n'
          '    override init() {\n'
          '        CloudSaveDefault.install()\n'
          '        super.init()\n'
          '    }\n'),
        r(model, '    enum CloudSaves { case off, own(URL), stale, shell(URL), none }\n',
          '    enum CloudSaves { case off, own(URL), stale, shell(URL), standard(URL), none }\n'),
        r(model, '            if case .url(let url) = shellCloud.resolve() { return .shell(url) }\n            return .none\n',
          '            if case .url(let url) = shellCloud.resolve() { return .shell(url) }\n'
          '            if let url = CloudSaveFolder.shared.documents { return .standard(url) }\n'
          '            return .none\n'),
        r(model, '        case .shell(let url): cloud = hostText("\\(url.lastPathComponent) (from Settings)"); cloudFromShell = true\n',
          '        case .shell(let url): cloudFolder = url; cloud = hostText("\\(url.lastPathComponent) (from Settings)"); cloudFromShell = true\n'
          '        case .standard(let url): cloudFolder = url; cloud = hostText("This app\'s folder in iCloud Drive")\n'),
        r(model, '        case .own(let url), .shell(let url): cloud = url\n', '        case .own(let url), .shell(let url), .standard(let url): cloud = url\n'),
        r('frontend-ios/Sources/ShellHost/ShellHostModel+Saves.swift', '        case .own, .shell: return true\n', '        case .own, .shell, .standard: return true\n'),
        r(shell, '#   DM_ENTITLEMENTS      empty: no Increased Memory Limit request in the prepared project (default: requested, as build_ipa.sh does)\n',
          '#   DM_ENTITLEMENTS      empty: no Increased Memory Limit request in the prepared project (default: requested, as build_ipa.sh does)\n'
          '#   DM_ICLOUD_CONTAINER  the app\'s own iCloud container, when the signing profile carries one: cloud saves default to it\n'),
        r(shell, '/usr/libexec/PlistBuddy -c "Add :DMForkPatches string $DM_FORK_PATCHES" Gen/Info.plist > /dev/null || die "DMForkPatches"\n',
          '/usr/libexec/PlistBuddy -c "Add :DMForkPatches string $DM_FORK_PATCHES" Gen/Info.plist > /dev/null || die "DMForkPatches"\n'
          'if [ -n "${DM_ICLOUD_CONTAINER:-}" ]; then\n'
          '  for key in icloud-container-identifiers ubiquity-container-identifiers; do\n'
          '    /usr/libexec/PlistBuddy -c "Add :com.apple.developer.$key array" -c "Add :com.apple.developer.$key:0 string $DM_ICLOUD_CONTAINER" Gen/DmShell.entitlements > /dev/null || die "iCloud entitlements"\n'
          '  done\n'
          '  /usr/libexec/PlistBuddy -c "Add :com.apple.developer.icloud-services array" -c "Add :com.apple.developer.icloud-services:0 string CloudDocuments" Gen/DmShell.entitlements > /dev/null || die "iCloud entitlements"\n'
          '  /usr/libexec/PlistBuddy -c "Add :NSUbiquitousContainers dict" -c "Add :NSUbiquitousContainers:$DM_ICLOUD_CONTAINER dict" \\\n'
          '    -c "Add :NSUbiquitousContainers:$DM_ICLOUD_CONTAINER:NSUbiquitousContainerIsDocumentScopePublic bool true" \\\n'
          '    -c "Add :NSUbiquitousContainers:$DM_ICLOUD_CONTAINER:NSUbiquitousContainerName string $DM_SHELL_NAME" \\\n'
          '    -c "Add :NSUbiquitousContainers:$DM_ICLOUD_CONTAINER:NSUbiquitousContainerSupportedFolderLevels string Any" Gen/Info.plist > /dev/null || die "NSUbiquitousContainers"\n'
          '  t "iCloud container: $DM_ICLOUD_CONTAINER (cloud saves default to it)"\n'
          'fi\n'),
    ]



def load(root=ROOT):
    return json.loads((root / 'fork/fork.json').read_text(encoding='utf-8'))


def rules(fork):
    upstream, repo, app, bundle, key = fork['upstream'], fork['repository'], fork['app_name'], fork['bundle_id'], fork['public_key']
    github, ours = f'https://github.com/{upstream}', f'https://github.com/{repo}'
    shell_id, shell_root = f'{bundle}.shell', f'/Library/Application Support/{bundle}/shell'
    return [
        Version(fork['revision']),
        QtVersion(fork['revision']),
        r('frontend/Sources/NX2Apple/ConsolePages.swift', 'ConsoleSectionHeading(title: t("console.gamePad.rumble"), compact: compact)',
          'let rumbleOnly = game.controllerSettings.allSatisfy { $0.env.hasPrefix("DM_RUMBLE") }\n'
          '            ConsoleSectionHeading(title: rumbleOnly ? t("console.gamePad.rumble") : t("launch.section.Controls"), compact: compact)'),
        r('frontend/Sources/NXCore/ReleaseSource.swift', f'init(repository: String = "{upstream}")', f'init(repository: String = "{repo}")'),
        r('frontend/Sources/NXCore/ReleaseNotes.swift', f'static let repository = "{upstream}"', f'static let repository = "{repo}"'),
        r('frontend/Sources/NXCore/EngineUpdater.swift', f'"{github}/releases/download/"', f'"{ours}/releases/download/"'),
        r('frontend/Sources/NXCore/EngineManifest.swift', f'static let publicKey = "{UPSTREAM_KEY}"', f'static let publicKey = "{key}"'),
        r('frontend/engine-signing.pub', f'\n{UPSTREAM_KEY}\n', f'\n{key}\n'),
        r('frontend/Sources/NXModel/RepoStore.swift', f'"{github}.git"', f'"{ours}.git"'),
        r('frontend/Sources/NXLauncher/ToolsCard.swift', f'Link("github.com/{upstream}"', f'Link("github.com/{repo}"'),
        r('frontend/Sources/NXLauncher/UpdateSheet.swift', f'"{github}/releases/tag/', f'"{ours}/releases/tag/', every=True),
        r('frontend/Sources/NXCore/Uninstall.swift', f'origin.contains("{upstream}")', f'origin.contains("{repo}")'),
        r('frontend-ios/Shell/App/ShellApp.swift', f'"{github}/releases"', f'"{ours}/releases"'),
        r('.github/workflows/build-mac-app.yml', f"static let publicKey = \"{UPSTREAM_KEY[:23]}'", f"static let publicKey = \"{key[:23]}'"),
        r('.github/workflows/build-mac-app.yml', f'<key>CFBundleIdentifier</key><string>{UPSTREAM_BUNDLE}</string>',
          f'<key>CFBundleIdentifier</key><string>{bundle}</string>'),
        r('.github/workflows/build-mac-app.yml', '<key>CFBundleName</key><string>NX2Apple</string>', f'<key>CFBundleName</key><string>{app}</string>'),
        r('.github/workflows/build-mac-app.yml', '<key>CFBundleDisplayName</key><string>NX2Apple</string>', f'<key>CFBundleDisplayName</key><string>{app}</string>'),
        r('.github/workflows/build-mac-app.yml', ZIP_STEP,
          f'rm -rf fork-zip && mkdir fork-zip && ditto "$APP" "fork-zip/{app}.app" && (cd fork-zip && ditto -c -k --keepParent "{app}.app" ../NX2Apple-macOS-arm64.zip)'),
        r('.github/workflows/build-mac-app.yml', '--title "NX2Apple $VERSION release candidate $RC"', f'--title "{app} $VERSION release candidate $RC"', every=True),
        r('.github/workflows/build-mac-app.yml', '"Release candidate $RC of NX2Apple $VERSION.', f'"Release candidate $RC of {app} $VERSION.'),
        r('.github/workflows/build-mac-app.yml', 'notes="NX2Apple $GITHUB_REF_NAME"', f'notes="{app} $GITHUB_REF_NAME"'),
        r('frontend-ios/Sources/ShellDemo/HostDemo.swift', f'"{github}/releases"', f'"{ours}/releases"'),
        r('frontend-qt/nspb_qt/app_update.py', f"'https://api.github.com/repos/{upstream}/releases/latest'", f"'https://api.github.com/repos/{repo}/releases/latest'"),
        r('frontend-qt/nspb_qt/app_update.py', f"'{github}/releases/latest'", f"'{ours}/releases'"),
        r('frontend-qt/nspb_qt/model.py', f"REPO_URL = '{github}.git'", f"REPO_URL = '{ours}.git'"),
        # Burrow finds the player's other devices on the Wi-Fi by mDNS (_irohv1._udp); iOS only lets an app browse listed services.
        r('frontend-ios/Shell/project-shell.yml', '          - _http._tcp\n', '          - _http._tcp\n          - _irohv1._udp\n'),
        # A system sitecustomize (Debian and Ubuntu ship one) is already imported, so the probe must load the shim's own.
        r('frontend-qt/tests/test_win.py', 'f"import sys; sys.path.insert(0, {str(sd)!r}); import sitecustomize\\n"',
          'f"import sys; sys.path.insert(0, {str(sd)!r}); sys.modules.pop(\'sitecustomize\', None); import sitecustomize\\n"'),
        r('frontend-qt/nspb_qt/ui.py', f"url = '{github}'", f"url = '{ours}'"),
        r('frontend-qt/nspb_qt/ui.py', "self.title_label = QLabel('NX2Apple')", f"self.title_label = QLabel('{app}')"),
        r('frontend-qt/nspb_qt/ui.py', "self.setWindowTitle(f'NX2Apple v{APP_VERSION}')", f"self.setWindowTitle(f'{app} v{{APP_VERSION}}')"),
        r('frontend-qt/nspb_qt/__main__.py', "app.setApplicationDisplayName('NX2Apple')", f"app.setApplicationDisplayName('{app}')"),
        Copy('frontend-qt/nspb_qt/assets/app_icon.png', 'fork/icon/windows/app_icon.png'),
        Copy('frontend-qt/nspb_qt/assets/app_icon.ico', 'fork/icon/windows/app_icon.ico'),
        # tarfile stops reading at the end-of-archive blocks, but git may still be writing the last record's padding: a closed pipe killed it
        # with SIGPIPE and the tree failed with "git archive failed: " and nothing after it. The pipe is read to its end, and a failure names how git ended.
        r('tools/engine.py', "    proc.stdout.close()\n    if proc.wait(): raise Fail(f'git archive failed: {proc.stderr.read().decode(errors=\"replace\").strip()[-500:]}')\n",
          "    while proc.stdout.read(1 << 16): pass\n"
          "    proc.stdout.close()\n"
          "    code = proc.wait()\n"
          "    if code:\n"
          "        how = f'was killed by signal {-code}' if code < 0 else f'exited {code}'\n"
          "        raise Fail(f'git archive {how} in {eng}: {proc.stderr.read().decode(errors=\"replace\").strip()[-500:] or \"no message\"}')\n"),
        r('tools/build_shell_template.py', "        shutil.rmtree(built / 'Frameworks', ignore_errors=True)\n",
          "        for fw in (built / 'Frameworks').glob('*'):\n"
          "            if fw.name not in ('BurrowFFI.framework', 'RoomServerFFI.framework'):\n"
          "                shutil.rmtree(fw, ignore_errors=True)\n"),
        r('frontend-qt/nspb_qt/win/shell_export.py', "        shutil.rmtree(staged_app / 'Frameworks', ignore_errors=True)\n",
          "        for fw in (staged_app / 'Frameworks').glob('*'):\n"
          "            if fw.name not in ('BurrowFFI.framework', 'RoomServerFFI.framework'):\n"
          "                shutil.rmtree(fw, ignore_errors=True)\n"),
        r('frontend-qt/nspb_qt/win/shell_export.py', "        executables = [f'Payload/{APP_NAME}/{SCHEME}']\n",
          "        executables = [f'Payload/{APP_NAME}/{SCHEME}']\n"
          "        if (staged_app / 'Frameworks' / 'BurrowFFI.framework' / 'BurrowFFI').is_file():\n"
          "            executables.append(f'Payload/{APP_NAME}/Frameworks/BurrowFFI.framework/BurrowFFI')\n"
          "        if (staged_app / 'Frameworks' / 'RoomServerFFI.framework' / 'RoomServerFFI').is_file():\n"
          "            executables.append(f'Payload/{APP_NAME}/Frameworks/RoomServerFFI.framework/RoomServerFFI')\n"),
        r('.github/workflows/build-qt.yml', "          command -v xcodegen || brew install xcodegen\n          python3 tools/engine.py -q sync\n",
          "          command -v xcodegen || brew install xcodegen\n          python3 tools/engine.py -q sync\n"
          "          fork/packages.sh\n"
          "          test -d burrow/apple/BurrowFFI.xcframework/ios-arm64\n"),
        r('.github/workflows/build-qt.yml', "          du -sh \"$RUNNER_TEMP/shell_template/DmShell.app\"\n",
          "          du -sh \"$RUNNER_TEMP/shell_template/DmShell.app\"\n"
          "          test -f \"$RUNNER_TEMP/shell_template/DmShell.app/Frameworks/BurrowFFI.framework/BurrowFFI\"\n"
          "          test -f \"$RUNNER_TEMP/shell_template/DmShell.app/Frameworks/RoomServerFFI.framework/RoomServerFFI\"\n"),
        r('.github/workflows/build-qt.yml', '              gh release create "$TAG" --prerelease --latest=false --verify-tag \\\n'
          '                --title "NX2Apple $ver release candidate $rc" \\\n                --notes "Release candidate $rc of NX2Apple $ver."\n',
          '              gh release create "$TAG" --draft --prerelease --latest=false --verify-tag \\\n'
          f'                --title "{app} $ver release candidate $rc" \\\n                --notes "Release candidate $rc of {app} $ver."\n'),
        r('.github/workflows/build-qt.yml', '              gh release create "$TAG" --verify-tag --title "$TAG" --notes "NX2Apple $TAG"\n',
          f'              gh release create "$TAG" --verify-tag --title "$TAG" --notes "{app} $TAG"\n'),
        r('frontend/Sources/NXCore/ShellLibrary.swift', f'defaultBundleID = "{UPSTREAM_SHELL_ID}"', f'defaultBundleID = "{shell_id}"'),
        r('frontend/Sources/NXCore/ShellRootMigration.swift', f'home + "{UPSTREAM_SHELL_ROOT}"', f'home + "{shell_root}"'),
        r('frontend/Sources/NXCore/ShellLibrary.swift',
          '    package static func previewRoot(defaults: UserDefaults = .standard, parent: String, home: String = NSHomeDirectory()) -> String {\n',
          '    package static func previewRoot(defaults: UserDefaults = .standard, parent: String, home: String = NSHomeDirectory()) -> String {\n'
          '        forgetSharedRoot(defaults: defaults, home: home)\n'),
        r('frontend/Sources/NXCore/ShellLibrary.swift',
          '    package static func resolveRoot(defaults: UserDefaults = .standard, parent: String, home: String = NSHomeDirectory()) -> String {\n',
          '    package static func resolveRoot(defaults: UserDefaults = .standard, parent: String, home: String = NSHomeDirectory()) -> String {\n'
          '        forgetSharedRoot(defaults: defaults, home: home)\n'),
        r('frontend/Sources/NXCore/ShellLibrary.swift', '    /// Moves an old root to the default place and saves the answer.',
          '    private static func forgetSharedRoot(defaults: UserDefaults, home: String) {\n'
          f'        if defaults.string(forKey: "shellRoot") == home + "{UPSTREAM_SHELL_ROOT}" {{ defaults.removeObject(forKey: "shellRoot") }}\n'
          '    }\n\n'
          '    /// Moves an old root to the default place and saves the answer.'),
        r('tools/build_shell_template.py', f"DM_BUNDLE_ID='{UPSTREAM_SHELL_ID}'", f"DM_BUNDLE_ID='{shell_id}'"),
        r('frontend-qt/nspb_qt/win/shell_export.py', f"DEFAULT_BUNDLE_ID = '{UPSTREAM_SHELL_ID}'", f"DEFAULT_BUNDLE_ID = '{shell_id}'"),
        r('frontend-qt/nspb_qt/ui.py', f"setPlaceholderText('{UPSTREAM_SHELL_ID}')", f"setPlaceholderText('{shell_id}')"),
        r('frontend-qt/nspb_qt/amiibo.py', f"SHELL_BUNDLE_PREFIX = '{UPSTREAM_SHELL_ID}'", f"SHELL_BUNDLE_PREFIX = '{shell_id}'"),
        r('frontend-qt/nspb_qt/refresh_flow.py', f"bundle_id = custom_bid or '{UPSTREAM_SHELL_ID}'", f"bundle_id = custom_bid or '{shell_id}'"),
        r('frontend-qt/nspb_qt/model.py', "return str(lib.default_state_dir() / 'shell')", "return str(lib.default_state_dir() / 'shell-online')"),
        r('frontend-qt/nspb_qt/library.py', "shell_root or str(self.state_dir / 'shell')", "shell_root or str(self.state_dir / 'shell-online')", every=True),
        r('frontend-qt/tests/test_swift_parity.py', "        shell_dir = state_dir / 'shell'\n", "        shell_dir = state_dir / 'shell-online'\n"),
        *[r(path, UPSTREAM_SHELL_ID, shell_id, every=True) for path in TESTS_NAMING_THE_SHELL],
        *[r(path, UPSTREAM_SHELL_ROOT, shell_root, every=True) for path in TESTS_NAMING_THE_SHELL_ROOT],
        r('frontend/Sources/NXLauncher/LauncherWordmark.swift', 'static let text = "NX2Apple"', f'static let text = "{app}"'),
        r('frontend/Sources/NXLauncher/AppCard.swift', 'CardRow("NX2Apple", detail:', f'CardRow("{app}", detail:'),
        r('frontend/Sources/NXLauncher/LauncherBrandMark.swift', '.accessibilityLabel("NX2Apple")', f'.accessibilityLabel("{app}")'),
        r('frontend/Sources/NX2Apple/NX2AppleApp.swift', 'WindowGroup("NX2Apple") {', f'WindowGroup("{app}") {{'),
        r('frontend-ios/Shell/build_shell.sh', 'DM_SHELL_NAME=${DM_SHELL_NAME:-NX2Apple}', f'DM_SHELL_NAME=${{DM_SHELL_NAME:-{app}}}'),
        r('tools/build_shell_template.py', "DM_SHELL_NAME='NX2Apple'", f"DM_SHELL_NAME='{app}'"),
        r('frontend-qt/nspb_qt/win/shell_export.py', "info.setdefault('CFBundleDisplayName', 'NX2Apple')", f"info.setdefault('CFBundleDisplayName', '{app}')"),
        r('tools/githooks.py', "if c.cwd == 'frontend' and not shutil.which('swift'):", "if c.cwd in ('frontend', 'frontend-ios') and not shutil.which('swift'):"),
        r('tools/try-pr', f'REPO=${{NX2APPLE_REPO:-{upstream}}}', f'REPO=${{NX2APPLE_REPO:-{repo}}}'),
        r('tools/try-pr', 'app="$dir/NX2Apple.app"', f'app="$dir/{app}.app"'),
        r('tools/try-pr', 'die "the zip has no NX2Apple.app"', f'die "the zip has no {app}.app"'),
        r('tools/try-pr', UPSTREAM_BUNDLE, bundle, every=True),
        r('tools/try-local', UPSTREAM_BUNDLE, bundle, every=True),
        r('tools/try-local', '<key>CFBundleName</key><string>NX2Apple</string>', f'<key>CFBundleName</key><string>{app}</string>'),
        r('tools/try-local', '<key>CFBundleDisplayName</key><string>NX2Apple</string>', f'<key>CFBundleDisplayName</key><string>{app}</string>'),
        r('tools/release_manifest.py', f"GITHUB_REPO = '{upstream}'", f"GITHUB_REPO = '{repo}'"),
        r('tools/release_notes.py', f"DEFAULT_REPO = '{upstream}'", f"DEFAULT_REPO = '{repo}'"),
        r('tools/release_notes.py', "FINAL_TAG = re.compile(r'^v(\\d+)\\.(\\d+)\\.(\\d+)$')", "FINAL_TAG = re.compile(r'^v(\\d+)\\.(\\d+)\\.(\\d+)(?:\\.(\\d+))?$')"),
        r('tools/release_notes.py', 'return tuple(int(x) for x in m.groups()) if m else None', 'return tuple(int(x or 0) for x in m.groups()) if m else None'),
        r('.github/ISSUE_TEMPLATE/config.yml', f'url: {github}#readme', f'url: {ours}#readme'),
        r('.github/ISSUE_TEMPLATE/config.yml', QUESTIONS.format(github=github), FORK_QUESTIONS.format(github=github)),
        *[r(f'.github/ISSUE_TEMPLATE/{form}', f'  - type: dropdown\n    id: {first}\n', ALSO_UPSTREAM.format(github=github) + f'  - type: dropdown\n    id: {first}\n')
          for form, first in (('launcher.yml', 'kind'), ('build_problem.yml', 'step'))],
        *[r(path, github, ours, every=True) for path in TESTS_NAMING_THE_REPOSITORY],
        r('AGENTS.md', AGENTS_FIRST, '\n\n' + AGENTS_FORK.format(repo=repo, upstream=upstream) + AGENTS_FIRST.lstrip('\n')),
        r('AGENTS.md', '- **Language and text.** Everything is in English', AGENTS_QUICK + '- **Language and text.** Everything is in English'),
        r('.gitignore', '/engine/\n', '/engine/\n/burrow/\n/nxroomserver/\n'),
        r('frontend/Package.swift', '    platforms: [.macOS(.v13)],\n', '    platforms: [.macOS(.v13)],\n    dependencies: [.package(path: "../online"), .package(path: "../burrow/apple")],\n'),
        r('frontend/Package.swift', '        .executableTarget(name: "NX2Apple", dependencies: ["NXLauncher", "NXModel", "NXCore"],',
          '        .target(name: "NXOnline", dependencies: ["NXLauncher", "NXModel", "NXCore", .product(name: "OnlineKit", package: "online"), .product(name: "BurrowModel", package: "apple")], path: "Sources/NXOnline",\n'
          '                swiftSettings: [.enableUpcomingFeature("IsolatedDefaultValues")]),\n'
          '        .executableTarget(name: "NX2Apple", dependencies: ["NXLauncher", "NXModel", "NXCore", "NXOnline", .product(name: "BurrowModel", package: "apple")],'),
        r('frontend/Sources/NX2Apple/SettingsPage.swift', '        if let players { PlayersCard(players: players) }\n', ''),
        # the Friends tab: Library | Builds | Friends in the top bar, the pending requests as a badge (NXOnline/FriendsPage.swift)
        r('frontend/Sources/NX2Apple/LauncherPage.swift', '    case library, builds, settings\n', '    case library, builds, friends, profile, settings\n'),
        r('frontend/Sources/NX2Apple/LauncherPage.swift', '        case .builds: return "shippingbox"\n',
          '        case .builds: return "shippingbox"\n        case .friends: return "person.2"\n        case .profile: return "person.crop.circle"\n'),
        r('frontend/Sources/NX2Apple/LauncherView+Header.swift', 'import NXLauncher\n', 'import NXLauncher\nimport NXOnline\n'),
        r('frontend/Sources/NX2Apple/LauncherView+Header.swift',
          '        if compact { Image(systemName: destination.symbol).accessibilityLabel(loc.t("nav." + destination.rawValue)) }\n',
          '        if compact {\n'
          '            Image(systemName: destination.symbol).accessibilityLabel(loc.t("nav." + destination.rawValue))\n'
          '                .overlay(alignment: .topTrailing) { if destination == .friends { FriendsTabBadge().offset(x: 9, y: -7) } }\n'
          '        }\n'),
        r('frontend/Sources/NX2Apple/LauncherView+Header.swift', '                Text(loc.t("nav." + destination.rawValue))\n            }\n',
          '                Text(loc.t("nav." + destination.rawValue))\n'
          '                if destination == .friends { FriendsTabBadge() }\n            }\n'),
        r('frontend/Sources/NX2Apple/LauncherView+Header.swift', '            ForEach([LauncherPage.library, .builds], id: \\.self) { destination in\n',
          '            ForEach([LauncherPage.library, .builds, .friends], id: \\.self) { destination in\n'),
        r('frontend/Sources/NX2Apple/LauncherView+Header.swift', '                navigationTabs(compact: true, tabInset: 14)\n            }\n',
          '                navigationTabs(compact: true, tabInset: 14)\n                navigationTabs(compact: true, tabInset: 5)\n            }\n'),
        r('frontend/Sources/NX2Apple/LauncherView+Header.swift', '        .background(TitlebarDoubleClick())   // an empty part of the bar acts as the title bar does\n',
          '        .background(TitlebarDoubleClick())   // an empty part of the bar acts as the title bar does\n'
          '        .onReceive(NotificationCenter.default.publisher(for: .openFriendsTab)) { _ in page = .friends }\n        .onReceive(NotificationCenter.default.publisher(for: .openProfilePage)) { _ in page = .profile }\n'),
        r('frontend/Sources/NX2Apple/LauncherView.swift', 'import NXLauncher\n\nstruct LauncherView: View {', 'import NXLauncher\nimport NXOnline\n\nstruct LauncherView: View {'),
        r('frontend/Sources/NX2Apple/LauncherView.swift',
          '                    if !m.running && !completedActivityVisible { activityBar }\n                }\n            } else {\n',
          '                    if !m.running && !completedActivityVisible { activityBar }\n                }\n'
          '            } else if page == .friends || page == .profile {\n'
          '                OnlinePage(profile: page == .profile, games: library.games.map { OnlineGame(titleID: $0.titleID, name: $0.displayName(loc.lang)) })\n'
          '                    .frame(maxWidth: .infinity, maxHeight: .infinity)\n'
          '            } else {\n'),
        # the iPhone shell: Friends beside the profile button in the library's top bar, a sheet as Settings' Controllers is
        r('frontend-ios/Sources/ShellUI/LibraryView.swift', '    @State var settingsOpenings = 0\n',
          '    @State var settingsOpenings = 0\n    @State var playPanel: GameTile?\n    @State var friendsOpen = false\n    @State var profileOpen = false\n    @State var onlineFocus = OnlineFocusScopes()\n'),
        r('frontend-ios/Sources/ShellUI/LibraryView.swift', '            .toolbar { libraryToolbarItems }\n',
          '            .toolbar { libraryToolbarItems }\n            .sheet(isPresented: $friendsOpen) { OnlineFriendsView() }\n'
          '            .playPanel(playPanelBinding(inMenu: false), start: startFromPlayPanel)\n'
          '            .sheet(isPresented: $profileOpen, onDismiss: runPendingMenuAction) { profileSheet }\n'
          '            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("io.github.lumysia.nx2apple-online.openFriendsTab"))) { _ in friendsOpen = true }\n'),
        r('frontend-ios/Sources/ShellUI/LibraryView.swift', UPSTREAM_PLAYERS_MENU,
          '        ToolbarItem(placement: .primaryAction) {\n'
          '            Button { if !fromSystemEcho { friendsOpen = true } } label: { FriendsToolbarLabel() }\n'
          '                .accessibilityIdentifier("friends.open")\n'
          '                .shellTarget("lib.friends", radius: 22) { friendsOpen = true }\n'
          '                .modifier(ToolbarFocusRegistration(targets: targets, target: "lib.friends", action: { friendsOpen = true }))\n'
          '                .disabled(menuPresented).accessibilityHidden(menuPresented)\n'
          '        }\n'
          '        ToolbarSpacer(.fixed, placement: .primaryAction)\n' + PROFILE_BUTTON),
        r('frontend-ios/Sources/ShellUI/LibraryView.swift', '        .environment(\\.shellNativeBars, true)\n',
          '        .environment(\\.shellNativeBars, true)\n        .environment(\\.onlineFocus, onlineFocusLink)\n'),
        r('frontend-ios/Sources/ShellHost/ShellHostModel.swift', '    public private(set) var details: [GameDetail] = []\n',
          '    public private(set) var details: [GameDetail] = [] { didSet { publishOnlineLibrary() } }\n'),
        r('frontend-ios/Sources/ShellUI/InputGate.swift',
          '    case cloudConflict, coverCrop,',
          '    case online, cloudConflict, coverCrop,'),
        r('frontend-ios/Sources/ShellUI/InputGate.swift',
          '        case .cloudConflict: "cld."\n',
          '        case .online: "onl."\n'
          '        case .cloudConflict: "cld."\n'),
        r('frontend-ios/Sources/ShellUI/LibraryView.swift',
          '    var activeTargets: [FocusTarget] {\n'
          '        let prefix: String\n',
          '    var activeTargets: [FocusTarget] {\n'
          '        if onlineOpen { return onlineFocus.targets }\n'
          '        let prefix: String\n'),
        r('frontend-ios/Sources/ShellUI/LibraryView+Actions.swift',
          '    var topLayer: FocusLayer? {\n'
          '        if activeCoverCrop != nil { return .coverCrop }\n',
          '    var topLayer: FocusLayer? {\n'
          '        if onlineOpen { return .online }\n'
          '        if activeCoverCrop != nil { return .coverCrop }\n'),
        r('frontend-ios/Sources/ShellUI/LibraryView+Actions.swift',
          '    var defaultFocus: String? {\n'
          '        if activeCoverCrop != nil { return "crp.done" }\n',
          '    var defaultFocus: String? {\n'
          '        if onlineOpen { return onlineFocus.fallback }\n'
          '        if activeCoverCrop != nil { return "crp.done" }\n'),
        r('frontend-ios/Sources/ShellUI/LibraryView+Actions.swift',
          '        guard !fromSystemEcho else { return }\n'
          '        if activeCoverCrop != nil { closeCoverCrop() }\n'
          '        else if buttonTestOpen { closeButtonTest() }\n',
          '        guard !fromSystemEcho else { return }\n'
          '        if onlineOpen { onlineBack() }\n'
          '        else if activeCoverCrop != nil { closeCoverCrop() }\n'
          '        else if buttonTestOpen { closeButtonTest() }\n'),
        r('frontend-ios/Sources/ShellUI/LibraryView+Actions.swift',
          '        switch action {\n'
          '        case .activate:\n'
          '            if let target = activeTargets.first(where: { $0.id == focus.id }) {\n',
          '        if topLayer == .online, action == .settings || action == .controllers || action == .shellSettings { return }\n'
          '        switch action {\n'
          '        case .activate:\n'
          '            if let target = activeTargets.first(where: { $0.id == focus.id }) {\n'),
        r('frontend/Tests/NX2AppleTests/LibraryRefreshTests.swift', '        for id in ["tab.library", "tab.builds", "top.rescan", "top.update", "top.settings"] {\n',
          '        for id in ["tab.library", "tab.builds", "tab.friends", "top.rescan", "top.update", "top.settings"] {\n'),
        r('frontend/Tests/NX2AppleTests/LibraryRefreshTests.swift', '        pad.show(default: "tab.builds")\n        pad.horizontal(1)\n        XCTAssertEqual(pad.focused, "top.rescan")\n',
          '        pad.show(default: "tab.builds")\n        pad.horizontal(1)\n        XCTAssertEqual(pad.focused, "tab.friends")\n'
          '        pad.horizontal(1)\n        XCTAssertEqual(pad.focused, "top.rescan")\n'),
        r('frontend/Tests/NX2AppleTests/BuildNavigationTests.swift', '                let builds = try XCTUnwrap(targets.first { $0.id == "tab.builds" })\n',
          '                let builds = try XCTUnwrap(targets.first { $0.id == "tab.friends" })\n'),
        r('frontend/Tests/NX2AppleTests/LibraryTests.swift', '        for id in ["tab.library", "tab.builds", "top.settings"] {\n',
          '        for id in ["tab.library", "tab.builds", "tab.friends", "top.settings"] {\n'),
        r('frontend/Tests/NX2AppleTests/LibraryTests.swift', '        XCTAssertEqual(pad.focused, "tab.builds")\n        pad.horizontal(1)\n        XCTAssertEqual(pad.focused, "top.update")\n',
          '        XCTAssertEqual(pad.focused, "tab.builds")\n        pad.horizontal(1)\n        XCTAssertEqual(pad.focused, "tab.friends")\n'
          '        pad.horizontal(1)\n        XCTAssertEqual(pad.focused, "top.update")\n'),
        r('frontend/Sources/NX2Apple/DesignGallery/GalleryCoverage.swift', '         ["RootView", "ConsoleInLanguage", "ConsoleDemoView"]),\n    ]\n',
          '         ["RootView", "ConsoleInLanguage", "ConsoleDemoView"]),\n'
          '        ("NX2Apple Online\'s Friends tab and My profile page: NXOnline\'s own captures draw them in every language.", ["LauncherPage.friends", "LauncherPage.profile"]),\n    ]\n'),
        r('frontend/Sources/NX2Apple/DesignGallery/COVERAGE.md', '## States: 285 of 285 in a scene\n', '## States: 285 of 287 in a scene\n'),
        r('frontend/Sources/NX2Apple/DesignGallery/COVERAGE.md', '| `LauncherPage.builds` | `buildsIdle` |\n',
          '| `LauncherPage.builds` | `buildsIdle` |\n'
          '| `LauncherPage.friends` | Reason: NX2Apple Online\'s Friends tab and My profile page: NXOnline\'s own captures draw them in every language. |\n| `LauncherPage.profile` | Reason: NX2Apple Online\'s Friends tab and My profile page: NXOnline\'s own captures draw them in every language. |\n'),
        r('frontend/Sources/NX2Apple/DesignGallery/COVERAGE.md', '`RootView`, `ConsoleInLanguage`, `ConsoleDemoView`\n',
          '`RootView`, `ConsoleInLanguage`, `ConsoleDemoView`\n'
          '- NX2Apple Online\'s Friends tab and My profile page: NXOnline\'s own captures draw them in every language. `LauncherPage.friends`, `LauncherPage.profile`\n'),
        r('frontend/Sources/NX2Apple/LauncherView.swift', '        .refreshSheetsWiring(batchOpen: $batchRefreshOpen,',
          '        .onReceive(toolsAge.$older) { _ in DispatchQueue.main.async { offerRefreshAfterEngineChange() } }\n'
          '        .onAppear(perform: answerRefreshLinks)\n'
          '        .onAppear(perform: connectOnlineLibrary)\n'
          '        .restartInRoomPrompt()\n'
          '        .refreshSheetsWiring(batchOpen: $batchRefreshOpen,'),
        r('frontend/Sources/NX2Apple/LauncherView+RefreshUI.swift',
          '    func openBatchRefresh() {\n        toolsAge.cancelSingleRefreshProbe()\n        batchRefreshOpen = true\n    }\n',
          '    func openBatchRefresh() {\n        toolsAge.cancelSingleRefreshProbe()\n        batchRefreshOpen = true\n    }\n\n'
          '    func offerRefreshAfterEngineChange() {\n'
          '        let engineID = stores.engineSync.selection.engineID\n'
          '        let key = "refreshOfferedForEngine"\n'
          '        guard performStartupChecks, !engineID.isEmpty, pendingBatchRefreshCount > 0, !batchRefreshOpen, !stores.build.running, page == .library,\n'
          '              UserDefaults.standard.string(forKey: key) != engineID else { return }\n'
          '        UserDefaults.standard.set(engineID, forKey: key)\n'
          '        openBatchRefresh()\n'
          '    }\n'),
        r('frontend/Sources/NX2Apple/LauncherView+HeroAction.swift', 'import NXLauncher\n', 'import NXLauncher\nimport NXOnline\n'),
        r('frontend-ios/Sources/ShellUI/ShellSettingsStore.swift',
          'import Foundation\n',
          'import Foundation\n#if canImport(UIKit)\nimport UIKit\n#endif\n'),
        r('frontend-ios/Sources/ShellUI/ShellSettingsStore.swift',
          '    public let defaults: UserDefaults\n\n',
          "    public let defaults: UserDefaults\n\n    /// On a phone the console mode defaults to handheld, the screen held like a Switch; an iPad, a TV and a Mac stay docked.\n    /// A game's own choice wins over it, as over every shell default.\n    public var handheldByDefault = ShellSettingsStore.isPhone\n    public static var isPhone: Bool {\n        #if canImport(UIKit)\n        UIDevice.current.userInterfaceIdiom == .phone\n        #else\n        false\n        #endif\n    }\n\n"),
        r('frontend-ios/Sources/ShellUI/ShellSettingsStore.swift',
          '            if abs(viewportY) >= 1e-6 { values["DM_VIEWPORT_Y"] = String(format: "%.2f", viewportY) }\n        }\n        return values\n',
          '            if abs(viewportY) >= 1e-6 { values["DM_VIEWPORT_Y"] = String(format: "%.2f", viewportY) }\n        }\n        if handheldByDefault { values["DM_OPMODE"] = "0" }\n        return values\n'),
        r('frontend/Sources/NX2Apple/LauncherView+RefreshUI.swift',
          'import NXLauncher\n',
          'import NXLauncher\nimport NXOnline\n'),
        r('frontend/Sources/NX2Apple/LauncherView+RefreshUI.swift',
          '    func triggerSingleRefresh(_ game: LibraryGame, targets: Set<String>? = nil) {\n        guard !stores.build.running else {\n            page = .builds; buildEditorOpen = true\n            return\n        }\n        guard toolsAge.singleRefreshProbingGameID == nil else { return }',
          '    /// `startNow`: a refresh link, which means build now: a queue that was only staged starts too, and each way it does not\n    /// start is logged (OnlineLinks.note).\n    func triggerSingleRefresh(_ game: LibraryGame, targets: Set<String>? = nil, startNow: Bool = false) {\n        guard !stores.build.running else {\n            if startNow { OnlineLinkHandler.note("refresh link: a build is running, \\(game.titleID) not started") }\n            page = .builds; buildEditorOpen = true\n            return\n        }\n        guard toolsAge.singleRefreshProbingGameID == nil else {\n            if startNow { OnlineLinkHandler.note("refresh link: another refresh is checking its files, \\(game.titleID) not started") }\n            return\n        }'),
        r('frontend/Sources/NX2Apple/LauncherView+RefreshUI.swift',
          '        enqueueSingleGameRefresh(game, assessment: assessment, externalIOSImgPath: nil, targets: normalizedTargets)\n',
          '        enqueueSingleGameRefresh(game, assessment: assessment, externalIOSImgPath: nil, targets: normalizedTargets, startNow: startNow)\n'),
        r('frontend/Sources/NX2Apple/LauncherView+RefreshUI.swift',
          '        externalMacImgPath: String? = nil,\n        allowTargetsWithoutExistingBuild: Bool = false\n    ) {',
          '        externalMacImgPath: String? = nil,\n        allowTargetsWithoutExistingBuild: Bool = false,\n        startNow: Bool = false\n    ) {'),
        r('frontend/Sources/NX2Apple/LauncherView+RefreshUI.swift',
          '        guard !ordered.isEmpty else {\n            enqueueRebuildOrConfigure(game)\n            return\n        }',
          '        guard !ordered.isEmpty else {\n            if startNow { OnlineLinkHandler.note("refresh link: nothing to refresh from for \\(game.titleID), the build editor opens instead") }\n            enqueueRebuildOrConfigure(game)\n            return\n        }'),
        r('frontend/Sources/NX2Apple/LauncherView+RefreshUI.swift',
          '        if !m.running && !stagingQueue && m.canStartBuildOrQueue {\n            m.startBuildOrQueue()\n        }\n    }',
          '        if !m.running && (!stagingQueue || startNow) && m.canStartBuildOrQueue {\n            m.startBuildOrQueue()\n            if startNow { OnlineLinkHandler.note("refresh link: build of \\(game.titleID) started") }\n        } else if startNow {\n            let why = m.running ? "a build is running" : !m.canStartBuildOrQueue ? "the build cannot start (tools, repo or a device missing)" : "queued"\n            OnlineLinkHandler.note("refresh link: \\(game.titleID) queued, not started: \\(why)")\n        }\n    }'),
        r('frontend/ARCHITECTURE.md', '| `NXLauncher` | views | `NXModel`, `NXCore`, SwiftUI, AppKit |\n',
          '| `NXLauncher` | views | `NXModel`, `NXCore`, SwiftUI, AppKit |\n'
          '| `NXOnline` | NX2Apple Online\'s views: online play and friends (fork/README.md) | `NXLauncher`, `NXModel`, `NXCore`, OnlineKit, BurrowModel, SwiftUI, AppKit |\n'),
        r('frontend/Sources/NX2Apple/LiveConsoleDriver.swift', 'import NXLauncher\n', 'import NXLauncher\nimport NXOnline\n'),
        r('frontend/Sources/NX2Apple/LiveConsoleDriver.swift',
          '            self.cloudGameID = gameID\n'
          '            self.cloudGate.begin(game, environment: environment, proceed: { [weak self] choice in   // the cloud\'s save first (LiveConsoleDriver+CloudSave.swift, #957)\n',
          '            self.cloudGameID = gameID\n'
          '            OnlineGameStart.start(game.titleID) { [weak self] online in   // the whole start environment, the room and the players\' cloud file names too, before the check reads it\n'
          '            guard let self, self.state.startingGameID == gameID else { return }\n'
          '            let environment = environment.merging(online) { $1 }\n'
          '            self.cloudGate.begin(game, environment: environment, proceed: { [weak self] choice in   // the cloud\'s save first (LiveConsoleDriver+CloudSave.swift, #957)\n'),
        r('frontend/Sources/NX2Apple/LiveConsoleDriver.swift',
          '            self.pendingLaunchUpstreamOverride = nil; self.state.returnFromGame()\n        })\n        }\n    }\n',
          '            self.pendingLaunchUpstreamOverride = nil; self.state.returnFromGame()\n        })\n            }\n        }\n    }\n'),
        r('frontend/Sources/NX2Apple/LauncherView+HeroAction.swift',
          '                    let environment = macEnvironment(game)   // the cloud check of an engine with its own report runs with it (CloudSaveGate)\n'
          '                    cloudGate.begin(\n',
          '                    OnlineGameStart.start(game.titleID) { online in   // the whole start environment, the room and the players\' cloud file names too, before the check reads it\n'
          '                    let environment = macEnvironment(game).merging(online) { $1 }   // the cloud check of an engine with its own report runs with it (CloudSaveGate)\n'
          '                    cloudGate.begin(\n'),
        r('frontend/Sources/NX2Apple/LauncherView+HeroAction.swift',
          '                        ended: { endGameLaunch() }\n                    )\n                },\n',
          '                        ended: { endGameLaunch() }\n                    )\n                    }\n                },\n'),
        r('.github/workflows/build-mac-app.yml', '      # swift build -c release with the SDK on the link,',
          P2P_STEP + '\n'
          '      # swift build -c release with the SDK on the link,'),
        r('.github/workflows/build-mac-app.yml', 'cp .build/release/NX2Apple "$APP/Contents/MacOS/NSPortBuilder"\n',
          'cp .build/release/NX2Apple "$APP/Contents/MacOS/NSPortBuilder"\n' + P2P_FRAMEWORK.format(app='$APP', build='.build')),
        r('tools/try-local', 'cp frontend/.build/release/NX2Apple "$app/Contents/MacOS/NSPortBuilder"\n',
          'cp frontend/.build/release/NX2Apple "$app/Contents/MacOS/NSPortBuilder"\n' + P2P_FRAMEWORK.format(app='$app', build='frontend/.build').lstrip()),
        r('tools/try-local', '\nfrontend/tools/build_launcher.sh\n', '\nfork/packages.sh\nfrontend/tools/build_launcher.sh\n'),
        r('.github/workflows/tests.yml', "      - name: Engine (tools/engine.py sync, issue #214; the launcher's tests read engine/)\n        run: python3 tools/engine.py sync\n",
          "      - name: Engine (tools/engine.py sync, issue #214; the launcher's tests read engine/)\n        run: python3 tools/engine.py sync\n" + P2P_STEP_CI),
        r('.github/workflows/tests.yml', '      - name: iOS shell package (frontend-ios, swift test)\n',
          P2P_CACHE.format(profile='ci', cond="        if: ${{ !cancelled() && steps.sync.outcome == 'success' }}\n")
          + "      - name: Burrow and nxroomserver (fork/packages.sh)\n        if: ${{ !cancelled() && steps.sync.outcome == 'success' }}\n        working-directory: .\n"
          "        env:\n          BURROW_PROFILE: ci\n        run: fork/packages.sh\n"
          '      - name: iOS shell package (frontend-ios, swift test)\n'),
        r('.github/workflows/build-mac-app.yml', 'rsync -a --exclude .build --exclude .swiftpm ../frontend-ios/ "$APP/Contents/Resources/frontend-ios/"',
          'rsync -a --exclude .build --exclude .swiftpm ../frontend-ios/ "$APP/Contents/Resources/frontend-ios/" && rsync -a --exclude .build --exclude .swiftpm ../online/ "$APP/Contents/Resources/online/"'
          ' && rsync -a --exclude .build --exclude .swiftpm ../burrow/apple/ "$APP/Contents/Resources/burrow/apple/"'
          ' && rsync -a --exclude .build --exclude .swiftpm ../nxroomserver/RoomServerKit/ "$APP/Contents/Resources/nxroomserver/RoomServerKit/"'),
        r('tools/try-local', 'rsync -a --exclude .build --exclude .swiftpm frontend-ios/ "$app/Contents/Resources/frontend-ios/"',
          'rsync -a --exclude .build --exclude .swiftpm frontend-ios/ "$app/Contents/Resources/frontend-ios/" && rsync -a --exclude .build --exclude .swiftpm online/ "$app/Contents/Resources/online/"'
          ' && rsync -a --exclude .build --exclude .swiftpm burrow/apple/ "$app/Contents/Resources/burrow/apple/"'
          ' && rsync -a --exclude .build --exclude .swiftpm nxroomserver/RoomServerKit/ "$app/Contents/Resources/nxroomserver/RoomServerKit/"'),
        r('frontend-ios/Package.swift', '    ],\n    targets: [\n', '    ],\n    dependencies: [.package(path: "../online"), .package(path: "../burrow/apple")],\n    targets: [\n'),
        r('frontend-ios/Package.swift', '.target(name: "ShellUI", resources:', '.target(name: "ShellUI", dependencies: [.product(name: "OnlineKit", package: "online"), .product(name: "BurrowModel", package: "apple")], resources:'),
        r('frontend-ios/Package.swift', '.target(name: "ShellHost", dependencies: ["ShellUI", "ShellControllers"],',
          '.target(name: "ShellHost", dependencies: ["ShellUI", "ShellControllers", .product(name: "OnlineKit", package: "online")],'),
        r('frontend-ios/Package.swift', '.testTarget(name: "ShellUITests", dependencies: ["ShellUI"]),',
          '.testTarget(name: "ShellUITests", dependencies: ["ShellUI", .product(name: "OnlineKit", package: "online"), .product(name: "BurrowModel", package: "apple")]),'),
        r('frontend-ios/Sources/ShellHost/ShellHostModel.swift', 'import Foundation\nimport Observation\n', 'import Foundation\nimport OnlineKit\nimport Observation\n'),
        r('frontend-ios/Sources/ShellHost/ShellHostModel.swift', '        var game = baseGame\n        // Remembered when Play is triggered',
          '        var game = baseGame\n'
          '        OnlinePresenceFeed.shared.playing(game.titleID) { [config, titleID = game.titleID] in config.activeRunningGameID() == titleID }\n'
          '        // Remembered when Play is triggered'),
        r('frontend-ios/Sources/ShellHost/ShellHostModel.swift', '        env["DM_SCREENSHOT_TEXT"] = Self.screenshotText()\n',
          '        env["DM_SCREENSHOT_TEXT"] = Self.screenshotText()\n'
          '        env["DM_GPU_LOST_TEXT"] = [hostText("The graphics processor stopped responding. Reopen the game."), hostText("OK")].joined(separator: "\\n")\n'),
        r('.github/workflows/tests.yml', '    name: Stack (is this the tip?)\n', '    name: Stack (is this the tip?)\n' + SYNC_PUSH_SKIP),
        r('.github/workflows/build-mac-app.yml', '    name: Stack (tip, packaging)\n', '    name: Stack (tip, packaging)\n' + SYNC_PUSH_SKIP),
        r('.github/workflows/tests.yml', r"|\.upstream-ref$|frontend-ios/|\.github/workflows/tests", r"|\.upstream-ref$|frontend-ios/|online/|fork/fork\.json|\.github/workflows/tests"),
        r('.github/workflows/tests.yml', "grep -Eq '^(frontend/|frontend-ios/Shell/|", "grep -Eq '^(frontend/|frontend-ios/Shell/|online/|fork/fork\\.json|"),
        r('.github/workflows/tests.yml', '`swift build -c release` (~9m) first, which can exceed 30m.\n    timeout-minutes: 45\n',
          '`swift build -c release` (~9m) first, which can exceed 30m.\n    timeout-minutes: 60\n'),
        r('.github/workflows/build-mac-app.yml', 'gh release create "$GITHUB_REF_NAME" --prerelease --latest=false --verify-tag --title "NX2Apple Online $VERSION release candidate $RC"',
          'gh release create "$GITHUB_REF_NAME" --draft --prerelease --latest=false --verify-tag --title "NX2Apple Online $VERSION release candidate $RC"'),
        r('frontend-ios/Sources/ShellHost/ShellHostModel.swift', '        scheduleJoinAndClaim(isStartup: true)\n',
          '        scheduleJoinAndClaim(isStartup: true)\n'
          '        OnlineLinks.play = { [weak self] titleID in\n'
          '            guard let url = URL(string: "nx2apple://launch/\\(titleID)") else { return }\n'
          '            _ = self?.handleDeepLink(url)\n'
          '        }\n'
          '        RunningGames.titles = { [config] in config.activeRunningGameID().map { [$0] } ?? [] }\n'
          '        RunningGames.quit = { [config] _ in config.requestStopRunningGame() }\n'
          '        CloudSaveFolder.shared.start { [weak self] in self?.refreshAll() }\n'),
        r('frontend/Sources/NX2Apple/LauncherView+HeroAction.swift', '                    heroPrimary(game)\n                    heroEngineMenu(game)\n',
          '                    heroPlay(game)\n                    heroEngineMenu(game)\n                    heroPlayTogether(game)\n'),
        r('frontend/Sources/NX2Apple/LauncherView+HeroAction.swift', 'HStack(spacing: 12) { heroPrimary(game); heroEngineMenu(game); heroManage(game) }',
          'HStack(spacing: 12) { heroPlay(game); heroEngineMenu(game); heroPlayTogether(game); heroManage(game) }'),
        r('frontend/Sources/NX2Apple/LauncherView+HeroAction.swift', '    private func heroManage(_ game: LibraryGame) -> some View {\n',
          '    @ViewBuilder private func heroPlay(_ game: LibraryGame) -> some View {\n'
          '        if game.primary == .play && game.isReady && !isLaunchingMacGame(game) {\n'
          '            let enabled = !launching && artworkEditor == nil\n'
          '            PlayTogether(titleID: game.titleID, name: game.displayName(loc.lang), version: game.playVersion, idleTitle: loc.t("library.play"),\n'
          '                         play: { primaryAction(game) }) { title, open in\n'
          '                Button(action: open) { LauncherHeroActionLabel(title: title, symbol: "play.fill") }\n'
          '                    .buttonStyle(LauncherActionButtonStyle()).fixedSize(horizontal: false, vertical: true).launcherHover(enabled: enabled)\n'
          '                    .disabled(!enabled)\n'
          '                    .keyboardShortcut(keyboardCard == nil && libraryInputAvailable && enabled ? KeyboardShortcut(.return, modifiers: []) : nil)\n'
          '                    .padTarget("hero.play", scope: "main", focusColor: LauncherPalette.onCream, enabled: enabled) {\n'
          '                        if !profileHelpOpen && enabled { open() }\n'
          '                    }\n'
          '            }\n'
          '            .id(game.id)\n'
          '            .onAppear { playLinksHere() }\n'
          '        } else {\n'
          '            heroPrimary(game)\n'
          '        }\n'
          '    }\n\n'
          '    @ViewBuilder private func heroPlayTogether(_ game: LibraryGame) -> some View {\n'
          '        if game.isReady && game.primary != .openOnDevice && game.primary != .play {\n'
          '            PlayTogether(titleID: game.titleID, name: game.displayName(loc.lang), version: game.playVersion, play: { primaryAction(game) }) {\n'
          '                heroSecondary($0, symbol: "person.2.fill", id: "hero.together", enabled: true, help: loc.t("online.rooms.title"), action: $1)\n'
          '            }\n'
          '            .onAppear { playLinksHere() }\n'
          '            HeatWarning()\n'
          '        }\n'
          '    }\n\n'
          '    private func playLinksHere() {\n'
          '        OnlineLinkHandler.play { titleID in\n'
          '            if let game = library.games.first(where: { OnlineLinkHandler.playTogether($0.titleID, titleID) && $0.isReady }) { primaryAction(game) }\n'
          '        }\n'
          '    }\n\n'
          '    private func heroManage(_ game: LibraryGame) -> some View {\n'),
        r('frontend/Sources/NX2Apple/LauncherView+LibraryCards.swift', '        library.selectedID = game.id\n        primaryAction(game)\n    }\n',
          '        library.selectedID = game.id\n        play(game)\n    }\n'),
        r('frontend/Sources/NX2Apple/LauncherView+LibraryCards.swift', '                activateLibraryCard(game)\n            }\n        ]\n',
          '                activateLibraryCard(game)\n            }\n        ]\n'
          '        if game.primary == .play && game.isReady {\n'
          '            items.append(ManageItem(id: "ctx.offline", symbol: "play", title: loc.t("online.playOffline"), enabled: descriptor.enabled) {\n'
          '                primaryAction(game)\n'
          '            })\n'
          '        }\n'),
        r('frontend/Sources/NX2Apple/LauncherView.swift', 'onPlayGame: completedBuildGame.flatMap { game in game.isReady ? { primaryAction(game) } : nil }',
          'onPlayGame: completedBuildGame.flatMap { game in game.isReady ? { play(game) } : nil }'),
        r('frontend/Sources/NX2Apple/LauncherView.swift', 'game.isReady, !launching { primaryAction(game) }\n                          }, queuePlayEnabled:',
          'game.isReady, !launching { play(game) }\n                          }, queuePlayEnabled:'),
        r('frontend/Sources/NX2Apple/LauncherView.swift', 'onPlay: completedBuildGame.flatMap { game in game.isReady ? { if !launching { primaryAction(game) } } : nil },',
          'onPlay: completedBuildGame.flatMap { game in game.isReady ? { if !launching { play(game) } } : nil },'),
        r('frontend/Tests/l10n-key-rules.json', '  "dynamicKeys": [\n',
          '  "dynamicKeys": [\n'
          '    {"prefix": "online.avatar.word.", "suffix": "", "why": "the avatar animals and made-up name words, AvatarAnimals.word (LauncherView+OnlineLibrary.swift)"},\n'),
        r('frontend/Sources/NX2Apple/NX2AppleApp.swift', 'import NXLauncher\n', 'import NXLauncher\nimport NXOnline\n'),
        r('frontend/Sources/NX2Apple/NX2AppleApp.swift', '    func applicationDidFinishLaunching(_ notification: Notification) {\n',
          '    func application(_ application: NSApplication, open urls: [URL]) {\n'
          '        OnlineLinkHandler.open(urls)\n'
          '    }\n\n'
          '    func applicationDidFinishLaunching(_ notification: Notification) {\n'),
        *[r(path, '<key>CFBundlePackageType</key><string>APPL</string>',
            '<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLName</key><string>Rooms and friends</string>'
            '<key>CFBundleURLSchemes</key><array><string>nx2a-online</string></array></dict></array>'
            '<key>CFBundlePackageType</key><string>APPL</string>') for path in ('.github/workflows/build-mac-app.yml', 'tools/try-local')],
        r('frontend-ios/Shell/project-shell.yml', '            CFBundleURLSchemes:\n              - nx2apple\n',
          '            CFBundleURLSchemes:\n              - nx2apple\n              - nx2a-online\n'),
        r('frontend-ios/Sources/ShellHost/ShellHostModel.swift', '    public func handleDeepLink(_ url: URL) -> Bool {\n',
          '    public func handleDeepLink(_ url: URL) -> Bool {\n        if OnlineLinks.open(url) { return true }\n'),
        Rows('patches/fork_env_switches.tsv', 'fork/env_switches.tsv'),
        *[Texts(f.stem) for f in sorted((ROOT / 'fork/l10n').glob('*.json'))],
        ShellCatalog('ShellUI'),
        ShellCatalog('ShellHost'),
        *[NamedLiterals(path) for path in named_literal_files()],
        r('frontend-ios/Tests/ShellHostTests/LauncherTests.swift', '#expect(hostText("NX2Apple") == "NX2Apple")',
          f'#expect(hostText("{app}") == "{app}")', every=True),
        r('frontend-ios/Tests/ShellUITests/ShellStringsTests.swift', '        "NX2Apple": ["de", "sv", "fr", "it", "ja"],',
          f'        "{app}": ["de", "sv", "fr", "it", "ja"],'),
        *[Copy(f'{app}/{part}', f'fork/icon/{part}') for app in ('frontend', 'frontend-ios')
          for part in ('AppIcon.icon/icon.json', 'AppIcon.icon/Assets/glow-soft.svg')],
        Copy('frontend-ios/AppIcon.png', 'fork/icon/AppIcon.png'),
        *flaky_wait_rules(),
        *profile_rules(),
        *cloud_save_name_rules(),
        *amiibo_folder_rules(),
        *cloud_save_container_rules(),
        r('frontend-ios/Sources/ShellHost/GameLauncher.swift', '    public var cloudSavesURL: URL?\n',
          '    public var cloudSavesURL: URL?\n'
          '    /// The online part of the start (the room, the players\' cloud file names), put together once before the cloud check: the check reads it and the plan merges it last, so the room\'s values win.\n'
          '    public var online: [String: String] = [:]\n'),
        r('frontend-ios/Sources/ShellHost/EngineLaunchPlan.swift', '        return EngineLaunchPlan(\n            environment: env,\n',
          '        env.merge(game.online) { _, online in online }\n        return EngineLaunchPlan(\n            environment: env,\n'),
        *ios_profile_rules(),
        r('frontend-ios/Sources/ShellUI/GameLaunchActions.swift', '            Button(action: primary) {\n                Label(game.state.actionTitle, systemImage: game.state.actionSymbol)\n',
          '            Button(action: primary) {\n                Label(OnlinePlayStart.title(game, p2p: p2p), systemImage: game.state.actionSymbol)\n'),
        r('frontend-ios/Sources/ShellUI/GameLaunchActions.swift', '            .accessibilityLabel(game.state.actionTitle + ", " + game.title)\n',
          '            .accessibilityLabel(OnlinePlayStart.title(game, p2p: p2p) + ", " + game.title)\n'),
        r('frontend-ios/Sources/ShellUI/GameLaunchActions.swift', '    private func buttons(in namespace: Namespace.ID) -> some View {\n',
          '    @ObservedObject private var p2p = P2PFriends.shared\n\n'
          '    private var playsOnline: Bool { Self.playsOnline(game.state) }\n\n'
          '    static func playsOnline(_ state: GameState) -> Bool {\n'
          '        if case .playable = state { return true }\n'
          '        return false\n'
          '    }\n\n'
          '    static func start(_ game: GameTile, panel: Binding<GameTile?>, direct: () -> Void) {\n'
          '        if playsOnline(game.state) { panel.wrappedValue = game } else { direct() }\n'
          '    }\n\n'
          '    private func buttons(in namespace: Namespace.ID) -> some View {\n'),
        r('frontend-ios/Sources/ShellUI/LibraryView.swift', 'select: select, primary: { primary($0) }, openSettings: openSettings, openControllers',
          'select: select, primary: { launch($0) }, openSettings: openSettings, openControllers'),
        r('frontend-ios/Sources/ShellUI/LibraryView.swift', 'controllers: controllers.count, select: select, primary: { primary($0) },',
          'controllers: controllers.count, select: select, primary: { launch($0) },'),
        r('frontend-ios/Sources/ShellUI/LibraryView.swift', '"set.play") { primary(selected, fromSettings: true) }',
          '"set.play") { launch(selected, fromSettings: true) }'),
        r('frontend-ios/Sources/ShellUI/LibraryView.swift', '                    .presentationSizing(LauncherMenuSizing(',
          '                    .playPanel(playPanelBinding(inMenu: true), start: startFromPlayPanel)\n'
          '                    .presentationSizing(LauncherMenuSizing('),
        r('frontend-ios/Sources/ShellUI/LibraryView+Actions.swift',
          '    func primary(_ detail: GameDetail, fromSettings: Bool = false) {\n'
          '        guard (fromSettings && topLayer == .settings) || libraryPressAllowed, noteTouch() else { return }\n',
          '    func pressAllowed(fromSettings: Bool) -> Bool { (fromSettings && topLayer == .settings) || libraryPressAllowed }\n'
          '    func launch(_ detail: GameDetail, fromSettings: Bool = false) {\n'
          '        guard pressAllowed(fromSettings: fromSettings), noteTouch() else { return }\n'
          '        GameLaunchActions.start(detail.game, panel: $playPanel) { primary(detail, fromSettings: fromSettings) }\n'
          '    }\n'
          '    func playPanelBinding(inMenu: Bool) -> Binding<GameTile?> {\n'
          '        Binding(get: { menuPresented == inMenu ? playPanel : nil }, set: { playPanel = $0 })\n'
          '    }\n'
          '    func startFromPlayPanel(_ game: GameTile) {\n'
          '        guard let detail = games.first(where: { $0.id == game.id }) else { return }\n'
          '        primary(detail, fromSettings: settingsOpen)\n'
          '    }\n'
          '    func primary(_ detail: GameDetail, fromSettings: Bool = false) {\n'
          '        guard pressAllowed(fromSettings: fromSettings), noteTouch() else { return }\n'),
        r('frontend-ios/Sources/ShellUI/LibraryView+Actions.swift', '                primary(game)\n            }\n        case .back',
          '                launch(game)\n            }\n        case .back'),
        r('frontend-ios/Sources/ShellUI/GameStateView.swift', '    @State private var localHelp = false\n',
          '    @State private var localHelp = false\n    @State private var panel: GameTile?\n'),
        r('frontend-ios/Sources/ShellUI/GameStateView.swift', '            GameLaunchActions(game: game, primary: perform, focusPrefix: "set.")\n        }\n',
          '            GameLaunchActions(game: game, primary: { GameLaunchActions.start(game, panel: $panel, direct: perform) }, focusPrefix: "set.")\n'
          '        }\n'
          '        .playPanel($panel) { _ in perform() }\n'),
        r('frontend/Sources/NXCore/ShellExport.swift', '        for item in ["Sources", "tools"] {\n            let itemLink = proj + "/" + item\n',
          '        ShellLocalPackages.link(project: proj, package: shellPackage(resources: resources, repo: repo, fm: fm), fm: fm)\n'
          '        for item in ["Sources", "tools"] {\n            let itemLink = proj + "/" + item\n'),
        r('frontend-ios/Shell/App/ShellApp.swift', '        dm_shell_present_game()\n',
          '        dm_shell_present_game()\n'
          '        InGameOnline.shared.setGameInput = { dm_shell_set_game_input($0 ? 1 : 0) }\n'
          '        InGameOnline.shared.gameDidStart()\n'),
        r('frontend-ios/Shell/App/ShellApp.swift', '    @MainActor @objc static func gameDidEnd() {\n',
          '    @MainActor @objc static func gameDidEnd() {\n        InGameOnline.shared.gameDidEnd()\n'),
        r('frontend-ios/Shell/App/ShellGlue.h', '#define DM_GLUE_FOCUS_REQUEST_QUIT 4\n',
          '#define DM_GLUE_FOCUS_REQUEST_QUIT 4\n#define DM_GLUE_FOCUS_HOLD_INPUT 5\n#define DM_GLUE_FOCUS_RELEASE_INPUT 6\n'),
        r('frontend-ios/Shell/App/ShellEngine.h', 'void dm_shell_present_game(void);\n',
          'void dm_shell_present_game(void);\nvoid dm_shell_set_game_input(int on);\n'),
        r('frontend-ios/Shell/App/ShellMain.m', 'void dm_shell_present_game(void) {\n',
          'void dm_shell_set_game_input(int on) {\n    if (g_boot_ok && g_focus) g_focus(on ? DM_GLUE_FOCUS_RELEASE_INPUT : DM_GLUE_FOCUS_HOLD_INPUT);\n}\n\n'
          'void dm_shell_present_game(void) {\n'),
        r('frontend-ios/Sources/ShellHost/ShellHostModel.swift', '            guard let self, !self.launchingGame else { return }\n            self.input.append(action, device: device)\n',
          '            #if os(iOS)\n            if InGameOnline.shared.take(action) { return }\n            #endif\n'
          '            guard let self, !self.launchingGame else { return }\n            self.input.append(action, device: device)\n'),
        SeriesTail(fork['patches']),
        *[Copy(f.name, f'fork/readme/{f.name}') for f in sorted((ROOT / 'fork/readme').glob('README*.md'))],
        Copy('CONTRIBUTING.md', 'fork/CONTRIBUTING.md'),
        Copy('LICENSE', 'fork/LICENSE'),
        Copy('NOTICE', 'fork/NOTICE'),
        Copy('LICENSES/MIT-upstream.txt', 'fork/LICENSES/MIT-upstream.txt'),
        Gone('CONTRIBUTING.it.md'), Gone('CONTRIBUTING.zh-CN.md'),
    ]


def paths(rules):
    return sorted({rule.path for rule in rules})


def run(rules, only=None, write=True):
    changed, stale = [], []
    for path in paths(rules):
        if only is not None and path not in only:
            continue
        f = ROOT / path
        if any(isinstance(rule, Gone) for rule in rules if rule.path == path):
            if f.is_file():
                changed.append(path)
                if write:
                    f.unlink()
            continue
        copies = [rule for rule in rules if rule.path == path and isinstance(rule, Copy)]
        if not f.is_file() and not copies:
            stale.append(f'{path}: the file is gone')
            continue
        if copies:
            had = f.read_bytes() if f.is_file() else None
            data = copies[-1].apply_bytes(had)
            if data != had:
                changed.append(path)
                if write:
                    f.parent.mkdir(parents=True, exist_ok=True)
                    f.write_bytes(data)
            continue
        before = f.read_text(encoding='utf-8')
        text = before
        for line in duplicated_lines(path, text, rules):
            stale.append(f'{path}: a line the rules add is there {text.splitlines().count(line)} times: {line.strip()[:90]!r}')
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
    fork = load()
    RULES = rules(fork)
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
        print('\n'.join(paths(RULES)))
        return 0
    if cmd == 'version':
        print(f'{upstream_version()}.{fork["revision"]}')
        return 0
    if cmd == 'upstream-version':
        print(upstream_version())
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
