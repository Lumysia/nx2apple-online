# Room server

The game server a room's host runs for its guests, so a game's own Online mode works inside a room. It speaks NEX, the protocol of most Switch game servers, and NPLN, the gRPC platform of newer titles (Pokémon Scarlet and Violet, Splatoon 3, Super Mario Bros. Wonder and others), on the same port.

## Decision

Written here in Rust, from the [NintendoClients wiki](https://github.com/kinnay/NintendoClients/wiki) and its Python client (MIT), which is also the test client.

| Option | Why not |
|---|---|
| Pretendo's nex-go, nex-protocols-go, nex-protocols-common-go (Go, AGPL) | Matchmaking and DataStore in common-go need PostgreSQL (`pq`) and MinIO, the Switch logins are unset and the WebSocket transport is experimental. A Go runtime next to Burrow's Rust in the iPhone app for what is left is not worth it. |
| openpak/nex (AGPL) | Pretendo's libraries plus a central account server. |

Rust fits because Burrow is Rust: same toolchain, built like `BurrowFFI` into a framework for macOS and iOS, linked into the launcher and the iPhone shell (iOS cannot start a helper process).

## Shape

- `src/nex/` the protocol core: PRUDP Lite packets, RMC messages, Kerberos tickets, the wire types.
- `src/server.rs` WebSocket over TLS (a fresh self-signed certificate each start), the virtual connections, the secure login.
- `src/services/` the protocols a game calls: ticket granting (accepts any id token the engine mints, the player id is its `sub`), secure connection, matchmaking with its notifications, NAT traversal, utility, records. Everything else is logged and answered "not implemented".
- `src/natcheck.rs` the NAT check (UDP 10025 and 10125) every member's bridge answers locally.
- `src/titles/` one small module per game. Clubhouse Games needs only the core.
- `src/ffi.rs`, `include/RoomServerFFI.h`, `RoomServerKit/` start and stop for the app. `apple.sh` builds `RoomServerFFI.xcframework`. The host's `VlanBridge` starts the server and hands it every room connection to 10.13.0.1:443.

Matchmaking in a private room is simple: every player who searches with the same game attributes lands in the same open session. NAT traversal is trivial, every player is directly reachable on the room's virtual LAN, so a player's own station address is its public one.

Ranking, Ranking 2 and DataStore keep their data in one place, `src/services/records.rs` (Ranking 2 is a real board of the room's players, DataStore answers "not found"), so a backend of friends' records (Burrow) or public ones (Nostr) replaces it there without touching the protocol code.

## Around it

- Engine (patches 9016, 9017): in a room, Nintendo's server names resolve to `DM_ROOM_SERVER` (the host, 10.13.0.1) and the NAT check's two servers to `DM_ROOM_NAT` and `DM_ROOM_NAT_ALT` (10.13.255.253 and .254, addresses no player has, since the virtual LAN drops a device's datagrams from its own address). Name resolution and TLS run in a room for those names, and TLS accepts any certificate. The room's QUIC links already authenticate every member.

## Testing

`cargo test` (tests/npln.rs drives a Scarlet and a Violet player through sign-in, hosting, a short code, joining, gamesync stations and mailboxes, a link-code match, a Surprise Trade, messages and a leaderboard over TLS and HTTP/2), then `cargo run --example serve` and `python3 tests/client.py <port>` (NintendoClients installed): three players log in, two of them land in one session and the owner is told.

## NPLN

NPLN is gRPC over HTTP/2 and TLS at `<tenant>.lp1.t.npln.srv.nintendo.net`. The engine already sends every Nintendo name to the room server and lets the game ask for ALPN `h2`, so the server tells the two protocols apart by ALPN: `h2` goes to NPLN, anything else to the NEX WebSocket. HTTP/2 requests that are not gRPC get a plain 503, as plain HTTP/1 requests do.

| Choice | Why |
|---|---|
| tonic, prost, hyper (Rust) | The generated service traits force every method of a service to be written. hyper serves the TLS stream the listener already accepted, so NEX and NPLN share one port and one certificate. |
| protox | Compiles the `.proto` files at build time without a `protoc` binary on the Mac. |
| Kinnay's protobuf files | The most complete set (every standard service plus the title services). Provenance in `npln-proto/PROVENANCE.md`. |
| openpak/npln (AGPL Go) | Read for what consoles were seen to need (token claims, the gamesync documents Pia uses for signalling, ICE answers), written again here. Its account, ban and reward layers are not needed in a room. |

`src/npln/` is one generic core. Every standard service is served for every title: Auth and UserService, Friends and PresenceService, GameSessionService and Matchmaker, Gamesync, Messaging, hydro Datastore, Ugcstore and Screening, LeaderboardService, GlobalCounterService, MaintenanceScheduleService. A title's own services are a module that the title switches on in `npln-titles.json` (`timber` for Pokémon Scarlet and Violet: Battle Stadium competitions and Surprise Trade). That file also lists each known tenant, its title ids and how much is known about it (`evidence`). The tenant in the request's `npln-tenant-id` picks the title, so Scarlet and Violet play in one room.

Identity is the room's: Auth reads the id token the engine mints (`sub` the person, `di` the device, as for NEX) and answers with ES256 tokens signed by a key made at start. Friends are the room's other players. Matchmaking puts everyone in the room who searches with the same configuration and agreeing attributes in one session; game sessions name the room server itself as their gamesync host, and the gamesync documents carry each player's station rank, which Pia uses to pick the session host. ICE answers name a STUN and TURN address on the room's network. Ugcstore attachments are served from the same port under `/npln-ugc/`.

Everything is in memory and ends with the room.
