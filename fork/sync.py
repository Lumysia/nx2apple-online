#!/usr/bin/env python3
"""Daily follow-up of NX2Apple: merge upstream main, keep the fork's rules applied, report what blocks.

  python3 fork/sync.py merge [--upstream-ref REF]   merge REF (default upstream/main) into HEAD; prints changed=yes|no|conflict
  python3 fork/sync.py release-plan                 what the scheduled run should release (prints key=value lines)
  python3 fork/sync.py next-rc VERSION              the next free vVERSION-rcN tag
  python3 fork/sync.py issue TITLE BODY_FILE        open or update the one fork-sync issue
  python3 fork/sync.py close-issue URL              close the fork-sync issue after a green run
  python3 fork/sync.py workflows                    disable every workflow fork.json does not list
"""
import importlib
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'fork'))
import rewrite  # noqa: E402

ISSUE_TITLE = 'Fork sync needs a look'
FINAL = re.compile(r'^v(\d+\.\d+\.\d+)$')


def git(*args, check=True):
    return subprocess.run(['git', *args], cwd=ROOT, capture_output=True, text=True, check=check)


def gh(*args, check=True):
    return subprocess.run(['gh', *args], cwd=ROOT, capture_output=True, text=True, check=check)


def fork():
    return json.loads((ROOT / 'fork/fork.json').read_text(encoding='utf-8'))


def out(**kv):
    lines = ''.join(f'{k}={v}\n' for k, v in kv.items())
    sys.stdout.write(lines)
    target = os.environ.get('GITHUB_OUTPUT')
    if target:
        with open(target, 'a', encoding='utf-8') as f:
            f.write(lines)


def resolve_conflicts():
    """Take upstream's side of every file the rules cover, then apply the rules. Returns the files no rule covers."""
    unmerged = sorted(set(git('diff', '--name-only', '--diff-filter=U').stdout.split()))
    covered = set(rewrite.paths())
    left = [p for p in unmerged if p not in covered]
    for p in unmerged:
        if p in covered:
            git('checkout', '--theirs', '--', p)
    return [p for p in unmerged if p in covered], left


def reset_revision(before_version):
    """A new upstream version starts the fork's revision again at 1."""
    data = fork()
    if rewrite.upstream_version() != before_version and data['revision'] != 1:
        data['revision'] = 1
        (ROOT / 'fork/fork.json').write_text(json.dumps(data, indent=2) + '\n', encoding='utf-8')
        return True
    return False


def cmd_merge(args):
    ref = args[args.index('--upstream-ref') + 1] if '--upstream-ref' in args else 'upstream/main'
    if git('merge-base', '--is-ancestor', ref, 'HEAD', check=False).returncode == 0:
        out(changed='no')
        return 0
    before = rewrite.upstream_version()
    sha = git('rev-parse', ref).stdout.strip()
    if git('merge', '--no-ff', '--no-commit', ref, check=False).returncode != 0:
        taken, left = resolve_conflicts()
        if left:
            git('merge', '--abort', check=False)
            print('conflicts no rule covers: ' + ', '.join(left), file=sys.stderr)
            out(changed='conflict', files=' '.join(left))
            return 1
        print('took upstream for ' + ', '.join(taken) + ' and applied the rules again')
    reset_revision(before)
    importlib.reload(rewrite)
    _, stale = rewrite.run(rewrite.RULES)
    if stale:
        for s in stale:
            print(f'stale rule: {s}', file=sys.stderr)
        git('merge', '--abort', check=False)
        out(changed='stale')
        return 1
    git('add', '-u')
    git('commit', '--no-edit', '-m', f'fork: merge NX2Apple {sha[:12]}')
    out(changed='yes', upstream=sha)
    return 0


def releases(repo):
    r = gh('api', f'repos/{repo}/releases?per_page=100', '--jq', '.[] | [.tag_name, .prerelease, .draft] | @tsv', check=False)
    rows = [l.split('\t') for l in r.stdout.splitlines() if l.strip()]
    return {t: (p == 'true', d == 'true') for t, p, d in rows}


