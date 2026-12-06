---
_label: "Mesh (Full P2P)"
_icon: icon.megaphone
---

**Mesh** is a topology where every participant opens a direct peer-to-peer connection to every other participant. There is no server in the media path.

## Context

- In a group call, each participant needs to receive media from every other participant.
- **Mesh** is the simplest answer: every peer connects directly to every other peer.
- It is the only topology that requires **no media server** at all.
- Every other topology ([SFU](../02-server/01-sfu.td), [MCU](../02-server/02-mcu.td), [Cascaded SFU](../02-server/03-cascaded-sfu.td), [Hybrid](../02-server/04-hybrid-p2p-sfu.td), [MoQ](../02-server/05-moq.td)) exists because mesh breaks down at scale.

## Motivation & Idea

The core idea is **direct exchange**: each peer encodes its stream once and sends a copy directly to every other peer.

- No server in the media path means **zero server cost**, **lowest possible latency**, and **maximum privacy** (media never touches infrastructure).
- The tradeoff is that every new participant adds a connection to every existing one:
  - With n participants, each peer maintains **n - 1 connections**.
  - Total connections across the session: **n(n - 1) / 2**.
  - Upload bandwidth per peer: **(n - 1) x stream bitrate**.
- Each connection is a full WebRTC session (ICE, DTLS, SRTP, congestion control). The overhead is not just bandwidth - it is CPU, memory, and negotiation time per connection.

::: details Bandwidth example
Assume each stream is 500 Kbps video + 64 Kbps audio = ~564 Kbps.

| Participants | Upload per peer | Total connections |
|---|---|---|
| 2 | 564 Kbps | 1 |
| 4 | 1.69 Mbps | 6 |
| 6 | 2.82 Mbps | 15 |
| 10 | 5.08 Mbps | 45 |
| 20 | 10.7 Mbps | 190 |

Upload cost scales linearly per peer, but total network load scales quadratically with the group.
:::

## Flows

### Joining a session

Each new joiner must negotiate a **separate WebRTC peer connection** with every participant already in the room. The signaling server relays offers and answers but is not in the media path.

For a 3-peer session where A joins first, then B, then C:

- When **B joins**, it negotiates with A only (1 new connection).
- When **C joins**, it negotiates with both A and B (2 new connections).
- Each negotiation is a full offer/answer exchange + ICE + DTLS handshake.

```mermaid
sequenceDiagram
    participant Signal as Signaling Server
    participant A as Peer A
    participant B as Peer B
    participant C as Peer C

    Note over A,Signal: A joins the room
    A->>Signal: join(roomId)

    Note over B,Signal: B joins - negotiate with A
    B->>Signal: join(roomId)
    Signal->>A: peer_joined(B)
    A->>Signal: offer to B
    Signal->>B: offer from A
    B->>Signal: answer to A
    Signal->>A: answer from B
    Note over A,B: ICE + DTLS handshake

    Note over C,Signal: C joins - negotiate with A and B
    C->>Signal: join(roomId)
    Signal->>A: peer_joined(C)
    Signal->>B: peer_joined(C)
    A->>Signal: offer to C
    Signal->>C: offer from A
    C->>Signal: answer to A
    Signal->>A: answer from C
    B->>Signal: offer to C
    Signal->>C: offer from B
    C->>Signal: answer to B
    Signal->>B: answer from C
    Note over A,C: ICE + DTLS handshake
    Note over B,C: ICE + DTLS handshake
```

This is where the O(n^2) problem becomes concrete. The 4th joiner would need 3 negotiations, the 5th would need 4, and so on.

### Streaming

After all connections are established, each peer sends its encoded stream to every other peer simultaneously:

- A sends to B and C.
- B sends to A and C.
- C sends to A and B.

Each direction is an independent RTP stream over its own SRTP session.

```mermaid
sequenceDiagram
    participant A as Peer A
    participant B as Peer B
    participant C as Peer C

    A-->>B: RTP stream (a-video)
    A-->>C: RTP stream (a-video)
    B-->>A: RTP stream (b-video)
    B-->>C: RTP stream (b-video)
    C-->>A: RTP stream (c-video)
    C-->>B: RTP stream (c-video)

    Note over A,C: 6 streams flowing simultaneously (3 peers x 2 directions)
```

There is **no adaptation per receiver**. A sends the same quality stream to both B and C. If C is on a poor connection, A cannot send it a lower bitrate without also downgrading B.

### Leaving

When a peer leaves, every remaining peer closes their connection to it. No server-side cleanup is needed.

```mermaid
sequenceDiagram
    participant Signal as Signaling Server
    participant A as Peer A
    participant B as Peer B
    participant C as Peer C

    B->>Signal: leave(roomId)
    Signal->>A: peer_left(B)
    Signal->>C: peer_left(B)
    A->>A: close PeerConnection(B)
    C->>C: close PeerConnection(B)
    Note over A,C: A and C remain connected to each other
```

## Pros, Cons & Tradeoffs

**Pros:**

- **Zero server media cost**: no SFU or MCU to run. Infra cost is signaling only.
- **Lowest latency**: media travels directly between peers with no server hop.
- **No single point of failure**: the session survives a server outage since there is no media server to lose.
- **Privacy**: media never touches a server. For E2EE this is the cleanest model.

**Cons:**

- **Upload cost grows with group size**: each additional participant adds one more upload stream per existing peer.
- **Connection overhead**: O(n^2) ICE, DTLS, and RTCP sessions all running on the client device.
  - Mobile and older hardware hit CPU limits before bandwidth does.
- **No simulcast adaptation per viewer**: a peer sends the same stream to all others.
  - Cannot send low-resolution to a poor connection and high-resolution to another simultaneously.
  - Bitrate adaptation is global across all receivers.
- **No server-side moderation or recording**: with no server in the path, there is no place to intercept or mute streams without client cooperation.

**Suitable for:**

- **1:1 calls**: a single direct connection is strictly better than routing through a server.
- **Small private groups (3-4 people)** on desktop with reliable upload, where infra cost is a hard constraint.
- **Offline / air-gapped environments**: where running any server is impractical.

Beyond 4 participants, upload cost and connection overhead reliably exceed what consumer connections and devices can handle.

**vs other topologies:**

- **[SFU](../02-server/01-sfu.td)**
  - SFU costs a media server, mesh costs nothing.
  - For 2 participants, mesh wins on latency and cost.
  - For 3+, SFU's single upload stream wins because mesh forces each client to upload n - 1 copies.
  - SFU also enables per-subscriber simulcast, which mesh simply cannot do.
- **[MCU](../02-server/02-mcu.td)**
  - MCU adds a full decode/mix/encode cycle on top of the server cost.
  - Mesh is simpler for small sessions where everyone has fast connections.
  - MCU only makes sense where a single mixed output is required downstream (recording, PSTN).
- **[Cascaded SFU](../02-server/03-cascaded-sfu.td)**
  - At 2-4 participants, mesh is simpler and cheaper since there is no server to manage.
  - Beyond that, cascaded SFU scales horizontally where mesh collapses under O(n^2) connections.
- **[Hybrid](../02-server/04-hybrid-p2p-sfu.td)**
  - Hybrid is essentially mesh for 1:1, but with a built-in upgrade path to SFU when a third participant joins.
  - Pure mesh has no such upgrade path, so if the group grows, all connections must be renegotiated manually.
  - For any product where group size can vary, hybrid is strictly better.
- **[MoQ](../02-server/05-moq.td)**
  - Entirely different problem spaces.
  - Mesh is for interactive two-way calls between a handful of people.
  - MoQ targets one-to-many broadcast at massive scale.
