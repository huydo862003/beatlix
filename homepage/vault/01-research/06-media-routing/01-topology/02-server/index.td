---
_label: "Server-Mediated"
_icon: icon.folder
---

[[directory-index]]

Server-mediated topologies place **a server (or network of servers) in the media path**. Each client connects to the server rather than to every other client, reducing upload cost from O(n) to O(1) per client.

The approaches differ in what the server does with the streams it receives:

- **[SFU](./01-sfu.td)** forwards packets untouched. Low CPU, low latency.
- **[MCU](./02-mcu.td)** decodes, composites, and re-encodes. High CPU, higher latency, but only one stream to the client.
- **[Cascaded SFU](./03-cascaded-sfu.td)** distributes forwarding across multiple SFU nodes for geographic scale.
- **[Hybrid](./04-hybrid-p2p-sfu.td)** uses P2P for 1:1 and upgrades to SFU when the group grows.
- **[MoQ](./05-moq.td)** uses a relay tree with pub/sub for one-to-many broadcast at massive scale.
