---
_label: "Peer-Assisted CDN"
_icon: icon.hand
---

A **peer-assisted CDN** combines a traditional CDN with P2P chunk exchange. Viewers who already have video segments re-upload them to nearby viewers over WebRTC data channels, reducing the CDN's egress load. The CDN remains the source of truth and fallback.

## Context

- A pure CDN (HLS/DASH) handles scale but all egress comes from the CDN's edge servers. At large scale, that egress cost is significant.
- Pure P2P ([gossip](./05-gossip/index.td), [tree](./02-tree.td)) eliminates server egress but cannot guarantee playback deadlines because peer availability is unpredictable.
- Peer-assisted CDN sits in between: peers share what they can, the CDN fills what they cannot.
- Peer5, Streamroot (now Lumen by Akamai), and PeerTube have used this approach.

## Motivation & Idea

The core idea: **let viewers seed chunks to each other, fall back to the CDN when peers cannot deliver in time**.

- Each viewer downloads video segments from the CDN edge server as normal.
- Once a viewer has a segment, it **re-uploads** it to nearby viewers over **WebRTC DataChannels** (SCTP over DTLS).
- An orchestrator assigns micro-chunks (200-500 ms of video) to peers based on their real-time uplink capacity and the playback deadline.
- Each viewer simultaneously downloads from **2-4 peers** and the CDN edge, assembling chunks by deadline.
- If a chunk does not arrive from a peer in time, the CDN delivers it directly.

The savings:

- In a well-connected audience, peers can offload **60-80% of CDN egress**.
- The CDN only delivers chunks that peers failed to deliver, plus the initial chunks to seed the mesh.
- Upload from each peer is **capped** to avoid saturating the viewer's upstream link.

## Flows

### Initial join - CDN only

A new viewer has no chunks to share. It downloads entirely from the CDN while the orchestrator finds nearby peers with available chunks.

```mermaid
sequenceDiagram
    participant CDN as CDN Edge
    participant Orch as Orchestrator
    participant New as New Viewer

    New->>Orch: join(streamId)
    Orch->>New: peer_list = [] (no peers yet)

    New->>CDN: request segment 1
    CDN-->>New: segment 1

    New->>CDN: request segment 2
    CDN-->>New: segment 2

    Note over New: now has segments to share with future peers
```

### Steady state - peers seed each other

Once the viewer has segments, the orchestrator connects it to nearby viewers. Chunks flow over WebRTC DataChannels. The CDN fills gaps.

```mermaid
sequenceDiagram
    participant CDN as CDN Edge
    participant Orch as Orchestrator
    participant V1 as Viewer 1
    participant V2 as Viewer 2
    participant V3 as Viewer 3

    Orch->>V3: peers = [V1, V2]

    V3->>V1: request segment 10 (WebRTC DataChannel)
    V1-->>V3: segment 10 (from peer)

    V3->>V2: request segment 11 (WebRTC DataChannel)
    Note over V2,V3: V2 does not have segment 11 yet

    V3->>CDN: request segment 11 (fallback)
    CDN-->>V3: segment 11

    Note over V3: segment 10 from peer, segment 11 from CDN
    Note over V3: player assembles both by playback deadline
```

### Peer departure - CDN absorbs

When a peer leaves, the orchestrator reassigns its chunk responsibilities to other peers or the CDN. No media gap because the CDN is always available as fallback.

```mermaid
sequenceDiagram
    participant CDN as CDN Edge
    participant Orch as Orchestrator
    participant V1 as Viewer 1 (departing)
    participant V3 as Viewer 3

    V1->>Orch: leave
    Orch->>V3: peer V1 removed, try V4 or fallback to CDN

    V3->>CDN: request segment 15 (was expecting from V1)
    CDN-->>V3: segment 15
    Note over V3: no media gap - CDN fills immediately
```

## Pros, Cons & Tradeoffs

**Pros:**

- **Reduces CDN egress 60-80%** in well-connected audiences. Significant cost savings at scale.
- **No media gaps**: the CDN is always available as fallback. Peers are a cost optimization, not a dependency.
- **Works with existing CDN infrastructure**: peers exchange chunks alongside the normal CDN delivery. No need to replace the CDN.
- **Scales with audience size**: more viewers means more peers seeding, which means higher CDN offload percentage.

**Cons:**

- **Still requires a CDN**: this is a cost optimization, not a replacement. The CDN must be provisioned for the worst case (all chunks from CDN if no peers are available).
- **WebRTC DataChannel overhead**: establishing peer connections, managing SCTP channels, and tracking chunk availability adds client complexity.
- **Upload cap required**: without capping each peer's upload contribution, the system degrades the very viewers it depends on for seeding.
- **Latency variance**: chunks from peers may arrive slower than from the CDN, depending on peer uplink quality. The orchestrator must manage playback deadlines carefully.
- **Privacy concerns**: viewer IP addresses are exposed to other viewers through WebRTC connections.

**Suitable for:**

- **Large live events** (sports, concerts, news) where CDN egress is a significant cost and the audience is large enough for peer seeding to work.
- **Cost-sensitive streaming** where reducing CDN bill matters more than minimizing complexity.
- **Non-interactive broadcast** where the audience watches but does not interact.

Not suitable for interactive calls, conferencing, or anything requiring bidirectional media.

**vs other topologies:**

- **[Gossip](./05-gossip/index.td)**

  - Peer-assisted CDN is essentially gossip chunk exchange with a CDN safety net.
  - Pure gossip has no fallback, so missed playback deadlines cause buffering. Peer-assisted CDN guarantees delivery via CDN.
- **[Tree overlay](./02-tree.td)**

  - Tree overlay pushes the full stream through peers. Peer-assisted CDN uses peers only as a supplement to CDN delivery.
  - Peer-assisted CDN is more practical because it does not depend on peer reliability for the primary path.
- **[Hybrid tree + gossip](./06-hybrid-tree-gossip.td)**

  - Both layer a repair mechanism on top of a primary path.
  - Hybrid tree+gossip is fully P2P (tree primary, gossip repair). Peer-assisted CDN uses CDN as primary, peers as supplement.
  - Peer-assisted CDN costs money (CDN) but guarantees delivery. Hybrid tree+gossip is free but cannot guarantee deadlines.
- **[MoQ](../02-server/05-moq.td)**

  - MoQ builds relay fan-out into the protocol with sub-second latency. Peer-assisted CDN bolts peer exchange onto existing CDN delivery.
  - MoQ is a protocol-level solution. Peer-assisted CDN is an operational optimization on top of HLS/DASH.
  - MoQ may eventually replace peer-assisted CDN by making CDN egress efficient enough that peer assistance is unnecessary.
