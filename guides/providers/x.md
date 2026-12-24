# Jido Chat X

The X adapter handles Direct Messages. Add `:xdk_elixir` for the default
transport. See the [provider setup guide](../providers.md) for the
dependency version.

## Client setup

Provider resources stay in the local immutable Client value. They do not enter
request, result, or inbound Signals.

```elixir
client =
  Jido.Chat.Client.new!(Jido.Chat.X.Adapter,
    id: "support-x",
    config: [xdk_client: my_xdk_client]
  )
```

The host owns X authentication and the `Xdk` client lifecycle. Start a Finch
pool in your supervision tree, for example `{Finch, name: MyApp.XFinch}` or
`Xdk.child_spec(name: MyApp.XFinch)`, then build an OAuth 1.0 user-context
client and supply it as `:xdk_client`:

```elixir
credentials =
  OAuther.credentials(
    consumer_key: System.fetch_env!("X_CONSUMER_KEY"),
    consumer_secret: System.fetch_env!("X_CONSUMER_SECRET"),
    token: System.fetch_env!("X_ACCESS_TOKEN"),
    token_secret: System.fetch_env!("X_ACCESS_TOKEN_SECRET")
  )

my_xdk_client = Xdk.new(finch: MyApp.XFinch, auth: {:oauth1, credentials})
```

The adapter starts no process. Without `:xdk_client`, a request through the
default transport fails as `not_attempted`. To replace the XDK transport, for
example in tests, implement the `Jido.Chat.X.Transport` behaviour, including
`fetch_participant_messages/2`, and pass it as `transport: MyTransport` to
`Jido.Chat.Client.new!/2`.

### Client config

| Key | Purpose |
| --- | --- |
| `:xdk_client` | The host's `Xdk` client (required for the default transport) |
| `:expansions`, `:dm_event_fields`, `:user_fields`, `:media_fields` | X API v2 field options sent with fetches |

Per-call `options:` are merged over the Client config. Only these keys reach
XDK queries. The request's `cursor` and `limit` alone choose a history page;
raw `:pagination_token` and `:max_results` in config are ignored. Request
deadlines come from the host's Finch pool (Finch defaults: 15 s receive,
5 s pool checkout).

Put the app's consumer secret in `credentials: %{consumer_secret: ...}` to use
`Jido.Chat.X.Webhook`.

## Rooms

X has two room forms:

- a numeric X user id, such as `"12345"`, for a one-to-one DM with that user;
- `"conversation:<dm_conversation_id>"` for an existing DM conversation.

Sending and history requests use the participant endpoints for a user id and
the conversation endpoints for a `conversation:` room. Inbound messages use the
conversation form when X includes a conversation id and the sender's user id
otherwise. `fetch_message` with a `conversation:` room returns `not_found` for
an event from another conversation.

## Typed operations

Use Jido Chat operations with the configured Client:

```elixir
{:ok, sent} = Jido.Chat.send_text(client, x_user_id, "Hello")

{:ok, page} =
  Jido.Chat.Signal.Policy.new!(Jido.Chat.Signal.FetchMessages, %{
    "client_id" => client.id,
    "request_id" => "history-1",
    "room_id" => "conversation:12345",
    "limit" => 50
  })
  |> then(&Jido.Chat.execute(client, &1))
```

The page result has `messages`, `next_cursor` and `complete`. To read the next
page, pass the previous `next_cursor` as the request `cursor`. History lists
only message events; X participant join and leave events are skipped. A page
without `data` is an empty complete page.

The adapter supports these native operations:

- `send_message`
- `delete_message`
- `fetch_message`
- `fetch_messages`
- `open_dm`, which returns the user id as the room without a provider call,
  because X creates the conversation on the first message

All other core operations return a typed `not_attempted` result without
provider I/O.

Incoming facts and fetched messages carry `media` for DM attachments: from
Account Activity `message_create.message_data.attachment.media` and from X API
v2 `attachments.media_keys` joined with `includes.media`. Each item has a
`url` resource reference, `kind`, the MIME type when known, dimensions,
`duration` in seconds and the X media key in `metadata["x"]`. Request
`expansions: ["attachments.media_keys"]` and the media fields you need.
Event ids prefer `dm_event_id` over `id`.

## Errors

