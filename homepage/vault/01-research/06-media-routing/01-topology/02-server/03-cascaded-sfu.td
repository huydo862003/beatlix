---
_label: "Cascaded SFU (Distributed Nodes)"
_icon: icon.star
---

A **cascaded SFU** replaces the single media server with a **mesh of SFU nodes** that relay streams to each other. Each participant connects to their nearest node. Nodes forward streams between themselves so the room spans multiple servers without the client knowing.

## Context

- A single [SFU](./01-sfu.td) works well for small-to-medium sessions in one geographic region.
- It eventually hits a ceiling:

  - **Bandwidth egress**: one server has finite outbound bandwidth.
  - **Connection count**: too many concurrent WebRTC connections for one process.
  - **Geographic latency**: participants far from the server see 100-200 ms of avoidable round-trip time.
- Cascaded SFU solves all three by distributing the SFU across multiple nodes.
- It is the production answer to "how do you run SFU on small commodity servers, or across multiple regions."
- Discord's global voice infrastructure is a real-world example at the extreme end (300+ cities by 2026).

## Motivation & Idea

The core idea: **cap each node at a known limit and add more nodes**.

- Each SFU node handles its own local clients as a standard SFU.
- Nodes connect to each other and **relay streams** between themselves so every participant receives every other participant's media, regardless of which node they are connected to.
- From the client's perspective, nothing changes - it still opens **one WebRTC connection to one SFU** and receives all remote streams from it. The inter-node relay is an infrastructure concern, invisible to the client.

The main motivation is **geography**:

- Each participant connects to the **nearest regional node** (routed by DNS geolocation or anycast).
- Nodes peer with each other over a **dedicated cloud backbone**, not the public internet.
- Each stream crosses the inter-node link **once**, then fans out locally to that region's subscribers.

The result: participants get SFU-level latency to their nearest node. Cross-region streams add backbone RTT, but that is far better than routing all traffic through a single remote server.

## Flows

### Geographic routing and join

When a client joins, the signaling server assigns them to their nearest SFU node. The client connects to that node and publishes its tracks. The node then sets up inter-node relay subscriptions with peer nodes to bring in remote participants' streams.

```mermaid
sequenceDiagram
    participant Signal as Signaling Server
    participant NodeEU as SFU Node (EU)
    participant NodeUS as SFU Node (US)
    participant A as Client A (EU)
    participant B as Client B (US)

    Note over A,NodeEU: A joins - routed to nearest node
    A->>Signal: join(roomId)
    Signal->>A: sfu_address = NodeEU
    A->>NodeEU: connect + publish(a-video)
    A-->>NodeEU: RTP (a-video)

    Note over B,NodeUS: B joins - routed to nearest node
    B->>Signal: join(roomId)
    Signal->>B: sfu_address = NodeUS
    B->>NodeUS: connect + publish(b-video)
    B-->>NodeUS: RTP (b-video)
```

### Inter-node relay

After both nodes know about the session, they subscribe to each other's streams. Each node pulls remote streams once, then fans them out to its own local clients.

- NodeEU subscribes to b-video from NodeUS.
- NodeUS subscribes to a-video from NodeEU.
- Each stream crosses the inter-node link **once**, regardless of how many local subscribers exist.

```mermaid
sequenceDiagram
    participant NodeEU as SFU Node (EU)
    participant NodeUS as SFU Node (US)
    participant A as Client A (EU)
    participant B as Client B (US)

    Note over NodeEU,NodeUS: inter-node relay setup
    NodeEU->>NodeUS: subscribe(b-video)
    NodeUS->>NodeEU: subscribe(a-video)

    NodeUS-->>NodeEU: RTP (b-video, inter-node)
    NodeEU-->>NodeUS: RTP (a-video, inter-node)

    Note over NodeEU,A: local fan-out
    NodeEU-->>A: RTP (b-video, forwarded locally)
    NodeUS-->>B: RTP (a-video, forwarded locally)
```

If 50 clients in EU all subscribe to b-video, NodeEU still only receives it **once** from NodeUS and fans it out locally 50 times. The inter-node link carries each stream exactly once.

### Dominant speaker optimization

In large rooms, forwarding every stream to every node wastes bandwidth. Nodes use **audio level signals** to determine which participants are actively speaking, and only subscribe to the top N active streams from peer nodes.

- Each node broadcasts audio levels for its local clients.
- Peer nodes subscribe to streams from the dominant speakers only.
- When a speaker goes silent, peer nodes can unsubscribe to reclaim bandwidth.

