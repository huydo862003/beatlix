---
_label: "Hybrid (P2P + SFU)"
_icon: icon.waves
---

A **hybrid topology** uses **P2P for small sessions** and transparently upgrades to an **SFU** when the participant count crosses a threshold. The same signaling plane serves both modes; the switch is invisible to the application layer.

## Context

An SFU has a **fixed operational cost** regardless of session size:

- For a **1:1 call** - the most common session type in most consumer products - that server cost buys nothing.
- Two peers can connect directly with **lower latency** and **no media server egress**.

The hybrid approach is a **cost optimization**: pay for server infrastructure only when it is actually needed.

It is the standard pattern for **self-hosted and open-source** WebRTC deployments, with Jitsi Meet being the most prominent example.

## How it works

The signaling server tracks participant count and negotiates the appropriate connection model per session:

**When 2 participants are in the session:**

- The signaling server negotiates a **direct WebRTC peer connection** between them.
- No SFU is involved in the media path.
- Latency: **50-150 ms** (no server hop).

**When a third participant joins:**

1. The signaling server **allocates an SFU** for the session.
2. Each existing participant **renegotiates** - their direct peer connection is replaced with a connection to the SFU.
3. The new participant connects **directly to the SFU**.
4. From this point, the session runs as a standard SFU session.

**Downgrade (less common):**

- If participants drop back to two, some implementations renegotiate back to P2P.
- Requires another full renegotiation round.
- Less commonly implemented due to the added complexity and disruption.

::: details Who uses this
**Jitsi Meet** is the canonical example:

- Two-person calls run P2P via direct WebRTC connections.
- When a third participant joins, Jitsi automatically migrates the session to **Jitsi Videobridge** (their SFU).
- The upgrade is transparent to participants - no manual reconnect required.

The hybrid pattern has become standard for **self-hosted and open-source** WebRTC deployments in 2026, where minimizing server cost matters more than signaling simplicity.
:::

## Pros

- **Zero media server cost for 1:1 calls**: the most common session type costs nothing on the media server side.
- **Lowest latency for small sessions**: P2P has no server hop. 50-150 ms is achievable versus 150-300 ms for SFU.
- **Automatic scaling**: the upgrade to SFU happens without user action when the group grows.
- **Same signaling plane**: both modes share one signaling system. No separate infrastructure for P2P sessions.

## Cons

- **Signaling complexity**: the signaling layer must handle two completely different connection models and the transition between them.
- **Upgrade disruption**: the renegotiation when upgrading from P2P to SFU takes **1-3 seconds** and can cause a brief media gap.
- **Bugs at the boundary**: the P2P-to-SFU transition is a common source of edge-case bugs:

  - Timing issues
  - Race conditions
  - Partial renegotiation failures
- **No downgrade guarantee**: most implementations do not downgrade back to P2P when the group shrinks.

  - If two people are left in a room that was previously larger, they stay on the SFU.
- **Not useful if most sessions are large**: if sessions are predominantly groups of 5+, the P2P leg is rarely reached and the added complexity is not worth it.

## Suitable use cases

- **Consumer products where 1:1 calls dominate**:

  - Messaging apps, tutoring platforms, telemedicine.
  - The majority of sessions benefit from zero media server cost.
- **Self-hosted or cost-sensitive deployments**: where saving server egress on 1:1 calls meaningfully reduces infrastructure spend.
- **Open-source / community deployments**: Jitsi Meet and similar projects target exactly this profile.

## Tradeoffs vs other topologies

- **[Mesh](./mesh.td)**:

  - Hybrid is essentially **mesh (P2P) for 1:1** with an automatic upgrade path.
  - Pure mesh has **no upgrade mechanism** - if the group grows, every connection must be renegotiated manually.
  - Hybrid is strictly better than pure mesh for any product where group size can vary.

- **[SFU](./sfu.td)**:

  - SFU **always incurs media server cost**, even for 1:1 calls.
  - Hybrid avoids that cost for small sessions by using P2P first.
  - If 1:1 calls are a significant portion of traffic, hybrid **saves meaningful egress cost**.
  - If most sessions are 3+, the **complexity of hybrid is not worth it** - just use SFU.

- **[MCU](./mcu.td)**:

  - MCU is not relevant to the hybrid pattern.
  - Hybrid is about **connection topology** for interactive calls; MCU is about **mixing** for pipeline use cases.
  - A hybrid session's live path can feed into an MCU recording sidecar simultaneously.

- **[Cascaded SFU](./cascaded-sfu.td)**:

  - Hybrid optimizes for the **small end** of the size spectrum (1:1).
  - Cascaded SFU optimizes for the **large end** (100+ participants, multiple regions).
  - For a product where sessions range from 1:1 to 100+, the two can coexist:

    - P2P for 1:1
    - Single SFU for medium groups
    - Cascaded SFU for large rooms

- **[MoQ](./moq.td)**:

  - Different problem spaces entirely.
  - Hybrid is an optimization strategy for **interactive calls**.
  - MoQ targets **large-scale one-to-many broadcast**.
  - No direct overlap.
