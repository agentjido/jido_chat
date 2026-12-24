# Jido Chat Slack

The Slack provider uses Slack's Web API for requests and either Socket Mode or a
host-owned HTTP webhook for incoming events. Add `:req` for the default Web API
transport. Add `:websockex` for the default Socket Mode Source. See the
[provider setup guide](../providers.md) for dependency versions.

## Set up the Slack app

Create a Slack app with "Create New App" and "From manifest", then paste this
manifest. It lists the bot scopes and events that the operations and facts in
this guide need:

```yaml
_metadata:
  major_version: 1
display_information:
  name: Jido Chat
features:
  bot_user:
    display_name: Jido Chat
    always_online: false
oauth_config:
  scopes:
    bot:
      - app_mentions:read
      - channels:history
      - channels:read
      - chat:write
      - files:read
      - files:write
      - groups:history
      - groups:read
      - im:history
      - im:read
      - im:write
      - mpim:history
      - mpim:read
      - mpim:write
      - reactions:write
      - users:read
settings:
  interactivity:
    is_enabled: true
  event_subscriptions:
    bot_events:
      - app_mention
      - member_joined_channel
      - member_left_channel
      - message.channels
      - message.groups
      - message.im
      - message.mpim
      - reaction_added
      - reaction_removed
  socket_mode_enabled: true
  org_deploy_enabled: false
  token_rotation_enabled: false
```

Install the app in the workspace and invite the bot to each channel it uses.
Copy the bot token (`xoxb-`) from "OAuth & Permissions". For Socket Mode,
create an app-level token (`xapp-`) with the `connections:write` scope under
"Basic Information"; a manifest cannot contain token values. For webhooks,
copy the signing secret from "Basic Information", turn Socket Mode off, and
set the Events API and interactivity request URLs to the host's endpoint.
For an AI assistant app, also enable "Agents & AI Apps" and subscribe to
`assistant_thread_started` and `assistant_thread_context_changed` (scope
`assistant:write`).

## Quick start

The adapter is stateless. A `Jido.Chat.Client` holds private credentials and
transport settings. Client construction starts no process and makes no request.

```elixir
client =
  Jido.Chat.Client.new!(Jido.Chat.Slack.Adapter,
    id: "slack/support",
    credentials: %{
      bot_token: System.fetch_env!("SLACK_BOT_TOKEN"),
      app_token: System.fetch_env!("SLACK_APP_TOKEN"),
      signing_secret: System.fetch_env!("SLACK_SIGNING_SECRET")
    },
    config: [bot_user_id: System.get_env("SLACK_BOT_USER_ID")]
  )

room_id = "C0123456789"

case Jido.Chat.send_text(client, room_id, "Hello from Jido") do
  {:ok, completed} -> {:ok, completed.data["result"]["id"]}
  {:error, %Jido.Chat.Error{code: code}} -> {:error, code}
end
```

A completion Signal holds the Slack message timestamp in
`data["result"]["id"]`. Pass `thread_id:` with a parent message timestamp to
reply in its thread. Slack send options go in `options:`:

```elixir
Jido.Chat.send_text(client, room_id, "Reply",
  thread_id: "1706745600.000100",
  options: [unfurl_links: false, reply_broadcast: true]
)
```

The bot token is required only for Web API operations. The app token is required
only for Socket Mode. The signing secret is required only for webhook checks.
Credentials never enter request, result, or incoming fact Signals.

## Configuration

Client `config` holds non-secret settings. Per-call `options:` are merged over
the Client config, so either place works. Options keep the keyword shape shared
by every provider; the adapter checks the type of each key below before it
sends a request and rejects a mistyped value as
`{:not_attempted, {:invalid_option, key}}`. Other keys pass through unchanged.

