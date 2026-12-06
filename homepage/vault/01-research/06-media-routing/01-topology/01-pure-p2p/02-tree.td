---
_label: "Tree Overlay (Single Tree)"
_icon: icon.tree
---

A **tree overlay** organizes peers into a single distribution tree rooted at the media source. The source pushes the stream to its children, each child pushes to its own children, and so on until every peer has received the data.

## Context

- [Mesh](./01-mesh.td) requires each peer to upload to every other peer, which is O(n) uploads per client.
- A tree reduces this: each peer uploads to a **fixed number of children** (its fan-out), typically 2-4.
- This is essentially **application-layer multicast** - replicating what IP multicast does at the network layer, but built on top of unicast connections between peers.
- MoQ's [relay tree](../02-server/05-moq.td) is a managed, infrastructure-operated version of this same idea.

## Motivation & Idea

The core idea: **each peer relays the stream to a small number of children, not to everyone**.

- The source sends the stream to k children (fan-out = k).
- Each child receives the stream and immediately pushes it to its own k children.
- After log_k(n) hops, every peer in the tree has the stream.
- Each peer only uploads **once per child**, not once per participant. Upload cost is O(k) per peer regardless of session size.

The tradeoffs:

- **Fragility**: if an internal peer leaves or crashes, every peer in its subtree is disconnected until the tree repairs itself. Repair requires re-attaching orphaned peers to new parents, which takes time and causes a media gap.
- **Hop latency**: a peer at depth d in the tree experiences d x (hop RTT) of latency from the source. In mesh or SFU, every peer is one hop away. In a tree, deeper peers see proportionally more delay. This is fundamentally different from router hops on the internet - see the note below.
- **Freeloading leaves**: leaf peers consume bandwidth without uploading to anyone. In a tree with fan-out k, roughly (k-1)/k of all peers are leaves.

::: details What addresses these tradeoffs
- **Fragility** is addressed by [multi-tree](./03-multi-tree.td) (only one substream breaks), [hybrid tree+gossip](./06-hybrid-tree-gossip.td) (gossip repairs gaps), and [peer-assisted CDN](./07-peer-assisted-cdn.td) (CDN guarantees delivery).
- **Freeloading** is addressed by [multi-tree](./03-multi-tree.td) - every peer is an internal node in at least one tree.
- **Hop latency** has no clean P2P fix. Mitigations include:
  - **Wider fan-out** (larger k) reduces tree depth but increases per-peer upload. It is a knob, not a solution.
  - **Locality-aware tree construction** places geographically close peers together so each hop has low RTT. Reduces per-hop cost but not hop count.
  - **[Multi-parent / DAG overlay](./04-multi-parent-dag.td)** gives each peer multiple parents instead of one. The peer plays whichever parent delivers first, effectively reducing depth. Used in academic systems like Chainsaw and mTreebone, but rarely adopted in production because the coordination overhead (tracking multiple parents, deduplicating chunks, handling partial deliveries) outweighs the latency savings.
  - In practice, **production systems solve this by using a server** ([SFU](../02-server/01-sfu.td)) where every peer is exactly one hop away. This is ultimately why tree overlays lost to SFU for interactive media.
:::

::: details Why overlay hops are not like router hops
Media already traverses many router hops on the internet, so it seems like adding a few overlay hops should not matter much. But overlay hops and router hops are fundamentally different:

**Router hop** (~microseconds):
- Dedicated ASIC reads the IP header and forwards the packet in hardware. No OS, no application, no CPU.
- Many routers use **cut-through switching** - they start forwarding before the full packet has even arrived.
- The packet never leaves the data plane.

**Overlay hop** (~tens of milliseconds minimum):
- Packet arrives at the peer's NIC, travels through the **OS kernel network stack** (interrupt, socket buffer, context switch).
- Delivered to the **userspace application** (another context switch).
- Application reads the data, checks buffer maps, runs scheduling logic, decides who to forward to.
- Application writes data back to a socket (back through the kernel, another context switch).
- Out through the NIC to the next peer.

That is at minimum 4 context switches and a full application-layer processing round per hop. On consumer hardware with asymmetric upload (slow outbound), shared bandwidth (other apps), CPU contention (browser, OS), and GC pauses (if the app is JS/Java).

And the forwarding unit is different. Routers forward individual **IP packets** (~1500 bytes) mid-flight. Overlay peers forward **chunks** (200 ms to 1 second of video). The peer must receive the **entire chunk** before forwarding (store-and-forward), adding chunk-duration latency per hop.

Could you optimize overlay hops to be router-fast? You would need kernel-bypass networking (DPDK, io_uring), packet-granularity forwarding, and dedicated hardware with provisioned bandwidth. But at that point you have built an [SFU](../02-server/01-sfu.td) or a [MoQ relay](../02-server/05-moq.td) - a dedicated forwarding server. The P2P cost advantage disappears because you are running infrastructure.

