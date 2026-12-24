---
modules: [Jido.Chat.Slack, Jido.Chat.Slack.Adapter]
---
# Slack adapter obligations

## Purpose

Define the public Slack adapter boundary. Use fixed fixtures and recording
transports. Keep live success tests separate from this offline gate.

### jido_chat_slack.adapter.I1 — Discovery is explicit and stateless
- **scope:** Public discovery, 23 capabilities, extension pairs, admitted facts, and application metadata.
- **must:** Declare exactly twenty-one native and two unsupported core operations, one card Action derived from the adapter's operation definitions, and fourteen admitted facts. Discovery and Client construction make no provider call and start no Slack process.
- **kind:** functional
- **status:** active

### jido_chat_slack.adapter.I2 — Native operations preserve the provider boundary
- **scope:** All twenty-one native core operations and two Client identities.
- **must:** Use each fixed request and its provider method. Validate completion, client/request identity, and causation through the public Chat API. Keep each Client's credentials isolated.
- **kind:** ordering
- **status:** active

### jido_chat_slack.adapter.I3 — Facade helpers use shared Actions
- **scope:** Available facade helpers, stream sources, typing, and thread creation.
- **must:** Execute supported helpers through their shared Action and preserve request identity. Reject unsupported helpers without provider I/O. Preserve portable file content and exact identifiers.
- **kind:** functional
- **status:** active

### jido_chat_slack.adapter.I4 — Invalid and unsupported content has no side effect
- **scope:** Private options, client-scoped resources, untrusted download hosts, and file references.
- **must:** Reject mistyped options, foreign resources, untrusted download URLs, and unsupported file references before transport I/O.
- **kind:** security
- **status:** active