| Key | Type | Use |
| --- | --- | --- |
| `:bot_user_id`, `:bot_id` | string | The bot's own IDs. They set `mentioned`, `is_self` and membership `bot_self`. |
| `:base_url` | string | Web API base URL. Default `https://slack.com/api`. |
| `:req`, `:headers` | module, map or list | Req module and extra HTTP headers for the default transport. |
| `:mrkdwn`, `:unfurl_links`, `:unfurl_media`, `:reply_broadcast` | boolean | `chat.postMessage` fields. |
| `:username`, `:icon_emoji`, `:icon_url` | string | Message author overrides. |
| `:blocks`, `:attachments` | list or JSON string | Raw Block Kit for sends and edits. Chat keyboards set `blocks` for you. |
| `:thread_ts` | string | Thread for a send. Prefer the `thread_id:` request field. |
| `:initial_comment` | string | File upload comment when the request has no caption. |
| `:include_num_members` | boolean | `conversations.info` field for `fetch_metadata`. Default `true`. |
| `:inclusive`, `:cursor`, `:limit` | boolean, string, positive integer | History query fields. |
| `:max_pages`, `:page_size` | positive integer | Thread pages read by `get_thread_participants`. Defaults 10 and 100. |
| `:trigger_id` | string | Interaction trigger required by `open_modal`. Pass it per call. |
| `:options_loader` | function or MFA | Answers `load_options` requests. It needs no bot token. |

## Agent connection

Use `Jido.Chat.Plugin` in the Agent and add the Slack connection to its `chat`
block. Environment references are resolved when the Agent starts. Route each
emitted fact to an Action, and route the commands that Action emits to
`Jido.Chat.Plugin.Execute`:

```elixir
defmodule SupportReply do
  use Jido.Action, name: "support_reply", schema: Jido.Joi.map()

  def run(params, context) do
    command =
      Jido.Chat.Signal.SendMessage.new!(%{
        "client_id" => context.chat.client_id,
        "request_id" => params["item_id"] <> ":reply",
        "room_id" => params["room_id"],
        "reply_to_id" => params["message_id"],
        "text" => "Received"
      })

    {:ok, context.agent_state, [Jido.Agent.Directive.emit(command)]}
  end
end

defmodule SupportAgent do
  use Jido.Agent, name: "support", plugins: [Jido.Chat.Plugin]

  state do
    schema Jido.Joi.object(%{})
  end

  chat do
    connection :slack do
      client Jido.Chat.Slack.Adapter,
        id: "slack/support",
        credentials: %{
          bot_token: env("SLACK_BOT_TOKEN"),
          app_token: env("SLACK_APP_TOKEN")
        },
        config: [bot_user_id: env("SLACK_BOT_USER_ID")]

      rooms [env("SLACK_CHANNEL_ID")]
      commands [Jido.Chat.SendMessage]
      source Jido.Chat.Slack.Source, emit: "jido.chat.message.received"
    end
  end

  routes do
    route "jido.chat.message.received", SupportReply
    route "jido.chat.command.*", Jido.Chat.Plugin.Execute
    # Add completion and failure routes when the Agent needs the results:
    # route "jido.chat.command.send_message.completed", RecordReply
    # route "jido.chat.command.send_message.failed", RecordReply
  end
end
```

The Socket Mode message reaches `SupportReply`, which emits one
`SendMessage` command. `Jido.Chat.Plugin.Execute` sends it through the Slack
Client as a thread reply to the received message. Start the Agent with
`Jido.start_agent/3` and wait with `Jido.AgentServer.await_ready/1`.
The `jido_chat_slack.source.I5` contract test in
`test/contracts/providers/slack/source_contract_test.exs` runs this Agent.

Jido Chat core owns the Sensor, Agent integration, room runtime, storage, and
durable declarations. The Slack provider owns only Slack protocol behavior.

## Socket Mode

For a host without the Agent Plugin, start the shared Sensor directly:

```elixir
{:ok, sensor} =
  Jido.Chat.Sensor.start_link(
    client: client,
    source: Jido.Chat.Slack.Source,
    emit: "jido.chat.**",
    rooms: ["C0123456789"],
    dispatch: {:pid, target: self()}
  )
```

The Source starts one linked `Jido.Chat.Slack.SocketModeWorker`. The worker opens
the connection, normalizes the inner payload, asks the Sensor to admit its facts,
and only then sends the Slack envelope acknowledgement. Input that the Sensor
rejects, or a sink that raises, throws or exits, is not acknowledged, so Slack
redelivers it; the worker stays connected. The worker reconnects with bounded
backoff. It does not store chat history or send a chat reply. Use one Source per
app token.

