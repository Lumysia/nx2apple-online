# How this fork works

NX2Apple Online is NX2Apple with online play, its own name, bundle identifier and update source, and the automation that keeps it in step with NX2Apple. What only the fork has lives in new files where it can. Lines it must change in NX2Apple's own files are rules.

## The rules

- `fork/rewrite.py` lists every change to a file NX2Apple owns (update repository, engine address, manifest key, bundle identifier and name, version, patch series, the top of AGENTS.md). Each rule says what upstream has and what the fork wants. Never edit a rewritten line by hand, the next sync puts the rule's text back.
- Whole files the fork owns are copied over upstream's (`Copy`): the icon (`fork/icon/`), the READMEs (`fork/readme/`, English first, the others translated from it, copied to the root) and `CONTRIBUTING.md` (`fork/CONTRIBUTING.md`). Upstream's translations of CONTRIBUTING are dropped.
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

## Versions and releases

- Version: NX2Apple's `appVersion` plus `revision` from `fork.json` (1.5.4.1 is the fork's build of 1.5.4), reset to 1 on a new NX2Apple version. A release between NX2Apple's: raise `revision` in a PR, then run the sync with `release` set to `rc` or `final`.
- Signing as in RELEASING.md: the app ad hoc in CI, the IPA on the player's Mac, `latest.json` with the Ed25519 key in `ENGINE_SIGNING_KEY` (public half in `frontend/engine-signing.pub` and `EngineManifest.swift`). No Apple certificate.
- Bundle identifiers `io.github.lumysia.nx2apple-online` and `….shell` for the iPhone app, so both install beside NX2Apple's. The game library, saves and engine store under Application Support are shared with NX2Apple. The shell's folder is `~/Library/Application Support/io.github.lumysia.nx2apple-online/shell` on the Mac and `shell-online` in the launcher's state folder on Windows.

## Online play

- Rooms, friends and the connections under them are [Burrow](https://github.com/Lumysia/burrow). `fork/burrow.sh` fetches it into `burrow/` at the tag and commit pinned in `fork.json` and builds it. Change Burrow there, release a tag, then move the pin. How the fork carries local-wireless play over it: [p2p.md](p2p.md). The app layer is `nextendo/Sources/NextendoKit/P2PFriends.swift`.
- Nextendo Network is the engine patch `patches/9000-nextendo-online.patch` plus the sign-in in the launcher and shell (`NextendoSession.shared`). CI takes the client ID from the variable `NEXTENDO_CLIENT_ID`. Only the refresh token is kept, never logged: a 0600 file on the Mac (an ad-hoc app would ask for the Keychain password after every update), a this-device keychain item on iPhone. Renewals run one at a time, since each one revokes the previous token.
- The patch keeps only what is specific to Nextendo, on top of nxnative's `DM_NETWORK=online`. It starts from [MJC626/nxnative-nextendo-online](https://github.com/MJC626/nxnative-nextendo-online) (MIT). seedds/nxnative#3257 by @cyril94440 and NX Port Studio by @RobiiAragon were read for what each game needed.

### Another server

`online-server.json` in `~/Library/Application Support/io.github.lumysia.nx2apple-online/` on the Mac, or the app's folder in Files on iPhone and iPad (read in `NextendoConfig.swift` and `P2PFriends.swift`):

```json
{"name": "My server", "api": "https://online.example/api", "client_id": "…", "relays": ["https://relay.example"]}
```

- `api` and `client_id`: a server that speaks Nextendo's API (OAuth sign-in, `nex-token`, `developers/network-config`, `online-status`) instead of Nextendo Network, or Nextendo Network (`https://nextendo.network/api`) through an application of your own. Games trust the certificate authority it hands out, so only name a server you trust. https only (http only to this device). Each server has its own sign-in. A file that does not read falls back to Nextendo Network and says so. The launcher's Client ID field wins over the file's.
- `relays`: iroh relays of your own, or `[]` for direct connections only. Without it, n0's public relays. A file with only `relays` leaves the server as it is.

## Upstream's code

The fork changes NX2Apple's and nxnative's code only for its own features. A small upstream problem is left to upstream, and a fix that clearly pays off is offered upstream as a PR rather than carried here.

## Windows

`frontend-qt`, built by `build-qt.yml` into `NX2Apple-windows-x64.zip`, with the fork's name, update source and icon (`fork/icon/windows`). A PC runs no games: it builds the iPhone and iPad app, the fork's shell with rooms and friends, so a Windows player plays online from the iPhone. The workflow runs `fork/burrow.sh` on a Mac runner and the shell template keeps `Frameworks/BurrowFFI.framework`.
