---
_label: "Hybrid (P2P + SFU)"
_icon: icon.waves
---

A **hybrid topology** uses **P2P for small sessions** and transparently upgrades to an **SFU** when the participant count crosses a threshold. The same signaling plane serves both modes.

## Context

- An [SFU](./01-sfu.td) has a fixed operational cost regardless of session size.
- For a **1:1 call** - the most common session type in most consumer products - that server cost buys nothing. Two peers can connect directly with lower latency and no media server egress.
- [Mesh](../01-pure-p2p/01-mesh.td) is perfect for 1:1 but has no built-in upgrade path when the group grows.
- Hybrid combines the two: **P2P when it is cheap, SFU when it is needed**.
- Jitsi Meet is the canonical example. The pattern has become standard for self-hosted and open-source WebRTC deployments in 2026.

## Motivation & Idea

The core idea: **pay for server infrastructure only when it is actually needed**.

- When a session has **2 participants**, the signaling server negotiates a direct WebRTC peer connection between them. No SFU is involved. Latency: **50-150 ms** (no server hop).
- When a **third participant joins**, the signaling server allocates an SFU for the session and renegotiates all existing connections to route through it.
- From this point, the session runs as a standard SFU session.
- The switch is **invisible to the application layer** - same signaling plane, same client API.

The tradeoff is **complexity at the boundary**:

- The signaling layer must handle two completely different connection models.
- The P2P-to-SFU transition involves a full renegotiation round (1-3 seconds, possible media gap).
- Edge-case bugs at the boundary (timing issues, race conditions) are common.

## Flows

### 1:1 call - P2P path

Two participants join. The signaling server detects only 2 participants and negotiates a direct peer connection. No SFU is allocated.

```mermaid
sequenceDiagram
    participant Signal as Signaling Server
    participant A as Client A
    participant B as Client B

    A->>Signal: join(roomId)
    B->>Signal: join(roomId)
    Signal->>A: peer_joined(B), mode=p2p
    Signal->>B: peer_joined(A), mode=p2p

    A->>Signal: offer to B
    Signal->>B: offer from A
    B->>Signal: answer to A
    Signal->>A: answer from B

    Note over A,B: ICE + DTLS handshake (direct)
    A-->>B: RTP stream
    B-->>A: RTP stream
    Note over A,B: direct P2P - no server in media path
```

This is identical to the [Mesh](../01-pure-p2p/01-mesh.td) flow for 2 peers. The session uses zero server bandwidth.

### Third peer joins - upgrade to SFU

When a third participant joins, the signaling server:

1. **Allocates an SFU** for the session.
2. Tells existing participants to **close their direct connections** and reconnect through the SFU.
3. Tells the new participant to connect directly to the SFU.

The critical step is the renegotiation: A and B must each tear down their P2P connection and open a new connection to the SFU. This takes **1-3 seconds** and can cause a brief media interruption.

```mermaid
sequenceDiagram
    participant Signal as Signaling Server
    participant SFU as SFU
    participant A as Client A
    participant B as Client B
    participant C as Client C

    Note over A,B: A and B are on P2P
    C->>Signal: join(roomId)

    Signal->>SFU: allocate_session(roomId)
    SFU->>Signal: session_ready

    Signal->>A: upgrade_to_sfu(sfu_address)
    Signal->>B: upgrade_to_sfu(sfu_address)
    Signal->>C: connect_to_sfu(sfu_address)

    Note over A,SFU: A renegotiates
    A->>A: close PeerConnection(B)
    A->>SFU: connect + publish(a-video)
    A->>SFU: subscribe(b-video, c-video)

    Note over B,SFU: B renegotiates
    B->>B: close PeerConnection(A)
    B->>SFU: connect + publish(b-video)
    B->>SFU: subscribe(a-video, c-video)

    C->>SFU: connect + publish(c-video)
    C->>SFU: subscribe(a-video, b-video)

    SFU-->>A: RTP (b-video, c-video)
    SFU-->>B: RTP (a-video, c-video)
    SFU-->>C: RTP (a-video, b-video)
    Note over A,C: session now runs as standard SFU
```

