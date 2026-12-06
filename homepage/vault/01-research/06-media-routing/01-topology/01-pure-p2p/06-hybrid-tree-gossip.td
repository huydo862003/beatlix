---
_label: "Hybrid Tree + Gossip (TAG)"
_icon: icon.tree
---

**Hybrid tree + gossip** (sometimes called TAG - Tree-Assisted Gossip) maintains **two overlays simultaneously**: a tree for fast initial delivery, and a gossip mesh for repair and redundancy.

## Context

- [Tree overlays](./02-tree.td) deliver data with low latency but break when internal peers leave.
- [Gossip](./05-gossip/index.td) is resilient to peer departures but has higher latency due to the pull round-trip.
- The hybrid approach combines both: use the tree for the **fast path** and gossip for the **repair path**.
- This gets you tree-level latency in the common case, with gossip-level resilience when things break.

## Motivation & Idea

The core idea: **the tree delivers fast, the gossip mesh patches holes**.

- A distribution tree is constructed from the source, same as in a [tree overlay](./02-tree.td). Data is pushed down the tree with low latency.
- In parallel, every peer maintains a set of gossip neighbors (peers not in its tree path).
- When a chunk arrives via the tree, the peer plays it immediately.
- When a chunk **does not** arrive (parent left, network issue, congestion), the peer requests it from its gossip neighbors as a fallback.
- The gossip mesh also discovers tree failures faster than the tree's own repair mechanism, since peers notice missing chunks and can report the gap.

The result:

- **Normal operation**: data flows through the tree with minimal latency and no duplication.
- **Failure**: gossip kicks in to fill gaps while the tree repairs. The media gap is shorter or eliminated entirely.

## Flows

### Normal delivery via tree

In steady state, data flows down the tree. Gossip neighbors are maintained but not actively used for data delivery.

```mermaid
sequenceDiagram
    participant Source as Source
    participant P1 as Peer 1 (tree child of Source)
    participant P2 as Peer 2 (tree child of P1)
    participant P3 as Peer 3 (gossip neighbor of P2)

    Source-->>P1: chunk 10 (tree push)
    P1-->>P2: chunk 10 (tree push)

    Note over P2,P3: P3 is P2's gossip neighbor but not in this tree path
    Note over P2: chunk 10 arrived via tree - play immediately
```

### Tree failure - gossip repair

When P1 leaves, P2 stops receiving chunks from the tree. After a short timeout, P2 falls back to its gossip neighbors to request missing chunks.

```mermaid
sequenceDiagram
    participant Source as Source
    participant P1 as Peer 1 (departing)
    participant P2 as Peer 2 (orphaned)
    participant P3 as Peer 3 (gossip neighbor)
    participant P4 as Peer 4 (gossip neighbor)

    P1->>P1: disconnect
    Note over P2: timeout - chunk 11 not received from tree

    P2->>P3: do you have chunk 11?
    P3->>P2: yes
    P3-->>P2: chunk 11 (gossip repair)

    P2->>P4: do you have chunk 12?
    P4->>P2: yes
    P4-->>P2: chunk 12 (gossip repair)

    Note over P2: gossip fills the gap while tree repairs
    Note over P2: tree repair eventually assigns P2 a new parent
```

### Tree repair with gossip-assisted discovery

The gossip mesh can detect tree failures faster than the tree's own heartbeat mechanism. When a peer notices missing chunks, it can report the gap to the tracker, speeding up tree repair.

```mermaid
sequenceDiagram
    participant Tracker as Tracker
    participant P2 as Peer 2 (orphaned)
    participant P5 as Peer 5 (new tree parent)

    P2->>Tracker: tree parent P1 is gone, need new parent
    Tracker->>P2: new parent = P5

    P2->>P5: connect (tree)
    P5-->>P2: chunk 15 (tree push resumed)

    Note over P2: back to tree delivery, gossip fallback idle
```

## Pros, Cons & Tradeoffs

**Pros:**

- **Tree-level latency in the common case**: data arrives in one hop from the parent, same as a pure tree.
- **Gossip-level resilience on failure**: when the tree breaks, gossip fills gaps immediately rather than waiting for tree repair.
- **Shorter media gaps**: the gap between tree failure and gossip fallback is typically one chunk period, much shorter than full tree repair.
- **Self-healing**: the gossip mesh discovers failures quickly and can trigger tree repair faster than heartbeats alone.

**Cons:**

- **Double the overlay maintenance**: both a tree and a gossip mesh must be constructed and maintained. More state per peer, more control messages.
- **Complexity**: implementing two overlapping overlays with correct fallback logic is significantly harder than either one alone.
- **Gossip overhead even during normal operation**: peers must maintain gossip neighbors and exchange buffer maps even when the tree is working fine. This overhead is wasted bandwidth in the common case.

**Suitable for:**

- **Live streaming with moderate churn** where tree fragility is a problem but gossip latency alone is too high.
- **Systems that need both low latency and resilience** without paying for server infrastructure.

**vs other topologies:**

- **[Tree overlay](./02-tree.td)**

  - Same latency in the normal case, but much better resilience when peers leave.
  - The gossip layer is the insurance policy that makes tree overlays viable in practice.
- **[Gossip](./05-gossip/index.td)**

  - Lower latency than pure gossip in the normal case since the tree provides a fast primary path.
  - Falls back to gossip-level latency only during failures, which is an acceptable tradeoff.
- **[Multi-tree](./03-multi-tree.td)**

  - Multi-tree achieves partial failure resilience by splitting across trees. Hybrid tree+gossip achieves it by layering a repair mesh on top of a single tree.
  - Multi-tree is more complex to construct; hybrid is more complex to operate (two overlays).
- **[Peer-assisted CDN](./07-peer-assisted-cdn.td)**

  - Peer-assisted CDN replaces the gossip repair layer with a CDN fallback, which guarantees delivery but costs money.
  - Hybrid tree+gossip is fully P2P with no infrastructure cost.
