# How this fork works

NX2Apple Online is NX2Apple with online play, its own name, bundle identifier and update source, and the automation that keeps it in step with NX2Apple. What only the fork has lives in new files where it can. Lines it must change in NX2Apple's own files are rules.

## The rules

- `fork/rewrite.py` lists every change to a file NX2Apple owns (update repository, engine address, manifest key, bundle identifier and name, version, patch series, the top of AGENTS.md). Each rule says what upstream has and what the fork wants. Never edit a rewritten line by hand, the next sync puts the rule's text back.
- Whole files the fork owns are copied over upstream's (`Copy`): the icon (`fork/icon/`), the READMEs (`fork/readme/`, English first, the others translated from it, copied to the root), `CONTRIBUTING.md` (`fork/CONTRIBUTING.md`), and `LICENSE` and `NOTICE` (`fork/LICENSE`, the AGPL with upstream's MIT notice kept, and `fork/NOTICE`). Upstream's translations of CONTRIBUTING are dropped.
- `fork_texts` puts the fork's name into NX2Apple's strings (`frontend/l10n`), and `NamedLiterals` follows in the iPhone shell's code. Text that means NX2Apple itself lives in the fork's files (READMEs, issue forms, `fork/l10n`).
- Values live in `fork/fork.json`.

```sh
python3 fork/rewrite.py apply    # upstream's text to the fork's
python3 fork/rewrite.py check    # fails on upstream text left or a rule that no longer matches
python3 fork/rewrite.py version
fork/precheck.sh                 # before a PR touching fork/l10n, the rules or patches/ (Linux, seconds)
python3 -m unittest discover -s fork/tests
```

## The sync

`main`'s NX2Apple part is NX2Apple's newest final release (Livia: "我们的main以后就是上游的最新的release的那个"): the fork follows NX2Apple only at its final release tags (`vX.Y.Z`, never a release candidate or `main`), so what ships here is a build of a release NX2Apple stands behind. Until 1.5.5, `main` still carries the NX2Apple commits after 1.5.4 that the old daily sync merged; the pull request that brings in 1.5.5 makes the NX2Apple part exactly that release again. `.github/workflows/fork-sync.yml` (`fork/sync.py`), daily or by hand:

1. Looks up NX2Apple's newest final release (`python3 fork/sync.py upstream-final`). When `main` does not have it yet and it is not in `skipped_releases`, merges that tag. A conflict in a ruled file takes upstream's side and applies the rules again. Any other conflict, a ruled file upstream deleted, or a rule that no longer matches stops the run.
2. Runs `tools/engine.py check`, `tests.yml` and `fork-checks.yml` on the merge, on the branch `fork-sync/<tag>`, and opens a pull request from it when green. Merging it is a person's call; the version then restarts at the tag's version (`revision` back to 1).
3. Publishes `main`'s engine to the `engine-experimental` pre-release, signed with the fork's key, once `tests.yml` is green on a commit with the same pin and patches.
4. Never releases on its own. Started with `release: rc` it tags `main` as it stands as the next candidate and gates on `main`'s own `tests.yml` and `fork-checks.yml` runs for that commit; with `release: final` it releases `main` (a candidate first when it has none). The candidate is published once `build-mac-app.yml`, `build-qt.yml` and the tests are green on exactly its tree, else it and its tag are deleted. The final tag goes on the same commit.

Between NX2Apple's finals, an upstream fix the fork needs is cherry-picked on purpose (`git cherry-pick -x`) in a pull request, and listed below with why. The next final brings the same commits again, and the merge takes them as they are.

