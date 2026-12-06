---
_label: "Zoom"
_icon: icon.table
---

Zoom uses an [SFU](../01-topology/02-server/01-sfu.td) as its primary media routing architecture, with [cascaded SFU](../01-topology/02-server/03-cascaded-sfu.td) for geographic distribution and a CDN-based broadcast path for large webinars.

Sources:

- [System Design: Design Zoom](https://www.techinterview.org/post/3233474320/system-design-design-zoom-video-conferencing-webrtc-sfu-mcu-screen-sharing-recording-breakout-rooms-scaling/)
- [How to Design a Zoom - Distributed Video Conferencing Architecture](https://medium.com/@li.ying.explore/how-to-design-a-zoom-distributed-video-conferencing-architecture-webrtc-rtp-sfu-0a45b3f928d0)

## SFU-first architecture

The core media path is SFU:

- Each participant sends **one stream** to the SFU.
- The SFU forwards streams to subscribers **without transcoding** - it selects which simulcast layer to forward based on each subscriber's conditions.
- With 10 participants, each person sends 1 stream and receives 9. The SFU handles the fan-out.

### Simulcast

Participants encode video at **multiple quality levels simultaneously** (e.g., 1080p, 720p, 360p) and send all layers to the SFU:

- The SFU **switches layers dynamically** per subscriber without transcoding - it just selects which simulcast layer to forward.
- Layer selection is driven by **TWCC bandwidth estimates** from subscriber feedback.
- Codec choices: VP8, VP9, AV1 for video. Opus for audio (6-510 kbps adaptive).

## Regional routing and cascading

### Meeting assignment

When a meeting is created:

- The control plane assigns it to an **SFU in the nearest region**.
- A distributed **meeting directory** maps meeting_id to SFU address.
- Each SFU handles **50-200 simultaneous meetings** (depending on participant count per meeting).

### Cascaded SFU for large meetings

For meetings with **100+ participants**, a single SFU is not enough. Zoom cascades multiple SFUs:

- A **primary SFU** receives media from speakers.
- **Secondary SFUs** subscribe to the primary and distribute to their viewer groups.
- This is a hierarchical SFU tree, not a flat mesh of SFUs.

### Cross-region meetings

For meetings with participants across regions:

- Each participant connects to the **nearest regional SFU**.
- SFUs **peer with each other** to exchange streams across regions.
- Added latency: ~**80 ms US-Europe** for the inter-SFU link.

## Webinar mode - CDN broadcast

For webinars with **1000+ viewers**, Zoom switches the audience to a CDN-based broadcast path:

- **Panelists** (speakers, hosts) remain on WebRTC, connected to the SFU. They interact with full bidirectional media.
- **The audience** receives an HLS/DASH stream via CDN. They are passive viewers, not WebRTC participants.
- The SFU output is ingested into a CDN origin, which fans it out to edge servers globally.

This dramatically reduces server load:

- The SFU only handles panelist connections (typically 10-50 people).
- The CDN handles audience scale (thousands to millions of viewers).
- Audience latency is higher (5-30 seconds via HLS/DASH) but acceptable for a broadcast format.

## Screen sharing

Screen content uses different encoding parameters than camera video:

- **Higher resolution** (1080p+) since text and UI elements need clarity.
- **Lower frame rate** (5-15 fps instead of 30) since screen content changes less frequently.
- **Content-adaptive encoding**: detects when the screen is static and reduces bitrate to near zero. Only sends full frames when the content actually changes.

## Recording architecture

Zoom's recording works as a **bot participant**:

- A recording bot joins the meeting as a regular participant.
- It receives all media streams from the SFU.
- It **mixes audio** from all participants into a single audio track.
- It **composites video** into a grid layout.
- It encodes the mixed output as MP4.

This is essentially an [MCU](../01-topology/02-server/02-mcu.td) running as a sidecar participant - decode all streams, composite, re-encode. It runs alongside the SFU live path without affecting it.

## Breakout rooms

Breakout rooms are implemented as **separate meetings on separate SFU instances**:

- When breakout rooms are created, new SFU sessions are allocated for each room.
- Participants are **moved** between the main meeting SFU and breakout room SFUs.
- This is a session migration, not a media routing trick - the participant disconnects from one SFU and reconnects to another.
