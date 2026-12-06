---
_label: "SFU (Selective Forwarding Unit)"
_icon: icon.arrow_right
---

A **Selective Forwarding Unit (SFU)** is a server that sits in the media path and forwards RTP packets from each publisher to each subscriber, without decoding or re-encoding anything.

## Context

- [Mesh](../01-pure-p2p/01-mesh.td) requires each client to upload n - 1 streams, which breaks down beyond 4 participants.
- SFU solves this by introducing a server that **collapses each client's upload to a single stream** while handling all fan-out.
- SFU is the **dominant topology for real-time group calls** in production today.
- It is the baseline all other server-mediated topologies are compared against:
  - [MCU](./02-mcu.td) trades server CPU for lower client download cost.
  - [Cascaded SFU](./03-cascaded-sfu.td) trades operational complexity for geographic scale.
  - [Hybrid](./04-hybrid-p2p-sfu.td) trades signaling complexity for cost savings on small sessions.

## Motivation & Idea

The core insight: **the server should forward, not process**.

- Each client uploads **one stream** to the SFU, regardless of how many participants are in the session.
- The SFU reads RTP packet headers to decide **who gets what**, then forwards copies without touching the encoded payload.
- Because it never decodes, the SFU adds **under 5 ms** of processing latency. The dominant latency factor is network RTT to the server.

The word "selective" is key. The SFU makes per-subscriber forwarding decisions:

- **Simulcast**: a publisher sends the same content at multiple bitrates (e.g., 1080p, 480p, 180p). The SFU picks the layer that matches each subscriber's available bandwidth.
- **SVC (Scalable Video Coding)**: similar idea but encoded in a single layered stream. The SFU drops enhancement layers per subscriber.
- **Silence suppression**: drops audio packets during silence. In large voice channels, only a few speakers are active at any time.
- **RTCP relay**: forwards receiver reports back to the publisher so its encoder can adapt bitrate to actual network conditions.

What the SFU does **not** do:

- Does not decode or re-encode streams.
- Does not composite or mix streams into a single output.
- Does not decide the visual layout - each client renders separately from the individual streams it receives.

::: details How Discord does it
Discord runs a custom SFU originally written in C++, later migrated to Rust:

- Bridges browser (WebRTC DTLS/SRTP) and native clients (a different transport), translating between the two as it forwards packets.
- By June 2026, over 80% of Discord voice traffic runs on Cloudflare's edge network across 300+ cities.
- At peak: 2.6 million concurrent voice users, 220+ Gbps of egress traffic.
:::

::: details How Google Meet does it
- Uses an SFU as its primary path for all live calls.
- Does not decode or mix on the server during live sessions - each client renders the grid layout locally.
- Switches to MCU-style server-side mixing only for recordings and PSTN gateway connections.
:::

## Flows

### Connect and publish

A client joins the session by connecting to the SFU via WebRTC. After the connection is established, the client publishes its tracks (audio, video).

- The signaling server tells the client which SFU to connect to.
- The client opens **one WebRTC connection** to the SFU (not to other peers).
- Publishing and subscribing are separate operations on that same connection.

```mermaid
sequenceDiagram
    participant Signal as Signaling Server
    participant SFU as SFU
    participant A as Client A

    A->>Signal: join(roomId)
    Signal->>A: sfu_address, sessionToken
    A->>SFU: WebRTC offer
    SFU->>A: answer
    Note over A,SFU: ICE + DTLS handshake

    A->>SFU: publish(trackId: "a-video")
    A->>SFU: publish(trackId: "a-audio")
    A-->>SFU: RTP stream (a-video)
    A-->>SFU: RTP stream (a-audio)
```

### Subscribe and receive

When another participant joins and publishes, the first client can subscribe to their tracks. The SFU starts forwarding the publisher's RTP packets to the subscriber.

```mermaid
sequenceDiagram
    participant SFU as SFU
    participant A as Client A
    participant B as Client B

    Note over B,SFU: B has already connected and published
    B-->>SFU: RTP stream (b-video)

    A->>SFU: subscribe(trackId: "b-video")
    SFU-->>A: RTP stream (b-video, forwarded)

    B->>SFU: subscribe(trackId: "a-video")
    SFU-->>B: RTP stream (a-video, forwarded)
```

Each subscriber receives **separate streams** per remote participant. The client is responsible for rendering the layout (grid, spotlight, etc.) locally from those individual streams.

### What the SFU reads per packet

The SFU makes all forwarding decisions from **RTP headers and header extensions**. It never reads past the header into the encoded payload. The fields it uses:

- **SSRC** (Synchronization Source) - identifies which participant's stream this packet belongs to. The SFU uses this to look up which subscribers should receive it.
- **PT** (Payload Type) - identifies the codec (e.g. VP8, Opus). Used to distinguish audio from video and match simulcast layers.
- **Sequence Number** - packet ordering. The SFU tracks this per subscriber to detect loss and generate NACK requests.
- **Timestamp** - media timing. Used for jitter calculations and lip-sync between audio and video tracks.
- **Marker Bit** - signals frame boundaries (e.g. last packet of a video frame). The SFU uses this to know when a complete frame has been forwarded.

For simulcast and selective forwarding, the SFU also reads **header extensions**:

- **RID** (Restriction Identifier) - labels which simulcast layer this packet belongs to (e.g. "high", "mid", "low").
- **MID** (Media ID) - identifies which media section (from SDP) this packet belongs to, used with BUNDLE to demux multiple tracks over one transport.
- **Audio Level** (RFC 6464) - the sender's current audio level. This is what enables silence suppression - the SFU reads this value to decide whether to forward or drop.

