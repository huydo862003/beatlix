---
_label: "Media Routing"
_icon: icon.folder
---

[[directory-index]]

Media routing is the question of how audio and video streams are arranged and forwarded in a multi-party session. With two participants, a direct peer-to-peer connection is trivial. With more, the topology of who connects to whom and how streams are forwarded becomes a core architectural decision.

## The Problem

In a group call with n participants, each person needs to receive streams from every other participant. The naive approach is a full mesh: every peer connects directly to every other peer. This works for small groups but breaks down quickly:

- A participant with 1 Mbps upload in a 6-person room must send 5 simultaneous streams, consuming 5 Mbps of upload bandwidth.
- Most consumer connections cannot sustain this.
- Each new participant multiplies the upload burden on every existing participant.

The problem is not just bandwidth: each WebRTC peer connection has its own ICE negotiation, DTLS handshake, and SRTP session. Maintaining O(n²) connections is expensive on every participant's device.

A media routing layer solves this by introducing a server or a smarter topology that reduces what each participant must upload and manage.

> See [WebRTC](../01-realtime-streaming-protocol-and-api/02-webrtc/index.td) for the underlying peer connection model this builds on.

## Resources

### How real products do it

- [How Discord Handles Two and Half Million Concurrent Voice Users using WebRTC](https://discord.com/blog/how-discord-handles-two-and-half-million-concurrent-voice-users-using-webrtc) - Discord engineering blog. Explains their custom C++ SFU (later rewritten in Rust), how it bridges browser and native clients, silence suppression, and their distributed deployment across 850+ servers in 30+ data centers. Key quote: "peer-to-peer networking becomes prohibitively expensive as the number of participants increases."
- [Google Meet Technical Deep Dive](https://playbook.blacklovertech.in/case-studies/google-meet-deepdive/) - Covers how Meet uses an SFU as its primary path (selective forwarding, low latency) and switches to MCU-style mixing only for recordings and PSTN interop where a single composite stream is required.
- [How to Design a Zoom - Distributed Video Conferencing Architecture](https://medium.com/@li.ying.explore/how-to-design-a-zoom-distributed-video-conferencing-architecture-webrtc-rtp-sfu-0a45b3f928d0) - Zoom's SFU-first architecture, regional server assignment, hybrid MCU usage for webinar broadcast paths (panelists on WebRTC, audience on HLS/DASH via CDN).

### Topology comparisons

- [WebRTC Topologies: Mesh, SFU and MCU Explained](https://www.forasoft.com/learn/video-streaming/articles-streaming/sfu-mcu-mesh-topologies) - Side-by-side breakdown of all three topologies with bandwidth, latency, and CPU tradeoffs. SFU: 150-300 ms latency, high egress bandwidth. MCU: 250-500 ms, low egress but compute-heavy.
- [WebRTC SFU Explained](https://bloggeek.me/webrtcglossary/sfu/) - Concise reference on what an SFU is, what it does not do (no decode/re-encode), and when to use it.
