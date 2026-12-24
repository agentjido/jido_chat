# Jido Chat Signal

Use the Signal Messenger adapter with `signal-cli`. Add `:req` for the
default JSON-RPC transport, or select the CLI transport to call your local
executable directly. See the [provider setup guide](../providers.md).

## Client and operations

Create an immutable client. Store the Signal account identity in
`credentials`. Store endpoint, executable, and transport policy in `config`.

```elixir
client = Jido.Chat.Client.new!(Jido.Chat.Signal.Adapter,
  id: "support-signal",
  credentials: %{account: System.get_env("SIGNAL_ACCOUNT")},
  config: [
    endpoint: System.get_env("SIGNAL_RPC_ENDPOINT"),
    executable: System.get_env("SIGNAL_CLI_PATH") || "signal-cli"
  ]
)

{:ok, result} = Jido.Chat.send_text(client, "+15555550100", "Hello from Jido")
message_id = result.data["result"]["id"]
```

The native operations are `send_message`, `send_file`, and `fetch_metadata`.
All other core operations are explicitly unsupported and stop before provider
I/O.

- Rooms are a peer's number or UUID, or `group:<group id>`.
- `fetch_metadata` returns `kind: "direct"` for a peer room without provider
  I/O. For a group room it calls the transport's `list_groups/2`
  (`listGroups`) and returns `kind: "group"` with the group's name, or
  `not_found` when the account is not a member.
- `reply_to_id` quotes the original message. A direct reply quotes the peer.
  signal-cli needs the original author for a quote, so a group reply is sent
  unquoted unless the private `quote_author` option names the sender. The
  result carries `reply_to_id` only when the quote was sent.
- Signal has no threads; a group is its own room. A request's `thread_id` is
  accepted for portability, but it is not sent and not echoed in the result.
- `send_file` sends one attachment from inline `content_base64` or a local
  file reference. Signal cannot send a remote URL, so a `url` reference or an
  `http(s)` file ID fails with `unsupported` before I/O.

## Client config

| Key | Default | Purpose |
| --- | --- | --- |
| `:endpoint` | `SIGNAL_RPC_ENDPOINT` or `http://127.0.0.1:8080/api/v1/rpc` | JSON-RPC daemon URL |
| `:req_options` | `[]` | Extra Req options; Req's 15 s receive timeout ends a stalled send |
| `:http_receive_timeout_ms` | receive wait + 5 s, at least 15 s | HTTP deadline for JSON-RPC `receive` |
| `:executable` | `SIGNAL_CLI_PATH` or `signal-cli` | CLI transport executable |
| `:config_path` (or `:config`) | none | signal-cli `-c` directory |
| `:receive_timeout_s` (or `:timeout_s`) | `1` for the CLI | Receive wait in seconds |
| `:max_messages` | none | Receive batch size |
| `:ignore_attachments`, `:ignore_stories`, `:ignore_avatars`, `:ignore_stickers`, `:send_read_receipts` | `false` | CLI receive flags |
| `:quote_author`, `:quote_message` | none | Private reply options |

Per-call `options:` are merged over the Client config.

## Errors

| Provider result | Code | Outcome |
| --- | --- | --- |
| HTTP 401, 403, 404, 429 from the daemon | `unauthorized`, `forbidden`, `not_found`, `rate_limited` | `rejected` |
| Other JSON-RPC errors below HTTP 500 | `provider_failure` | `rejected` |
| Request timeout | `timeout` | `unknown`: the message may have been sent |
| Refused connection, missing executable, invalid file source | `provider_failure` | `not_attempted` |
| Remote file source | `unsupported` | `not_attempted` |
| HTTP 5xx, a failed `signal-cli` command, other transport failures | `provider_failure` | `unknown` |

## Inbound polling

Start the Signal daemon in manual receive mode for JSON-RPC polling.

```sh
signal-cli -a +15555550100 daemon --http=127.0.0.1:8080 --receive-mode manual --no-receive-stdout
```

`Jido.Chat.Signal.Source` is a receive-only polling Source for the shared Jido
Chat Sensor. It supports both the CLI and JSON-RPC transports. The Source passes
the account as a distinct private argument and passes only client config and
polling policy in the option list.

The Source normalizes receive batches into ordered `MessageReceived` and
`NormalizationFailed` Signals. signal-cli removes messages once `receive`
returns them, so the Source never drops a batch for one item: a malformed,
unsafe or oversized message becomes a `NormalizationFailed` fact, and a batch
over the delivery size, Signal count or failure count limit is normalized in
smaller deliveries. The normalizer has no catch-all; a defect raises and
`Jido.Chat.normalize/3` reports it as `:adapter_failure`. Its key includes the
transport, account, endpoint, executable, and CLI config path so separate
provider identities do not share a polling process.

Jido Chat core owns the managed Sensor, Rooms, provider declarations, bridges,
storage, and application Signal Bus. This package starts no managed process
tree by itself.

## Features from 1.x

Ported: `fetch_metadata` (1.x served it as a fallback) and group listing,
which v3 uses for group names through the transports' `list_groups/2`.

Not ported:

- A host-facing group listing operation. v3 core has no operation for it;
  call `list_groups/2` on the transport directly.
- Several files in one message. v3 `SendFile` carries exactly one `source`,
  and `SendMessage` has no attachments.
- Using `groupV2.masterKey` as a room ID, raw payloads, attachment sizes and
  `sourceDevice` in inbound data, `listener_child_specs/2`, and
  `PollingWorker`, removed by design. Use `Jido.Chat.Signal.Source` with the
  core Sensor.

## Transport choices

- `Jido.Chat.Signal.Transport.JsonRpcClient` uses a `signal-cli daemon --http`
  endpoint.
- `Jido.Chat.Signal.Transport.CliClient` runs one local `signal-cli` command
  for each send or receive request.

Signal does not provide an official bot API. Protect account files and local
daemon endpoints. Do not put account identity or raw provider data in Signal
payloads or logs.

## Checks

Run `mix test`, `mix test.contracts`, and `mix quality`. The shared live suite
registers all 38 baseline cases and reports unsupported cases. Set
`SIGNAL_ACCOUNT` and `SIGNAL_TEST_RECIPIENT` to dedicated test identities.
Set `SIGNAL_TRANSPORT=rpc` with `SIGNAL_RPC_ENDPOINT` for a running daemon, or
set `SIGNAL_TRANSPORT=cli` with `SIGNAL_CLI_PATH` for the local executable.
The send cases leave their messages in the test conversation. The attachment
cases verify the bytes submitted to signal-cli and its send response.
A14 uses a temporary local file and requires the CLI transport.

```sh
JIDO_CHAT_LIVE_PROVIDERS=signal mix test test/live/signal_test.exs --only live_baseline
```

P21 also requires `RUN_LIVE_SIGNAL_RECEIVE_TESTS=true` and
`SIGNAL_TEST_SENDER`. Set the sender to the UUID reported by signal-cli, or to
the phone number if the envelope contains no UUID. Use a dedicated receiving
account with no other receiver. When the test prints `SIGNAL_INPUT_READY`,
send the displayed text from the separate test account.

```sh
JIDO_CHAT_LIVE_PROVIDERS=signal RUN_LIVE_SIGNAL_RECEIVE_TESTS=true \
  mix test test/live/signal_test.exs --only live_case:P21
```
