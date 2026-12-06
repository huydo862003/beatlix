---
_label: "MCU (Multipoint Control Unit)"
_icon: icon.refresh
---

An **MCU (Multipoint Control Unit)** is a server that decodes all incoming streams, composites them into a single layout, re-encodes the result, and sends one output stream per participant.

## Context

- Before [SFU](./01-sfu.td) became viable, MCU was the standard server-mediated topology for group calls.
- Both SFU and MCU solve the same problem as [Mesh](../01-pure-p2p/01-mesh.td): reducing each client's upload to one stream.
- The difference is what the server does with the streams it receives:
  - **SFU** forwards packets untouched. Each client decodes n - 1 streams.
  - **MCU** decodes all streams, composites a single layout, re-encodes, and sends one stream. Each client decodes exactly **one stream**.
- Today MCU has been replaced by SFU for live interactive calls, but it survives in **recording pipelines**, **PSTN/SIP interop**, and **webinar broadcast** where a single mixed output is required.

## Motivation & Idea

The core idea: **move all the work to the server so the client does as little as possible**.

- Each participant uploads one stream, same as with SFU.
- The MCU then runs a **decode-composite-encode pipeline**:
  1. **Decode** every incoming stream into raw frames.
  2. **Composite** raw frames into a single canvas (e.g., a grid of tiles). The MCU controls the layout.
  3. **Encode** the composited canvas into a new outgoing stream.
  4. **Deliver** one outgoing stream per participant.
- The client only ever decodes **one stream**, regardless of how many participants are in the session.

The tradeoff:
- **Server CPU is high**: decode + composite + encode per participant. CPU scales with participant count and resolution.
- **Latency is high**: the encode cycle adds **250-500 ms** on top of network RTT.
- **Layout is server-controlled**: every client sees the same composite. Individual preferences (pinning a speaker, hiding a participant) require server-side re-compositing.

The upside that keeps MCU alive:
- A **single mixed output stream** is exactly what recording pipelines, PSTN gateways, and broadcast outputs need.
- **Codec translation** is free: the MCU already has raw frames in the middle of the pipeline, so it can receive VP8 from one client and send H.264 to another.

## Flows

### Connect, publish, and receive composite

Each client connects to the MCU and uploads one stream. The MCU decodes all incoming streams, composites them into a single layout, and sends the composite back to each client.

Each client's composite **excludes their own video** - they see only the other participants.

```mermaid
sequenceDiagram
    participant MCU as MCU
    participant A as Client A
    participant B as Client B
    participant C as Client C

    A->>MCU: connect + publish(a-video, a-audio)
    B->>MCU: connect + publish(b-video, b-audio)
    C->>MCU: connect + publish(c-video, c-audio)

    A-->>MCU: RTP (a-video)
    B-->>MCU: RTP (b-video)
    C-->>MCU: RTP (c-video)

    Note over MCU: decode all streams
    Note over MCU: composite into grid layout
    Note over MCU: encode one output per client

    MCU-->>A: RTP (composite: B + C)
    MCU-->>B: RTP (composite: A + C)
    MCU-->>C: RTP (composite: A + B)
```

The composite output is a **single new video stream** - not a bundle of individual streams. The client just decodes one stream and renders one video element.

### Participant leaves - recomposite

When a participant leaves, the MCU removes them from the layout, re-composites, and re-encodes the output for all remaining clients. The clients do not need to renegotiate anything - they continue receiving one stream, just with a different layout.

```mermaid
sequenceDiagram
    participant MCU as MCU
    participant A as Client A
    participant B as Client B
    participant C as Client C

    Note over A,C: 3-way call in progress
    B->>MCU: leave
    MCU->>MCU: remove B from layout

    Note over MCU: re-composite and re-encode
    MCU-->>A: RTP (new composite: C only)
    MCU-->>C: RTP (new composite: A only)
```

### Recording sidecar

In modern production systems, MCU is most commonly used as a **sidecar** alongside an SFU. The live call runs on the SFU (low latency, per-client layout). A parallel MCU-style mixer receives the same streams and produces a single recorded file.

