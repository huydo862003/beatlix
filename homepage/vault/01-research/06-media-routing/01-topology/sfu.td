---
_label: "SFU (Selective Forwarding Unit)"
_icon: icon.arrow_right
---

A **Selective Forwarding Unit (SFU)** is a server that sits in the media path and forwards RTP packets from each publisher to each subscriber, without decoding or re-encoding anything.

## Context

SFU is the dominant topology for real-time group calls. It emerged as the direct answer to the core failure of mesh:

- Clients cannot sustain O(n) upload streams to n participants.
- By introducing a server, the SFU collapses each client's upload to a single stream.
- The server handles all the fan-out.

The SFU is the **baseline** you compare everything else against:

- **MCU** trades server CPU for lower client download cost.
- **Cascaded SFU** trades operational complexity for geographic scale.
- **Hybrid** trades signaling complexity for cost savings on small sessions.

## How it works

Each participant opens a single WebRTC connection to the SFU instead of to every other peer:

- Each peer **uploads one stream** to the SFU.
- The SFU reads RTP headers to decide what to forward.
- The SFU **forwards copies** of each stream to all relevant subscribers.
- The SFU never touches the encoded payload.

Because the SFU never decodes, it adds minimal processing latency (under 5 ms). The main latency contribution is the network round-trip to the server.

::: details Why "selective" forwarding
The SFU does not blindly forward everything. It makes per-subscriber decisions:

- **Simulcast**: a publisher sends the same content at multiple bitrates (e.g., 1080p, 480p, 180p).

  - The SFU forwards the layer appropriate for each subscriber's available bandwidth.
  - Different subscribers can receive different quality levels from the same publisher simultaneously.
- **SVC (Scalable Video Coding)**: similar to simulcast but encoded in a single layered stream.

  - The SFU drops enhancement layers it does not need to forward for a given subscriber.
- **Silence suppression**: audio packets are dropped entirely during silence.

  - Discord notes that large voice channels have only a few concurrent speakers at any time.
  - Dropping silent audio dramatically reduces egress.
- **RTCP relay**: the SFU relays RTCP receiver reports from subscribers back to the publisher.

  - The publisher's encoder can then adjust its bitrate to match actual network conditions.
:::

## What the SFU does not do

- Does not decode or re-encode streams.
- Does not composite or mix streams into a single output.
- Does not decide the visual layout - each client renders the grid locally from the separate streams it receives.

This keeps server CPU low but means each client must decode **n - 1 incoming streams** simultaneously.

::: details How Discord does it
Discord runs a custom SFU originally written in C++, later migrated to Rust:

- Bridges browser (WebRTC DTLS/SRTP) and native clients (a different transport), translating between the two as it forwards packets.
- By June 2026, over 80% of Discord voice traffic runs on Cloudflare's edge network across 300+ cities.
- At peak: 2.6 million concurrent voice users, 220+ Gbps of egress traffic.
:::

::: details How Google Meet does it
- Uses an SFU as its primary path for all live calls.
- Does not decode or mix on the server during live sessions - each client renders the grid layout locally.
- Switches to MCU-style server-side mixing only for recordings and PSTN gateway connections, where a single composite stream is required downstream.
:::

## Pros

- **Single upload per client**: each peer uploads one stream regardless of session size.
- **Low server CPU**: forwarding RTP packets requires almost no compute per stream.
- **Per-subscriber adaptation**: simulcast and SVC let the SFU send different quality levels to different subscribers based on their conditions.
- **Layout flexibility**: each client renders the layout locally and can pin, spotlight, or hide any participant independently.
- **Low latency**: 150-300 ms end-to-end, dominated by network RTT.
- **Horizontal scaling**: SFU servers are stateless enough to scale out; large sessions can span a cluster.

## Cons

- **Client must decode n - 1 streams**: as session size grows, client CPU becomes the bottleneck.

  - At 20+ participants, only a subset (active speakers, visible tiles) should be subscribed.
- **Server egress scales as O(m × n)**: for m publishers and n subscribers, the SFU must send m streams to each of n subscribers.

  - Egress cost grows with session size.
- **No codec translation**: the SFU forwards packets as-is.

  - If a publisher sends VP8 and a subscriber only supports H.264, the SFU cannot bridge them. An MCU can.
- **Single server is a geographic bottleneck**: participants far from the server get higher latency.

  - Requires a cascaded deployment to fix.

## Suitable use cases

- **Group video calls (5-50 participants)**: the standard case. Each client can handle decoding a moderate number of streams.
- **Large voice channels**: silence suppression dramatically reduces actual forwarding load.

  - Discord scales to thousands of voice users per channel with this.
- **Sessions with heterogeneous network conditions**: simulcast makes the SFU the right choice when participants have wildly different bandwidth.

## Tradeoffs vs other topologies

- **[Mesh](./mesh.td)**:

  - SFU costs a media server; mesh costs nothing.
  - For 2 participants, mesh wins on latency and cost.
  - For 3+, SFU's single upload stream wins.
  - SFU enables simulcast adaptation that mesh cannot do.

- **[MCU](./mcu.td)**:

  - SFU has lower server CPU and lower latency (no encode cycle).
  - MCU reduces client download to one stream and handles codec translation.
  - SFU wins for live interactive calls.
  - MCU wins only where a single mixed output is required (recording, PSTN).

- **[Cascaded SFU](./cascaded-sfu.td)**:

  - A single SFU is simpler and cheaper for small-to-medium deployments.
  - Cascaded SFU removes the single-server ceiling and reduces geographic latency.
  - Start with a single SFU; migrate to cascaded when you hit the limits.

- **[Hybrid](./hybrid-p2p-sfu.td)**:

  - SFU always incurs server media cost, even for 1:1 calls.
  - Hybrid avoids that cost for small sessions by using P2P first.
  - If 1:1 calls are a significant portion of traffic, hybrid saves meaningful egress cost.
  - If most sessions are 3+, the complexity of hybrid is not worth it.

- **[MoQ](./moq.td)**:

  - SFU is for interactive group calls; MoQ targets one-to-many broadcast.
  - SFU egress scales as O(subscribers); MoQ relay egress scales as O(relay fan-out).
  - MoQ is not yet a viable alternative for two-way interactive sessions.