The default `Jido.Chat.Slack.SocketMode.WebSockexClient` verifies the server
certificate against the operating system CA store and checks the host name.
Pass `socket_client_opts: [ssl_options: ...]` to use another trust store.
The socket closes when the worker stops.

Source options are passed to the worker: `:open_client`, `:open_client_opts`,
`:socket_client`, `:socket_client_opts`, `:reconnect_interval_ms` (default
250), `:max_backoff_ms` (default 5,000), `:path_prefix` and `:response_builder`.
Tests can replace the open and socket clients to run without a network.

## Webhooks

The host owns the HTTP server and response deadline. Verify the exact request
body before decoding it, answer Slack's `url_verification` request with its
challenge, and normalize everything else:

```elixir
with :ok <- Jido.Chat.Slack.Webhook.verify(client, raw_body, request_headers),
     {:ok, payload} <- Jido.Chat.Slack.Webhook.decode(raw_body, request_headers) do
  case Jido.Chat.Slack.Webhook.challenge(payload) do
    {:ok, response} ->
      response

    :error ->
      {:ok, delivery} = Jido.Chat.normalize(client, payload)
      MyApp.accept(delivery.signals)
      Jido.Chat.Slack.Webhook.response(:ok) || %{status: 200, body: ""}
  end
else
  {:error, :invalid_signature} -> %{status: 401, body: ""}
  {:error, _reason} -> %{status: 400, body: ""}
end
```

`verify/4` rejects a missing secret, an altered body and a timestamp more than
300 seconds old. `Jido.Chat.Slack.Webhook.response/2` and
`Jido.Chat.Slack.InteractionResponse` build the plain HTTP interaction response
and Socket Mode acknowledgement payloads. They start no process and perform no I/O.

## Supported operations

Slack uses native implementations for 21 of the 23 core operations: messages,
finite text streams (buffered into one `chat.postMessage`), files, edits,
deletes, metadata, thread and message reads, users, subjects, participants, read
receipts, downloads, reactions, ephemeral messages, modals, dynamic options,
message history, thread lists, and direct rooms. `start_typing` and
`create_thread` are unsupported and return `:unsupported` without a request.
`Jido.Chat.capabilities/1` returns the exact matrix.

History reads support backward pagination only. `download_file` accepts only a
resource reference from the same Client whose URL is HTTPS on
`files.slack.com`; any other URL is rejected before I/O, so the bot token is
never sent to another host. A redirect away from `files.slack.com` does not
carry the authorization header.

### Cards

`Jido.Chat.Slack.SendCard` is the one native Slack extension Action. Its request
is `Jido.Chat.Slack.Signal.SendCard` (`jido.chat.slack.command.send_card`). It
renders a canonical `Jido.Chat.Card` with `Jido.Chat.Slack.Renderer.card/1` and
posts the Block Kit blocks with the card's fallback text:

```elixir
alias Jido.Chat.Card

card =
  Card.new(%{
    title: "Deploy",
    components: [Card.text("Ready to ship"), Card.actions([Card.button("Approve", "approve")])]
  })

request =
  Jido.Chat.Slack.Signal.SendCard.new!(%{
    "client_id" => client.id,
    "request_id" => "deploy-1",
    "room_id" => room_id,
    "card" => card |> Card.to_map() |> Jason.encode!() |> Jason.decode!()
  })

{:ok, completed} = Jido.Chat.execute(client, request)
```

Add `"thread_id"` to post the card as a thread reply. A card that exceeds a
Slack limit, such as 50 message blocks, fails before any request.
`Jido.Chat.Slack.actions/0`, `operations/0`, `signal_definitions/0` and
`catalog/0` list the extension for host catalogs and routes; Agents add
`Jido.Chat.Slack.SendCard` to `commands`.

## Incoming facts

Events API, interactivity, modal, options, and slash command payloads normalize
to these public facts:

