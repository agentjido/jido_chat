# Jido Chat Discord

Add `:req` for the default REST transport. Add `:mint` and `:mint_web_socket`
for the default Gateway Source. See the [provider setup guide](../providers.md)
for dependency versions.


Build a Client, then execute Chat Actions with request Signals. Client construction
starts no connection. HTTP calls use the token in that Client. The host starts
and stops each receive process.

Before the first call, create an application in the Discord developer portal,
add a bot, copy its token into `DISCORD_BOT_TOKEN`, and invite the bot to a
server with permission to view the channel and send messages.

```elixir
client = Jido.Chat.Client.new!(Jido.Chat.Discord.Adapter,
  id: "discord/test",
  credentials: %{token: System.fetch_env!("DISCORD_BOT_TOKEN")}
)

case Jido.Chat.send_text(client, System.fetch_env!("DISCORD_TEST_CHANNEL_ID"), "Hello from Jido") do
  {:ok, completed} -> completed.data["result"]["id"]
  {:error, %Jido.Chat.Error{code: :rate_limited, signal: failed}} -> failed.data["retry_after_ms"]
  {:error, error} -> error
end
```

## Agent connection

Add this connection to the existing Agent `chat` block. The Agent must use
`Jido.Chat.Plugin`. Environment references are resolved when the Agent starts.
The host loads `.env`; the adapter does not load credentials in production.

```elixir
connection :discord do
  client Jido.Chat.Discord.Adapter,
    id: "discord/test",
    credentials: %{token: env("DISCORD_BOT_TOKEN")}

  rooms [env("DISCORD_TEST_CHANNEL_ID")]
  commands [Jido.Chat.SendMessage]
  source Jido.Chat.Discord.Source, emit: "jido.chat.message.received"
end
```

The shared Plugin owns `Jido.Chat.Sensor`. Use normal Agent routes for received
facts. A reply Action builds a `Jido.Chat.Signal.SendMessage` with
`context.chat.client_id`, the incoming room, and a new request ID. It emits that
command. Route `"jido.chat.command.*"` to `Jido.Chat.Plugin.Execute` with
`emits: []`. Route completion and failure Signals to host Actions as needed.
The host reply Action must filter bot messages to prevent reply loops. See
`test/support/providers/discord/live_agent.ex` for the Agent, reply Action, and
routes that the live receive test uses.

## Explicit receive process

For a host without the Chat Plugin:

```elixir
{:ok, sensor} = Jido.Chat.Sensor.start_link(
  client: client,
  source: Jido.Chat.Discord.Source,
  emit: "jido.chat.message.received",
  rooms: [System.fetch_env!("DISCORD_TEST_CHANNEL_ID")],
  dispatch: {:pid, target: self()},
  options: [intents: 46593]
)
```

Source options such as `intents` and `interaction_sink` go in the Sensor's
`options` list.

The Source starts one linked Mint WebSocket worker. It returns before it sends
input to the Sensor. It uses Gateway v10 JSON, heartbeats, ACK checks, session
resume, and bounded reconnect delay. It closes the socket when it stops.
It starts no Nostrum application and uses no application-wide bot token.

Default Gateway intents are `46593`: guilds, guild messages and reactions,
direct messages and reactions, and message content. Message Content is a
privileged intent: enable it on the bot's page in the Discord developer portal,
or the Gateway rejects the connection. Select other intents with
`source Jido.Chat.Discord.Source, emit: "jido.chat.**", options: [intents: value]`.
This Source uses one shard. Bots that require sharding need a different source.

`Source.key/2` hashes the token to prevent duplicate Sensors for the same token.
The Sensor checks the catalog, source, room, and emit pattern. It keeps bounded
in-memory event identities. Admission does not confirm durable storage or a
chat reply. The worker stops on rejected input. A host supervisor can restart
it, but a new worker has no saved Gateway session. No durable replay is promised.

The Source normalizes messages, edits, deletes, reactions, thread creation,
slash commands, components, and modal submissions. It learns active thread
parents from Gateway guild and thread events. A known thread uses its parent
room as `room_id` and its channel ID as `thread_id`. Slash command and component
facts carry the same pair; the core modal submission fact has no `thread_id`.
The private `Jido.Chat.Discord.Interaction` uses the same `room_id`, so answer an
interaction with the fact's `room_id`.

Core edit, delete, reaction, and single-message query requests have no
`thread_id`. Direct SDK calls must use the thread channel as `room_id` for
these operations. A parent-scoped Agent connection needs shared request schema
support before it can use these operations within a thread.

