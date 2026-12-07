# Room server

The game server a room's host runs for its guests, so a game's own Online mode works inside a room. It speaks NEX, the protocol of Nintendo's Switch game servers. NPLN (gRPC, newer titles) is a later, separate service in this directory.

## Decision

Written here in Rust, from the [NintendoClients wiki](https://github.com/kinnay/NintendoClients/wiki) and its Python client (MIT), which is also the test client.

| Option | Why not |
|---|---|
| Pretendo's nex-go, nex-protocols-go, nex-protocols-common-go (Go, AGPL) | Matchmaking and DataStore in common-go need PostgreSQL (`pq`) and MinIO, the Switch logins are unset and the WebSocket transport is experimental. A Go runtime next to Burrow's Rust in the iPhone app for what is left is not worth it. |
| openpak/nex (AGPL) | Pretendo's libraries plus a central account server. |
| Nextendo Network (PolyForm Shield) | Not usable. |

Rust fits because Burrow is Rust: same toolchain, built like `BurrowFFI` into a framework for macOS and iOS, linked into the launcher and the iPhone shell (iOS cannot start a helper process).

## Shape

- `nex/` the generic core: PRUDP Lite over WebSocket (TLS), RMC, Kerberos tickets, the ticket-granting login that accepts any id token the engine mints, secure connection, NAT traversal, matchmaking, notifications, utility.
- `titles/` one small module per game: its game server id, NEX version and what it does beyond the core (session attributes it matches on, ranking, DataStore answers).
- `ffi/` start and stop for the app: the server listens on a loopback port, and `VlanBridge` hands it every room connection to the host's address on port 443.

Matchmaking in a private room is simple: every player who searches with the same game attributes lands in the same open session. NAT traversal is trivial, every player is directly reachable on the room's virtual LAN, so a player's own station address is its public one.

Ranking and DataStore sit behind a storage trait, so a backend of friends' records (Burrow) or public ones (Nostr) can be added without touching the protocol code.

## Around it

- Engine (patch 9000's successor): in a room, Nintendo's game server names resolve to the host (10.13.0.1), and TLS to them accepts the room server's certificate. The room's QUIC links already authenticate every member.
- `VlanBridge`: a connection to the host's address on a port the room server owns goes to the server instead of the game.

## Testing

`cargo test` here. `tests/client.py` logs in and matchmakes against a running server with NintendoClients.