### Why it needs no database

Everything the SFU needs lives in **process memory**. There is no persistent state to query:

- **Routing table** - a map of SSRC to subscriber list, built when clients connect and subscribe.
- **Simulcast state** - which layer each subscriber is currently receiving, updated on RTCP feedback. Just a per-subscriber enum.
- **Audio levels** - last reported level per SSRC. A single float.

The entire hot path is: read header, look up SSRC in the in-memory routing table, copy the packet to each subscriber's send buffer. This is why SFU CPU is so low - it is essentially a packet router, not an application server.

### Simulcast layer switching

A publisher sends the same content at multiple quality levels. The SFU independently selects which layer to forward to each subscriber based on that subscriber's network conditions.

- The publisher **always sends all layers** - it does not change encoding based on who is subscribing.
- The SFU switches layers per subscriber **without notifying the publisher**.
- Different subscribers can receive different layers simultaneously.

```mermaid
sequenceDiagram
    participant A as Client A (publisher)
    participant SFU as SFU
    participant B as Client B (good bandwidth)
    participant C as Client C (poor bandwidth)

    A-->>SFU: RTP (1080p layer)
    A-->>SFU: RTP (480p layer)
    A-->>SFU: RTP (180p layer)

    Note over SFU: select per subscriber
    SFU-->>B: RTP (1080p)
    SFU-->>C: RTP (180p)

    C->>SFU: RTCP REMB (bandwidth improved)
    Note over SFU,C: SFU upgrades C to 480p
    SFU-->>C: RTP (480p)
    Note over A,SFU: A still sends all three layers unchanged
```

### Unsubscribe

A client can stop receiving a specific track without leaving the session. The SFU stops forwarding that track to the client.

```mermaid
sequenceDiagram
    participant SFU as SFU
    participant A as Client A

    A->>SFU: unsubscribe(trackId: "b-video")
    Note over SFU,A: SFU stops forwarding b-video to A
    Note over SFU,A: A's other subscriptions continue unchanged
```

### Leave

When a client disconnects, the SFU removes its published tracks and stops forwarding them to all subscribers.

```mermaid
sequenceDiagram
    participant Signal as Signaling Server
    participant SFU as SFU
    participant A as Client A
    participant B as Client B

    B->>SFU: disconnect
    SFU->>SFU: remove B's published tracks
    Note over SFU,A: SFU stops forwarding b-video, b-audio to A
    Signal->>A: peer_left(B)
```

## Pros, Cons & Tradeoffs

**Pros:**

- **Single upload per client**: each peer uploads one stream regardless of session size.
- **Low server CPU**: forwarding RTP packets requires almost no compute per stream.
- **Per-subscriber adaptation**: simulcast and SVC let the SFU send different quality levels to different subscribers based on their conditions.
- **Layout flexibility**: each client renders the layout locally and can pin, spotlight, or hide any participant independently.
- **Low latency**: 150-300 ms end-to-end, dominated by network RTT.
- **Horizontal scaling**: SFU servers are stateless enough to scale out; large sessions can span a cluster.

**Cons:**

- **Client must decode n - 1 streams**: as session size grows, client CPU becomes the bottleneck.
  - At 20+ participants, only a subset (active speakers, visible tiles) should be subscribed.
- **Server egress scales as O(m x n)**: for m publishers and n subscribers, the SFU must send m streams to each of n subscribers.
  - Egress cost grows with session size.
- **No codec translation**: the SFU forwards packets as-is.
  - If a publisher sends VP8 and a subscriber only supports H.264, the SFU cannot bridge them. An MCU can.
- **Single server is a geographic bottleneck**: participants far from the server get higher latency.
  - Requires a cascaded deployment to fix.

**Suitable for:**

- **Group video calls (5-50 participants)**: each client can handle decoding a moderate number of streams.
- **Large voice channels**: silence suppression reduces forwarding load. Discord scales to thousands per channel this way.
- **Heterogeneous networks**: simulcast makes the SFU the right choice when participants have wildly different bandwidth.

**vs other topologies:**

- **[Mesh](../01-pure-p2p/01-mesh.td)**
  - Mesh is free but each client must upload n - 1 streams, which breaks at 3+ participants.
  - SFU collapses that to a single upload and enables per-subscriber simulcast, which mesh cannot do.
  - For 2 participants, mesh still wins on latency and cost since there is no server in the path.
- **[MCU](./02-mcu.td)**
  - SFU has lower server CPU and lower latency because it never decodes or re-encodes.
  - MCU wins only where a single mixed output is required (recording pipelines, PSTN gateways).
  - MCU can also do codec translation (e.g. VP8 to H.264), which SFU cannot since it forwards packets as-is.
- **[Cascaded SFU](./03-cascaded-sfu.td)**
  - A single SFU is simpler and cheaper for small-to-medium deployments.
  - When you hit the limits (bandwidth ceiling, geographic latency, connection count), cascade by adding nodes.
  - Start with one SFU and migrate to cascaded when you need it.
- **[Hybrid](./04-hybrid-p2p-sfu.td)**
  - SFU always incurs media server cost, even for 1:1 calls where a direct connection would be better.
  - Hybrid avoids that cost by using P2P for small sessions and upgrading to SFU when the group grows.
  - Worth it only if 1:1 calls are a significant portion of traffic, otherwise the signaling complexity is not justified.
- **[MoQ](./05-moq.td)**
  - SFU is for interactive group calls where everyone talks to everyone.
  - MoQ is for one-to-many broadcast at massive scale, using relay fan-out instead of per-subscriber connections.
  - Not yet viable for two-way interactive sessions.
