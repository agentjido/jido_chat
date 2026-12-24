defmodule Jido.Chat.Teams.AuthTest do
  use ExUnit.Case, async: false

  alias Jido.Chat.Teams.Auth
  alias Jido.Chat.Teams.Auth.TokenCache

  defmodule FakeReq do
    def request(opts) do
      send(Process.get(:test_pid), {:token_request, opts})
      [response | rest] = Process.get(:responses)
      Process.put(:responses, rest)
      response
    end
  end

  setup do
    start_supervised!(TokenCache)
    Process.put(:test_pid, self())
    :ok
  end

  describe "fetch_token/1" do
    test "posts client credentials and reads the token response" do
      responses([ok(%{access_token: "t1", expires_in: "120", token_type: "Bearer"})])

      assert {:ok, %{access_token: "t1", expires_in: 120, token_type: "Bearer"}} =
               Auth.fetch_token(
                 req: FakeReq,
                 microsoft_app_id: "app",
                 client_secret: "secret",
                 token_url: "https://login.test/token",
                 scope: "scope-1"
               )

      assert_received {:token_request, request}
      assert request[:url] == "https://login.test/token"

      assert request[:form] == [
               grant_type: "client_credentials",
               client_id: "app",
               client_secret: "secret",
               scope: "scope-1"
             ]
    end

    test "falls back to one hour for missing or invalid lifetimes" do
      responses([
        ok(%{"access_token" => "t1"}),
        ok(%{"access_token" => "t2", "expires_in" => "soon"}),
        ok(%{"access_token" => "t3", "expires_in" => 0})
      ])

      for _ <- 1..3 do
        assert {:ok, %{expires_in: 3600, token_type: "Bearer"}} = Auth.fetch_token(opts())
      end
    end

    test "returns OAuth, transport and missing token errors" do
      responses([
        ok(%{"token_type" => "Bearer"}),
        {:ok, %Req.Response{status: 401, body: %{"error" => "invalid_client"}}},
        {:error, :closed}
      ])

      assert {:error, :missing_access_token} = Auth.fetch_token(opts())

      assert {:error, {:oauth_error, 401, %{"error" => "invalid_client"}}} =
               Auth.fetch_token(opts())

      assert {:error, :closed} = Auth.fetch_token(opts())
    end

    test "requires both credentials before sending a request" do
      assert {:error, {:missing_credential, :app_password}} =
               Auth.fetch_token(req: FakeReq, app_id: "app")

      refute_received {:token_request, _}
    end
  end

  describe "token_url/1" do
    @tenant_guid "8f2a6c1e-3b4d-4e5f-9a7b-1c2d3e4f5a6b"
    @default_url "https://login.microsoftonline.com/botframework.com/oauth2/v2.0/token"

    test "keeps an explicit token URL ahead of the app tenant" do
      assert {:ok, "https://login.example.test/token"} =
               Auth.token_url(
                 token_url: "https://login.example.test/token",
                 app_tenant_id: @tenant_guid
               )
    end

    test "reads the app tenant from its alias, nested credentials and the application env" do
      expected = {:ok, tenant_url(@tenant_guid)}

      assert expected == Auth.token_url(microsoft_app_tenant_id: @tenant_guid)
      assert expected == Auth.token_url(credentials: %{app_tenant_id: @tenant_guid})
      assert expected == Auth.token_url(credentials: %{"microsoft_app_tenant_id" => @tenant_guid})

      put_app_env(:app_tenant_id, @tenant_guid)
      on_exit(fn -> Application.delete_env(:jido_chat, Jido.Chat.Teams) end)
      assert expected == Auth.token_url([])
    end

    test "ignores the conversation tenant_id and rejects an invalid app tenant" do
      assert {:ok, @default_url} = Auth.token_url(tenant_id: @tenant_guid)
      assert {:error, {:invalid_credential, :app_tenant_id}} = Auth.token_url(app_tenant_id: "x")
    end

    test "requests the token from the app tenant endpoint" do
      responses([ok(%{"access_token" => "t1"})])

      assert {:ok, %{access_token: "t1"}} =
               Auth.fetch_token(opts() ++ [app_tenant_id: @tenant_guid])

      assert_received {:token_request, request}
      assert request[:url] == tenant_url(@tenant_guid)
    end
  end

  describe "credential/2" do
    test "reads direct, nested and application credentials in that order" do
      assert {:ok, "direct"} =
               Auth.credential([client_id: "direct", credentials: %{app_id: "nested"}], :app_id)

      assert {:ok, "nested"} =
               Auth.credential([credentials: %{"app_password" => "nested"}], :app_password)

      put_app_env(:microsoft_app_id, "configured")
      on_exit(fn -> Application.delete_env(:jido_chat, Jido.Chat.Teams) end)

      assert {:ok, "configured"} = Auth.credential([], :app_id)

      assert {:error, {:missing_credential, :tenant_id}} =
               Auth.credential([tenant_id: ""], :tenant_id)
    end
  end

  describe "TokenCache" do
    test "returns an explicit access token without a request" do
      assert {:ok, "explicit"} = TokenCache.fetch(access_token: "explicit", req: FakeReq)
      refute_received {:token_request, _}
    end

    test "reuses a cached token per app, token URL and scope until invalidated" do
      responses([ok(%{"access_token" => "t1"}), ok(%{"access_token" => "t2"})])
      nested = [req: FakeReq, credentials: %{"app_id" => "app", "app_password" => "secret"}]

      assert {:ok, "t1"} = TokenCache.fetch(nested)
      assert {:ok, "t1"} = TokenCache.fetch(nested)
      assert :ok = TokenCache.invalidate(nested)
      assert {:ok, "t2"} = TokenCache.fetch(nested)
    end

    test "keys tokens by the application-configured app ID" do
      responses([ok(%{"access_token" => "for-a"}), ok(%{"access_token" => "for-b"})])
      on_exit(fn -> Application.delete_env(:jido_chat, Jido.Chat.Teams) end)
      opts = [req: FakeReq, app_password: "secret"]

      put_app_env(:app_id, "app-a")
      assert {:ok, "for-a"} = TokenCache.fetch(opts)
      put_app_env(:app_id, "app-b")
      assert {:ok, "for-b"} = TokenCache.fetch(opts)
      assert TokenCache.explicit?(access_token: "t")
      refute TokenCache.explicit?(access_token: "")
    end

    test "refreshes a token that expires within a minute" do
      responses([
        ok(%{"access_token" => "short", "expires_in" => 30}),
        ok(%{"access_token" => "next"})
      ])

      assert {:ok, "short"} = TokenCache.fetch(opts())
      assert {:ok, "next"} = TokenCache.fetch(opts())
    end
  end

  defp put_app_env(key, value), do: Application.put_env(:jido_chat, Jido.Chat.Teams, [{key, value}])
  defp tenant_url(tenant), do: "https://login.microsoftonline.com/#{tenant}/oauth2/v2.0/token"
  defp opts, do: [req: FakeReq, app_id: "app", app_password: "secret"]
  defp responses(values), do: Process.put(:responses, values)
  defp ok(body), do: {:ok, %Req.Response{status: 200, body: body}}
end
