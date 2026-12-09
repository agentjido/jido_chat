# Jido.Chat

[![Hex.pm](https://img.shields.io/hexpm/v/jido_chat.svg)](https://hex.pm/packages/jido_chat)
[![Hex Docs](https://img.shields.io/badge/hex-docs-lightgreen.svg)](https://hexdocs.pm/jido_chat/)
[![CI](https://github.com/agentjido/jido_chat/actions/workflows/ci.yml/badge.svg)](https://github.com/agentjido/jido_chat/actions/workflows/ci.yml)
[![License](https://img.shields.io/hexpm/l/jido_chat.svg)](https://github.com/agentjido/jido_chat/blob/main/LICENSE)
[![Website](https://img.shields.io/badge/website-jido.run-0f172a.svg)](https://jido.run)
[![Ecosystem](https://img.shields.io/badge/ecosystem-jido.run-0ea5e9.svg)](https://jido.run/ecosystem)
[![Discord](https://img.shields.io/badge/discord-join-5865F2.svg?logo=discord&logoColor=white)](https://jido.run/discord)

`jido_chat` is the core adapter contract and canonical data model for `Jido.Chat` integrations.

## Release Status

`jido_chat` is published on Hex as part of the Jido 1.x chat package release
line.

`Jido.Chat` is an Elixir implementation aligned to the Vercel Chat SDK
([chat-sdk.dev/docs](https://www.chat-sdk.dev/docs)).

The package is intentionally scoped to the adapter layer:

- `jido_chat` owns typed content/event models, adapter contracts, typed thread/channel handles, and deterministic fallback behavior.
- `jido_messaging` owns supervised runtime concerns such as webhook ingress, delivery queues, retries, room/session state, bridge lifecycle, and process trees.
- A trusted application/runtime resolver owns stable identity resolution. In an `Author`, `id` is the framework-neutral stable identity and `user_id` is the provider identity. Adapters may pass an `Author.id` supplied by that resolver, but they must not infer it from provider IDs, display names, usernames, or email addresses, and they must not call a provider to obtain it for this contract.

It provides:

- `Jido.Chat` as a lightweight struct + event-loop facade for local/in-memory flows
- typed thread and channel handles (`Thread`, `ChannelRef`)
- canonical outbound payloads (`Postable`, `PostPayload`, `FileUpload`, `StreamChunk`)
- rich content models (`Markdown`, `Card`, `Modal`, `ModalResponse`)
- typed normalized inbound/event payloads (`Incoming`, `Message`, `SentMessage`, `Response`, `EventEnvelope`)
- explicit adapter capability negotiation and fallback behavior (`Jido.Chat.Adapter`, `CapabilityMatrix`)
- lightweight state and concurrency hooks used by `Jido.Chat` today (`StateAdapter`, `Concurrency`)
- framework-agnostic AI history conversion (`Jido.Chat.AI`)
- provider-free ExUnit adapter conformance support (`Jido.Chat.AdapterTestKit`)

## Installation

```elixir
def deps do
  [
    {:jido_chat, "~> 1.0"}
  ]
end
```

Run `mix deps.get` after adding the dependency.

## Canonical Adapter Interface

`Jido.Chat.Adapter` is the canonical contract for new integrations.
`Jido.Chat.ChannelRef` and `Jido.Chat.Thread` are the typed handles for room and thread operations.
Adapters can expose native rich posting through `post_message/3`, which receives the full
typed `Jido.Chat.PostPayload` including attachments. `send_file/3` remains the low-level
upload hook used by the core fallback path for single-upload posts.

Interactive onboarding uses optional `authenticate/3`, discovered through the
existing `:authenticate` capability and invoked by `Jido.Chat.Adapter.authenticate/4`.
Legacy adapters remain unsupported without new required callbacks. See the
[authentication contract](guides/authentication.md) for requests, phases and host
persistence responsibilities.

## Adapter Author Checklist

1. Implement the required `Jido.Chat.Adapter` callbacks for your transport.
2. Declare explicit surface support through `capabilities/0` instead of relying on callback inference.
3. If you build directly on the lightweight `Jido.Chat` facade and ship a custom `Jido.Chat.StateAdapter`, implement `lock/5`, `release_lock/3`, and `force_release_lock/2`, and persist `locks` plus `pending_locks` in snapshots. To support bounded queue and burst controls, also implement the optional `lock_with_options/6` and `drain_lock/5` callbacks. Existing adapters can continue to use the original callbacks.
4. Treat `Jido.Chat.PostPayload` as the canonical outbound contract. It can now carry text, markdown, raw payloads, cards, streams, attachments, and `FileUpload` values.
5. Preserve compatibility with legacy inbound payloads. Existing messages, wire maps, and adapter payloads do not need `author` or reply fields; normalization keeps their useful values and leaves the enriched fields unset.
6. Treat `Author.id` as trusted, framework-neutral stable identity. Only pass it through when an application/runtime resolver supplied it. Never derive it from a provider ID, display name, username, or email, and do not make provider profile calls to resolve it for this contract.
7. Reply context is shallow and uses only data already present in the event. It does not perform replied-message lookup.
8. Run `mix quality` before publishing adapter changes.

See the [Adapter Test Kit](guides/adapter_test_kit.md) guide for the reusable
conformance case, deterministic factories and mocks, and provider-extension
tests.

### Audio roles

When the provider explicitly identifies a voice note or an uploaded audio file,
set `audio_role` to `:voice_note` or `:audio_file` on the entry in
`Jido.Chat.Incoming.media`. Both use `kind: :audio`, even when they share the same
MIME type:

```elixir
Jido.Chat.Media.new(%{kind: :audio, media_type: "audio/ogg", audio_role: :voice_note})
```

Omit the role when the provider gives no explicit signal. The role defaults to
`nil` regardless of MIME type, filename, or duration. Adapters creating
`Jido.Chat.Content.Audio` can also pass `audio_role:` to either constructor.

An agent can match `%Jido.Chat.Media{kind: :audio, audio_role: :voice_note}` for
voice notes and `%Jido.Chat.Media{kind: :audio}` for generic audio handling. The
consuming application decides whether to transcribe or route the audio.

### Message lifecycle events

Adapter `parse_event/2` implementations must map provider edit and delete
deliveries to `:message_updated` and `:message_deleted` envelopes. Their typed
payloads are `Jido.Chat.MessageUpdatedEvent` and
`Jido.Chat.MessageDeletedEvent`. Each payload must include the provider
`message_id`. It should also include adapter, channel, thread, author,
timestamp, metadata, and raw provider context when these values are available.

An update should put the new content in `message`. A delete uses `message: nil`
when the provider does not send the deleted content. Core does not fetch or
recover that content. Lifecycle handlers use `on_message_updated/2` and
`on_message_deleted/2`. They are separate from `on_new_message/3`, so provider
edit deliveries, including bot streaming edits, do not start a new-message
handler loop.

Core normalizes and routes each lifecycle delivery. Duplicate-delivery policy,
persisted-message lookup, and the result for an unknown persisted message ID
belong to the consuming runtime or persistence layer.

## Usage (Core Loop)

```elixir
chat =
  Jido.Chat.new(
    user_name: "jido",
    adapters: %{telegram: Jido.Chat.Telegram.Adapter}
  )
  |> Jido.Chat.on_new_mention(fn thread, incoming ->
    Jido.Chat.Thread.post(thread, "hi #{incoming.display_name || "there"}")
  end)
```

## Additional Core Helpers

```elixir
ai_messages = Jido.Chat.AI.to_messages(history, include_names: true)

payload =
  Jido.Chat.PostPayload.new(%{
    text: "Hello",
    files: [%{path: "/tmp/report.pdf", filename: "report.pdf"}]
  })
```

## Scope Notes

- `Jido.Chat` includes lightweight subscription/state/concurrency hooks today so the core facade can run locally without a larger runtime.
- Burst and debounce timing is caller-driven. The core stores bounded pending state and exposes `drain_lock/4`; it does not start a timer or a supervised process.
- Production ingress, retries, room/session state, and supervised delivery orchestration belong in `jido_messaging`, not this package.
- The AI conversion helpers are structurally compatible with Chat SDK / AI SDK message shapes, but they keep Elixir-native naming and callback conventions.

## Reference Docs

The package-level parity matrix and migration notes are tracked in the
`proj_jido_chat` workspace while this package is moving through the 1.x release
batch.

## Local Documentation

Run `mix docs` to generate HTML and Markdown documentation in `doc/`, including Markdown pages and `llms.txt`.
