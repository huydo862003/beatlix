---
_label: "MoQ (Media over QUIC)"
_icon: icon.radio
---

**Media over QUIC (MoQ)** is an IETF protocol for live media delivery where intermediate relay nodes subscribe to a stream once and push it to their own downstream subscribers. It is designed for **one-to-many broadcast at massive scale** with low latency.

MoQ is **not a replacement for WebRTC**. It does not handle two-way calls. It targets the problem that [SFU](./01-sfu.td) cannot solve: delivering a live stream to thousands or millions of passive viewers with sub-second latency.

## Context

- [SFU](./01-sfu.td) maintains a **dedicated connection per subscriber** and pushes streams to each one. Egress scales as O(subscribers).
- For a live concert with 500,000 viewers at 3 Mbps each, that is **1.5 Tbps of egress from a single server**. This does not work.
- **CDN delivery** (HLS, DASH) handles broadcast scale by caching at edge servers, but adds **10-30 seconds of latency** because viewers must wait for buffered chunks.
- [Cascaded SFU](./03-cascaded-sfu.td) distributes load across nodes, but requires custom inter-node protocols and explicit session wiring.
- MoQ closes the gap: **relay fan-out like a CDN, latency approaching WebRTC**, with the relay model built into the protocol itself.

## Motivation & Idea

The core idea: **subscribe-once, fan-out-many**, built into the transport.

A **MoQ relay** is both a subscriber and a publisher:

- It subscribes to a track from its upstream source (publisher or parent relay).
- It immediately pushes received data to all its own downstream subscribers.
- It does **not buffer, decode, or re-encode** - data flows as soon as it is produced.

Relays chain into a **delivery tree**:

```
Streamer (publisher)
  -> Relay A  (North America)        <- publisher sends once here
      -> Relay B  (US East)
          -> Viewer 1
          -> Viewer 2
          -> ... 50,000 viewers
      -> Relay C  (US West)
          -> ... 50,000 viewers
  -> Relay D  (Europe)               <- publisher sends once here
      -> ... 400,000 viewers
```

The publisher sends **two streams** (one to Relay A, one to Relay D), not 500,000. Each relay handles its own fan-out. Adding 100,000 more viewers in Europe adds load to Relay D and its children - it does not touch the publisher or Relay A.

This is exactly how a CDN works for HLS/DASH. The difference is MoQ uses **push/subscribe** instead of pull-and-cache, so data flows immediately rather than after a full chunk is buffered.

### Why relays need structured data

For a relay to forward data without understanding the codec, the data needs **explicit structure** that tells the relay where it can safely cut, drop, or start forwarding. MoQ defines three levels:

- **Object**: the smallest unit. A single frame or packet, delivered over a QUIC stream or datagram.
- **Group**: a sequence of objects that is **independently decodable**. No object in a group may depend on objects from another group.
  - In video terms, a group roughly corresponds to a GOP (group of pictures between keyframes).
- **Track**: a time-ordered sequence of groups. The unit a subscriber requests by name.

The **group boundary** is the key:

- A relay can **drop an entire group** when overloaded, without breaking downstream decoding. No codec parsing needed.
- A **late joiner** starts at the next group boundary without waiting for a keyframe request to propagate back to the origin.
- Relays can **prioritize** by group priority. Under congestion, low-priority groups (B-frames, lower quality layers) are dropped first.

Without this structure, a relay would need to parse codec frames to know where it is safe to cut - defeating the purpose of a generic relay.

::: details Compared to cascaded SFU
Cascaded SFU achieves similar geographic distribution, but through custom inter-node protocols. Each SFU node must be explicitly wired into the session.

MoQ builds the relay model **into the transport protocol**. Any MoQ-compliant relay can participate without custom integration. The relay does not need to understand the session - it just subscribes to tracks and forwards objects.
:::

## Flows

### Publisher announce

The publisher starts by **announcing** a namespace to its directly connected relay. The announcement propagates down the relay tree so edge relays know what content is available for subscription.

```mermaid
sequenceDiagram
    participant Publisher as Publisher
    participant RelayA as Relay A (origin-facing)
    participant RelayB as Relay B (edge)

    Publisher->>RelayA: ANNOUNCE(namespace="concert/stream")
    RelayA->>RelayB: ANNOUNCE(namespace="concert/stream")
    Note over RelayB: now knows this namespace is available
```

No data flows yet. The announcement just registers that this namespace exists and can be subscribed to.

### Viewer subscribe

When a viewer wants to watch, it sends a **SUBSCRIBE** to its nearest relay. If that relay is not already subscribed upstream for this track, the subscription propagates up the relay tree until it reaches the publisher.

The key efficiency: if a second viewer subscribes to the same track on the same edge relay, **no new upstream subscription is needed**. The relay is already receiving the data.

```mermaid
sequenceDiagram
    participant Publisher as Publisher
    participant RelayA as Relay A (origin-facing)
    participant RelayB as Relay B (edge)
    participant Viewer1 as Viewer 1
    participant Viewer2 as Viewer 2

    Viewer1->>RelayB: SUBSCRIBE(track="concert/stream/video")
    Note over RelayB: not yet subscribed upstream - propagate
    RelayB->>RelayA: SUBSCRIBE(track="concert/stream/video")
    RelayA->>Publisher: SUBSCRIBE(track="concert/stream/video")

    Note over Publisher,RelayB: subscription established - data starts flowing
    Publisher-->>RelayA: OBJECT(group=1, seq=1, data=keyframe)
    RelayA-->>RelayB: OBJECT(group=1, seq=1, data=keyframe)
    RelayB-->>Viewer1: OBJECT(group=1, seq=1, data=keyframe)

    Viewer2->>RelayB: SUBSCRIBE(track="concert/stream/video")
    Note over RelayB: already subscribed upstream - no propagation needed

    Publisher-->>RelayA: OBJECT(group=1, seq=2, data=frame)
    RelayA-->>RelayB: OBJECT(group=1, seq=2, data=frame)
    RelayB-->>Viewer1: OBJECT(group=1, seq=2, data=frame)
    RelayB-->>Viewer2: OBJECT(group=1, seq=2, data=frame)
```