| NX2Apple commit | What | Why the fork took it early |
|---|---|---|
| `037508e8` (#1881) | patch 0092: IPPROTO_IP options on offline local UDP sockets | Unreal Engine 4 games set them on their local sockets, which local play in a room uses |
| `83dde330` (#1882) | the iPhone app's settings gear stays reachable during TV play with a controller | players in a room on a TV need the in-game menu to reach the room |

A cherry-pick leaves this list when the next final release includes it.

Pushes use the GitHub App `nx2apple-online-sync` (variable `NX2A_SYNC_APP_ID`, secret `NX2A_SYNC_APP_KEY`, Contents and Workflows read/write), since the workflow token cannot push workflow changes or start workflows. A failure opens or comments on the issue "Fork sync needs a look" and posts to the ntfy topic in `NTFY_URL`. The next green run closes it. Fix it in a PR. The fork follows NX2Apple's nxnative pin and never moves it.

When `tools/engine.py check` names a fork patch that does not apply after the merge, upstream amended a patch of its own that this one sits on. Nothing is pushed on a red run, so reproduce the merge in a throwaway worktree (`git fetch --no-tags upstream refs/tags/<tag>:refs/tags/upstream/<tag>`, `python3 fork/sync.py merge --upstream-ref refs/tags/upstream/<tag>`, then `python3 tools/engine.py check`). A fresh `engine/` lacks the blobs that `git am -3` merges three ways with and fails with "sha1 information is lacking", so run `python3 tools/engine.py sync` on `main` first, then apply the merged series in a worktree of `engine/` at the pin and resolve there. Regenerate the patch so that it applies to `main` as it is and to the merge, or the pull request fails its own checks, and confirm both with `check` in a fresh checkout.

## Versions and releases

- Version: the NX2Apple final release `main` follows plus `revision` from `fork.json`; candidates are `v<version>-rcN`. The fork's first release is 1.5.5.1, on NX2Apple 1.5.5; there are no 1.5.4.x releases. Following the next final restarts at `<that version>.1`. A new build between NX2Apple's releases: raise `revision` in a pull request, then run the sync with `release` set to `rc`, and to `final` once Livia approves the candidate.
- Signing as in RELEASING.md: the app ad hoc in CI, the IPA on the player's Mac, `latest.json` with the Ed25519 key in `ENGINE_SIGNING_KEY` (public half in `frontend/engine-signing.pub` and `EngineManifest.swift`). No Apple certificate.
- Bundle identifiers `io.github.lumysia.nx2apple-online` and `….shell` for the iPhone app, so both install beside NX2Apple's. The game library, saves and engine store under Application Support are shared with NX2Apple. The shell's folder is `~/Library/Application Support/io.github.lumysia.nx2apple-online/shell` on the Mac and `shell-online` in the launcher's state folder on Windows.

## Online play

- Rooms, friends and the connections under them are [Burrow](https://github.com/Lumysia/burrow). `fork/packages.sh` fetches it into `burrow/`, and the room server [nxroomserver](https://github.com/Lumysia/nxroomserver) into `nxroomserver/`, each at the tag and commit pinned in `fork.json`, and builds both. Change either in its own repository, release a tag, then move the pin. How the fork carries local-wireless play over it: [p2p.md](p2p.md). The app layer is `online/Sources/OnlineKit/P2PFriends.swift`.
- In-game online play works only inside a room. The engine patches 9016 and 9017 send a game's Nintendo server names to the room's own room server (`DM_ROOM_SERVER`), which the host runs from [nxroomserver](https://github.com/Lumysia/nxroomserver), and the NAT check's two servers to `DM_ROOM_NAT` and `DM_ROOM_NAT_ALT`, which every device's bridge answers. The launcher and shell set these variables for the game. Outside a room a game that asks for online fails cleanly, with no online.
- Patch 9000 starts from the online patch for nxnative by [MJC626](https://github.com/MJC626) (MIT). seedds/nxnative#3257 by @cyril94440 and NX Port Studio by @RobiiAragon were read for what each game needed.

### Relays

`online-server.json` in `~/Library/Application Support/io.github.lumysia.nx2apple-online/` on the Mac, or the app's folder in Files on iPhone and iPad (`Relays.shared` in `online/Sources/OnlineKit/OnlineRelays.swift`, Burrow's `BurrowModel` reads it), names iroh relays of your own:

```json
{"relays": ["https://relay.example"]}
```

`relays` is a list of http(s) addresses, or `[]` for direct connections only. Without the file, n0's public relays are used. A file that does not read is ignored.

## Upstream's code

The fork changes NX2Apple's and nxnative's code only for its own features. A small upstream problem is left to upstream, and a fix that clearly pays off is offered upstream as a PR rather than carried here.

A fix the fork needed before upstream had it is carried as a rewrite rule until a final release includes the upstream PR. Then the rule is dropped.

| Upstream PR | What | Carried as |
|---|---|---|
| LNPANDY/NX2Apple#1887 | `engine.py tree` reads `git archive` to its end, so git is not killed by SIGPIPE on its last write (it failed with an empty "git archive failed") | the `tools/engine.py` rule in `fork/rewrite.py` (#293) |

## Windows

`frontend-qt`, built by `build-qt.yml` into `NX2Apple-windows-x64.zip`, with the fork's name, update source and icon (`fork/icon/windows`). A PC runs no games: it builds the iPhone and iPad app, the fork's shell with rooms and friends, so a Windows player plays online from the iPhone. The workflow runs `fork/packages.sh` on a Mac runner and the shell template keeps `Frameworks/BurrowFFI.framework`.

## Building and installing on a Mac

`fork/local/` builds the app the way CI does and installs it, behind a gate that must pass first: the engine host, the
iOS shell and the iPhone app compile, the OnlineKit tests pass (at least one test case, none failing), and the built app's
iOS packages resolve. UI-level tests are not part of it: Livia tests the screens herself.

```
fork/local/local-build.sh                    # pull main, gate, build, install in /Applications and open it
fork/local/install-when.sh lbg --after 123   # detached: after PR #123 is on main and no game runs, under the build lock
fork/local/run-locked.sh <script> <log>      # any other build, one at a time
```

A game that is running holds the install back until it closes; a launcher that is busy is asked to quit again every
2 minutes. Machine settings (an external disk for build output, size caps) go in the untracked `.local/settings.sh`,
read by `fork/local/build-env.sh`.

