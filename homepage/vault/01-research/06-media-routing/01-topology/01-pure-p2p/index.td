---
_label: "Pure P2P"
_icon: icon.folder
---

[[directory-index]]

Pure P2P topologies have **no server in the media path**. Streams flow directly between participants. The only server involved is the signaling server (or tracker), which facilitates connection setup but never touches the media.

The approaches differ in **how peers are connected to each other**:

- **[Mesh](./mesh.td)** - every peer connects to every other peer. Simplest, but O(n^2) connections.
- **[Tree overlay](./tree.td)** - peers form a distribution tree rooted at the source. Low latency, but fragile when internal peers leave.
- **[Multi-tree](./multi-tree.td)** - stream is split across multiple independent trees. Every peer relays in at least one tree, fixing the freeloader problem.
- **[Gossip](./gossip.td)** - no fixed structure. Peers randomly exchange chunks with neighbors. Highly resilient, but higher latency.
- **[Hybrid tree + gossip](./hybrid-tree-gossip.td)** - tree for fast delivery, gossip mesh for repair when the tree breaks.
- **[Peer-assisted CDN](./peer-assisted-cdn.td)** - peers seed chunks to each other over WebRTC DataChannels, with CDN as fallback. Not purely P2P (requires CDN), but the media path includes peer-to-peer exchange.