Gateway protocol reference: [Discord Gateway documentation](https://docs.discord.com/developers/events/gateway).

## Native Discord Actions

`Jido.Chat.Discord.operations/0` returns request/Action pairs.
`signal_definitions/0` returns their request, completion, and failure definitions.
`event_definitions/0` lists incoming facts. A Client catalog includes these and
all core Chat definitions. `actions/0` lists the native Actions, and `catalog/0`
builds a catalog of the core and native definitions without a Client.

| Action | Use |
| --- | --- |
| `Jido.Chat.Discord.SendRichMessage` | Send embeds, native components, or TTS. |
| `Jido.Chat.Discord.StartMessageThread` | Start a thread on an existing message. |
| `Jido.Chat.Discord.RespondInteraction` | Respond, defer, update, or open a modal. |

Use each Action through `Jido.Chat.execute(client, request)`, `Jido.Exec`, or
Flow. Data uses string keys and includes `client_id` and `request_id`.
RespondInteraction requires a private `Jido.Chat.Discord.Interaction` in the
`:interaction` execution option. Its Inspect output hides all fields. Bare token
options are not supported: Core execution errors can log option values. For
Gateway input, set the explicit Source option
`interaction_sink: {HostModule, :put, [host_name]}`. The Source calls
`HostModule.put(interaction, host_name)`: the private
`Jido.Chat.Discord.Interaction` comes first, then the extra arguments. The call
happens before normalization and Signal admission. It must return `:ok`
promptly. Failure stops the Source before fact admission.

The host must own a bounded store, room checks, atomic single-use lookup, expiry,
and cleanup. Store the private value outside Signals and Agent state. Pass it to
`Jido.Chat.execute(client, request, options: [interaction: private_control])`.
Set `config: [bot_id: application_id]` on the response Client. The Action checks
the client, configured bot, room, interaction ID, and three-second initial
response deadline. The SDK has no implicit token store. The standard Agent Plugin
does not supply per-interaction private execution options. An explicit host
Action must obtain the private control and run the response. See
`test/support/providers/discord/live_interaction_host.ex`
for the bounded test composition. The worker passes each interaction ID to the
sink once, so a session resume that replays an interaction does not reach the
sink a second time. It remembers the last 1,024 IDs, and a restarted worker
remembers none. Cleanup must also cover failed admission and shutdown.

Neither normalization nor the Source places tokens in Signals. The Source
does not acknowledge or answer interactions.

## HTTP interactions

When the application has an Interactions Endpoint URL, Discord sends
interactions to the host's HTTP server instead of the Gateway. The host owns the
server; `Jido.Chat.Discord.Webhook` handles one request without I/O:

```elixir
result =
  Jido.Chat.Discord.Webhook.handle(client, raw_body, headers,
    interaction_sink: {HostModule, :put, [host_name]}
  )

%{status: status, body: body} = Jido.Chat.Discord.Webhook.response(result)
# Send status with body as JSON, or with no body when body is nil.
```

`handle/4` checks the signature, decodes the JSON body, answers Discord's PING
with `{:ok, :ping}`, and normalizes any other interaction to `{:ok, delivery}`.
The optional sink receives the private `Jido.Chat.Discord.Interaction` before
normalization, as with the Gateway Source; a sink failure returns
`{:error, :interaction_rejected}`. `response/1` returns `200` with a PONG body for
PING, `202` with no body for an accepted interaction, `401` for a bad signature
or missing public key, and `400` otherwise. After a `202`, answer the interaction
within three seconds with RespondInteraction, PostEphemeral, or OpenModal.

`Webhook.verify(client, exact_body, headers)` alone checks the signature. It
reads the application's hex-encoded Ed25519 public key from
`credentials: %{public_key: key}` and returns `:ok`,
`{:error, :invalid_signature}`, or `{:error, :missing_public_key}`. A host that
decodes the body itself can build the private control from the verified input:

```elixir
%Jido.Chat.Discord.Interaction{
  client_id: client.id,
  bot_id: client.config[:bot_id],
  room_id: input["parent_id"] || input["channel_id"],
  interaction_id: input["id"],
  token: input["token"],
  received_at: System.monotonic_time(:millisecond),
  user_id: get_in(input, ["member", "user", "id"]) || get_in(input, ["user", "id"])
}
```

Take `received_at` from `System.monotonic_time(:millisecond)` when the request
arrives; the three-second deadline uses that clock.

## Ephemeral replies and modals

Core `PostEphemeral` and `OpenModal` answer an interaction, so both need a private
`Jido.Chat.Discord.Interaction` in the `:interaction` execution option, with the
same checks as RespondInteraction. Without one they fail with outcome
`not_attempted` and no I/O.

- `PostEphemeral` sends an interaction reply with the ephemeral flag (64). The
  control's `user_id` must equal the request's `user_id`, and its room must equal
  the request's `room_id`. The result is the sent message.
- `OpenModal` opens a Discord modal from a `Jido.Chat.Modal` with one to five
  `text_input` elements. Other element kinds are rejected before I/O. The
  result is `%{"opened" => true, "id" => interaction_id}`; the submission arrives
  as a `jido.chat.modal.submitted` fact.

Neither falls back to a direct message. Use `OpenDm` and `SendMessage` when a
host wants that.

Core Chat supports messages, files, edits, deletes, typing, reactions, direct
rooms, thread creation, message queries, metadata, and downloads. `ListThreads`
returns public archived threads. Its cursor is an archive timestamp; forward
archive scans are unsupported. Message history uses snowflake cursors and
supports forward and backward reads. Streams buffer finite chunks and send one
final message. Discord renders Markdown; HTML requests are rejected. Shared
keyboards map to Discord buttons. Discord applies its own size and row limits.

Files use inline base64 or explicit local file references. Received attachments
use stable `discord://attachment/channel/message/attachment` references.
Downloads fetch a fresh signed URL from Discord. Signed URLs and raw provider
payloads stay out of public Signals. Remote URL uploads are unsupported.

HTTP retries belong to the host. A rate limit rejection returns a failure
Signal with `retry_after_ms`. Do not repeat an operation with an unknown outcome
without a host policy for duplicate side effects.

| Provider result | Code | Outcome |
| --- | --- | --- |
| HTTP 401, 403, 404 | `unauthorized`, `forbidden`, `not_found` | `rejected` |
| HTTP 429 | `rate_limited` with `retry_after_ms` | `rejected` |
| Other HTTP 4xx | `provider_failure` | `rejected` |
| HTTP 5xx or another transport failure | `provider_failure` | `unknown` |
| Request timeout | `timeout` | `unknown`: Discord may have received the request |
| Connection refused, DNS failure, unreachable host | `provider_failure` | `not_attempted` |

## Validation

Use the current local Chat and Jido V3 code:

```sh
mix deps.get
mix format --check-formatted
mix compile --warnings-as-errors
mix test
mix coveralls.json
mix test.contracts
mix covenant.check --static
JIDO_CHAT_LIVE_PROVIDERS=discord mix test test/live/discord_test.exs --include live
JIDO_CHAT_LIVE_PROVIDERS=discord RUN_LIVE_DISCORD_UI=true mix test test/live/discord_test.exs --only live_case:A17-LIVE
```

Default tests exclude `:live`. The coverage gate checks production files and
requires at least 90%. Live tests require `DISCORD_BOT_TOKEN` and
`DISCORD_TEST_CHANNEL_ID`. They check the `agentjido-test` server, make temporary
messages, and delete them after the test. They test public Chat API calls and a
real Gateway → shared Sensor → V3 Agent → Chat reply path. The receive test uses
a bot-generated probe with a strict prefix so it cannot form a reply loop.


The suite reports all 38 baseline case IDs and the additional Discord cases for
pagination, archived threads, and direct lookup and delivery. It reports `unsupported` for
HTML (P03), draft and edit-stream behavior (P05–P07, A05–A06, A08), webhook
status (A03), and the native poll Action (A15). Discord streams send the final
rendered text in one message (P04 and A07).

A17 sends a real message with two buttons and creates a temporary guild slash
command. It replays the button, modal, and slash interactions through the
Gateway worker and verifies each response with a local transport. It then
edits the real message and checks that Discord removed the buttons.

A17-LIVE checks real interaction delivery and responses. In the signed-in
Discord app, open `agentjido-test / bridge`. Wait for `UI_READY`. Click the
callback button, click the modal button, submit `jido-ui-proof`, and run the
command printed by the test. It checks the received Signals, responses within
three seconds, and cleanup of the host's interaction records.

The extra DM delivery probe reports Discord permission rejection separately
from successful OpenDm.
Set `DISCORD_TEST_USER_ID` to an authorized test user for direct lookup (D03) and
delivery (D04). The suite reports either case as blocked when its setup is missing.

See [the operation matrix](discord-operation-matrix.md) for evidence and limits.
Covenant checks 20 active obligations in five components. Production coverage
and obligation coverage are separate gates. Fixed schema fixtures are reviewed
API expectations; no test rewrites them from the implementation.

The worker redacts state, current message, reason details, debug log, and process
dictionary in OTP status/error reports. A controlled raw-frame failure tests
this boundary. The Mint socket process runs with the Erlang sensitive flag,
which limits process inspection and tracing. This does not establish secrecy
for every TLS, VM crash-dump, or host logger failure path. Hosts must protect
those logs.