| XDK result | Code | Outcome |
| --- | --- | --- |
| `ApiError` 401, 403, 404 | `unauthorized`, `forbidden`, `not_found` | `rejected` |
| `RateLimitError` | `rate_limited` with `retry_after_ms` | `rejected` |
| Other `ApiError` 4xx | `provider_failure` | `rejected` |
| `ApiError` 5xx, other `TransportError` | `provider_failure` | `unknown` |
| `TransportError` timeout | `timeout` | `unknown`: X may have received the request |
| Refused or unresolved connection, missing `:xdk_client` | `provider_failure` | `not_attempted` |
| `DecodeError`, malformed results | `invalid_provider_result` | `unknown` |

## Inbound delivery

For Account Activity webhooks, configure a host endpoint and subscribe the
authenticated X account. `Jido.Chat.X.Webhook` checks requests without I/O;
the host owns routing, acknowledgements and responses:

```elixir
# GET: answer the challenge-response check (CRC).
{:ok, %{"response_token" => _} = body} = Jido.Chat.X.Webhook.crc_response(client, params["crc_token"])

# POST: verify x-twitter-webhooks-signature over the raw body before decoding.
:ok = Jido.Chat.X.Webhook.verify(client, headers, raw_body)
{:ok, delivery} = Jido.Chat.normalize(client, Jason.decode!(raw_body))

Enum.each(delivery.signals, fn signal ->
  # Apply the fact through the host-owned Jido Chat runtime or application flow.
end)
```

Both read `credentials.consumer_secret` and return
`{:error, :missing_consumer_secret}` without it. `verify/3` returns
`{:error, :invalid_signature}` for an absent or wrong header, and
`crc_response/2` returns `{:error, :missing_crc_token}` for an empty token.

The normalized input can be an Account Activity payload with
`direct_message_events`, an X API v2 page with `data` or `dm_events`, a map
with one `dm_event`, a single event, or a list of these. Atom-keyed events
normalize like string-keyed ones.

Normalization is deterministic. It keeps provider item order, gives each item
a stable identity, and turns each unsupported or malformed provider item into
an explicit normalization-failure fact without dropping the other items.

## Features from V2

Ported: inbound and fetched media, and webhook signature and CRC checks.

Not ported:

- File sends. V2 `send_file` appended `filename: url` lines to the DM text.
  V3 `SendFile` delivers a file, and a link in text is not an attachment;
  real DM media needs the X media upload flow, which this adapter does not
  wrap. `send_file` stays unsupported.
- Rich posts. X DMs are plain text. V2 rendered Markdown, attachment links
  and a `Replying to <id>:` line into the text; V3 sends the request `text`
  unchanged and has no DM reply target to map `reply_to_id` to.
- `handle_webhook/3` and `format_webhook_response/2`, removed by design: the
  host routes requests with `Jido.Chat.X.Webhook` and `Jido.Chat.normalize/3`.

## Runtime ownership

Jido Chat core owns the optional managed Room and provider runtime. This
adapter owns only X request mapping, response mapping, and input normalization.
It does not start a listener, room process, persistence process, or second
messaging tree.

## Offline checks

```bash
mix test
mix test.contracts
mix quality
mix docs -f html -f markdown
```

Normal tests use fixed transports and make no X request. Live tests are tagged
and excluded by default.

## Live checks

The shared live suite registers all 38 baseline cases and reports unsupported
cases. Set the OAuth 1.0 credentials in `X_CONSUMER_KEY`, `X_CONSUMER_SECRET`,
`X_ACCESS_TOKEN` and `X_ACCESS_TOKEN_SECRET` (see `.env.example`) for A02, the
read-only XDK identity check. Live tests stay tagged `:live` and opt-in.

```bash
JIDO_CHAT_LIVE_PROVIDERS=x mix test test/live/x_test.exs --only live_baseline
```

To enable DM writes, set `RUN_LIVE_X_SEND_TESTS=true` and
`X_TEST_RECIPIENT_ID` to a dedicated numeric test user ID. P01 and A07 leave
their test DMs in the conversation. P13 and A01 send a test DM, read it back,
and delete it only after checking the event ID, conversation ID, sender,
and exact text. A failed ownership check leaves the DM in place.

P21 requires a host-owned Account Activity webhook and a fresh test message
from a separate sender. The shared suite has no live webhook fixture for X.

## Documentation

Run `mix docs -f html -f markdown`. The command creates HTML documentation and
`doc/llms.txt`.
