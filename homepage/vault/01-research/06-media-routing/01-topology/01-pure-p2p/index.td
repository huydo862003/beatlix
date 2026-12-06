---
_label: "Pure P2P"
_icon: icon.folder
---

[[directory-index]]

Pure P2P topologies have **no server in the media path**. Streams flow directly between participants. The only server involved is the signaling server (or tracker), which facilitates connection setup but never touches the media.

The approaches differ in **how peers are connected to each other**:

- **[Mesh](./01-mesh.td)** - every peer connects to every other peer. Simplest, but O(n^2) connections.
- **[Tree overlay](./02-tree.td)** - peers form a distribution tree rooted at the source. Low latency, but fragile when internal peers leave.
- **[Multi-tree](./03-multi-tree.td)** - stream is split across multiple independent trees. Every peer relays in at least one tree, fixing the freeloader problem.
- **[Gossip](./05-gossip/index.td)** - no fixed structure. Peers randomly exchange chunks with neighbors. Highly resilient, but higher latency.
- **[Hybrid tree + gossip](./06-hybrid-tree-gossip.td)** - tree for fast delivery, gossip mesh for repair when the tree breaks.
- **[Multi-parent / DAG](./04-multi-parent-dag.td)** - each peer receives from multiple parents instead of one, forming a DAG rather than a tree. Resilient to parent failure but adds coordination overhead. Academic, rarely used in production.
- **[Peer-assisted CDN](./07-peer-assisted-cdn.td)** - peers seed chunks to each other over WebRTC DataChannels, with CDN as fallback. Not purely P2P (requires CDN), but the media path includes peer-to-peer exchange.
