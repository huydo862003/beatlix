---
_label: "Cascaded SFU (Distributed Nodes)"
_icon: icon.star
---

A **cascaded SFU** replaces the single media server with a **mesh of SFU nodes** that relay streams to each other. Each participant connects to their nearest node. Nodes forward streams between themselves so the room spans multiple servers without the client knowing.

## Context

A single SFU eventually hits a ceiling:

- **Bandwidth egress**: one server has finite outbound bandwidth.
- **Connection count**: too many concurrent WebRTC connections for one process.
- **Geographic latency**: participants far from the server see 100-200 ms of avoidable round-trip time.

The naive fix is a bigger server. The better fix is to **cap each node at a known limit and add more nodes**. Cascading is how you scale an SFU deployment horizontally without changing anything on the client side.

This is the production answer to "how do you run SFU on small commodity servers, or across multiple regions." Discord's global voice infrastructure is a real-world example at the extreme end.

## How it works

Each node handles two kinds of traffic:

- **Local clients**: participants directly connected to this node.
  - The node receives their streams and forwards them outward to peer nodes.
- **Remote streams**: streams arriving from peer nodes, representing participants connected elsewhere.
  - The node fans these out to its own local subscribers.

A client has **one WebRTC connection to one SFU node** and receives all remote participants' streams from it. The inter-node relay is completely invisible from the client side.

### Geographic routing

The main motivation for cascading in production is **geography**:

1. Each participant connects to the **nearest regional node**, routed by DNS geolocation or anycast.
2. Nodes peer with each other over a **dedicated cloud backbone**, not the public internet.
3. Each stream crosses the inter-node link **once**, then fans out locally to that region's subscribers.

Participants get SFU-level latency to their nearest node. The inter-node hop adds some latency, but over a **low-jitter backbone link** rather than consumer internet.

Discord's deployment on Cloudflare's edge (300+ cities by 2026) follows this model.

::: details Dominant speaker optimization
Forwarding every stream to every node is wasteful in large rooms. A common optimization:

- Each node tracks **audio levels** across all participants (via RTCP or a sidecar protocol).
- Nodes collectively compute which speakers are dominant.
- Each node only subscribes to the **top N active streams** from peer nodes rather than the full set.
- Local subscribers receive only what they need.

This is equivalent to what a single SFU does with selective forwarding, but applied at the inter-node level.
:::

## Pros

- **Horizontal scaling**: cap each node at a known limit, add nodes as load grows. No single server is a bottleneck.
- **Geographic latency**: participants connect to their nearest node.
  - Cross-region streams still traverse the backbone, but local streams stay local.
- **Commodity hardware**: small, cheap nodes are easier to provision and replace than a single large server.
- **Fault isolation**: a single node failure affects only its local clients. Peer nodes continue serving their participants.
- **Transparent to clients**: the client still opens one WebRTC connection to one SFU. The cascade is an infrastructure concern.

## Cons

- **Inter-node bandwidth cost**: every stream must cross at least one inter-node link.
  - For n nodes, a stream from one node reaches (n - 1) nodes before fanning out locally.
- **Operational complexity**: node membership, stream routing tables, dominant speaker signals, and health checks must all be coordinated across the cluster.
- **Overkill for small deployments**: a single SFU is simpler and cheaper for sessions that fit within one server's capacity.
  - The cascade only pays off when you actually hit the ceiling.
- **Slightly higher latency than a single nearby SFU**: inter-node forwarding adds no decode/encode step, only network RTT between nodes.

## Suitable use cases

- **Global products with users across regions**: the inter-node backbone keeps latency low for all participants regardless of location.
- **Large sessions (100+ participants)**: a single-server SFU bottlenecks; cascading distributes the egress load.
- **Cost-sensitive infrastructure**: small commodity nodes are cheaper than vertical scaling.
- **High-availability requirements**: node failures are isolated rather than catastrophic.

## Tradeoffs vs other topologies

- **[Mesh](./mesh.td)**:
  - Mesh has zero server cost but collapses above ~4 participants.
  - Cascaded SFU scales to thousands with no client change.
  - For any real group product, cascaded SFU (or single SFU) wins.

- **[SFU](./sfu.td)**:
  - Single SFU is **simpler and cheaper** for small-to-medium deployments.
  - Cascaded SFU adds **operational complexity** but removes the single-server ceiling and reduces geographic latency.
  - Start with a single SFU; migrate to cascaded when you hit the limits.

- **[MCU](./mcu.td)**:
  - Both use server infrastructure but solve different problems.
  - Cascaded SFU **scales forwarding**; MCU **changes what the server does** (decode/mix/encode).
  - They are not direct alternatives.
  - A session can use cascaded SFU for the live path and MCU-style mixing in a recording sidecar simultaneously.

- **[Hybrid](./hybrid-p2p-sfu.td)**:
  - Hybrid optimizes for sessions that are often **small (1:1)**.
  - Cascaded SFU optimizes for sessions that are **large or geographically distributed**.
  - For a product where sessions range from 1:1 to 100+, the two can coexist:
    - P2P for 1:1
    - Single SFU for medium groups
    - Cascaded SFU for large rooms

- **[MoQ](./moq.td)**:
  - Cascaded SFU is the **WebRTC-era answer** to the same problem MoQ solves at the protocol level.
  - MoQ builds relay fan-out into the transport itself; cascaded SFU achieves similar results with more operational overhead.
  - Cascaded SFU is **available today** and works with existing WebRTC clients.
  - MoQ is the **cleaner long-term architecture** but requires new client support and ecosystem maturity.
  - MoQ may eventually replace cascaded SFU for broadcast-scale scenarios, but not for interactive calls.
