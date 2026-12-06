---
_label: "Discord"
_icon: icon.calendar
---

Discord serves **2.6 million concurrent voice users** across 850+ servers in 30+ data centers. Their media routing is built on a custom [SFU](../01-topology/02-server/01-sfu.td), originally written in C++, later migrated to Rust.

Source: [How Discord Handles Two and Half Million Concurrent Voice Users using WebRTC](https://discord.com/blog/how-discord-handles-two-and-half-million-concurrent-voice-users-using-webrtc)

## Why client-server, not P2P

Discord chose client-server over peer-to-peer for three reasons:

- **Scale**: "peer-to-peer networking becomes prohibitively expensive as the number of participants increases." Large voice channels can have 1000+ people taking turns speaking.
- **IP privacy**: in P2P, each participant's IP address is exposed to every other participant. The SFU hides client IPs behind Discord's infrastructure.
- **Moderation**: the SFU can drop audio packets from server-muted users. In P2P, moderation requires client cooperation.

## SFU architecture

The voice server has two components:

- **Signaling component**: handles session setup, authentication, and room state. Written in Elixir.
- **Media relay (SFU)**: forwards RTP packets between participants. Originally C++, migrating to Rust.

The SFU does not decode or re-encode media. It reads RTP headers and forwards packets to the right subscribers.

### Protocol customizations

Discord deviates from standard WebRTC in several ways:

- **No SDP exchange**: native clients exchange ~1000 bytes of configuration data instead of WebRTC's typical ~10 KB SDP offers. They use lower-level WebRTC APIs to bypass SDP entirely.
- **No ICE**: since all clients connect to Discord's servers (not to each other), there is no need for ICE candidate gathering or connectivity checks. The client just connects directly to the assigned server.
- **Custom encryption**: Discord replaced DTLS/SRTP with **Salsa20 encryption**, which is faster and has lower computational overhead. The SFU can still read RTP headers without decrypting the payload.

### Bridging browser and native clients

Discord supports both browser clients (using the browser's WebRTC API) and native apps (desktop, iOS, Android, using a custom C++ media engine built on the WebRTC native library).

The SFU acts as a bridge between the two:

- Browser clients use standard WebRTC transport (DTLS/SRTP).
- Native clients use Discord's custom transport (Salsa20 encryption).
- The SFU translates between the two as it forwards packets. It does not transcode the media - it only rewrites the transport-layer headers.

### Silence suppression

A major optimization for large voice channels:

- Clients stop sending audio packets during periods of silence.
- In a 100-person channel, only a few people are speaking at any time. The vast majority of participants produce zero audio traffic.
- The SFU and clients handle packet sequence number rewriting to account for the gaps, so the receiver does not interpret silence as packet loss.

This results in "significant bandwidth and CPU savings."

### Server muting

The SFU implements moderation by **dropping audio packets** from muted users at the server level. The muted user's client still sends packets, but the SFU never forwards them to other participants.

## Infrastructure

### Scale numbers (as of the blog post)

- **850+ voice servers** across **13 regions** in **30+ data centers**.
- **2.6 million concurrent voice users**.
- **220 Gbps egress traffic**.
- **120 million packets per second**.

### Cloudflare edge deployment

By June 2026, over 80% of Discord voice traffic runs on **Cloudflare's edge network** across 300+ cities. This is a [cascaded SFU](../01-topology/02-server/03-cascaded-sfu.td) deployment - each participant connects to the nearest edge node, and nodes relay between each other.

### Backend services

Three signaling services, all written in Elixir:

- **Discord Gateway**: maintains WebSocket connections for general events.
- **Discord Guilds**: assigns voice servers to sessions. Uses **etcd** for service discovery to find the least-utilized server.
- **Discord Voice**: manages SFU setup and media forwarding configuration.

### Failover

- SFU crash: automatic restart with "minimal service interruption (few dropped packets)."
- Server failure or DDoS: the server is removed from service discovery. Clients receive new server assignments and reconnect automatically.

## Native app advantages

Native apps bypass browser limitations:

- Circumvent Windows' automatic volume ducking (when Windows lowers other app audio during a call).
- Custom volume controls per participant.
- Access raw audio for voice activity detection.
- System-wide push-to-talk (works even when Discord is not focused).
- Game audio/video sharing.
- Send metadata with media packets (priority speaker indicators).

The tradeoff: maintaining "a customized version of WebRTC" requires continuous effort to track upstream WebRTC changes.
