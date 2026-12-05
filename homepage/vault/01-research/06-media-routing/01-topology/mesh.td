---
_label: "Mesh (Full P2P)"
_icon: icon.megaphone
---

**Mesh** is a topology where every participant opens a direct peer-to-peer connection to every other participant. There is no server in the media path - streams flow directly between devices.

## Context

Mesh is the baseline topology:

- Requires **no media server** - infra cost is signaling only.
- The natural starting point and cheapest option for small sessions.
- Every other topology in this folder exists because mesh breaks down at scale.

Understanding mesh matters not just as a viable option for tiny sessions, but as the reference point for understanding *what problem* each other approach is solving.

## How it works

Each peer encodes its stream once and sends a separate copy to every other peer.

With n participants:
- Each peer maintains **n - 1 outgoing connections** and **n - 1 incoming connections**.
- Total connections across the session: **n(n - 1) / 2**.
- Upload bandwidth per peer: **(n - 1) × stream bitrate**.

Each connection is a full WebRTC peer connection with its own:
- ICE negotiation and connectivity checks
- DTLS handshake
- SRTP session and congestion control loop

::: details Bandwidth example
Assume each stream is 500 Kbps video + 64 Kbps audio = ~564 Kbps.

| Participants | Upload per peer | Total connections |
|---|---|---|
| 2 | 564 Kbps | 1 |
| 4 | 1.69 Mbps | 6 |
| 6 | 2.82 Mbps | 15 |
| 10 | 5.08 Mbps | 45 |
| 20 | 10.7 Mbps | 190 |

Upload cost scales linearly per peer, but total network load scales quadratically with the group.
:::

## Pros

- **Zero server media cost**: no SFU or MCU to run. Infra cost is signaling only.
- **Lowest latency**: media travels directly between peers with no server hop.
- **No single point of failure**: the session survives a server outage since there is no media server to lose.
- **Privacy**: media never touches a server. For E2EE this is the cleanest model.

## Cons

- **Upload cost grows with group size**: each additional participant adds one more upload stream per existing peer.
- **Connection overhead**: O(n²) ICE, DTLS, and RTCP sessions all running on the client device.
  - Mobile and older hardware hit CPU limits before bandwidth does.
- **No simulcast adaptation per viewer**: a peer sends the same stream to all others.
  - Cannot send low-resolution to a poor connection and high-resolution to another simultaneously.
  - Bitrate adaptation is global across all receivers.
- **No server-side moderation or recording**: with no server in the path, there is no place to intercept or mute streams without client cooperation.

## Suitable use cases

- **1:1 calls**: a single direct connection is strictly better than routing through a server.
- **Small private groups (3-4 people)**:
  - Works if all participants are on desktop with reliable upload.
  - Only if infra cost is a hard constraint.
- **Offline / air-gapped environments**: where running any server is impractical.

Beyond 4 participants, upload cost and connection overhead reliably exceed what consumer connections and devices can handle.

## Tradeoffs vs other topologies

- **[SFU](./sfu.td)**:
  - SFU costs a media server; mesh costs nothing.
  - For 2 participants, mesh wins on latency and cost.
  - For 3+, SFU's single upload stream wins.
  - SFU enables per-subscriber simulcast adaptation that mesh cannot do.

- **[MCU](./mcu.td)**:
  - MCU adds server-side decode/mix/encode on top of the server cost.
  - Mesh is simpler for small sessions.
  - MCU is only relevant for specific pipelines (recording, PSTN) where a single mixed stream is required.

- **[Cascaded SFU](./cascaded-sfu.td)**:
  - At 2-4 participants, mesh is simpler and cheaper.
  - Beyond that, cascaded SFU scales where mesh collapses.
  - Cascaded SFU solves the scaling problem mesh fundamentally cannot.

- **[Hybrid](./hybrid-p2p-sfu.td)**:
  - Hybrid is essentially mesh for 1:1, with an automatic upgrade path to SFU.
  - Pure mesh has no upgrade path - if the group grows, all connections must be renegotiated manually.
  - Hybrid is strictly better than pure mesh for any product where group size can vary.

- **[MoQ](./moq.td)**:
  - Entirely different problem spaces.
  - Mesh is for interactive two-way calls.
  - MoQ targets large-scale one-to-many broadcast.
  - They are not in direct competition.
