---
_label: "Techniques"
_icon: icon.music
---

Gossip-based live streaming has three main design decisions: **how peers find each other** (neighbor selection), **how they learn what each other has** (buffer map exchange), and **how they decide what to request** (chunk scheduling). Each has well-known techniques with different tradeoffs.

## Neighbor Selection

A peer's neighbor list determines who it can exchange chunks with. The selection strategy affects delivery latency, bandwidth efficiency, and resilience to churn.

### Random selection

The simplest approach. The tracker assigns each peer a random set of neighbors from the participant pool.

- Simple to implement.
- Good resilience since the graph is randomly connected.
- Poor locality - a peer in Tokyo may end up exchanging chunks with a peer in London, adding unnecessary RTT per hop.

### Locality-aware selection

Bias neighbor selection toward peers that are **geographically or network-topologically close**. Peers in the same ISP or region are preferred.

- Reduces per-hop RTT, which lowers chunk delivery latency. This matters for live streaming where every millisecond of delay pushes the stream further behind real-time.
- Reduces inter-ISP traffic, which makes the protocol ISP-friendly.
- Risk of **local clustering**: if all neighbors are nearby and a network partition separates that region, the peer loses all its sources. Mitigated by keeping a few random long-range neighbors alongside the local ones.

### Bandwidth-aware selection

Prioritize peers with **higher upload capacity** as neighbors, so the peer receives chunks from sources that can deliver faster.

- High-bandwidth peers become popular, improving overall delivery speed.
- Risk of overloading popular peers. Must be combined with connection limits per peer.
- HEAP (Heterogeneity-Aware gossip Protocol) lets each peer dynamically adjust its contribution based on available bandwidth, so low-capacity peers (mobile, asymmetric connections) contribute proportionally without being excluded.

### Combined strategies

Production live streaming systems typically combine multiple strategies:

- **Primary**: locality-aware selection for low-RTT delivery.
- **Secondary**: bandwidth-aware weighting so high-capacity peers are preferred within the local set.
- **Safety**: a few random long-range neighbors to prevent mesh partitioning.

## Buffer Map Exchange

Each peer maintains a **buffer map** - a bitmap of which chunks it currently holds in its sliding window. Peers exchange these periodically so neighbors know what to request.

In live streaming, the buffer window is small (5-30 seconds of content) and moves forward continuously. Old chunks are evicted as new ones arrive.

### Full buffer map

The peer sends its entire buffer map to all neighbors every T seconds (typically 0.5-1s for live streaming).

- Simple and correct. Every neighbor knows exactly what the peer has.
- Bandwidth overhead scales with buffer size and neighbor count. For a 30-second buffer at 1-second chunk granularity, the map is only ~30 bits per neighbor, which is negligible. For finer granularity (200 ms chunks), it grows proportionally.

### Differential buffer map

The peer sends only the **changes** since the last exchange. Only newly received chunks are reported.

- Much less bandwidth per exchange.
- Requires both sides to maintain state about what was last sent. If a differential is lost (UDP packet drop), the maps go out of sync.
- Recovery: periodically send a full map (e.g. every 10th exchange) to resync.

### Bloom filter buffer map

The peer encodes its buffer map as a **Bloom filter** (compact probabilistic data structure) and sends that instead.

- Compact representation, much smaller than a full bitmap for large buffer windows.
- False positives are possible - a neighbor may think the peer has a chunk it does not, and skip requesting it from that peer. For live streaming this can cause a chunk to arrive late or not at all if no other neighbor has it.
- In practice, the false positive rate is tuned low enough (< 1%) that the occasional miss is acceptable.

## Chunk Scheduling

Once a peer knows what its neighbors have (via buffer maps), it must decide **which chunks to request from which neighbor**. For live streaming, the scheduling strategy is dominated by one constraint: **chunks must arrive before their playback deadline**.

### Deadline-first

Request chunks in **playback order**, prioritizing the chunk closest to its playback deadline.

- The most important scheduling rule for live streaming. Everything else is secondary.
- Ensures the player buffer stays full and minimizes stalling.
- If a chunk's deadline passes before it arrives, it is useless - skip it and move on.

### Deadline-first with availability weighting

Request deadline-urgent chunks first, but when multiple chunks have similar urgency, prefer the one available from **fewer neighbors**. This ensures chunks that are spreading slowly get requested before they become extinct in the local neighborhood.

- Used by CoolStreaming and PRIME.
- The availability weighting is a tiebreaker, not the primary criterion. Playback deadline always wins.

### Bandwidth-proportional request distribution

When multiple neighbors have the same chunk, the peer must choose **which neighbor to request it from**. For live streaming, the choice should factor in delivery speed:

- **Fastest first**: request from the neighbor with the lowest recent RTT. Gets the chunk to the player fastest.
- **Bandwidth-proportional**: distribute requests across neighbors proportional to their measured upload bandwidth. Avoids overloading fast peers while still using slow peers for some chunks.
- **Least loaded**: request from the neighbor currently serving the fewest requests. Balances load across the neighbor set.

### Sliding window management

For live streaming, the buffer window must be managed aggressively:

- **Evict old chunks**: chunks past the playback window are useless. Evict them immediately to free memory and keep buffer maps small.
- **Skip missed chunks**: if a chunk's deadline passes and it has not arrived, do not keep requesting it. Mark it as skipped and let the player handle the gap (concealment, freeze frame, etc.).
- **Pre-fetch within window**: request chunks slightly ahead of the current playback position to absorb jitter in delivery times. The pre-fetch window is typically 2-5 seconds ahead.
