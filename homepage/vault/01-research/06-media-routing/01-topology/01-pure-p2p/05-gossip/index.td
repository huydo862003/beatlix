---
_label: "Gossip (Epidemic Mesh)"
_icon: icon.folder
---

[[directory-index]]

**Gossip** (also called epidemic or swarming) is a topology with no fixed structure. Peers randomly exchange data chunks with their neighbors. Like an infectious disease spreading through a population, data eventually reaches everyone.

## Context

- [Tree overlays](../02-tree.td) are efficient but fragile - one peer leaving can disconnect an entire subtree.
- Gossip eliminates this fragility by removing the fixed structure entirely.
- Each peer maintains a set of neighbors and exchanges chunks with them. If one neighbor leaves, the peer still has others.
- This is the approach used in BitTorrent-style systems. For media streaming, it trades some latency for high resilience.

## Motivation & Idea

The core idea: **no fixed structure, just peers telling each other what they have and requesting what they need**.

There are three communication styles:

- **Push**: a peer that has a new chunk randomly picks neighbors and sends it to them. Simple but causes duplication - multiple peers may push the same chunk to the same receiver.
- **Pull**: a peer periodically asks its neighbors "what do you have?" and requests chunks it is missing. Avoids duplication but adds a round-trip of latency per chunk.
- **Push-pull**: peers announce what they have (push the metadata), and receivers request what they need (pull the data). This is the most common approach in practice - it balances duplication against latency.

The key property: **there is no single point of failure**. Losing any peer only removes one source of chunks. Other neighbors still have the data. The mesh self-heals by peers discovering new neighbors through periodic gossip.

## Flows

### Joining the mesh

A new peer contacts a tracker or bootstrap node to get an initial neighbor list. It then starts exchanging chunk availability information with its neighbors.

```mermaid
sequenceDiagram
    participant Tracker as Tracker
    participant P1 as Peer 1
    participant P2 as Peer 2
    participant New as New Peer

    New->>Tracker: join(streamId)
    Tracker->>New: neighbor_list = [P1, P2]

    New->>P1: hello, I have chunks []
    P1->>New: I have chunks [1, 2, 3, 4, 5]
    New->>P1: request chunks [1, 2, 3]
    P1-->>New: chunk 1, chunk 2, chunk 3

    New->>P2: hello, I have chunks [1, 2, 3]
    P2->>New: I have chunks [3, 4, 5, 6]
    New->>P2: request chunks [4, 5, 6]
    P2-->>New: chunk 4, chunk 5, chunk 6
```

### Steady-state chunk exchange (push-pull)

Each peer periodically advertises its buffer map (which chunks it has) to its neighbors. Neighbors request chunks they are missing. Chunks spread through the mesh organically.

```mermaid
sequenceDiagram
    participant Source as Source
    participant P1 as Peer 1
    participant P2 as Peer 2
    participant P3 as Peer 3

    Source-->>P1: chunk 10 (new)
    Source-->>P3: chunk 10 (new)

    P1->>P2: buffer_map update: [... 10]
    P2->>P1: request chunk 10
    P1-->>P2: chunk 10

    P3->>P2: buffer_map update: [... 10]
    Note over P2,P3: P2 already has chunk 10 - no request needed
```

### Peer departure - self-healing

When a peer leaves, its neighbors notice (timeout or explicit leave). They discover new neighbors through the tracker or through their existing neighbors' neighbor lists. No subtree disconnection, no global repair.

```mermaid
sequenceDiagram
    participant P1 as Peer 1
    participant P2 as Peer 2 (departing)
    participant P3 as Peer 3
    participant Tracker as Tracker

    P2->>P2: disconnect

    P1->>P2: buffer_map update
    Note over P1: timeout - P2 is gone
    P1->>Tracker: need new neighbor
    Tracker->>P1: try P3

    P1->>P3: hello, I have chunks [...]
    P3->>P1: I have chunks [...]
    Note over P1,P3: mesh continues with one fewer peer
```

## Pros, Cons & Tradeoffs

**Pros:**

- **Highly resilient**: no single point of failure. Losing any peer only removes one chunk source. The mesh self-heals.
- **No freeloading by design**: every peer both downloads and uploads chunks, since the exchange is reciprocal.
- **Handles churn well**: peers joining and leaving do not cause cascading failures like in tree overlays.
- **Simple to implement**: no complex tree construction, just neighbor management and chunk scheduling.

**Cons:**

- **Higher latency**: the pull round-trip (ask what you have, request what I need, receive) adds delay compared to tree push. Chunks arrive in 2-3 exchange rounds rather than 1 hop.
- **Data duplication**: in push mode, the same chunk may be pushed to a peer that already has it, wasting bandwidth. Push-pull reduces but does not eliminate this.
- **Control overhead**: buffer map exchanges consume bandwidth. With many neighbors and frequent updates, this overhead can be significant.
- **Playback deadline pressure**: for live streaming, chunks must arrive before their playback deadline. Gossip's higher latency makes this harder to guarantee than tree-based delivery.

**Suitable for:**

- **High-churn environments** where peers join and leave frequently, making tree overlays impractical.
- **Large-scale live streaming** where resilience matters more than minimal latency (10-60 seconds of delay from live is acceptable).

**vs other topologies:**

- **[Tree overlay](../02-tree.td)**

  - Tree has lower latency (one hop from parent) and no data duplication.
  - Gossip is far more resilient to peer departures since there is no structure to break.
  - For live streaming with strict latency requirements, tree is better if churn is low.
- **[Multi-tree](../03-multi-tree.td)**

  - Multi-tree gets some of gossip's resilience (partial failure only breaks one substream) while keeping tree-level latency.
  - Gossip is simpler to implement but has higher latency and control overhead.
- **[Mesh](../01-mesh.td)**

  - WebRTC mesh connects every peer to every other peer with full streams. Gossip connects peers to a subset of neighbors and exchanges chunks.
  - Mesh is for interactive calls (everyone sees everyone). Gossip is for media distribution (everyone gets the same stream).
- **[SFU](../../02-server/01-sfu.td)**

  - SFU centralizes all forwarding on the server, eliminating the need for peer-to-peer chunk exchange.
  - Gossip avoids server cost but adds latency and complexity on the client side.
- **[Peer-assisted CDN](../07-peer-assisted-cdn.td)**

  - Peer-assisted CDN is essentially gossip with a CDN fallback. The CDN ensures playback deadlines are met even when peer exchange is slow.
