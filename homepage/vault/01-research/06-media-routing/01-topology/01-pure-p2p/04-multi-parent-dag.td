---
_label: "Multi-Parent / DAG Overlay"
_icon: icon.grid
---

A **multi-parent overlay** (also called a DAG overlay) gives each peer **multiple parents** instead of one. The peer receives chunks from whichever parent delivers first, reducing effective latency and surviving individual parent failures without disconnecting.

## Context

- In a single [tree overlay](./02-tree.td), each peer has exactly one parent. If that parent leaves or is slow, the peer loses its stream entirely until the tree repairs.
- A multi-parent overlay addresses this by connecting each peer to **k parents** (typically 2-4). The peer receives data from any of them.
- This forms a **directed acyclic graph (DAG)** rather than a tree - data can flow through multiple paths from the source to any peer.
- Academic systems like **Chainsaw**, **mTreebone**, and **DagStream** explored this approach.

## Motivation & Idea

The core idea: **give each peer multiple sources of data so no single failure or slow path is fatal**.

In a single tree:

- One parent means one path. If that path is slow, the peer sees high latency. If the parent leaves, the peer sees a media gap.

In a multi-parent DAG:

- Each peer maintains connections to **k parents**.
- When a chunk is produced at the source, it flows down multiple paths through the DAG.
- The peer receives the chunk from **whichever parent delivers it first** and ignores duplicates from other parents.
- If one parent leaves, the peer still has k-1 other parents delivering data. No gap, no repair needed.

The tradeoffs:

- **Chunk deduplication**: since multiple parents may deliver the same chunk, the peer must track what it has already received and discard duplicates. This adds memory and CPU overhead per chunk.
- **Coordination overhead**: the peer must manage multiple parent connections, request scheduling (which chunks to request from which parent), and handle partial deliveries when parents have different chunks available.
- **Bandwidth overhead**: receiving the same chunk from multiple parents wastes bandwidth unless the system uses a pull-based approach where the peer requests specific chunks from specific parents.

### Pull vs push in multi-parent systems

Multi-parent overlays typically use **pull-based** or **pull-hybrid** approaches rather than pure push:

- **Pure push** (all parents push everything) causes massive duplication. With k parents, each chunk arrives k times.
- **Pull-based** (Chainsaw approach): parents notify the peer what chunks they have. The peer explicitly requests each chunk from exactly one parent. No duplication, but adds a notification + request round-trip.
- **Push-pull hybrid** (mTreebone approach): a primary parent pushes data via a tree backbone. Secondary parents are only used for repair when the primary path fails. This gets tree-level latency in the common case with multi-parent resilience on failure.

## Flows

### Joining with multiple parents

When a new peer joins, the tracker assigns it k parents based on available capacity, geographic proximity, and existing DAG structure.

```mermaid
sequenceDiagram
    participant Tracker as Tracker
    participant P1 as Parent 1
    participant P2 as Parent 2
    participant P3 as Parent 3
    participant New as New Peer

    New->>Tracker: join(streamId)
    Tracker->>New: parents = [P1, P2, P3]

    New->>P1: connect
    New->>P2: connect
    New->>P3: connect

    Note over New: now receiving chunk notifications from 3 parents
```

### Chunk delivery (pull-based)

Each parent notifies the peer about chunks it has. The peer requests each chunk from exactly one parent, avoiding duplication.

```mermaid
sequenceDiagram
    participant P1 as Parent 1
    participant P2 as Parent 2
    participant P3 as Parent 3
    participant Peer as Peer

    P1->>Peer: I have chunk 10
    P2->>Peer: I have chunk 10
    P3->>Peer: I have chunk 10, 11

    Peer->>P1: request chunk 10
    Peer->>P3: request chunk 11
    P1-->>Peer: chunk 10
    P3-->>Peer: chunk 11

    Note over Peer: chunk 10 requested from P1 only, no duplication
    Note over Peer: chunk 11 only available from P3
```

### Parent failure - seamless fallback

When one parent leaves, the peer continues receiving from its remaining parents. No tree repair, no media gap.

```mermaid
sequenceDiagram
    participant P1 as Parent 1 (departing)
    participant P2 as Parent 2
    participant P3 as Parent 3
    participant Peer as Peer
    participant Tracker as Tracker

    P1->>P1: disconnect
    Note over Peer: timeout on P1

    P2->>Peer: I have chunk 15
    Peer->>P2: request chunk 15
    P2-->>Peer: chunk 15
    Note over Peer: still receiving from P2 and P3, no gap

    Peer->>Tracker: lost parent P1, need replacement
    Tracker->>Peer: new parent = P4
    Peer->>Peer: connect to P4
    Note over Peer: back to k parents
```

