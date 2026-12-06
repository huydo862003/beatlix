---
_label: "Real Systems"
_icon: icon.zap
---

Gossip-based P2P **live** streaming had its peak in the mid-2000s to early 2010s, when bandwidth was expensive and CDNs were not yet commoditized. Several systems reached large-scale production deployment.

## CoolStreaming (2004)

The first successful large-scale P2P live streaming system.

- **Overlay**: uses the **SCAMP** (Scalable Membership) gossip protocol for neighbor discovery. Each peer maintains a small random neighbor list, refreshed periodically through gossip.
- **Delivery**: pull-based. Peers exchange buffer maps and request missing chunks from neighbors.
- **Scheduling**: hybrid deadline + availability. Chunks near playback deadline are prioritized. Among equally urgent chunks, prefer the one with fewer available sources.
- **Scale**: demonstrated live streaming to tens of thousands of concurrent viewers.
- **Latency**: ~10-20 seconds of buffer delay from the live source, depending on network conditions.
- **Significance**: proved that gossip-based P2P live streaming was viable at scale. Most subsequent systems built on its design.

## PPLive / PPStream / SopCast (2005-2010)

Commercial Chinese P2P live streaming platforms that served millions of concurrent users.

- **Overlay**: mesh-based with gossip neighbor discovery. Peers connect to 20-50 neighbors.
- **Delivery**: pull-based. Peers exchange buffer maps and request chunks.
- **Scale**: PPLive reportedly reached **4 million concurrent users** during peak events (Chinese New Year Gala). PPStream and SopCast had similar scale.
- **Latency**: typically 15-60 seconds behind live. Users accepted this because the alternative (no stream at all) was worse.
- **Business model**: ad-supported live TV streaming. P2P reduced CDN costs to near zero.
- **Decline**: as CDN prices dropped and mobile shifted traffic to HTTP streaming (HLS/DASH), these platforms either shut down or migrated to hybrid CDN models. The P2P architecture struggled on mobile due to NAT traversal issues and battery drain.

## GridMedia (2006)

A push-pull hybrid gossip system from Tsinghua University, designed specifically to reduce live streaming latency compared to pure pull approaches.

- **Overlay**: each peer connects to a set of "partner" peers discovered through gossip.
- **Delivery**: **push-pull hybrid**. Partners push buffer map updates proactively (no waiting for the next polling round). Peers pull specific chunks they are missing immediately upon seeing the update.
- **Innovation**: the push-pull combination reduced latency compared to pure pull (CoolStreaming) by eliminating the polling interval delay. As soon as a partner has a new chunk, the peer knows about it and can request it.
- **Scheduling**: considers both playback deadline and partner bandwidth. Requests are distributed proportionally to each partner's measured upload speed.

## PRIME (2008)

Designed to minimize the two bottlenecks of live gossip streaming: **bandwidth bottleneck** (not enough upload capacity in the swarm) and **content bottleneck** (chunks not spreading fast enough to meet playback deadlines).

- **Overlay**: mesh-based with parent-child relationships. Each peer has multiple parents (like a [multi-parent DAG](../04-multi-parent-dag.td)) but uses gossip for chunk exchange.
- **Delivery**: push-pull hybrid. Parents push content reports (what they have). Children pull specific chunks.
- **Innovation**: explicitly models the tradeoff between using bandwidth for buffer map exchange (control overhead) versus chunk delivery (useful data). Every byte spent on a buffer map is a byte not spent on actual media. PRIME minimizes control overhead to maximize delivery bandwidth within the playback deadline window.
- **Scheduling**: bandwidth-aware. Each peer estimates its parents' available bandwidth and distributes requests proportionally so no single parent is overloaded.

## Common patterns across live streaming systems

Looking across these systems:

- **Pull-based or push-pull delivery won**: pure push causes too much duplication and wastes bandwidth that live streaming cannot afford. Every successful live system either uses pull or push-pull.
- **Buffer map exchange is the dominant overhead**: in all these systems, buffer map bandwidth is a significant fraction of total control traffic. Reducing it (differential maps, push-based notification) directly improves delivery speed within the playback deadline window.
- **Gossip neighbor lists are small**: typically 20-50 neighbors, not hundreds. Larger lists increase control overhead without proportional delivery improvement.
- **Latency was always the weakness**: all these systems had 10-60 seconds of delay from live. For contexts where this was acceptable (live TV rebroadcast), it worked. For interactive or near-real-time use cases, it was never competitive with server-mediated approaches.
- **CDN eventually replaced most of them**: as CDN prices dropped, the complexity and latency of P2P live streaming became hard to justify for most use cases.