def upstream_latest(repo):
    r = gh('api', f'repos/{repo}/releases/latest', '--jq', '.tag_name', check=False)
    return r.stdout.strip() if r.returncode == 0 else ''


def cmd_release_plan(_args):
    data = fork()
    base = rewrite.upstream_version()
    ours = f'{base}.{data["revision"]}'
    latest = upstream_latest(data['upstream'])
    m = FINAL.match(latest)
    mine = releases(data['repository'])
    if not m:
        out(release='none', reason='upstream has no final release')
    elif f'v{ours}' in mine:
        out(release='none', reason=f'v{ours} is out')
    elif m.group(1) != base:
        out(release='none', reason=f'upstream released {latest} but main is at {base}', missed='yes' if tuple(map(int, m.group(1).split('.'))) < tuple(map(int, base.split('.'))) else 'no')
    else:
        out(release='final', version=ours, upstream_tag=latest)
    return 0


def next_rc(version, tags):
    n = [int(m.group(1)) for t in tags for m in [re.fullmatch(re.escape(f'v{version}-rc') + r'([1-9][0-9]*)', t)] if m]
    return f'v{version}-rc{max(n, default=0) + 1}'


def cmd_next_rc(args):
    tags = git('ls-remote', '--tags', 'origin').stdout.split()
    tags = [t[len('refs/tags/'):] for t in tags if t.startswith('refs/tags/') and not t.endswith('^{}')]
    print(next_rc(args[0], tags))
    return 0


def issue_body(text):
    mention = ' '.join('@' + m for m in fork()['maintainers'])
    return f'{text.rstrip()}\n\n{mention}\n'


def find_issue(repo):
    r = gh('issue', 'list', '-R', repo, '--state', 'open', '--search', f'"{ISSUE_TITLE}" in:title', '--json', 'number,title', check=False)
    for i in json.loads(r.stdout or '[]'):
        if i['title'] == ISSUE_TITLE:
            return str(i['number'])
    return ''


def cmd_issue(args):
    repo = fork()['repository']
    body = issue_body(Path(args[1]).read_text(encoding='utf-8'))
    n = find_issue(repo)
    if n:
        gh('issue', 'comment', n, '-R', repo, '--body', body)
        print(f'commented on #{n}')
    else:
        r = gh('issue', 'create', '-R', repo, '--title', ISSUE_TITLE, '--body', body)
        print(r.stdout.strip())
    return 0


def cmd_close_issue(args):
    repo = fork()['repository']
    n = find_issue(repo)
    if n:
        gh('issue', 'close', n, '-R', repo, '--comment', f'The sync went through again: {args[0]}')
        print(f'closed #{n}')
    return 0


def cmd_workflows(_args):
    data = fork()
    keep = set(data['workflows'])
    r = gh('api', f'repos/{data["repository"]}/actions/workflows?per_page=100', '--jq', '.workflows[] | [.id, .path, .state] | @tsv')
    for line in r.stdout.splitlines():
        wid, path, state = line.split('\t')
        name = path.rsplit('/', 1)[-1]
        if not path.startswith('.github/workflows/'):
            continue
        if name not in keep and state == 'active':
            gh('workflow', 'disable', wid, '-R', data['repository'])
            print(f'disabled {name}')
        elif name in keep and state.startswith('disabled'):
            gh('workflow', 'enable', wid, '-R', data['repository'])
            print(f'enabled {name}')
    return 0


COMMANDS = {'merge': cmd_merge, 'release-plan': cmd_release_plan, 'next-rc': cmd_next_rc, 'issue': cmd_issue,
            'close-issue': cmd_close_issue, 'workflows': cmd_workflows}


def main(argv):
    if not argv or argv[0] not in COMMANDS:
        print(__doc__, file=sys.stderr)
        return 2
    return COMMANDS[argv[0]](argv[1:])


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
