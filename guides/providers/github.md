# Jido Chat GitHub

The GitHub adapter maps GitHub issues and pull requests to Jido Chat rooms and
their comments to messages. It ships in `jido_chat` itself. The standalone
`jido_chat_github` package is the Jido Chat 1.x line and has no v3 release;
remove it when you move to v3.

## Install

Jido Chat v3 is not on Hex yet. Add it from the `main` branch, with Req
for the default REST transport:

```elixir
defp deps do
  [
    {:jido_chat, github: "agentjido/jido_chat", branch: "main"},
    {:req, "~> 0.7.1"}
  ]
end
```

Run `mix deps.get`. Once v3 is on Hex, replace the Git source with the Hex
version constraint. If Req is missing, operations on the default transport fail
with outcome `not_attempted` and the reason
`{:missing_dependency, :req}`, and send no request.

## Client setup

Store the token in `credentials`. It can be a personal access token, a GitHub
App installation token, or `GITHUB_TOKEN` in Actions. It needs write access to
issues (and pull requests, to comment on them).

```elixir
client =
  Jido.Chat.Client.new!(Jido.Chat.GitHub.Adapter,
    id: "support-github",
    credentials: %{
      token: System.fetch_env!("GITHUB_TOKEN"),
      webhook_secret: System.fetch_env!("GITHUB_WEBHOOK_SECRET")
    }
  )

{:ok, sent} = Jido.Chat.send_text(client, "agentjido/jido_chat#123", "Hello from Jido")
comment_id = sent.data["result"]["id"]
```

Credentials:

| Key | Use |
| --- | --- |
| `token` | Bearer token for every REST call. Required for operations. |
| `webhook_secret` | Secret for `Jido.Chat.GitHub.Webhook.verify/3`. |

Config keys (`config:` on the Client, merged with per-call options):

| Key | Default | Use |
| --- | --- | --- |
| `:base_url` | `https://api.github.com` | REST base URL, for GitHub Enterprise Server use `https://HOST/api/v3`. |
| `:receive_timeout` | Req default | Response timeout in milliseconds. |
| `:user_login` | `GET /user` | Login of the token's user. `remove_reaction` uses it to find the reaction to delete. Set it for GitHub App tokens, which cannot call `GET /user`. |
| `:req_adapter` | Req default | Req adapter module, for tests. |

For tests, pass `transport: MyTransport` to `Jido.Chat.Client.new!/2`. The
module implements `Jido.Chat.GitHub.Transport`, one `request/5` callback that
receives unencoded path segments.

## Rooms and IDs

- An issue or pull request room is `owner/repository#number`, such as
  `agentjido/jido_chat#123`. Message IDs are issue comment IDs.
- A repository room is `owner/repository`. Its threads are its issues and pull
  requests. A thread ID is the issue room, and so is its `delivery_room_ref`:
  send messages to it as to any issue room.

Owners may use letters, digits and `-`. Repository names may also use `.` and
`_`, but cannot be `.` or `..`. Any other Room ID, such as one with an extra
`/`, fails with outcome `not_attempted` before any request.

## Operations

| Operation | GitHub call | Notes |
| --- | --- | --- |
| `send_message` | Create issue comment | |
| `send_file` | Create issue comment | Links a file at a public `http`/`https` URL, given as a `url` resource reference. `media_kind: "image"` embeds it. Inline content and file references are `not_attempted`: GitHub has no comment upload API. |
| `edit_message` | Get, then update issue comment | Gets the comment first; a comment of another issue is `not_found`. |
| `delete_message` | Get, then delete issue comment | Gets the comment first; a comment of another issue is `not_found`. |
| `fetch_message` | Get issue comment | A comment of another issue is `not_found`. |
| `fetch_messages` | List issue comments | `limit` 1 to 100, default 30. `cursor` is the page number, default `"1"`. A full page returns the next cursor. |
| `get_user` | Get user | A numeric ID reads `/user/:id`; a login reads `/users/:login`. |
| `add_reaction` | Create comment reaction | GitHub accepts `+1`, `-1`, `laugh`, `confused`, `heart`, `hooray`, `rocket` and `eyes`. Names such as `thumbsup` and `tada` and the matching emoji map to them. Other values are `not_attempted`. |
| `remove_reaction` | Delete comment reaction | Deletes the reaction left by the token's user (`:user_login` or `GET /user`). |
| `list_threads` | List repository issues | Repository room. GitHub's default: open issues and pull requests, most recent first. Paged as `fetch_messages`. |
| `fetch_thread` | Get issue | `room_id` is the repository room or an issue room of the same repository; `thread_id` is the issue room. |
| `create_thread` | Create issue | Repository room; `name` is the title. |
| `fetch_subject` | Get issue | Title of the issue room, or of `thread_id` when given. |
| `get_thread_participants` | Get issue, list comments | Author, assignees and comment authors (scope `observed`). Reads up to 1,000 comments; past that, `complete` is `false`. |