```mermaid
sequenceDiagram
    participant A as Client A
    participant SFU as SFU (live path)
    participant MCU as MCU (recording)
    participant B as Client B

    A-->>SFU: RTP (a-video)
    B-->>SFU: RTP (b-video)

    SFU-->>A: RTP (b-video, forwarded)
    SFU-->>B: RTP (a-video, forwarded)

    SFU-->>MCU: RTP (a-video, copy)
    SFU-->>MCU: RTP (b-video, copy)

    Note over MCU: decode + composite + encode
    MCU->>MCU: write mixed stream to file
```

Google Meet uses this pattern: SFU for live calls, MCU-style mixing for the recorded output.

## Pros, Cons & Tradeoffs

**Pros:**

- **Minimal client download**: always one stream.
  - Client CPU and download bandwidth do not scale with group size.
- **Codec translation**: the MCU decodes to raw frames before re-encoding.
  - Can receive VP8 from one client and send H.264 to another at no extra cost.
- **Works with legacy endpoints**: SIP phones, PSTN gateways, and old video conferencing hardware expect a single mixed audio/video stream.
- **Simplifies recording**: a recording pipeline gets a single pre-mixed file rather than n separate tracks to sync in post.

**Cons:**

- **High server CPU**: decode + composite + encode for every participant stream.
  - CPU scales with participant count and resolution.
  - A 10-person 1080p call requires substantial compute.
- **High latency**: the encode cycle adds 250-500 ms on top of network RTT.
  - Makes MCU unsuitable for conversations where round-trip delay is noticeable.
- **Layout is server-controlled**: every client sees the same composite.
  - Individual layout preferences require extra signaling and re-compositing on the server.
- **Quality loss**: every encode cycle degrades video quality.
  - An SFU forwards the original encoded bits; an MCU produces a re-encoded copy.
- **No simulcast**: the MCU encodes one output per participant.
  - Cannot send different quality levels to different subscribers based on their conditions.

**Suitable for:**

- **Recording pipelines**: the most common modern use - the recording system needs a single mixed file.
- **PSTN / SIP interop**: legacy endpoints expect a single mixed audio stream, so an MCU is required to bridge WebRTC to phone calls.
- **Webinar broadcast**: panelists use an SFU path while the audience receives an HLS/DASH stream from a server-side mix.
- **Constrained client environments**: very old hardware or browsers that cannot decode multiple simultaneous video streams.

**vs other topologies:**

- **[Mesh](../01-pure-p2p/01-mesh.td)**
  - In mesh, each client downloads n - 1 separate streams.
  - MCU reduces that to one stream, but at the cost of server CPU and 250-500 ms of encode latency.
  - For small sessions on fast connections, mesh is simpler since it avoids all server costs entirely.
- **[SFU](./01-sfu.td)**
  - SFU has lower server CPU, lower latency, and lets each client control its own layout.
  - MCU only wins where a single mixed output is actually needed (recording pipelines, PSTN gateways).
  - For live interactive calls, SFU is the right choice because the encode latency MCU adds is noticeable.
- **[Cascaded SFU](./03-cascaded-sfu.td)**
  - These solve different problems and are not really alternatives.
  - Cascaded SFU scales forwarding across nodes; MCU changes what the server does with the streams.
  - In practice they coexist: cascaded SFU for the live path, MCU-style mixing in a recording sidecar.
- **[Hybrid](./04-hybrid-p2p-sfu.td)**
  - Hybrid is about connection topology for interactive calls.
  - MCU is about mixing for pipeline use cases like recording and broadcast.
  - They operate in different contexts and do not compete.
- **[MoQ](./05-moq.td)**
  - MoQ relays individual tracks without mixing them, while MCU produces a single composite.
  - For broadcast at scale, MoQ is the direction the industry is heading.
  - MCU-style mixing may survive as an ingestion step that feeds a MoQ origin with a pre-mixed stream.
