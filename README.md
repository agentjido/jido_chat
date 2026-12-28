# Jido Chat

[![Hex.pm](https://img.shields.io/hexpm/v/jido_chat.svg)](https://hex.pm/packages/jido_chat)
[![Hex Docs](https://img.shields.io/badge/hex-docs-lightgreen.svg)](https://hexdocs.pm/jido_chat/1.3.0/)
[![CI](https://github.com/agentjido/jido_chat/actions/workflows/ci.yml/badge.svg)](https://github.com/agentjido/jido_chat/actions/workflows/ci.yml)
[![License](https://img.shields.io/hexpm/l/jido_chat.svg)](https://github.com/agentjido/jido_chat/blob/main/LICENSE)
[![Ecosystem](https://img.shields.io/badge/ecosystem-jido.run-0ea5e9.svg)](https://jido.run/ecosystem)
[![Discord](https://img.shields.io/badge/discord-join-5865F2.svg?logo=discord&logoColor=white)](https://jido.run/discord)

Jido Chat is an Elixir library for developers building chat bots and
assistants that run on Telegram, Discord, Slack, and other platforms. Each
platform has its own payloads, message IDs, threading, and features. Jido Chat
defines one adapter contract and one set of typed messages, threads, and
events, so you write your bot's handlers once and each platform adapter
translates.

Jido Chat does not require Jido: version 1.3.0 depends only on Jason, Zoi, and
Splode, and platform adapters such as `jido_chat_telegram` are separate
packages built on it.

[Documentation](https://hexdocs.pm/jido_chat/1.3.0/) · [Jido ecosystem](https://jido.run/ecosystem)

> **Status:** This README documents Jido Chat 1.3.0, the latest release on Hex.
> The `main` branch is developing 3.0, which is not published and changes the
> API. Install 1.3.0; see [Versions and support](#versions-and-support).

## Why Jido Chat?

A bot written against one platform's SDK ties its logic to that platform's
payloads and features. A second platform means a second set of handlers, and
cards or streamed replies need a branch per platform. Jido Chat moves those
differences into adapters and gives your handlers one model:

- **One handler for every platform.** Adapters turn each payload into the same
  `Incoming` message. See the [Quick start](#quick-start) and
  [Connect a Telegram bot](#connect-a-telegram-bot).
- **Replies that degrade instead of failing.** A card falls back to text where
  the platform can't render it. See [Post cards that fall back to text](#post-cards-that-fall-back-to-text).
- **Streamed replies on any adapter that can edit.** See
  [Stream a reply into one message](#stream-a-reply-into-one-message).
- **Capabilities you can check before calling.** See
  [Platform adapters and capabilities](#platform-adapters-and-capabilities).
- **Redelivered webhooks run once.** See
  [Answer webhooks from your endpoint](#answer-webhooks-from-your-endpoint).
- **Adapters you can test without the platform.** See
  [Test an adapter with the Adapter Test Kit](#test-an-adapter-with-the-adapter-test-kit).

## Installation

Jido Chat requires Elixir 1.18 or later. Add it to `deps/0` in `mix.exs`:

```elixir
def deps do
  [
    {:jido_chat, "~> 1.3"}
  ]
end
```

Run `mix deps.get`. Jido Chat needs no configuration and starts no processes.
To reach a real platform, also add its adapter package, as in
[Connect a Telegram bot](#connect-a-telegram-bot).

## Quick start

This example writes a tiny adapter for a pretend "console" platform that
prints messages instead of calling an API, registers a handler for messages
that mention the bot, and delivers one incoming message. It needs no account
or API key. Save it as `quickstart.exs` in your project and run
`mix run quickstart.exs`.

```elixir
defmodule Console.Adapter do
  use Jido.Chat.Adapter

  @impl true
  def channel_type, do: :console

  # Turn the platform's payload into a normalized message.
  @impl true
  def transform_incoming(%{"room" => room, "user" => user, "id" => id, "text" => text}) do
    {:ok, %{external_room_id: room, external_user_id: user, external_message_id: id, text: text}}
  end

  # Deliver a message. A real adapter calls the platform's API here.
  @impl true
  def send_message(room, text, _opts) do
    IO.puts("[#{room}] #{text}")
    {:ok, %{external_room_id: room, external_message_id: "reply-1"}}
  end

  @impl true
  def edit_message(room, message_id, text, _opts) do
    IO.puts("[#{room}] (edit #{message_id}) #{text}")
    {:ok, %{external_room_id: room, external_message_id: message_id}}
  end

  @impl true
  def capabilities, do: %{send_message: :native, edit_message: :native}
end

chat =
  Jido.Chat.new(user_name: "helpdesk", adapters: %{console: Console.Adapter})
  |> Jido.Chat.on_new_mention(fn thread, incoming ->
    Jido.Chat.Thread.post(thread, "Hi #{incoming.external_user_id}, I'm on it.")
  end)

payload = %{"room" => "support", "user" => "ada", "id" => "m-1", "text" => "@helpdesk export failed"}
{:ok, _chat, incoming} = Jido.Chat.handle_webhook(chat, :console, payload)

IO.inspect({incoming.author.user_id, incoming.text})
```

It prints:

```text
[support] Hi ada, I'm on it.
{"ada", "@helpdesk export failed"}
```

The handler never saw the console payload, only a normalized
`Jido.Chat.Incoming`. Swapping `Console.Adapter` for a Telegram or Slack
adapter leaves the handler unchanged. The examples below reuse this adapter:
move the `Console.Adapter` module into `lib/console_adapter.ex`.

## How a message reaches your handler

A `Jido.Chat` value holds your adapters, handlers, thread subscriptions, and
recently seen message IDs. It is an immutable struct, not a process: each call
returns an updated value, and you keep the latest one. An inbound request
takes this path:

```text
platform payload (webhook, poll, or socket event)
  -> adapter: verify_webhook/2, then parse_event/2 or transform_incoming/1
  -> Jido.Chat.Incoming message, or an EventEnvelope for other events
  -> Jido.Chat: skip a message ID it has already seen, then pick handlers
       thread you subscribed to   -> on_subscribed_message handlers
       text mentions @user_name   -> on_new_mention handlers
       anything else              -> on_new_message handlers whose regex matches
  -> your handler posts through a Jido.Chat.Thread
  -> adapter: its native callback, or a core fallback
  -> updated Jido.Chat value returned to you
```

The pieces:

- **Adapter**: a module that implements `Jido.Chat.Adapter` for one platform.
  It must define `channel_type/0`, `transform_incoming/1`, and
  `send_message/3`, and should declare every operation in `capabilities/0`.
- **Incoming and EventEnvelope**: normalized input. Besides messages, adapters
  report reactions, edits, deletes, button actions, modal submissions, and
  slash commands, each with its own `on_*` handler.
- **Thread and ChannelRef**: handles for posting, editing, typing, and storing
  per-thread or per-channel state.
- **PostPayload**: what you send: text, Markdown, a card, a stream, or files.
- **Capabilities**: each operation is `:native` (the adapter does it),
  `:fallback` (core emulates it with other callbacks), or `:unsupported`.

Your application owns the HTTP endpoint or poller, where the latest `Jido.Chat`
value lives, platform credentials, retries, and supervision. It also owns
stable identity: `Author.user_id` is the platform's ID, and `Author.id` is set
only by a trusted resolver in your application. Jido Chat owns normalization,
routing, duplicate detection, and fallbacks. It starts no timers: burst and
debounce handling is caller-driven through `Jido.Chat.drain_lock/4`. The model
follows the [Vercel Chat SDK](https://www.chat-sdk.dev/docs), with Elixir
naming and callbacks.

### Rules for adapter authors

- Declare every capability explicitly. A `:native` declaration needs its
  callback; core supplies fallbacks for posting, streaming, and webhooks.
- Treat `Jido.Chat.PostPayload` as the outbound contract. It can carry text,
  Markdown, raw payloads, cards, streams, attachments, and `FileUpload` values.
  Implement `post_message/3` for native rich posts; otherwise core sends
  `display_text` through `send_message/3`, or one upload through `send_file/3`.
- Map platform edits and deletes from `parse_event/2` to `:message_updated`
  and `:message_deleted` envelopes with the platform `message_id`. A delete
  keeps `message: nil` when the platform omits the content; core never fetches
  it.
- Set `audio_role: :voice_note` or `:audio_file` on audio media only when the
  platform says so explicitly, never from the MIME type, filename, or
  duration. For example:
  `Jido.Chat.Media.new(%{kind: :audio, media_type: "audio/ogg", audio_role: :voice_note})`.
- Never derive `Author.id` from platform IDs, names, usernames, or email, and
  never call the platform to resolve it. Reply context is shallow: use only
  data already in the event, without looking up the replied-to message.
- Keep accepting older inbound payloads that lack `author` or reply fields.
- A custom `Jido.Chat.StateAdapter` must implement `lock/5`, `release_lock/3`,
  and `force_release_lock/2`, and persist `locks` and `pending_locks`. The
  optional `lock_with_options/6` and `drain_lock/5` add queue and burst limits.
- Interactive pairing, such as a QR-code login, uses the optional
  `authenticate/3` callback and the `:authenticate` capability. The
  [authentication contract](https://github.com/agentjido/jido_chat/blob/v1.3.0/guides/authentication.md)
  covers requests, phases, and what the host must persist.

## Platform adapters and capabilities

Each platform adapter is its own Hex package. These six are published, and
their latest releases install together with Jido Chat 1.3.0. Each is the
maintained 1.x line of its adapter and gets bug and security fixes. The notes
come from each adapter's declared `capabilities/0`, not from live tests.

| Platform | Package | Latest | Declared highlights |
| --- | --- | --- | --- |
| Telegram | [`jido_chat_telegram`](https://hex.pm/packages/jido_chat_telegram) | 1.3.0 | Native streaming, edits, deletes, reactions, files, typing |
| Discord | [`jido_chat_discord`](https://hex.pm/packages/jido_chat_discord) | 1.2.0 | Modals, message history, edits, reactions, files, typing |
| Slack | [`jido_chat_slack`](https://hex.pm/packages/jido_chat_slack) | 1.2.0 | Cards, modals, message history, edits, reactions, files |
| Signal | [`jido_chat_signal`](https://hex.pm/packages/jido_chat_signal) | 1.0.1 | Text and files through a `signal-cli` daemon; no edits or reactions |
| GitHub | [`jido_chat_github`](https://hex.pm/packages/jido_chat_github) | 1.1.0 | Issue comments with edits, deletes, reactions, and history |
| X | [`jido_chat_x`](https://hex.pm/packages/jido_chat_x) | 1.0.2 | Direct messages with deletes, files, and history; no edits or reactions |

The [Jido ecosystem page](https://jido.run/ecosystem) lists every chat
package, including adapters not yet on Hex. Check an adapter's matrix before
relying on an operation. With the quick start adapter:

```elixir
Console.Adapter
|> Jido.Chat.Adapter.capabilities()
|> Map.take([:send_message, :edit_message, :stream, :cards, :add_reaction])
|> Enum.sort()
|> IO.inspect()
#=> [add_reaction: :unsupported, cards: :unsupported, edit_message: :native,
#=>  send_message: :native, stream: :fallback]
```

`stream` is `:fallback` because core can emulate it with `send_message/3` and
`edit_message/4`. Calling an operation the adapter doesn't implement, such as
`Jido.Chat.Adapter.add_reaction/5` here, returns `{:error, :unsupported}`.

## Examples

Each example runs against Jido Chat 1.3.0 with no account or API key unless it
says otherwise. Scripts use `Console.Adapter` from `lib/console_adapter.ex` and
run with `mix run <file>`.

### Connect a Telegram bot

Add the Telegram adapter next to Jido Chat, then run `mix deps.get`:

```elixir
{:jido_chat_telegram, "~> 1.3"}
```

This needs a bot token from Telegram's @BotFather, a webhook secret you
choose, and the numeric ID of a chat the bot belongs to. Load them in
`config/runtime.exs`. Without a webhook secret, the adapter accepts every
request, so always set one in production.

```elixir
import Config

config :jido_chat_telegram,
  telegram_bot_token: System.get_env("TELEGRAM_BOT_TOKEN"),
  telegram_webhook_secret: System.get_env("TELEGRAM_WEBHOOK_SECRET")
```

The script below feeds the adapter the request Telegram would send to your
webhook. The reply is a real Bot API call that posts "On it!" to that chat.
Set `TELEGRAM_BOT_TOKEN`, `TELEGRAM_WEBHOOK_SECRET`, and `TELEGRAM_CHAT_ID`,
then run it.

```elixir
chat =
  Jido.Chat.new(user_name: "helpdesk_bot", adapters: %{telegram: Jido.Chat.Telegram.Adapter})
  |> Jido.Chat.on_new_mention(fn thread, _incoming ->
    IO.inspect(Jido.Chat.Thread.post(thread, "On it!"), label: "reply")
  end)

update = %{
  "update_id" => 1,
  "message" => %{
    "message_id" => 42,
    "date" => 1_706_745_600,
    "chat" => %{"id" => String.to_integer(System.fetch_env!("TELEGRAM_CHAT_ID")), "type" => "private"},
    "from" => %{"id" => 99, "first_name" => "Ada"},
    "text" => "@helpdesk_bot is the export fixed?"
  }
}

headers = %{"x-telegram-bot-api-secret-token" => System.fetch_env!("TELEGRAM_WEBHOOK_SECRET")}
{:ok, _chat, event, response} = Jido.Chat.handle_webhook_request(chat, :telegram, %{headers: headers, payload: update})
IO.inspect({event.event_type, response.status})
```

A successful run prints `reply: {:ok, %Jido.Chat.SentMessage{...}}`, then
`{:message, 200}`, and the message appears in the chat. A wrong secret header
returns status 401 before any handler runs. An invalid token makes the reply
`{:error, %ExGram.Error{}}` carrying Telegram's `401 Unauthorized`. The
[Telegram adapter documentation](https://hexdocs.pm/jido_chat_telegram/1.3.0/readme.html)
covers polling, streaming, and Telegram-only features.

### Route commands and follow up in a thread

`on_new_message/3` runs a handler when the text matches a regex. A handler
with three arguments receives the `Jido.Chat` value and can return an updated
one, here to subscribe to the thread so later messages reach
`on_subscribed_message/2` without a mention. Save as `routing.exs`.

```elixir
alias Jido.Chat.Thread

chat =
  Jido.Chat.new(user_name: "helpdesk", adapters: %{console: Console.Adapter})
  |> Jido.Chat.on_new_message(~r/^!status\b/, fn thread, _incoming ->
    Thread.post(thread, "All systems normal.")
  end)
  |> Jido.Chat.on_new_mention(fn chat, thread, _incoming ->
    Thread.post(thread, "Opened a ticket. Reply here to add details.")
    Thread.subscribe(chat, thread)
  end)
  |> Jido.Chat.on_subscribed_message(fn thread, incoming ->
    Thread.post(thread, "Added to the ticket: #{incoming.text}")
  end)

messages = [
  {"m-1", "ops", "!status"},
  {"m-2", "ops", "hello everyone"},
  {"m-3", "support", "@helpdesk the export is broken"},
  {"m-4", "support", "It fails on CSV files"}
]

chat =
  Enum.reduce(messages, chat, fn {id, room, text}, chat ->
    payload = %{"room" => room, "user" => "ada", "id" => id, "text" => text}
    {:ok, chat, _incoming} = Jido.Chat.handle_webhook(chat, :console, payload)
    chat
  end)

IO.inspect(Jido.Chat.subscribed?(chat, "console:support"))
```

It prints:

```text
[ops] All systems normal.
[support] Opened a ticket. Reply here to add details.
[support] Added to the ticket: It fails on CSV files
true
```

"hello everyone" matched no handler. Subscriptions live in the `Jido.Chat`
value, so keep the value each call returns. The
[`Jido.Chat` reference](https://hexdocs.pm/jido_chat/1.3.0/Jido.Chat.html)
lists every handler type.

### Answer webhooks from your endpoint

`handle_webhook_request/4` verifies and parses a request, runs handlers, and
returns a `Jido.Chat.WebhookResponse` for your endpoint to send back. Because
the `Jido.Chat` value changes on every request, this example keeps it in an
Elixir `Agent` process. Handlers run inside that process, so keep them short.
Save as `webhook.exs`.

```elixir
chat =
  Jido.Chat.new(user_name: "helpdesk", adapters: %{console: Console.Adapter})
  |> Jido.Chat.on_new_mention(fn thread, _incoming -> Jido.Chat.Thread.post(thread, "On it.") end)

{:ok, store} = Agent.start_link(fn -> chat end)

handle = fn request ->
  Agent.get_and_update(store, fn chat ->
    {:ok, chat, _event, response} = Jido.Chat.handle_webhook_request(chat, :console, request)
    {response, chat}
  end)
end

request = %{payload: %{"room" => "support", "user" => "ada", "id" => "m-7", "text" => "@helpdesk hi"}}

for label <- ["first", "redelivery"] do
  response = handle.(request)
  IO.inspect({response.status, response.body}, label: label)
end
```

It prints:

```text
[support] On it.
first: {200, %{ok: true}}
redelivery: {200, %{ok: true}}
```

The platform retried message `m-7`, and the handler did not run again. The
value remembers the last 1,000 message IDs; pass
`metadata: %{dedupe_limit: 5_000}` to `Jido.Chat.new/1` to change that. In
Phoenix or Plug, build the request from the connection's headers and decoded
body, and send `response.status` and `response.body`.
[`handle_webhook_request/4`](https://hexdocs.pm/jido_chat/1.3.0/Jido.Chat.html#handle_webhook_request/4)
documents the request and response fields.

### Post cards that fall back to text

`Jido.Chat.Card` builds a structured message with fields and buttons. An
adapter that implements `post_message/3` receives the whole card. The console
adapter does not, so core sends the card's text fallback instead. Save as
`card.exs`.

```elixir
alias Jido.Chat.Card

card =
  Card.new(%{title: "Deploy finished"})
  |> Card.add(Card.fields([Card.field("Service", "billing"), Card.field("Version", "2.4.0")]))
  |> Card.add(Card.actions([Card.button("Roll back", "rollback")]))

chat = Jido.Chat.new(adapters: %{console: Console.Adapter})
thread = Jido.Chat.thread(chat, :console, "ops")

{:ok, sent} = Jido.Chat.Thread.post(thread, %{card: card})
IO.inspect(sent.id)
```

It prints:

```text
[ops] Deploy finished

Service: billing

Version: 2.4.0

Roll back
"reply-1"
```

Slack's adapter implements `post_message/3`, so it receives the card itself.
Pass `%{markdown: "**Build** passed"}` to post Markdown the same way. When a
user clicks a button, the adapter
reports an action event that `Jido.Chat.on_action/3` handles by its action ID.
The [`Jido.Chat.Card` reference](https://hexdocs.pm/jido_chat/1.3.0/Jido.Chat.Card.html)
covers tables, selects, charts, and images.

### Stream a reply into one message

Language models return text in chunks. `Jido.Chat.Adapter.stream/4` turns a
stream of chunks into one message. Adapters with native streaming, such as
Telegram in private chats, render it themselves. Here core falls back to
posting a placeholder and editing it as chunks arrive. Save as `stream.exs`.

```elixir
chunks = Stream.map(["Checking", " the logs", "... done."], & &1)

{:ok, response} = Jido.Chat.Adapter.stream(Console.Adapter, "support", chunks)
IO.inspect(response.message_id)
```

It prints:

```text
[support] Working...
[support] (edit reply-1) Checking
[support] (edit reply-1) Checking the logs
[support] (edit reply-1) Checking the logs... done.
"reply-1"
```

The fallback renders each snapshot as safe Markdown, closing unfinished
emphasis, links, and code fences. Inside a handler,
`Jido.Chat.Thread.post(thread, chunks)` does the same for a list of chunks; in
1.3.0 it rejects a lazy `Stream` with `{:error, :invalid_postable}`, so pass
streams to `Jido.Chat.Adapter.stream/4`. Its
[reference](https://hexdocs.pm/jido_chat/1.3.0/Jido.Chat.Adapter.html#stream/4)
covers the fallback modes and placeholder text.

### React to edits, deletes, and reactions

Edits, deletes, and reactions arrive as `Jido.Chat.EventEnvelope` values with
their own handlers. An edit never triggers new-message handlers, so a bot that
edits its own messages can't loop. A platform adapter builds these envelopes
in `parse_event/2`; this script passes them to `route_event/4` directly. Save
as `events.exs`.

```elixir
chat =
  Jido.Chat.new(adapters: %{console: Console.Adapter})
  |> Jido.Chat.on_message_updated(fn e -> IO.puts("edited #{e.message_id}: #{e.message.text}") end)
  |> Jido.Chat.on_message_deleted(fn e -> IO.puts("deleted #{e.message_id}") end)
  |> Jido.Chat.on_reaction(fn e -> IO.puts("#{e.emoji} on #{e.message_id}") end)

events = [
  %{event_type: :message_updated, payload: %{message_id: "m-1", message: %{text: "fixed typo"}}},
  %{event_type: :message_deleted, payload: %{message_id: "m-1"}},
  %{event_type: :reaction, payload: %{message_id: "m-2", emoji: "thumbsup", added: true}}
]

for event <- events do
  {:ok, _result} = Jido.Chat.route_event(chat, :console, Map.put(event, :thread_id, "console:ops"))
end
```

It prints:

```text
edited m-1: fixed typo
deleted m-1
thumbsup on m-2
```

Duplicate-delivery policy and lookups of stored messages belong to your
application. The
[`Jido.Chat.Adapter` reference](https://hexdocs.pm/jido_chat/1.3.0/Jido.Chat.Adapter.html)
lists the event types an adapter can report.

### Turn chat history into LLM messages

`Jido.Chat.AI.to_messages/2` converts chat messages into the role and content
maps that LLM clients expect. Messages from the bot (`is_me: true`) become
`"assistant"`, and image attachments become image parts. It makes no network
call. Save as `history.exs`.

```elixir
history = [
  %{text: "Is invoice 1042 paid?", author: %{user_id: "u1", user_name: "ada"}},
  %{text: "Yes, on May 3.", author: %{user_id: "bot", user_name: "helpdesk", is_me: true}}
]

messages = Jido.Chat.AI.to_messages(history, include_names: true)

IO.inspect(
  messages == [
    %{role: "user", name: "ada", content: "Is invoice 1042 paid?"},
    %{role: "assistant", name: "helpdesk", content: "Yes, on May 3."}
  ]
)
#=> true
```

The [`Jido.Chat.AI` reference](https://hexdocs.pm/jido_chat/1.3.0/Jido.Chat.AI.html)
covers text attachments and custom transforms.

### Save and restore bot state

`Jido.Chat.to_map/1` turns the `Jido.Chat` value, including subscriptions and
thread state, into a JSON-safe map, and `from_map/1` restores it. Store it
between requests or across restarts. This script writes nothing to disk. Save
as `state.exs`.

```elixir
chat =
  Jido.Chat.new(user_name: "helpdesk", adapters: %{console: Console.Adapter})
  |> Jido.Chat.subscribe("console:support")
  |> Jido.Chat.put_thread_state("console:support", %{ticket: "T-42"})

json = chat |> Jido.Chat.to_map() |> Jason.encode!()
restored = json |> Jason.decode!() |> Jido.Chat.from_map()

IO.inspect({Jido.Chat.subscribed?(restored, "console:support"), Jido.Chat.thread_state(restored, "console:support")})
```

It prints `{true, %{"ticket" => "T-42"}}`. JSON has no atoms, so atom keys in
thread state come back as strings. Handlers are functions and are not
serialized: register them again on the restored value. See
[`Jido.Chat.to_map/1`](https://hexdocs.pm/jido_chat/1.3.0/Jido.Chat.html#to_map/1).

### Test an adapter with the Adapter Test Kit

`Jido.Chat.AdapterTestKit` generates ExUnit tests that check an adapter's
capability declarations, plus helpers for your own tests. It needs no platform
SDK or account. Save as `test/console_adapter_test.exs` and run
`mix test test/console_adapter_test.exs`.

```elixir
defmodule Console.AdapterTest do
  use Jido.Chat.AdapterTestKit, adapter: Console.Adapter, async: true

  test "a webhook payload becomes a message event" do
    payload = %{"room" => "support", "user" => "ada", "id" => "m-1", "text" => "hi"}
    request = webhook_request(adapter_name: :console, payload: payload)

    envelope = assert_webhook_event(@adapter, request)
    assert envelope.event_type == :message
    assert envelope.payload.text == "hi"
  end

  test "send_message returns a normalized response" do
    result = Jido.Chat.Adapter.send_message(@adapter, "support", "Hello")
    assert_capability_result(@adapter, :send_message, result)
  end
end
```

All 4 tests pass: the kit's 2 generated conformance tests and the 2 above.
The send test prints `[support] Hello`. The
[Adapter Test Kit guide](https://hexdocs.pm/jido_chat/1.3.0/adapter_test_kit.html)
covers factories, the mock transport, and capability-gated tests.

## When to use something else

- If your bot only ever talks to one platform and needs features outside the
  shared contract, its own SDK, such as `ex_gram` for Telegram or `nostrum`
  for Discord, gives you everything without a translation layer.
- If you need supervised ingress, delivery queues, and retries built in,
  [`jido_messaging`](https://hex.pm/packages/jido_messaging) 1.1.1 provides
  them on top of Jido Chat and Jido 2.x. Its repository is archived, so it
  gets no further fixes; for new work, supervise Jido Chat in your own
  application instead.
- If you build in TypeScript, use the
  [Vercel Chat SDK](https://www.chat-sdk.dev/docs) that Jido Chat follows.

## Documentation

- [`Jido.Chat`](https://hexdocs.pm/jido_chat/1.3.0/Jido.Chat.html): the
  `Jido.Chat` value, handler registration, and webhook and event routing.
- [`Jido.Chat.Adapter`](https://hexdocs.pm/jido_chat/1.3.0/Jido.Chat.Adapter.html):
  every adapter callback, capability statuses, and fallbacks.
- [`Jido.Chat.Thread`](https://hexdocs.pm/jido_chat/1.3.0/Jido.Chat.Thread.html):
  posting, editing, files, history, and per-thread state.
- [Adapter Test Kit guide](https://hexdocs.pm/jido_chat/1.3.0/adapter_test_kit.html):
  conformance tests and mocks for adapter packages.
- [Authentication contract](https://github.com/agentjido/jido_chat/blob/v1.3.0/guides/authentication.md):
  interactive pairing requests, phases, and host responsibilities.
- [Telegram adapter](https://hexdocs.pm/jido_chat_telegram/1.3.0/readme.html):
  bot setup, polling, streaming, and Telegram-only features.

## Versions and support

- **Current release:** 1.3.0, installed with `{:jido_chat, "~> 1.3"}`. The
  1.x line follows Semantic Versioning, so 1.x releases don't break the
  public API.
- **Elixir and OTP:** Jido Chat requires Elixir `~> 1.18`. CI for 1.3.0
  tested Elixir 1.18 on OTP 27 and 28, Elixir 1.19 on OTP 28, and Elixir 1.20
  on OTP 29.
- **Fixes:** 1.x releases come from the `v2.x` branch and get bug and
  security fixes, like the 1.x adapter packages. New work targets 3.0 on
  `main`. No end date for 1.x fixes has been announced.
- **Security:** report vulnerabilities privately through
  [GitHub private vulnerability reporting](https://github.com/agentjido/jido_chat/security/advisories/new),
  never in a public issue. The
  [security policy](https://github.com/agentjido/jido_chat/blob/main/SECURITY.md)
  lists supported versions and what to expect.
- **Changes:** release notes are in the
  [changelog](https://hexdocs.pm/jido_chat/1.3.0/changelog.html).

## Community and contributing

Ask questions and share what you build on [Discord](https://jido.run/discord).
Report bugs in [GitHub issues](https://github.com/agentjido/jido_chat/issues).
Read [CONTRIBUTING.md](https://github.com/agentjido/jido_chat/blob/main/CONTRIBUTING.md)
before opening a pull request.

## License

Jido Chat is released under the
[Apache License 2.0](https://github.com/agentjido/jido_chat/blob/main/LICENSE).
