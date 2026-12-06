---
_label: "Multi-Tree"
_icon: icon.tree
---

**Multi-tree** streaming splits the media stream across **multiple independent distribution trees**. Each tree carries a different slice of the data. A peer that is a leaf in one tree can be an internal node in another, so every peer contributes upload capacity.

## Context

- A single [tree overlay](./02-tree.td) has two problems: leaf peers contribute no upload, and losing an internal peer disconnects an entire subtree.
- Multi-tree addresses both by running several trees in parallel.
- The stream is split into **substreams** (e.g. using Multiple Description Coding or layered coding). Each substream flows through a different tree.
- SplitStream (2003) is the canonical academic example.

## Motivation & Idea

The core idea: **spread the relay burden across all peers by using multiple trees**.

- The source splits its stream into k substreams.
- k independent trees are constructed, each carrying one substream.
- A peer is an **internal node in exactly one tree** and a **leaf in the others**.

  - As an internal node, it relays that substream to its children.
  - As a leaf, it only receives.
- This guarantees every peer contributes upload for at least one substream, eliminating the freeloader problem.

If one tree breaks (a peer leaves), only the substream in that tree is interrupted. The other substreams continue flowing through their intact trees. With proper coding (MDC), the receiver can still decode at reduced quality from the remaining substreams while the broken tree repairs.

## Flows

### Stream splitting and tree construction

The source splits the stream into substreams. Each substream is rooted at the source and distributed through its own independent tree.

```mermaid
sequenceDiagram
    participant Source as Source
    participant P1 as Peer 1
    participant P2 as Peer 2
    participant P3 as Peer 3

    Note over Source,P3: Tree A (substream 1): Source -> P1 -> P2, P3 is leaf
    Note over Source,P3: Tree B (substream 2): Source -> P3 -> P1, P2 is leaf
    Note over Source,P3: Tree C (substream 3): Source -> P2 -> P3, P1 is leaf

    Source-->>P1: substream 1
    P1-->>P2: substream 1 (relayed)

    Source-->>P3: substream 2
    P3-->>P1: substream 2 (relayed)

    Source-->>P2: substream 3
    P2-->>P3: substream 3 (relayed)

    Note over P1,P3: every peer uploads in exactly one tree
```

### Partial failure and degraded playback

When an internal peer in one tree leaves, only that substream is interrupted. Other substreams continue through their intact trees.

```mermaid
sequenceDiagram
    participant Source as Source
    participant P1 as Peer 1 (departing)
    participant P2 as Peer 2
    participant P3 as Peer 3

    Note over P1: P1 leaves - Tree A breaks
    Note over P2: P2 loses substream 1 from Tree A
    Note over P2,P3: substreams 2 and 3 still flowing through Trees B and C

    Note over P2: decode at reduced quality from remaining substreams
    Note over P2: wait for Tree A repair to restore full quality
```

## Pros, Cons & Tradeoffs

**Pros:**

- **No freeloading**: every peer relays in at least one tree, so everyone contributes upload.
- **Partial failure resilience**: losing a peer only breaks one tree. With MDC, the receiver can still decode from the remaining substreams at reduced quality.
- **Even upload distribution**: the relay burden is spread across all peers rather than concentrated near the root.

**Cons:**

- **Complex tree management**: constructing and maintaining k independent trees with balanced internal/leaf placement is significantly harder than managing one tree.
- **Requires stream splitting**: the source must encode the stream in a way that supports independent substreams (MDC or SVC). Not all codecs support this natively.
- **Repair is per-tree**: each broken tree must be repaired independently, adding coordination overhead.
- **Higher overhead**: maintaining multiple trees means more control messages, more state per peer, and more bookkeeping.

**Suitable for:**

- **Research and academic streaming systems** where peer upload fairness and resilience are studied.
- **Scenarios with moderate churn** where single-tree fragility is a problem but full gossip overhead is too high.

Multi-tree is rarely used in production today. The complexity of managing multiple trees usually pushes systems toward gossip-based approaches or server-mediated topologies instead.

**vs other topologies:**

- **[Tree overlay](./02-tree.td)**

  - Multi-tree fixes single tree's freeloader problem and partial failure resilience.
  - But adds significant complexity in tree construction and maintenance.
- **[Gossip](./05-gossip/index.td)**

  - Gossip is simpler to implement and handles churn better since there is no fixed structure to break.
  - Multi-tree has lower latency and less data duplication, but is harder to manage.
- **[Mesh](./01-mesh.td)**

  - Mesh is simpler for small groups. Multi-tree is more bandwidth-efficient for large groups.
- **[SFU](../02-server/01-sfu.td)**

  - SFU eliminates all the peer relay complexity by moving it to the server.
  - Multi-tree avoids server cost but requires peers to relay reliably, which is hard on consumer connections.
