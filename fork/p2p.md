# Playing together without an account

Internet play for local-wireless games, and friends, with no server or account. Players, friends, rooms and the transport are [Burrow](https://github.com/Lumysia/burrow) (its [design note](https://github.com/Lumysia/burrow/blob/main/docs/design.md)). This note is what only the fork adds: carrying a game's local wireless play. A game's own Online mode works too, but only inside a room, served by the room's own game server (below). Outside a room such a game has no online.

## The virtual LAN

- The engine plays local wireless over ldn_mitm's LAN protocol (UDP/TCP 11452) and keeps it on the link on purpose (TTL 1, interface pinning, on-link peers only). An iPhone app cannot make a network interface, so it cannot be pointed at players across the internet as it is.
- Patch `9001-virtual-lan.patch` (`DM_NETWORK=vlan`) gives the game a private subnet inside the engine (10.13.0.0/16). Everything to or from it goes through a port on 127.0.0.1 where the app listens. Datagrams carry a small header with the other end's address. An outgoing connection is announced over UDP, then made to the app. For an incoming one the app first sends who it is from to the engine's inbox socket, then connects, so the engine never waits for a connection to name itself.
- The engine knows nothing of Burrow, so the patch is plain sockets and could go upstream as a general bridge for local play.
- `VlanBridge` (OnlineKit) turns each datagram into a room datagram and each connection into a room stream. Rooms are `P2PRooms.swift`.
- In-game Online: the host runs the [room server](https://github.com/Lumysia/nxroomserver), a NEX game server, and the bridge hands it every connection to 10.13.0.1:443. Each member's bridge answers the NAT check itself. The launcher sets `DM_ROOM_SERVER` (10.13.0.1) and `DM_ROOM_SERVER_ALT` (10.13.255.254) for the game, so the game's online traffic stays inside the room.

## Rooms

- A room is a game and a code, which Burrow stretches into the room's secret and where the host is published. Guests prove they know the secret.
- The host forwards between guests and copies broadcasts to everyone. A member's slot is fixed for the room's life and gives its address (`VlanAddress`, host 10.13.0.1), so everyone sees the same addresses. Members see each other's names.
- Anyone who knows the code can publish a record naming themselves host, so a code is as private as the people you gave it to. A player who joined keeps the host they joined. Friends' rooms need no code: they are in the friend's presence.
- Outages: QUIC rides out lost packets and changed paths. When a guest's link ends, Burrow dials again and the host keeps the slot for a minute. A restarted host reopens its room and guests come back to their slots. Datagrams to an absent player are lost, as on real wireless. A game's TCP connection ends with the QUIC connection, and the game sees that player drop.
- The game log gets `[dm] room:` lines (opened or joined, players coming, dropping, back or leaving, direct or relayed path, why a link ended), with names and virtual-LAN addresses, never keys.
