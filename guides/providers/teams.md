# Jido Chat Microsoft Teams

The Teams adapter sends and receives Microsoft Teams messages through the
Microsoft Bot Connector. Add `{:jose, "~> 1.11.13"}` to the host's dependencies;
`:req` is already in Jido's dependency graph. Without either, operations and
request verification return
`{:error, {:not_attempted, {:missing_dependency, app}}}`.

## Setup

1. Register a bot in Azure Bot Service and note its Microsoft App ID and
   client secret. A single-tenant bot also needs its Microsoft Entra tenant ID.
2. Point the bot's messaging endpoint at a host route that receives Bot
   Connector Activities.
3. Build a Client with the credentials:

```elixir
client =
  Jido.Chat.Client.new!(Jido.Chat.Teams.Adapter,
    id: "support-teams",
    credentials: %{app_id: app_id, app_password: app_password, app_tenant_id: tenant_id}
  )
```

4. Add the optional caches to the host supervisor. Starting `:jido_chat`
   starts neither:

```elixir
children = [
  Jido.Chat.Teams.Auth.TokenCache,
  Jido.Chat.Teams.Auth.JwtVerifier
]
```

Without `TokenCache`, every operation requests a new OAuth token. Without
`JwtVerifier`, every verification fetches the Bot Connector signing keys.

## Configuration keys

Per-call `options:` override the client `config`. Client `credentials` take
priority over both: a credential set on the client cannot be replaced by
`config` or `options:`, under its own name or an alias. `config :jido_chat,
Jido.Chat.Teams, app_id: ...` supplies credentials that are absent from all of
them.

| Key | Purpose |
| --- | --- |
| `:app_id` (`:microsoft_app_id`, `:client_id`) | Microsoft App ID. Token requests and verification need it. |
| `:app_password` (`:microsoft_app_password`, `:client_secret`) | Client secret. Token requests need it. |
| `:app_tenant_id` (`:microsoft_app_tenant_id`) | Tenant of a single-tenant bot. Selects that tenant's token endpoint. |
| `:access_token` | A caller-supplied token. A non-empty value skips token requests and the 401 refresh. |
| `:token_url`, `:scope` | Override the OAuth endpoint and scope. Set `:token_url` in the Client config; per-call options cannot change it. |
| `:service_url`, `:tenant_id`, `:scope`, `:team_id`, `:channel_id`, `:bot_id`, `:user_id`, `:conversation_ref` | Route a room given as a plain conversation ID. |
| `:allowed_service_hosts` | Bot Connector hosts the transport may call. Defaults to the public and government `smba` hosts. Client config only, like `:allowed_file_hosts` and `:req`. |
| `:allowed_file_hosts` | Hosts of pre-authenticated attachment URLs. Defaults to `sharepoint.com`, `sharepoint.us` and `sharepoint-mil.us`. |
| `:max_media_bytes` | The largest attachment `download_file` returns, a positive integer (default 25 MB, 26,214,400 bytes). A larger download stops early with `media_too_large`. |
| `:openid_keys_url`, `:openid_cache_seconds`, `:openid_refetch_seconds`, `:issuer`, `:clock_skew_seconds`, `:jwks` | Request verification. See `Jido.Chat.Teams.Auth.JwtVerifier`. |

## Rooms

A room ID is an encoded `Jido.Chat.Teams.ConversationRef`. It holds the
conversation ID and the verified `serviceUrl`, which replies need. Inbound
facts carry it as `room_id`; reuse that value to reply. To address a known
conversation, build one:

```elixir
room =
  Jido.Chat.Teams.ConversationRef.encode(%{
    conversation_id: "a:1abc...",
    service_url: "https://smba.trafficmanager.net/amer",
    scope: :personal
  })
```

The sender is part of the reference only in a personal chat, so every member
of a group chat or channel shares one room ID.

## Capabilities

Native operations:

- `send_message`, with `reply_to_id` to reply to an Activity
- `edit_message`
- `delete_message`
- `start_typing`
- `fetch_metadata` (`id` and conversation `kind`)
- `download_file` for the `resource_ref` of inbound media

All other core operations return `unsupported` without provider I/O. The Bot
Connector has no API for a bot to add or remove a reaction, so outbound
reactions are unsupported.

## Inbound delivery

Verify each request before normalizing it:

```elixir
with :ok <-
       Jido.Chat.Teams.Auth.JwtVerifier.verify(
         %{headers: headers, payload: activity},
         app_id: app_id
       ),
     {:ok, delivery} <- Jido.Chat.normalize(client, activity) do
  # Apply delivery.signals through the host-owned runtime.
end
```

`headers` is a map or a list of `{name, value}` pairs, such as Plug's
`conn.req_headers`; header names match case-insensitively.

Verification checks the RS256 signature, issuer, audience, lifetime and that
the token's `serviceUrl` claim equals the Activity's. A token signed with an
unknown key ID refetches the keys, at most once per `:openid_refetch_seconds`.
A failed refetch counts toward that limit and keeps the cached keys.

| Activity | Fact |
| --- | --- |
| `message` | `MessageReceived`, with `media` for file and image attachments |
| `messageUpdate` | `MessageUpdated`, with `media` |
| `messageDelete` | `MessageDeleted` |
| `messageReaction` | One `ReactionAdded` or `ReactionRemoved` per reaction |
| `conversationUpdate` with `membersAdded` or `membersRemoved` | One `MembershipChanged` per member |
| Anything else | `NormalizationFailed` with `unsupported_item` |

A malformed Activity becomes one `NormalizationFailed` fact with
`invalid_item`; the other Activities in the delivery are kept. This includes an
Activity whose conversation reference has a field that is not UTF-8, or whose
encoded Room ID is longer than the 2,048-byte limit of a conversation subject.

Teams reports a member who leaves and a member who is removed the same way.
When the sender is the member, the transition is `left`; otherwise it is
`removed`.

Media references hold the attachment URL. A personal-chat file URL is a
pre-authenticated SharePoint link, so treat the facts that carry it as
sensitive. Adaptive Cards and inline HTML attachments are not media.

## Errors

| Bot Connector result | Code | Outcome |
| --- | --- | --- |
| 401 | `unauthorized` | `rejected` |
| 403 | `forbidden` | `rejected` |
| 404 | `not_found` | `rejected` |
| 429 | `rate_limited`, with `retry_after_ms` | `rejected` |
| Other 4xx, oversized or badly redirected download | `provider_failure` | `rejected` |
| 5xx or a transport error | `provider_failure` | `unknown` |
| Timeout | `timeout` | `unknown` |
| Bad room, untrusted service or media URL, no token | `provider_failure` | `not_attempted` |

A cached token rejected with 401 is refreshed once before the error is
reported.

## Live checks

`test/jido_chat/providers/teams/live_integration_test.exs` is tagged `:live`
and excluded by default. Set `RUN_LIVE_TEAMS_TESTS=true`, `MICROSOFT_APP_ID`,
`MICROSOFT_APP_PASSWORD`, `TEAMS_TEST_CONVERSATION_REF` (an encoded
reference) and, for a single-tenant bot, `MICROSOFT_APP_TENANT_ID`. It sends,
edits, types in and deletes one Activity.