The gap between overlay hops and router hops is structural, not an optimization problem. A consumer device running application code cannot forward like a hardware router.
:::

## Flows

### Tree construction

When a new peer joins, it contacts a **tracker** (or bootstrap node) that assigns it a position in the tree. The tracker knows the current tree structure and places the new peer as a child of an existing node with available capacity.

```mermaid
sequenceDiagram
    participant Tracker as Tracker
    participant Source as Source (root)
    participant P1 as Peer 1
    participant P2 as Peer 2
    participant P3 as Peer 3 (new)

    Note over Source,P2: existing tree: Source -> P1, Source -> P2

    P3->>Tracker: join(streamId)
    Tracker->>Tracker: find parent with capacity
    Tracker->>P3: parent = P1

    P3->>P1: connect
    P1->>P3: accept
    P1-->>P3: stream data (relayed from Source)
    Note over P1,P3: P3 is now a child of P1
```

### Stream delivery

Data flows down the tree from root to leaves. Each peer receives from one parent and pushes to its children. The same data traverses each edge exactly once.

```mermaid
sequenceDiagram
    participant Source as Source (root)
    participant P1 as Peer 1
    participant P2 as Peer 2
    participant P3 as Peer 3 (child of P1)
    participant P4 as Peer 4 (child of P1)

    Source-->>P1: chunk N
    Source-->>P2: chunk N

    P1-->>P3: chunk N (relayed)
    P1-->>P4: chunk N (relayed)

    Note over Source,P4: Source uploads 2x, P1 uploads 2x, P2 and P3 and P4 upload 0x
```

### Peer departure and tree repair

When an internal peer leaves, its children lose their source. The tracker must re-attach them to other nodes with available capacity. During repair, affected peers experience a media gap.

```mermaid
sequenceDiagram
    participant Tracker as Tracker
    participant Source as Source (root)
    participant P1 as Peer 1 (departing)
    participant P3 as Peer 3 (orphaned)
    participant P4 as Peer 4 (orphaned)
    participant P2 as Peer 2

    P1->>Tracker: leave
    Note over P3,P4: stream interrupted - no parent

    Tracker->>P3: new parent = P2
    Tracker->>P4: new parent = Source

    P3->>P2: connect
    P2-->>P3: stream data (resumed)

    P4->>Source: connect
    Source-->>P4: stream data (resumed)
    Note over P3,P4: gap duration depends on repair speed
```

## Pros, Cons & Tradeoffs

**Pros:**

- **Low upload per peer**: each peer uploads only to its k children, not to everyone.
- **Efficient bandwidth**: each chunk traverses each edge once. No duplication.
- **Predictable latency**: latency from source to any peer is proportional to its depth in the tree (log_k(n) hops).
- **Easy to optimize**: the tree structure can be optimized for latency, bandwidth, or geographic locality.

**Cons:**

- **Fragile**: an internal peer leaving disconnects its entire subtree until the tree repairs.
- **Leaf peers freeload**: peers at the leaves consume bandwidth without contributing any upload.
- **Uneven load**: peers near the root carry more relay burden than peers near the leaves.
- **Repair latency**: re-attaching orphaned subtrees takes time, causing media gaps.
- **Single path**: each peer has exactly one source of data. If that path is congested or slow, there is no alternative.
- **Hop latency accumulates with depth**: a peer at depth d in the tree experiences d x (hop RTT) of latency from the source. In mesh or SFU, every peer is one hop away. In a tree with fan-out 3 and 1000 peers, the deepest leaves are ~6 hops from the source.

**Suitable for:**

- **Stable peer populations** where churn is low and internal peers rarely leave mid-stream.
- **Latency-sensitive applications** where the predictable hop count matters.
- **Academic and research contexts** - tree overlays are well-studied but rarely used in production media streaming today due to fragility.

**vs other topologies:**

- **[Mesh](./01-mesh.td)**

  - Mesh has every peer connected to every other peer, so losing one peer does not disconnect anyone.
  - Tree is more bandwidth-efficient (O(k) upload vs O(n)) but far more fragile.
  - Mesh works for small groups; tree works for larger groups but needs churn protection.
- **[Gossip](./05-gossip/index.td)**

  - Gossip has no fixed structure, so it is resilient to peer departures but has higher latency and control overhead.
  - Tree has lower latency and no data duplication, but breaks when peers leave.
  - Hybrid approaches (tree + gossip) combine the strengths of both.
- **[Multi-tree](./03-multi-tree.td)**

  - Multi-tree distributes the relay burden more evenly and tolerates individual tree failures.
  - Single tree is simpler but more fragile.
- **[SFU](../02-server/01-sfu.td)**

  - SFU moves the relay burden to the server, eliminating peer fragility entirely.
  - Tree overlay avoids server cost but requires peers to relay, which is unreliable on consumer connections.