| Slack input | Fact |
| --- | --- |
| `message`, `app_mention` | `MessageReceived` |
| `message` with `message_changed`, `message_deleted` | `MessageUpdated`, `MessageDeleted` |
| `reaction_added`, `reaction_removed` | `ReactionAdded`, `ReactionRemoved` |
| `member_joined_channel`, `member_left_channel` | `MembershipChanged` |
| `assistant_thread_started` | `AssistantThreadStarted` |
| `assistant_thread_context_changed` | `AssistantContextChanged` |
| `block_actions` | `ActionReceived` (one per action) |
| `view_submission`, `view_closed` | `ModalSubmitted`, `ModalClosed` |
| `block_suggestion` | `OptionsRequested` |
| slash command form | `SlashCommandReceived` |
| any other item | `NormalizationFailed` |

`url_verification` produces no fact. One malformed item becomes a
`NormalizationFailed` fact without failing the rest of the delivery. Raw Slack
payloads, trigger IDs, response URLs and credentials are not copied into facts.

## Errors

A failed request returns `{:error, %Jido.Chat.Error{}}`. Its `code` is a safe
category, and its `signal` is the failed result Signal, whose
`data["outcome"]` says whether Slack received the request:

| Slack answer | `code` | `outcome` |
| --- | --- | --- |
| `invalid_auth`, `not_authed`, `token_revoked`, `token_expired`, `account_inactive`, HTTP 401 | `:unauthorized` | `rejected` |
| `missing_scope`, `no_permission`, `not_in_channel`, `restricted_action`, HTTP 403 | `:forbidden` | `rejected` |
| `channel_not_found`, `message_not_found`, `user_not_found`, `thread_not_found`, `file_not_found`, HTTP 404 | `:not_found` | `rejected` |
| `ratelimited`, HTTP 429 | `:rate_limited` | `rejected` |
| other `ok: false` errors, such as `invalid_blocks` | `:provider_failure` | `rejected` |
| request timeout | `:timeout` | `unknown` |
| other transport or HTTP failures | `:provider_failure` | `unknown` |
| connection refused, DNS failure, unreachable host | `:provider_failure` | `not_attempted` |
| missing token, mistyped option, untrusted download, render error | `:provider_failure` | `not_attempted` |
| `start_typing`, `create_thread` | `:unsupported` | `not_attempted` |

An HTTP 429 with a `Retry-After` header also sets `data["retry_after_ms"]` on the
failed Signal. Do not retry an `unknown` outcome automatically: Slack may have
posted the message.

```elixir
case Jido.Chat.send_text(client, room_id, "Hello") do
  {:ok, completed} ->
    completed.data["result"]["id"]

  {:error, %Jido.Chat.Error{code: :rate_limited, signal: failed}} ->
    {:retry_after, failed.data["retry_after_ms"]}

  {:error, %Jido.Chat.Error{code: code}} ->
    {:error, code}
end
```

## Validation

Default checks do not call Slack:

```sh
mix format --check-formatted
mix compile --warnings-as-errors
mix test
mix test.contracts
mix coveralls
```

`test/contracts/jido_chat_slack/` defines the Slack Covenant obligations; their
tests are in `test/contracts/providers/slack/`.

The live suite registers all 38 shared baseline cases. It reports the reason
for each unsupported or blocked case. Use `SLACK_BOT_TOKEN` and
`SLACK_TEST_CHANNEL_ID` for a dedicated test app and channel. The suite
creates and removes temporary messages and files. File cases require the
`files:read` and `files:write` scopes.

```sh
JIDO_CHAT_LIVE_PROVIDERS=slack mix test test/live/slack_test.exs --only live_baseline
```

P21 uses `SLACK_APP_TOKEN` and Socket Mode to receive a test message from
the configured channel. Enable the message event subscription for that
channel and use a dedicated app with one active Socket Mode connection.

A17 sends a real message with a Block Kit button. It replays button, modal
submission, and slash command envelopes through the Slack Source and checks
their acknowledgments locally. It then edits the message and verifies that
Slack removed the button.

To check real button delivery, enable Slack interactivity and run A17-LIVE.
Wait for `SLACK_UI_READY` and click **Verify Jido SDK** in the test channel.

```sh
JIDO_CHAT_LIVE_PROVIDERS=slack RUN_LIVE_SLACK_UI=true \
  mix test test/live/slack_test.exs --only live_case:A17-LIVE
```

For the separate direct-room lookup, set `SLACK_TEST_USER_ID` and select
`--only live_case:S01`.
