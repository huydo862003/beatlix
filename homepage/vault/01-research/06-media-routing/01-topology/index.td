---
_label: "Topology"
_icon: icon.folder
---

[[directory-index]]

**Topology** is the question of:

- **Who connects to whom**: e.g., does every peer connect directly to every other peer, or does each peer connect to a central server?
- **What happens to the media in between**: e.g., is it forwarded as-is, decoded and mixed, or dropped during silence?

These two questions are orthogonal axes. Moving work off the client (by routing through a server) **reduces client upload cost** but **introduces server CPU cost and processing latency**.

## Context

In a two-party call, the answer is trivial: a direct peer-to-peer connection. The moment a third participant joins, a decision is required. Each new participant needs to receive streams from every other participant - but how those streams get there, and through what intermediary, defines the topology.

**Real products rarely commit to a single topology**:

- Google Meet and Zoom use **SFU** for live calls and switch to **MCU-style mixing** for the recording pipeline.
- Zoom webinars put panelists on SFU and serve the audience via HLS generated from a server-side mixed feed.
- Discord runs **SFU** for all voice and video, with silence suppression at the node to avoid forwarding empty streams.
- Jitsi Meet uses **P2P** for 1:1 calls and upgrades to **SFU** when a third participant joins.

## The three tradeoff axes

The three dimensions pulled against each other are:

1. **Client upload** - how many streams each peer must encode and send:
   - **Mesh**: each client uploads n - 1 streams. Scales quadratically.
   - **SFU / MCU / others**: each client uploads one stream, always.

2. **Server CPU** - what the server does with the streams it receives:
   - **SFU**: forwards RTP packets untouched. Near-zero CPU per stream.
   - **MCU**: decodes every stream, composites them, re-encodes. CPU scales with participant count and resolution.
   - **Cascaded SFU / Hybrid / MoQ**: same forwarding model as SFU - no decode.

3. **Latency** - how much processing delay the server adds:
   - **No server (Mesh, P2P leg of Hybrid)**: lowest possible. 50-150 ms.
   - **SFU / Cascaded SFU**: forwarding adds under 5 ms. Total 150-300 ms, dominated by RTT.
   - **MCU**: decode-composite-encode adds 250-500 ms on top of RTT.

## Comparison

| | Mesh | SFU | MCU | Cascaded SFU | Hybrid | MoQ |
|---|---|---|---|---|---|---|
| **Client uploads** | n - 1 streams | 1 | 1 | 1 | 1 (or 0 for P2P) | 1 |
| **Server CPU** | none | low | high | low | low | low |
| **Added latency** | none | <5 ms | 250-500 ms | <5 ms | none / <5 ms | <5 ms |
| **Layout control** | client | client | server | client | client | n/a |
| **Scales to large groups** | no | medium | medium | yes | yes (SFU leg) | yes (broadcast) |
| **Infra required** | none | SFU | MCU | SFU cluster | SFU + signaling | relay network |

## When to use what

### [Pure P2P](./01-pure-p2p/index.td)

- **[Mesh](./01-pure-p2p/01-mesh.td)**: 1:1 calls, or small groups (up to ~4) on fast connections with no server budget.
- **[Tree overlay](./01-pure-p2p/02-tree.td)**: larger P2P groups where latency matters and churn is low. Fragile when internal peers leave.
- **[Multi-tree](./01-pure-p2p/03-multi-tree.td)**: fixes tree's freeloader problem by splitting the stream across multiple trees. More resilient but complex.
- **[Gossip](./01-pure-p2p/05-gossip/index.td)**: high-churn environments where resilience matters more than latency. BitTorrent-style chunk exchange.
- **[Hybrid tree + gossip](./01-pure-p2p/06-hybrid-tree-gossip.td)**: tree for fast delivery, gossip for repair. Best of both when complexity is acceptable.
- **[Multi-parent / DAG](./01-pure-p2p/04-multi-parent-dag.td)**: each peer receives from multiple parents. Resilient to parent failure but high coordination overhead. Academic.
- **[Peer-assisted CDN](./01-pure-p2p/07-peer-assisted-cdn.td)**: reduce CDN egress by having viewers seed chunks to each other. CDN is fallback. For large live events where cost matters.

### [Server-Mediated](./02-server/index.td)

- **[SFU](./02-server/01-sfu.td)**: the default for any real-time group call. Start here.
- **[MCU](./02-server/02-mcu.td)**: recording pipelines, PSTN/SIP interop, webinar broadcast outputs. Not for live interactive calls.
- **[Cascaded SFU](./02-server/03-cascaded-sfu.td)**: when a single SFU hits capacity or geographic limits. Scale by adding nodes.
- **[Hybrid P2P + SFU](./02-server/04-hybrid-p2p-sfu.td)**: when most sessions are 1:1 and server cost matters. Jitsi Meet pattern.
- **[MoQ](./02-server/05-moq.td)**: large-scale live broadcast (thousands+ viewers). Not for interactive calls. Not production-ready for general use as of 2026.