`Jido.Chat.GitHub.OpenIssue` is a native Action that opens an issue with a
`title` and an optional Markdown `text` body in a repository room. It returns
the created thread like `create_thread`.

```elixir
request =
  Jido.Chat.Signal.Policy.new!(Jido.Chat.GitHub.Signal.OpenIssue, %{
    "client_id" => client.id,
    "request_id" => "open-1",
    "room_id" => "agentjido/jido_chat",
    "title" => "Nightly build failed",
    "text" => "See the log."
  })

{:ok, completed} = Jido.Chat.execute(client, request)
issue_room = completed.data["result"]["delivery_room_ref"]
```

All other core operations, such as `start_typing` and `open_dm`, are
unsupported and return outcome `not_attempted` without a request.

## Errors

| Condition | Outcome | Code |
| --- | --- | --- |
| Invalid Room ID, thread ID, page, reaction or file source; missing token or Req | `not_attempted` | `provider_failure` (`unsupported` for unsupported operations) |
| HTTP 401 | `rejected` | `unauthorized` |
| HTTP 403 | `rejected` | `forbidden` |
| HTTP 403 with `x-ratelimit-remaining: 0` or `retry-after`, or HTTP 429 | `rejected` | `rate_limited`, with `retry_after_ms` when GitHub sends `retry-after` or `x-ratelimit-reset` |
| HTTP 404 | `rejected` | `not_found` |
| Other HTTP 4xx | `rejected` | `provider_failure` |
| HTTP 5xx, transport error | `unknown` | `provider_failure` (`timeout` for a timeout) |
| A response that is not the expected shape | `unknown` | `invalid_provider_result` |

The adapter does not retry. `remove_reaction` reports `not_found` when the
token's user has no such reaction on the comment. GitHub addresses a comment
by repository and ID only, so `fetch_message`, `edit_message` and
`delete_message` compare the comment's `issue_url` with the issue room and
report `not_found` for a comment of another issue.

## Webhooks

Subscribe the webhook to the **Issue comments** and **Issues** events with
content type `application/json`. The host receives the request, verifies the
exact body, decodes it, and normalizes it:

```elixir
:ok = Jido.Chat.GitHub.Webhook.verify(client, raw_body, headers)
{:ok, delivery} = Jido.Chat.normalize(client, Jason.decode!(raw_body))
```

`verify/3` checks `x-hub-signature-256` and returns `{:error,
:invalid_signature}` or `{:error, :missing_webhook_secret}`. Answer `ping`
deliveries in the host; there is nothing to normalize.

`normalize/3` accepts one webhook payload or a list of them. Items are
classified by their `action`:

| Payload | Fact |
| --- | --- |
| Issue comment, `created` | `MessageReceived` in the issue room, `conversation_kind: "thread"`, the issue title as `conversation_name` |
| Issue comment, `edited` | `MessageUpdated` |
| Issue comment, `deleted` | `MessageDeleted`, with the webhook sender as `actor_id` |
| Issue, `opened` | `ThreadStarted` in the repository room, with the issue room as `thread_id` |
| Any other or missing action, or another payload | `NormalizationFailed`, code `unsupported_item` |
| A known action the fact schema rejects, such as a comment without an ID, a field of the wrong type (a string `issue`, a map ID, a non-object `user` or `sender`) or a repository name that cannot be a Room ID | `NormalizationFailed`, code `invalid_item` |

Each item fails on its own and keeps its index, so the other items in the
delivery are kept. Normalization is deterministic: the same input gives the
same delivery and item IDs. GitHub sends no webhook for reactions.

## Not ported from 1.x

- `handle_webhook`, `parse_event` and `format_webhook_response`: in v3 the host
  owns HTTP and acknowledgements, and calls `Webhook.verify/3` and
  `Jido.Chat.normalize/3`.
- `post_channel_message`: use `Jido.Chat.GitHub.OpenIssue`.
- `fetch_channel_messages`: use `list_threads` on the repository room.
- `open_thread`: use `fetch_thread`.
- Reactions on the issue body (1.x `target: :issue`): core reactions address a
  message, and the issue body is not a comment.
- Reaction webhook events: GitHub does not send them.

## Live checks

```bash
RUN_LIVE_GITHUB_TESTS=true GITHUB_TOKEN=... GITHUB_TEST_ISSUE=owner/repo#1 \
  mix test test/jido_chat/providers/github/live_integration_test.exs --include live
```

The test creates, reads, edits, reacts to and deletes one comment on the test
issue. Live tests are tagged `:live` and excluded by default.