After the upgrade, the session behaves exactly like an [SFU](./01-sfu.td) session. All SFU features (simulcast, selective forwarding, etc.) are available.

### Downgrade back to P2P (optional)

If participants drop back to two, some implementations renegotiate back to P2P. This is **less commonly implemented** because:

- It requires another full renegotiation round (1-3 seconds of disruption).
- The savings are marginal if the session was already on the SFU for a while.
- Most implementations just leave the two remaining participants on the SFU.

```mermaid
sequenceDiagram
    participant Signal as Signaling Server
    participant SFU as SFU
    participant A as Client A
    participant B as Client B

    Note over A,B: C left - only A and B remain on SFU
    Signal->>A: downgrade_to_p2p
    Signal->>B: downgrade_to_p2p

    A->>A: close connection to SFU
    B->>B: close connection to SFU

    A->>Signal: offer to B
    Signal->>B: offer from A
    B->>Signal: answer to A
    Signal->>A: answer from B

    Note over A,B: ICE + DTLS handshake (direct)
    A-->>B: RTP stream
    B-->>A: RTP stream
    Note over A,B: back to P2P - SFU deallocated
```

## Pros, Cons & Tradeoffs

**Pros:**

- **Zero media server cost for 1:1 calls**: the most common session type costs nothing on the media server side.
- **Lowest latency for small sessions**: P2P has no server hop. 50-150 ms is achievable versus 150-300 ms for SFU.
- **Automatic scaling**: the upgrade to SFU happens without user action when the group grows.
- **Same signaling plane**: both modes share one signaling system. No separate infrastructure for P2P sessions.

**Cons:**

- **Signaling complexity**: the signaling layer must handle two completely different connection models and the transition between them.
- **Upgrade disruption**: the renegotiation when upgrading from P2P to SFU takes **1-3 seconds** and can cause a brief media gap.
- **Bugs at the boundary**: the P2P-to-SFU transition is a common source of edge-case bugs:

  - Timing issues.
  - Race conditions.
  - Partial renegotiation failures.
- **No downgrade guarantee**: most implementations do not downgrade back to P2P when the group shrinks.

  - If two people are left in a room that was previously larger, they stay on the SFU.
- **Not useful if most sessions are large**: if sessions are predominantly groups of 5+, the P2P leg is rarely reached and the added complexity is not worth it.

**Suitable for:**

- **Consumer products where 1:1 calls dominate** - messaging apps, tutoring platforms, telemedicine where the majority of sessions benefit from zero media server cost.
- **Self-hosted or cost-sensitive deployments** where saving server egress on 1:1 calls meaningfully reduces infrastructure spend.
- **Open-source / community deployments** - Jitsi Meet and similar projects target exactly this profile.

**vs other topologies:**

- **[Mesh](../01-pure-p2p/01-mesh.td)**

  - Hybrid is essentially mesh for 1:1, but with a built-in upgrade path to SFU when the group grows.
  - Pure mesh has no such mechanism, so if the group grows beyond 2 you are stuck renegotiating everything manually.
  - For any product where group size can vary, hybrid is strictly better.
- **[SFU](./01-sfu.td)**

  - SFU always incurs media server cost, even for 1:1 calls where a direct connection would be cheaper.
  - Hybrid saves meaningful egress when 1:1 calls make up a large portion of traffic.
  - But if most sessions are 3+ participants, the added signaling complexity of hybrid is not worth the savings.
- **[MCU](./02-mcu.td)**

  - Not really relevant to the hybrid pattern.
  - Hybrid is about connection topology for interactive calls; MCU is about mixing for pipeline use cases like recording.
- **[Cascaded SFU](./03-cascaded-sfu.td)**

  - Hybrid optimizes for the small end of the spectrum (saving cost on 1:1).
  - Cascaded SFU optimizes for the large end (100+ participants, multiple regions).
  - For products spanning both, they coexist:

    - P2P for 1:1
    - single SFU for medium groups
    - cascaded SFU for large rooms
- **[MoQ](./05-moq.td)**

  - Different problem spaces entirely.
  - Hybrid is an optimization for interactive calls.
  - MoQ targets large-scale one-to-many broadcast.