### Push-pull hybrid (mTreebone approach)

A primary tree backbone pushes data with low latency. Secondary parents are only activated when the primary path fails.

```mermaid
sequenceDiagram
    participant Source as Source
    participant Primary as Primary Parent (tree)
    participant Backup1 as Backup Parent 1
    participant Backup2 as Backup Parent 2
    participant Peer as Peer

    Source-->>Primary: chunk 20 (tree push)
    Primary-->>Peer: chunk 20 (tree push, low latency)
    Note over Peer: chunk 20 arrived via tree, play immediately

    Primary->>Primary: disconnect
    Note over Peer: timeout on chunk 21 from tree

    Peer->>Backup1: do you have chunk 21?
    Backup1->>Peer: yes
    Backup1-->>Peer: chunk 21 (pull repair)
    Note over Peer: backups fill the gap while tree repairs
```

## Pros, Cons & Tradeoffs

**Pros:**

- **Resilient to parent failure**: losing one parent out of k does not interrupt the stream. The peer continues receiving from k-1 others.
- **Lower effective latency than deep trees**: the peer gets data from whichever parent delivers first. If one path is slow, another may be faster.
- **No subtree disconnection**: unlike single-tree, a peer leaving does not cascade-disconnect an entire subtree.
- **Graceful degradation**: as parents leave, quality degrades gradually rather than failing suddenly.

**Cons:**

- **Chunk deduplication overhead**: the peer must track received chunks and discard duplicates. Adds per-chunk CPU and memory cost.
- **Coordination complexity**: managing k parent connections, request scheduling, and partial availability is significantly harder than receiving from one parent.
- **Pull round-trip**: pull-based approaches add a notification + request round-trip per chunk, increasing latency compared to pure tree push.
- **Higher connection count per peer**: each peer maintains k parent connections plus connections to its own children. More state, more keepalives, more NAT traversal.
- **Rarely used in production**: the coordination overhead typically outweighs the benefits. Production systems solve the same problems more simply with [SFU](../02-server/01-sfu.td) (server handles all forwarding) or [hybrid tree+gossip](./06-hybrid-tree-gossip.td) (gossip repairs tree failures).

**Suitable for:**

- **Research and academic contexts** exploring resilient P2P streaming.
- **High-churn environments** where single-tree fragility is unacceptable but server infrastructure is not available.
- **Systems where latency variance matters** and receiving from the fastest parent provides meaningful improvement.

In practice, multi-parent DAG has been superseded by simpler approaches. [Gossip](./05-gossip/index.td) achieves similar resilience with less coordination. [Hybrid tree+gossip](./06-hybrid-tree-gossip.td) achieves similar failure recovery with a simpler model. [SFU](../02-server/01-sfu.td) eliminates the problem entirely by moving forwarding to the server.

**vs other topologies:**

- **[Tree overlay](./02-tree.td)**

  - Multi-parent fixes single tree's main weakness: one parent leaving kills the stream.
  - Single tree is simpler to implement and has lower per-chunk overhead (no deduplication, no request scheduling).
  - Multi-parent adds complexity that is hard to justify when gossip or SFU solves the same problems more cleanly.
- **[Multi-tree](./03-multi-tree.td)**

  - Multi-tree splits the stream across independent trees. Multi-parent gives each peer multiple parents within a single stream.
  - Multi-tree solves freeloading (every peer relays in one tree). Multi-parent solves fragility (k parents instead of one).
  - Both add complexity; production systems typically use neither.
- **[Gossip](./05-gossip/index.td)**

  - Gossip achieves similar resilience (no single point of failure) with a simpler model (no parent hierarchy, just neighbors exchanging chunks).
  - Multi-parent DAG has potentially lower latency (structured paths from source) but higher coordination cost.
- **[Hybrid tree + gossip](./06-hybrid-tree-gossip.td)**

  - Hybrid tree+gossip achieves the same goal (tree speed + failure resilience) with a cleaner separation of concerns: tree for the fast path, gossip for repair.
  - Multi-parent DAG merges both roles into one overlay, which is harder to reason about and debug.
- **[SFU](../02-server/01-sfu.td)**

  - SFU gives every peer exactly one parent (the server) with guaranteed availability and one-hop latency.
  - Multi-parent DAG is the P2P attempt at the same reliability guarantee, but cannot match it because peers are unreliable by nature.
