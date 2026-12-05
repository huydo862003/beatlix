---
_label: "MoQ (Media over QUIC)"
_icon: icon.radio
---

**Media over QUIC (MoQ)** is an IETF **publish/subscribe transport** for live and on-demand media, running over **QUIC** and **WebTransport**. It defines a relay model where intermediate nodes subscribe to a stream once and fan it out to downstream subscribers, combining **WebRTC-class latency** with **CDN-class scale**.

MoQ is **not a replacement for WebRTC in two-way calls**. It targets **one-to-many live delivery** - the space where LL-HLS is too slow and per-viewer SFU sessions are too expensive.

## Context

The existing approaches (SFU, cascaded SFU) all build on **WebRTC's transport layer**: DTLS/SRTP over UDP, with per-subscriber connections:

- Works well for **interactive group calls**.
- Struggles at **broadcast scale** (thousands to millions of viewers):

  - Every subscriber requires a dedicated connection.
  - The SFU must actively send each stream to each one.
  - Egress scales as O(subscribers) at the server level.

**CDN delivery** (HLS, DASH) handles broadcast scale but adds **3-30 seconds of latency** - too much for live interaction.

MoQ is the protocol-level attempt to close that gap:

- **Relay fan-out built into the transport**.
- Latency approaching WebRTC.
- Scale approaching a CDN.

## Data model

MoQ organizes media into a **strict hierarchy**. The structure is what enables relay efficiency:

- **Track**: a time-ordered sequence of groups.

  - The unit of subscription - a subscriber requests a track by name and receives its objects.
- **Group**: a collection of objects forming a **join point**.

  - Groups must be **independently decodable** - no object in a group may depend on objects in another group.
  - This is what allows relays and late joiners to work correctly.
- **Object**: the base addressable unit.

  - A sequence of bytes with an ID, delivered over a QUIC stream or datagram.

::: details Why groups matter for routing
The **group boundary** is what makes relay decisions cheap:

- **Congestion control**: a relay can drop an entire group without breaking downstream decoding, as long as it signals the gap. No need to parse codec frames.
- **Late join**: a new subscriber can start at the next group boundary without waiting for a keyframe request to propagate back to the origin.
- **Prioritization**: groups can be assigned priorities. A relay under load drops low-priority groups first.

This is equivalent to what an SFU does with **simulcast layers** - making forwarding decisions at a structural boundary rather than at the codec level - but generalized into the transport protocol itself.
:::

## Relay architecture

A MoQ relay is **both a publisher and a subscriber**. It subscribes to a track from an upstream source, then re-publishes it to downstream subscribers. Relays chain into a delivery tree:

```
Publisher
  -> Relay A (region 1)
      -> Subscriber 1
      -> Subscriber 2
  -> Relay B (region 2)
      -> Relay C
          -> Subscriber 3
          -> Subscriber 4
```

**Key property**: each relay subscribes to its upstream **once**, regardless of how many downstream subscribers it has:

- Adding 1000 more subscribers to Relay C does not increase load on Relay B, Relay A, or the publisher.
- Load is **distributed at each relay tier**.
- This is how CDN fan-out works for HLS/DASH. MoQ brings the same model to low-latency live media.

## Pros

- **CDN-scale fan-out**: relay tree distributes egress load across the network.

  - The publisher's upstream connection does not grow with subscriber count.
- **Low latency**: targets sub-500 ms, approaching WebRTC.

  - QUIC enables this with stream prioritization and 0-RTT resumption.
- **Network-aware routing**: relays can be placed at network edges.

  - Each subscriber connects to the nearest relay rather than a central server.
- **Group-aware drop decisions**: relays can intelligently drop content under congestion without parsing codec frames.
- **Built on QUIC**:

  - No head-of-line blocking between tracks (multiplexing).
  - Connection migration.
  - 0-RTT reconnection.

## Cons

- **Not production-ready for general use (as of 2026)**:

  - The IETF draft (`draft-ietf-moq-transport`) is still active.
  - Implementations exist but are not widely deployed for end-user products.
- **Not designed for interactive two-way calls**:

  - MoQ is a pub/sub model.
  - Does not handle the signaling, ICE negotiation, or bidirectional media flow that interactive calls require.
- **Ecosystem immaturity**: browser support, relay implementations, and tooling are early-stage compared to WebRTC.
- **Operational complexity**: running a relay tree is more complex than running a fleet of SFUs.

  - Relay peering, routing tables, and failover must all be managed.

## Suitable use cases

- **Large-scale live streaming** (thousands to millions of viewers):

  - Where HLS/DASH latency is too high.
  - Where per-viewer SFU connections are too expensive.
- **Sports, concerts, live events**: audiences that need low-latency but are **passive viewers** rather than interactive participants.
- **CDN infrastructure teams** building the next generation of live delivery infrastructure.

Not suitable for standard group calls or any use case requiring **true bidirectional interactivity**.

## Tradeoffs vs other topologies

- **[Mesh](./mesh.td)**:

  - Entirely different problem spaces.
  - Mesh is for **small interactive calls** with no server.
  - MoQ is for **large-scale broadcast**.
  - They do not compete.

- **[SFU](./sfu.td)**:

  - SFU maintains a **dedicated connection** to every subscriber and handles **bidirectional** interactive media.
  - MoQ uses a **relay tree** where each relay aggregates downstream subscribers, targeting one-to-many delivery.
  - SFU egress scales as **O(subscribers)**; MoQ relay egress scales as **O(relay fan-out)**, not O(total subscribers).
  - SFU supports **true bidirectional media**; MoQ is primarily one-to-many.
  - SFU is the right answer for **group calls**; MoQ is the right answer when "group" becomes "audience."

- **[MCU](./mcu.td)**:

  - MCU produces a **single mixed stream**; MoQ relays **individual tracks**.
  - For broadcast at scale, MoQ is the direction the industry is moving toward.
  - MCU-style mixing may survive as an **ingestion step** that feeds a MoQ origin.
  - The two are complementary rather than competing.

- **[Cascaded SFU](./cascaded-sfu.td)**:

  - These solve the same scaling problem with different tools.
  - Cascaded SFU achieves geographic distribution and fan-out using **WebRTC and custom inter-node protocols**.
  - MoQ builds the relay model **into the transport layer**, making it more standardized and potentially more network-efficient.
  - Cascaded SFU is **available today** and works with existing WebRTC clients.
  - MoQ is the **cleaner long-term architecture** but requires new client support and ecosystem maturity.
  - MoQ may eventually replace cascaded SFU for broadcast-scale scenarios, but not for interactive calls.

- **[Hybrid](./hybrid-p2p-sfu.td)**:

  - No meaningful overlap.
  - Hybrid is an optimization for **interactive calls** that are often small.
  - MoQ is for **passive audiences** at massive scale.
