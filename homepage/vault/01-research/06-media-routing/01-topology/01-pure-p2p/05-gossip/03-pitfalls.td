---
_label: "Common Pitfalls"
_icon: icon.flag
---

Gossip-based streaming has well-known failure modes. Most of these were discovered through production deployments in the mid-2000s and directly contributed to the decline of pure P2P streaming in favor of CDN and server-mediated approaches.

## Free-riding

**The problem**: peers that download chunks but refuse to upload. They consume delivery capacity without contributing any. In a system that depends on peer upload for delivery, free-riders degrade quality for everyone.

**Why it happens**:

- Users intentionally cap their upload to save bandwidth.
- Firewalled or NATted peers cannot accept incoming connections, so they can only pull, never serve.
- Asymmetric connections (most consumer broadband) have far more download than upload capacity.

**Mitigations**:

- **Tit-for-tat** (BitTorrent): only upload to peers that upload to you. Effective for file sharing but harsh for live streaming where every chunk has a playback deadline - punishing a slow uploader means they miss playback.
- **Reputation systems**: track each peer's contribution ratio over time. Low-reputation peers get deprioritized for chunk requests. Adds bookkeeping and can be gamed (Sybil attacks).
- **BAR gossip**: a protocol designed for environments with both Byzantine (malicious) and rational (selfish) peers. Uses verifiable data exchange to prevent cheating. Significantly more complex than naive gossip.

## Stale buffer maps

**The problem**: a peer's buffer map says it has chunk N, but by the time the neighbor requests it, the peer has already evicted chunk N from its buffer. The request fails, the neighbor must find another source, and the playback deadline may be missed.

**Why it happens**:

- Buffer maps are exchanged periodically (e.g. every 500 ms). Between exchanges, the peer continues receiving and evicting chunks.
- In live streaming, the buffer window moves forward continuously. Old chunks are evicted to make room for new ones.
- High churn makes the problem worse because buffer maps from departed peers linger until timeout.

**Mitigations**:

- **Shorter exchange intervals**: reduces staleness but increases control overhead bandwidth.
- **Request-time verification**: when requesting a chunk, the peer can include a "do you still have this?" check. Adds a round-trip but avoids wasted transfers.
- **Overprovision the buffer window**: keep chunks longer than strictly necessary so they are still available when neighbors request them.

## Playback deadline misses

**The problem**: chunks must arrive before their playback time. If gossip delivery is too slow, the player either stalls (buffering) or skips (quality degradation). Unlike CDN where a server can always deliver on demand, gossip delivery depends on neighbors having the chunk and being willing to send it in time.

**Why it happens**:

- Pull-based gossip adds at least one round-trip (buffer map exchange + request + delivery) per chunk. Under load, this can exceed the chunk duration.
- If the chunk is rare (few neighbors have it), the peer may need multiple request attempts before finding a source.
- Network congestion between peers is unpredictable and uncontrollable (unlike CDN edge servers on provisioned links).

**Mitigations**:

- **Deadline-first scheduling**: always request the chunk closest to its playback deadline first. This is the most important scheduling rule for live streaming gossip.
- **CDN fallback** (the [peer-assisted CDN](../07-peer-assisted-cdn.td) approach): if a chunk does not arrive from peers by a safety margin before its deadline, request it from a CDN edge. Guarantees delivery but requires CDN infrastructure.
- **Aggressive pre-fetching**: request chunks well before their deadline. Requires larger buffers and more bandwidth but provides margin for gossip's variable delivery time.

## Chunk duplication

**The problem**: in push-based or naive push-pull systems, the same chunk can be delivered to a peer multiple times from different neighbors. Each duplicate wastes bandwidth that could have been used for a different chunk.

**Why it happens**:

- In push mode, multiple neighbors independently decide to push the same chunk to the same peer.
- In push-pull, a peer may request a chunk from one neighbor, and another neighbor pushes it unsolicited before the request completes.

**Mitigations**:

- **Pure pull**: never push data, only push metadata (buffer maps). Peers explicitly request each chunk from exactly one neighbor. Eliminates duplication entirely but adds the pull round-trip latency.
- **Push-pull with suppression**: when a peer receives a chunk, it immediately notifies all neighbors to cancel any pending push of that chunk. Reduces but does not eliminate duplication.
- **Network coding**: instead of sending raw chunks, peers send **linear combinations** of chunks. Any k independent combinations are sufficient to reconstruct the original k chunks. Duplicates are impossible because every coded chunk is useful regardless of what the peer already has. Adds computational overhead for encoding/decoding.

## Mesh partitioning

**The problem**: the gossip mesh can split into disconnected components if too many peers leave simultaneously or if neighbor selection creates clusters with weak inter-cluster links. Peers in a disconnected component stop receiving new chunks entirely.

**Why it happens**:

- Locality-aware neighbor selection can create tightly clustered local groups with few links between them. If the cross-cluster links leave, the mesh partitions.
- Flash crowds (many peers joining simultaneously) can overwhelm the tracker, leading to incomplete neighbor assignments.
- NAT/firewall issues can prevent certain peers from connecting to each other, creating invisible partitions.

**Mitigations**:

- **Random long-range neighbors**: always keep a few random neighbors alongside locality-biased ones. These random links act as bridges between clusters.
- **Gossip-based membership** (SCAMP, HyParView): protocols that actively maintain a well-connected random graph by periodically shuffling neighbor lists. Each peer periodically proposes a random subset of its neighbors to another peer, keeping the graph mixed.
- **Partition detection**: monitor chunk delivery rate. A sudden drop in new chunks (while buffer maps show neighbors are also not receiving) indicates a partition. The peer can re-contact the tracker for new neighbors.

## NAT traversal at scale

**The problem**: peers behind symmetric NATs cannot accept incoming connections. In a gossip mesh, these peers can only pull from peers they initiated connections to. They cannot be reached by other peers who want to push or respond to them.

**Why it happens**:

- Consumer networks are predominantly behind NAT. Symmetric NATs are common on mobile and corporate networks.
- WebRTC's ICE/STUN/TURN solves this for 1:1 connections, but running ICE for 20-50 gossip neighbors per peer is expensive in both time and TURN server bandwidth.

**Mitigations**:

- **TURN relay**: route traffic through TURN servers for NATted peers. Works but adds latency and server cost, undermining the P2P cost savings.
- **Supernode architecture**: designate publicly reachable peers as "supernodes" that relay traffic for NATted peers. Used in early Skype. Relies on the availability and goodwill of supernode operators.
- **Accept the limitation**: in practice, many gossip streaming systems simply exclude heavily NATted peers from active participation. They become pure consumers via CDN fallback, reducing the effective P2P ratio.
