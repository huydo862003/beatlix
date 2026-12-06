---
_label: "Google Meet"
_icon: icon.message
---

Google Meet uses an [SFU](../01-topology/02-server/01-sfu.td) for all live calls and switches to [MCU](../01-topology/02-server/02-mcu.td)-style mixing only for recordings and PSTN bridging. During COVID-19, Meet scaled from ~3 million to **100 million daily participants** in three months.

Sources:

- [Design a Video Conferencing System (Zoom / Google Meet)](https://hld.handbook.academy/curriculum/case-studies/video-conferencing/)
- [System Design Interview: Video Conferencing](https://www.techinterview.org/post/3233460400/system-design-video-conferencing/)

## SFU-first architecture

Meet's live call path runs entirely through an SFU:

- Each client uploads **one stream** to the SFU.
- The SFU forwards streams to subscribers **without decoding or re-encoding**.
- Each client renders the grid layout locally from the separate streams it receives.
- The SFU never controls the layout - clients independently pin, spotlight, or hide participants.

### Simulcast and layer selection

Publishers encode video at **2-3 resolution layers simultaneously** (e.g., 180p, 360p, 720p):

- The SFU selects which layer to forward to each subscriber.
- Selection is based on **TWCC (Transport-Wide Congestion Control)** feedback: receivers send periodic reports with arrival timestamps, and the sender computes delay gradients and loss rates to estimate available bandwidth.
- Layer switching happens within **~1 second** of network condition changes.
- The SFU rewrites RTP metadata (PictureID for VP8) to maintain a continuous decoder timeline across layer switches.

### Codec strategy

- **Opus** for audio: mandatory, adapts bitrate dynamically (6-510 kbps) based on network conditions.
- **VP9** for video: the current default. Good compression, supports SVC (Scalable Video Coding) where the SFU can peel layers per subscriber from a single encoded stream.
- **AV1**: phasing in since late 2024. ~30% better compression than VP9, enabling "usable video at 40 kbps" for bandwidth-constrained users. Heavier CPU cost for encoding.
- **VP8/H.264**: fallback for older clients.

## MCU usage - recordings and PSTN only

Meet does **not** use MCU for live calls. MCU-style mixing runs only in two side pipelines:

- **Recording**: per-track audio and video are captured from the SFU and routed to object storage. Post-meeting, an async compositor mixes them into a single MP4. This decouples recording from the live path - if the compositor stalls, it does not cause back-pressure on live media.
- **PSTN / SIP bridging**: phone endpoints expect a single mixed audio stream. An MCU audio mixer bridges WebRTC participants into the phone call.

## COVID-19 scaling

Meet went from ~3 million to 100 million daily participants in three months. Key engineering responses:

- **Default video forced from HD to SD globally**: a single control knob that cut per-session bandwidth roughly in half. The fastest way to buy headroom.
- **Fatter containers**: deployed 4x CPU/RAM per container. These handled 1.8x the requests of four baseline instances due to fixed per-container overhead amortization.
- **AV1 investment**: enabled usable video at 40 kbps for users on poor connections. This widened the audience that could participate without buffering.

## Noise cancellation

Meet's noise cancellation runs **in the cloud, not on-device**:

- Audio is sent from the client to a Google data center.
- A **Graph Neural Network (GNN)** running on **TPUs** separates speech from background noise.
- The cleaned audio is re-encrypted and sent back to the meeting.
- Added latency: ~20 ms.

This cloud-based approach means noise cancellation works on any device regardless of its local CPU/GPU capabilities, but it requires the audio to make a round-trip to Google's infrastructure.

## Infrastructure numbers

At scale (~10 million concurrent participants across 500,000 meetings):

- ~**10,000 SFU nodes** at ~1,000 participants per node.
- ~**20 Tbps aggregate media ingress**.
- **TURN relay** costs dominate infrastructure spend despite serving only 5-10% of sessions (the sessions that cannot establish direct UDP connectivity).
- Regional routing pins **meetings** (not individual users) to the region where the majority of participants are located.

## Latency targets

- Audio end-to-end: **p99 < 150 ms**.
- Video end-to-end: **p99 < 500 ms**.
- Join latency budget: **~3 seconds** (DNS/TLS + signaling + ICE + DTLS + first media packet).

## E2EE tradeoff

Meet supports end-to-end encryption via **Encoded Transforms**: frame payloads are encrypted while RTP headers (SSRC, sequence number, timestamp) remain in plaintext. The SFU can still rewrite headers for layer switching without touching the ciphertext.

The tradeoff: E2EE disables cloud-side features that require access to raw media:

- Noise cancellation (runs on TPUs, needs raw audio).
- Server-side recording composition.
- Live transcription / captions.