### Late join at group boundary

When a viewer joins mid-stream, it cannot start decoding from an arbitrary point - it needs a keyframe. MoQ handles this at the protocol level: the viewer subscribes with `start=next_group`, and the relay waits for the next independently decodable group before forwarding.

```mermaid
sequenceDiagram
    participant Publisher as Publisher
    participant Relay as Relay
    participant Late as Late Viewer

    Note over Publisher,Relay: group=5 is in progress
    Publisher-->>Relay: OBJECT(group=5, seq=3)
    Publisher-->>Relay: OBJECT(group=5, seq=4)

    Late->>Relay: SUBSCRIBE(track="...", start=next_group)
    Note over Relay,Late: wait for next group boundary

    Publisher-->>Relay: OBJECT(group=6, seq=1, data=keyframe)
    Relay-->>Late: OBJECT(group=6, seq=1, data=keyframe)
    Publisher-->>Relay: OBJECT(group=6, seq=2)
    Relay-->>Late: OBJECT(group=6, seq=2)
    Note over Relay,Late: Late viewer can decode cleanly from group=6
```

This eliminates the need for keyframe requests to propagate back to the publisher - a round-trip that adds latency in SFU-based systems.

### Unsubscribe propagation

When a viewer unsubscribes, the edge relay checks if any other downstream subscribers exist for that track. If not, it propagates the unsubscribe upstream. This continues up the tree until a relay that still has other subscribers absorbs the unsubscribe.

```mermaid
sequenceDiagram
    participant Publisher as Publisher
    participant RelayA as Relay A
    participant RelayB as Relay B
    participant Viewer as Viewer

    Viewer->>RelayB: UNSUBSCRIBE(track="concert/stream/video")
    Note over RelayB: no more downstream subscribers for this track
    RelayB->>RelayA: UNSUBSCRIBE(track="concert/stream/video")
    Note over RelayA: check if other relays still subscribed
    RelayA->>Publisher: UNSUBSCRIBE(track="concert/stream/video")
    Note over Publisher: stop producing if no subscribers remain
```

## Pros, Cons & Tradeoffs

**Pros:**

- **CDN-scale fan-out**: each relay serves its own downstream subscribers. The publisher's upstream bandwidth does not grow with viewer count.
- **Sub-second latency**: data is pushed as it is produced, not buffered into chunks. QUIC enables 0-RTT resumption and stream prioritization.
- **Network-aware placement**: relays deploy at network edges. Each viewer connects to their nearest relay, not a central server.
- **Generic relays**: relays do not need to understand the codec or the session. They operate on tracks, groups, and objects.
- **QUIC transport**: no head-of-line blocking between tracks, connection migration, 0-RTT reconnection.

**Cons:**

- **Not production-ready (as of 2026)**: the base spec (`draft-ietf-moq-transport`) is still an active IETF draft. Implementations exist but are not widely deployed for end-user products.
- **One-to-many only**: MoQ is pub/sub. It does not handle the signaling, ICE, or bidirectional flow that interactive calls require. It cannot replace WebRTC for group calls.
- **Immature ecosystem**: browser support, relay implementations, and tooling are early-stage.
- **Relay infrastructure to operate**: running a relay tree requires managing relay peering, routing, and failover - more complex than a fleet of SFUs.

**Suitable for:**

- Live streaming to large passive audiences (sports, concerts, news) - thousands to millions of viewers who watch but do not interact.
- Low-latency broadcast where HLS is too slow - second-screen sync, live betting, real-time commentary.
- CDN providers building the next generation of live delivery.

Not suitable for group calls, conferencing, or anything requiring bidirectional media.

**vs other topologies:**

- **[Mesh](../01-pure-p2p/01-mesh.td)**
  - Entirely different problem spaces, no overlap.
- **[SFU](./01-sfu.td)**
  - SFU connects to every subscriber directly with O(subscribers) egress and supports bidirectional media.
  - MoQ distributes fan-out across a relay tree where the origin only connects to a handful of relays, not to every viewer.
  - Use SFU for interactive group calls, MoQ for broadcast to passive audiences.
- **[MCU](./02-mcu.td)**
  - MCU produces a single mixed stream; MoQ relays individual tracks without mixing.
  - They are complementary rather than competing: an MCU output could feed a MoQ origin as an ingestion step.
- **[Cascaded SFU](./03-cascaded-sfu.td)**
  - Both solve fan-out scaling but at different layers.
  - Cascaded SFU uses custom inter-node wiring on top of WebRTC and requires explicit session management.
  - MoQ builds relay fan-out into the transport protocol itself, so any compliant relay can participate without custom integration.
  - Cascaded SFU works today with existing clients; MoQ is the cleaner architecture but needs ecosystem maturity.
- **[Hybrid](./04-hybrid-p2p-sfu.td)**
  - No overlap.
  - Hybrid optimizes interactive calls; MoQ serves passive audiences at scale.
