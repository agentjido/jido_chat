# Jido Chat WhatsApp

The WhatsApp provider connects a WhatsApp linked device (WhatsApp Web
multi-device) to Jido Chat. It uses [Amarula](https://hex.pm/packages/amarula)
for the protocol connection. See the [provider setup guide](../providers.md).

It supplies:

- `Jido.Chat.WhatsApp.Adapter`, a stateless adapter for outbound requests;
- `Jido.Chat.WhatsApp.Source`, a push Source for the shared Chat Sensor;
- `Jido.Chat.WhatsApp.ConnectionWorker`, one linked-device connection;
- owner-scoped QR pairing through `Jido.Chat.Adapter.authenticate/4`, and
  `mix jido_chat.whatsapp.pair` for a terminal;
- opaque, client-scoped media references.

## Setup

Add the optional dependency:

```elixir
{:amarula, "~> 0.6.2"}
```

Without it, every operation returns
`{:error, {:not_attempted, {:missing_dependency, :amarula}}}` before any I/O.

Starting `:jido_chat` starts no WhatsApp process. The host supervises the shared
Amarula runtime and, when it uses the split store, the node-local Mnesia session
store:

```elixir
children = [
  {Jido.Chat.WhatsApp, mnesia: [require_ram_schema: true]}
]
```

Omit `:mnesia` when no connection uses `Jido.Chat.WhatsApp.Storage.Split`. The
Mnesia store starts the `:mnesia` application itself; a release that uses it must
include `:mnesia` (for example in the host's `extra_applications`).

## Pair a linked device

For local operator setup, link an account to an Amarula profile by QR code:

```sh
mix jido_chat.whatsapp.pair support --timeout 180
```

Phone-code pairing is disabled because Amarula logs pairing codes.

An application runs pairing with `Jido.Chat.Adapter.authenticate/4`. The host
authorizes every call, supplies a non-nil owner ID, and passes trusted options:
`:supervisor` (a DynamicSupervisor), `:owner` (a monitored process),
`:attempt_id` (a stable string), `:context` (opaque host data) and `:sink_mfa`
(the private persistence callback). Optional keys are `:transport`,
`:connect_opts`, `:ttl_ms` (default 180,000) and `:volatile_namespaces`.

| Request | Effect |
| --- | --- |
| `%{op: :begin}` | Starts a session; returns `:pending` before the QR exists. |
| `%{op: :status, session: s}` | Returns the challenge, account, or saved state. |
| `%{op: :retry, session: s}` | Reconnects or rereads identity; keeps the session. |
| `%{op: :confirm, session: s, account_id: phone}` | Saves the displayed account. |
| `%{op: :cancel, session: s}` | Destroys the provisional session. |

Phases are `:pending`, `:challenge` (with `%{type: :qr, value: qr}`),
`:authenticated` (with `%{external_id: phone, display_name: name}`), `:saved`,
`:failed` and `:cancelled`. Errors are sanitized atoms such as `:unauthorized`,
`:pairing_unavailable`, `:pairing_expired`, `:identity_not_ready`,
`:identity_changed` and `:save_failed`.

On confirmation the session freezes its temporary storage and calls the sink
with a `Jido.Chat.WhatsApp.Pairing.Request` whose request is
`%{op: :persist, attempt_id: id, account: account, credentials: records}`.
Persistence must be idempotent for the attempt ID and return
`{:ok, %{receipt: %{id: id, name: name}, binding: binding, runtime: runtime}}`.
The session then seeds volatile records into Mnesia and sends
`%{op: :start, runtime: %{binding: b, runtime: r, connection_options: opts}}`.
Activation failure keeps the receipt and reports `runtime_pending: true`.
Callbacks are bounded to ten seconds and the remaining session lifetime.

## Client and configuration

```elixir
client =
  Jido.Chat.Client.new!(Jido.Chat.WhatsApp.adapter(),
    id: "support-whatsapp",
    config: [profile: "support"]
  )

{:ok, sent} = Jido.Chat.send_text(client, "15551234567@s.whatsapp.net", "Hello")
```

Per-call `options:` are merged over `client.config`. Operations never open a
connection; the selected profile must already be running.

| Key | Meaning |
| --- | --- |
| `:profile` | Amarula profile of a running linked device. |
| `:conn` / `:connection` | Explicit connection handle, used instead of `:profile`. |
| `:quoted`, `:mentions` | Amarula reply and mention options for text sends. |
| `:caption`, `:seconds`, `:ptt`, `:ptv`, `:view_once`, `:file_name`, `:filename`, `:title` | Media send options. Options the media kind does not use are dropped. |
| `:status` / `:action` | StartTyping state: `composing`, `recording` or `paused`. |

A room ID is a JID (`...@s.whatsapp.net`, `...@lid` or `...@g.us`) or a bare
phone number. `format: :markdown` converts Markdown to WhatsApp formatting;
other formats send the text unchanged.

## Capabilities

Native operations: `send_message`, `stream_text` (renders the finite stream and
sends one message), `send_file` (image or document), `edit_message`,
`delete_message`, `start_typing`, `fetch_metadata`, `fetch_thread`, `get_user`,
`download_file`, `add_reaction`, `remove_reaction` and `open_dm`. Every other
operation is unsupported and makes no transport call. WhatsApp has no native
extension Actions.

## Inbound events

```elixir
{:ok, sensor} =
  Jido.Chat.Sensor.start_link(
    client: client,
    source: Jido.Chat.WhatsApp.source(),
    emit: "jido.chat.**",
    options: [profile: "support", config: %{sync_history: false, sync_full_history: false}],
    dispatch: {:pid, target: self()}
  )
```

Source options are `:profile`, `:config` (`:storage`, `:storage_root`,
`:sync_history`, `:sync_full_history`, `:qr_timeout`), `:connect_opts`,
`:lifecycle_mfa`, `:lifecycle_opts`, `:identity_timeout_ms` (1..5,000, default
2,500), `:connect_timeout_ms` (1..300,000, default 30,000) and `:push_timeout`.
A connect that does not finish within `:connect_timeout_ms` fails cleanly, and
the connection is stopped if it completes later.

The Source emits `MessageReceived`, `MessageUpdated`, `MessageDeleted`,
`ReactionAdded`, `ReactionRemoved` and `NormalizationFailed`. One malformed item
becomes a `NormalizationFailed` fact. A reply carries the thread ID
`"whatsapp:<chat JID>:<quoted message ID>"` on its received, edited and deleted
facts. Media carries an opaque `resource_ref` for `Jido.Chat.download_file/3`.
Signals never carry credentials, QR data, Amarula structs, media keys or
download URLs.

Inbound batches, including history sync chunks, are admitted in deliveries of
at most 100 items and split further when a delivery is over 1 MiB or has more
than 20 `NormalizationFailed` facts. A room ID that is empty, over 2,048 bytes
or not UTF-8 makes only its own item a `NormalizationFailed` fact.

A `:lifecycle_mfa` callback receives sanitized connection status maps with
`category: :connection_lifecycle` and a `presentation`. It is not a chat Signal
path. Events include `:input_dropped` (the Sensor or admission callback did not
accept a delivery; the worker keeps running), `:storage_unavailable` and
`:error`. After a managed storage outage the worker reconnects once storage is
ready; if that connect fails it reports `:error` with `status: :failed` and
does not retry, because repeated linked-device connects risk an account ban.
Call `ConnectionWorker.reconnect/1` to try again.

## Storage

Connection storage is explicit: an Amarula storage spec in `config.storage`, a
file root in `config.storage_root`, or the split store built from a saved host
binding with `Jido.Chat.WhatsApp.connection_options/2`. The split store keeps
`session` and `sender_key` records in Mnesia and sends every other request to
the host sink as a `Jido.Chat.WhatsApp.Storage.Request` (`:get`, `:put`,
`:delete`, `:delete_namespace`, `:clear`, `:list_keys`). Hosts authorize each
request, including the `__binding_check__` namespace.

`Jido.Chat.WhatsApp.cleanup_connection/2` clears one profile without opening a
connection. Normal worker shutdown keeps credentials;
`ConnectionWorker.logout/1` unlinks the device and clears them.

## Errors

| Situation | Result |
| --- | --- |
| `amarula` not installed | `{:not_attempted, {:missing_dependency, :amarula}}` |
| No running connection, invalid room, file or options | `{:not_attempted, reason}` |
| Unsupported destination (newsletter, status, bot) | `{:not_attempted, :unsupported}` |
| Media HTTP 401, 403, 404/410, 429 | `{:rejected, :unauthorized \| :forbidden \| :not_found \| :rate_limited}` |
| Amarula `:not_found` or another provider rejection | `{:rejected, reason}` |
| Timeout or lost connection after the send started | `{:unknown, :timeout, %{}}` or `{:unknown, :provider_failure, %{}}` |

Jido Chat reports these as failure Signals with `outcome` `not_attempted`,
`rejected` or `unknown`. An `unknown` send may have been delivered; do not retry
it blindly. Transport error data is never logged.

## Known limitations

If storing a new pairing fails and the pairing session then expires or is
cancelled, the device can stay linked on the phone until the user removes it.

## Live tests

Live tests are tagged `:live` and excluded by default. They need a paired
profile and `RUN_LIVE_WHATSAPP_TESTS=true`, `WHATSAPP_PROFILE` and
`WHATSAPP_TEST_JID`.
