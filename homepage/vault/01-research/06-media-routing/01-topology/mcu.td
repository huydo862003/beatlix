---
_label: "MCU (Multipoint Control Unit)"
_icon: icon.refresh
---

An **MCU (Multipoint Control Unit)** is a server that decodes all incoming streams, composites them into a single layout, re-encodes the result, and sends one output stream per participant.

## Context

MCU was the dominant approach before SFU became viable:

- Solved the mesh bandwidth problem by moving all processing to the server.
- Clients upload once and download once, regardless of group size.
- The cost was server CPU and encode latency.

As hardware improved and SFU implementations matured:

- MCU lost its position as the default for live calls.
- Today it survives in specific pipeline roles where its main property - **a single mixed output stream** - is exactly what is needed.

## How it works

Each participant connects to the MCU and uploads one stream, the same as with an SFU. The difference is what the server does with it:

1. **Decode**: every incoming stream is decoded into raw frames.
2. **Composite**: raw frames are laid out into a single canvas (e.g., a grid of tiles). The MCU controls the layout.
3. **Encode**: the composited canvas is re-encoded into a new outgoing stream.
4. **Deliver**: each participant receives one outgoing stream from the MCU.

The client only ever decodes **one stream**, regardless of session size.

## Pros

- **Minimal client download**: always one stream.

  - Client CPU and download bandwidth do not scale with group size.
- **Codec translation**: the MCU decodes to raw frames before re-encoding.

  - Can receive VP8 from one client and send H.264 to another at no extra cost.
  - The codec boundary is in the middle of the pipeline.
- **Works with legacy endpoints**: SIP phones, PSTN gateways, and old video conferencing hardware expect a single mixed audio/video stream.

  - MCU is the bridge.
- **Simplifies recording**: a recording pipeline gets a single pre-mixed file rather than n separate tracks to sync in post.

## Cons

- **High server CPU**: decode + composite + encode for every participant stream.

  - CPU scales with participant count and resolution.
  - A 10-person 1080p call requires substantial compute.
- **High latency**: the encode cycle adds 250-500 ms on top of network RTT.

  - Makes MCU unsuitable for conversations where round-trip delay is noticeable.
- **Layout is server-controlled**: every client sees the same composite.

  - Individual layout preferences (pinning a speaker, hiding a participant) require extra signaling and re-compositing on the server.
- **Quality loss**: every encode cycle degrades video quality.

  - An SFU forwards the original encoded bits; an MCU produces a re-encoded copy.
- **No simulcast**: the MCU encodes one output per participant.

  - Cannot send different quality levels to different subscribers based on their conditions.

## Suitable use cases

- **Recording pipelines**: the most common modern use.

  - The recording system needs a single mixed file.
  - Google Meet uses SFU for live sessions and MCU-style mixing for the recorded output.
- **PSTN / SIP interop**: legacy phone endpoints and SIP gateways expect a single mixed audio stream.

  - An MCU (or MCU audio mixer) is required to bridge WebRTC participants to a phone call.
- **Webinar broadcast to passive audiences**:

  - Zoom puts panelists on WebRTC (SFU path).
  - Serves the audience an HLS/DASH stream produced from a server-side mix - effectively an MCU output fed into a CDN.
- **Constrained client environments**: very old hardware or browsers that cannot decode multiple simultaneous video streams.

## Tradeoffs vs other topologies

- **[Mesh](./mesh.td)**:

  - In mesh, each client downloads one stream per remote participant (n - 1 streams).
  - In MCU, each client downloads one stream total, regardless of group size.
  - MCU adds server cost and encode latency; mesh adds client upload cost.
  - For small sessions on fast connections, mesh is simpler.
  - MCU only wins when client download is a hard constraint.

- **[SFU](./sfu.td)**:

  - SFU has lower server CPU (no decode/encode), lower latency, and more layout flexibility.
  - MCU reduces client download to one stream and enables codec translation.
  - For live interactive calls, SFU wins.
  - MCU wins only where a single mixed output is required (recording, PSTN).

- **[Cascaded SFU](./cascaded-sfu.td)**:

  - These solve different problems.
  - Cascaded SFU scales forwarding across nodes; MCU changes what the server does with each stream.
  - They are not direct alternatives.
  - A session can use cascaded SFU for the live path and MCU-style mixing in a recording sidecar simultaneously.

- **[Hybrid](./hybrid-p2p-sfu.td)**:

  - Hybrid is about connection topology for interactive calls.
  - MCU is about mixing for pipeline use cases.
  - They operate in different contexts and are not in direct competition.
  - A hybrid session's live path can feed into an MCU recording sidecar.

- **[MoQ](./moq.td)**:

  - MCU produces a single mixed stream; MoQ relays individual tracks.
  - For broadcast at scale, MoQ is the direction the industry is moving toward.
  - MCU-style mixing may survive as an ingestion step that feeds a MoQ origin.
