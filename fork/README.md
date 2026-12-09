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

## The daily sync

`.github/workflows/fork-sync.yml` (`fork/sync.py`), daily after NX2Apple's engine sync, or by hand.

1. Merges NX2Apple's `main`. A conflict in a ruled file takes upstream's side and applies the rules again. Any other conflict, a ruled file upstream deleted, or a rule that no longer matches stops the run.
2. Runs `tools/engine.py check`, `tests.yml` and `fork-checks.yml` on the merge, pushes it to `main` when green, and disables every workflow `fork.json` does not list (NX2Apple's own automation needs its secrets or belongs to it).
3. Publishes `main`'s engine to the `engine-experimental` pre-release, signed with the fork's key, once `tests.yml` is green on a commit with the same pin and patches.
4. Tags a release candidate when NX2Apple has a final release the fork has not followed and `main` is at its version, or when started with `release: rc`. The candidate is published once `build-mac-app.yml`, `build-qt.yml` and the tests are green on exactly its tree, else it and its tag are deleted. The final tag goes on the same commit. Started with `release: rc`, the run does not merge NX2Apple: it tags `main` as it stands and gates on `main`'s own `tests.yml` and `fork-checks.yml` runs for that commit, waiting for them when they are still going, so a fix reaches a candidate soon after it merges. NX2Apple's changes come in through the daily run, which keeps the full gate.
5. If `main` already moved past that version, the run stops. Then either release by hand (a branch at NX2Apple's tag with the fork's commits, `v<version>.1-rc1`, `gh release edit … --draft=false` once green, then `v<version>.1` on the same commit) or add the tag to `skipped_releases` in `fork.json`.

Pushes use the GitHub App `nx2apple-online-sync` (variable `NX2A_SYNC_APP_ID`, secret `NX2A_SYNC_APP_KEY`, Contents and Workflows read/write), since the workflow token cannot push workflow changes or start workflows. A failure opens or comments on the issue "Fork sync needs a look" and posts to the ntfy topic in `NTFY_URL`. The next green run closes it. Fix it in a PR. The fork follows NX2Apple's nxnative pin and never moves it.

When `tools/engine.py check` names a fork patch that does not apply after the merge, upstream amended a patch of its own that this one sits on. Nothing is pushed on a red run, so reproduce the merge in a throwaway worktree (`python3 fork/sync.py merge` after `git fetch upstream main`, then `python3 tools/engine.py check`). A fresh `engine/` lacks the blobs that `git am -3` merges three ways with and fails with "sha1 information is lacking", so run `python3 tools/engine.py sync` on `main` first, then apply the merged series in a worktree of `engine/` at the pin and resolve there. Regenerate the patch so that it applies to `main` as it is and to the merge, or the pull request fails its own checks, and confirm both with `check` in a fresh checkout.

## Versions and releases

- Version: NX2Apple's `appVersion` plus `revision` from `fork.json` (1.5.4.1 is the fork's build of 1.5.4), reset to 1 on a new NX2Apple version. A release between NX2Apple's: raise `revision` in a PR, then run the sync with `release` set to `rc` or `final`.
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

## Windows

`frontend-qt`, built by `build-qt.yml` into `NX2Apple-windows-x64.zip`, with the fork's name, update source and icon (`fork/icon/windows`). A PC runs no games: it builds the iPhone and iPad app, the fork's shell with rooms and friends, so a Windows player plays online from the iPhone. The workflow runs `fork/packages.sh` on a Mac runner and the shell template keeps `Frameworks/BurrowFFI.framework`.

## Building and installing on a Mac

`fork/local/` builds the app the way CI does and installs it, behind a gate that must pass first: the engine host, the
iOS shell and the iPhone app compile, the OnlineKit and NXOnline tests pass (at least one test case each, none failing),
and the built app's iOS packages resolve.

```
fork/local/local-build.sh                    # pull main, gate, build, install in /Applications and open it
fork/local/install-when.sh lbg --after 123   # detached: after PR #123 is on main and no game runs, under the build lock
fork/local/run-locked.sh <script> <log>      # any other build, one at a time
```

A game that is running holds the install back until it closes; a launcher that is busy is asked to quit again every
2 minutes. Machine settings (an external disk for build output, size caps) go in the untracked `.local/settings.sh`,
read by `fork/local/build-env.sh`.