```mermaid
sequenceDiagram
    participant NodeA as SFU Node A
    participant NodeB as SFU Node B
    participant NodeC as SFU Node C

    Note over NodeA,NodeC: 3 nodes, large room
    NodeA->>NodeB: audio_level(speaker=X, level=0.9)
    NodeA->>NodeC: audio_level(speaker=X, level=0.9)

    Note over NodeB: X is dominant - subscribe
    NodeB->>NodeA: subscribe(x-video)
    NodeA-->>NodeB: RTP (x-video)

    NodeA->>NodeB: audio_level(speaker=X, level=0.0)
    Note over NodeB: X went silent - unsubscribe
    NodeB->>NodeA: unsubscribe(x-video)
```

This is equivalent to what a single SFU does with selective forwarding, but applied at the inter-node level.

### Client leave

When a client disconnects from its local node, the node removes its published tracks. If no other local clients are publishing on that node, the node can unsubscribe from the inter-node relay.

```mermaid
sequenceDiagram
    participant NodeEU as SFU Node (EU)
    participant NodeUS as SFU Node (US)
    participant A as Client A (EU)

    A->>NodeEU: disconnect
    NodeEU->>NodeEU: remove a-video from published tracks
    NodeEU->>NodeUS: notify track removed(a-video)
    Note over NodeUS: stop forwarding a-video to local subscribers
```

## Pros, Cons & Tradeoffs

**Pros:**

- **Horizontal scaling**: cap each node at a known limit, add nodes as load grows. No single server is a bottleneck.
- **Geographic latency**: participants connect to their nearest node. Cross-region streams still traverse the backbone, but local streams stay local.
- **Commodity hardware**: small, cheap nodes are easier to provision and replace than a single large server.
- **Fault isolation**: a single node failure affects only its local clients. Peer nodes continue serving their participants.
- **Transparent to clients**: the client still opens one WebRTC connection to one SFU. The cascade is an infrastructure concern.

**Cons:**

- **Inter-node bandwidth cost**: every stream must cross at least one inter-node link. For n nodes, a stream from one node reaches (n - 1) nodes before fanning out locally.
- **Operational complexity**: node membership, stream routing tables, dominant speaker signals, and health checks must all be coordinated across the cluster.
- **Overkill for small deployments**: a single SFU is simpler and cheaper for sessions that fit within one server's capacity. The cascade only pays off when you actually hit the ceiling.
- **Slightly higher latency than a single nearby SFU**: inter-node forwarding adds no decode/encode step, only network RTT between nodes.

**Suitable for:**

- **Global products with users across regions** - the inter-node backbone keeps latency low regardless of location.
- **Large sessions (100+ participants)** - cascading distributes the egress load that bottlenecks a single SFU.
- **Cost-sensitive infrastructure** - small commodity nodes are cheaper than vertical scaling.
- **High-availability requirements** - node failures are isolated rather than catastrophic.

**vs other topologies:**

- **[Mesh](../01-pure-p2p/01-mesh.td)**

  - Mesh has zero server cost but collapses above ~4 participants.
  - Cascaded SFU scales to thousands with no client-side change at all.
- **[SFU](./01-sfu.td)**

  - A single SFU is simpler and cheaper when it fits within one server's capacity.
  - Cascaded SFU adds operational complexity (node coordination, routing tables, health checks) but removes the single-server ceiling.
  - The natural path is to start with a single SFU and migrate to cascaded when you hit bandwidth, connection, or geographic limits.
- **[MCU](./02-mcu.td)**

  - These solve different problems and are not really alternatives.
  - Cascaded SFU scales how streams are forwarded; MCU changes what happens to the streams (decode/mix/encode).
  - In practice they coexist: cascaded SFU handles the live call path, MCU-style mixing runs as a recording sidecar.
- **[Hybrid](./04-hybrid-p2p-sfu.td)**

  - Hybrid optimizes for the small end of the spectrum (saving server cost on 1:1 calls).
  - Cascaded SFU optimizes for the large end (100+ participants, multiple regions).
  - For products where sessions range from 1:1 to 100+, the two coexist naturally:

    - P2P for 1:1
    - single SFU for medium groups
    - cascaded SFU for large rooms
- **[MoQ](./05-moq.td)**

  - Cascaded SFU is the WebRTC-era answer to the same fan-out problem that MoQ addresses at the protocol level.
  - Cascaded SFU works today with existing WebRTC clients and battle-tested tooling.
  - MoQ is architecturally cleaner (relay fan-out is native to the transport) but still requires new client support and ecosystem maturity.
  - MoQ may eventually replace cascaded SFU for broadcast-scale scenarios, but not for interactive calls.
