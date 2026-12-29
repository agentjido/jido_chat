defmodule Jido.Chat.Teams.Auth.JwtVerifierTest do
  use ExUnit.Case, async: true

  alias Jido.Chat.Teams.Auth.JwtVerifier

  @app_id "00000000-0000-0000-0000-000000000001"
  @service_url "https://smba.trafficmanager.net/amer/"
  @now 1_787_137_200

  # RSA key generation is slow and the keys are immutable, so tests share them.
  setup_all do
    private_key = JOSE.JWK.generate_key({:rsa, 2048})
    {_key_info, public_key} = JOSE.JWK.to_public_map(private_key)
    public_key = Map.merge(public_key, %{"kid" => "test-key", "alg" => "RS256", "use" => "sig"})

    {:ok, private_key: private_key, other_key: JOSE.JWK.generate_key({:rsa, 2048}), jwks: [public_key]}
  end

  test "accepts a valid Bot Connector token", ctx do
    request = request(token(ctx.private_key, valid_claims()))

    assert {:ok, claims} =
             JwtVerifier.verify_with_claims(request,
               app_id: @app_id,
               jwks: ctx.jwks,
               now: @now
             )

    assert claims["aud"] == @app_id
    assert claims["serviceurl"] == @service_url
  end

  test "rejects a wrong audience", ctx do
    claims = Map.put(valid_claims(), "aud", "another-app")

    assert {:error, :invalid_audience} =
             JwtVerifier.verify(request(token(ctx.private_key, claims)),
               app_id: @app_id,
               jwks: ctx.jwks,
               now: @now
             )
  end

  test "rejects a service URL mismatch", ctx do
    claims = Map.put(valid_claims(), "serviceurl", "https://smba.trafficmanager.net/emea/")

    assert {:error, :service_url_mismatch} =
             JwtVerifier.verify(request(token(ctx.private_key, claims)),
               app_id: @app_id,
               jwks: ctx.jwks,
               now: @now
             )
  end

  test "rejects an expired token", ctx do
    claims = Map.put(valid_claims(), "exp", @now - 301)

    assert {:error, :expired_token} =
             JwtVerifier.verify(request(token(ctx.private_key, claims)),
               app_id: @app_id,
               jwks: ctx.jwks,
               now: @now
             )
  end

  test "rejects a request with no authorization header", ctx do
    request = %{payload: %{"serviceUrl" => @service_url}, headers: %{}}

    assert {:error, :missing_authorization} =
             JwtVerifier.verify(request, app_id: @app_id, jwks: ctx.jwks, now: @now)
  end

  defmodule FakeReq do
    def request(opts) do
      send(Process.get(:test_pid), {:keys_request, opts[:url]})
      Process.get(:keys_response)
    end
  end

  test "accepts JWKS documents with string or atom keys and an audience list", ctx do
    request = request(token(ctx.private_key, Map.put(valid_claims(), "aud", ["x", @app_id])))

    for jwks <- [%{"keys" => ctx.jwks}, %{keys: ctx.jwks}] do
      assert :ok = JwtVerifier.verify(request, app_id: @app_id, jwks: jwks, now: @now)
    end
  end

  test "reads string-keyed requests with a capitalized Authorization header", ctx do
    request = %{
      "headers" => %{"Authorization" => "bearer " <> token(ctx.private_key, valid_claims())},
      "payload" => %{serviceUrl: @service_url}
    }

    assert :ok = JwtVerifier.verify(request, app_id: @app_id, jwks: ctx.jwks, now: @now)
  end

  test "reads Plug-style header lists with any name case", ctx do
    token = token(ctx.private_key, valid_claims())

    for headers <- [
          [{"content-type", "application/json"}, {"authorization", "Bearer " <> token}],
          [{"AUTHORIZATION", ["Bearer " <> token]}],
          %{"AuThOrIzAtIoN" => "Bearer " <> token}
        ] do
      request = %{headers: headers, payload: %{"serviceUrl" => @service_url}}
      assert :ok = JwtVerifier.verify(request, app_id: @app_id, jwks: ctx.jwks, now: @now)
    end

    for headers <- [[], [:invalid, {1, "x"}], "authorization"] do
      request = %{headers: headers, payload: %{"serviceUrl" => @service_url}}

      assert {:error, :missing_authorization} =
               JwtVerifier.verify(request, app_id: @app_id, jwks: ctx.jwks, now: @now)
    end
  end

  test "rejects each invalid claim with its own reason", ctx do
    cases = [
      {Map.put(valid_claims(), "iss", "https://evil.test"), :invalid_issuer},
      {Map.put(valid_claims(), "aud", 42), :invalid_audience},
      {Map.delete(valid_claims(), "exp"), :expired_token},
      {Map.put(valid_claims(), "nbf", @now + 301), :token_not_yet_valid}
    ]

    for {claims, reason} <- cases do
      assert {:error, ^reason} =
               JwtVerifier.verify(request(token(ctx.private_key, claims)),
                 app_id: @app_id,
                 jwks: ctx.jwks,
                 now: @now
               )
    end

    assert :ok =
             JwtVerifier.verify(request(token(ctx.private_key, valid_claims())),
               app_id: @app_id,
               jwks: ctx.jwks,
               now: @now + 600 + 300
             )
  end

  test "requires the activity service URL", ctx do
    request = %{request(token(ctx.private_key, valid_claims())) | payload: %{}}

    assert {:error, :missing_service_url} =
             JwtVerifier.verify(request, app_id: @app_id, jwks: ctx.jwks, now: @now)
  end

  test "rejects a non-bearer header and a token signed by another key", ctx do
    signed = token(ctx.private_key, valid_claims())

    for header <- ["Basic abc", "Bearer", signed] do
      request = %{headers: %{"authorization" => header}, payload: %{"serviceUrl" => @service_url}}

      assert {:error, :invalid_authorization} =
               JwtVerifier.verify(request, app_id: @app_id, jwks: ctx.jwks, now: @now)
    end

    assert {:error, :invalid_signature} =
             JwtVerifier.verify(request(token(ctx.other_key, valid_claims())),
               app_id: @app_id,
               jwks: [%{"kty" => "broken"} | ctx.jwks],
               now: @now
             )
  end

  test "fetches signing keys once and serves later requests from the cache", ctx do
    start_supervised!(JwtVerifier)
    Process.put(:test_pid, self())
    Process.put(:keys_response, {:ok, %Req.Response{status: 200, body: %{"keys" => ctx.jwks}}})
    url = "https://keys.test/#{System.unique_integer([:positive])}"
    opts = [app_id: @app_id, now: @now, req: FakeReq, openid_keys_url: url]
    request = request(token(ctx.private_key, valid_claims()))

    assert :ok = JwtVerifier.verify(request, opts)
    assert :ok = JwtVerifier.verify(request, opts)
    assert_received {:keys_request, ^url}
    refute_received {:keys_request, _}

    assert :ok = JwtVerifier.clear_cache()
    Process.put(:keys_response, {:ok, %Req.Response{status: 200, body: %{keys: ctx.jwks}}})
    assert :ok = JwtVerifier.verify(request, opts)
    assert_received {:keys_request, ^url}
  end

  test "returns key endpoint failures without caching them", ctx do
    Process.put(:test_pid, self())
    request = request(token(ctx.private_key, valid_claims()))

    for {response, expected} <- [
          {{:ok, %Req.Response{status: 503, body: "down"}}, {:openid_keys_error, 503, "down"}},
          {{:error, :timeout}, :timeout}
        ] do
      Process.put(:keys_response, response)
      url = "https://keys.test/#{System.unique_integer([:positive])}"
      opts = [app_id: @app_id, now: @now, req: FakeReq, openid_keys_url: url]

      assert {:error, ^expected} = JwtVerifier.verify(request, opts)
      assert {:error, ^expected} = JwtVerifier.verify(request, opts)
      assert_received {:keys_request, ^url}
      assert_received {:keys_request, ^url}
    end
  end

  test "fetches the keys again when the token names a key the cache does not hold", ctx do
    start_supervised!(JwtVerifier)
    Process.put(:test_pid, self())
    rotated = ctx.other_key
    {_info, rotated_public} = JOSE.JWK.to_public_map(rotated)
    rotated_public = Map.merge(rotated_public, %{"kid" => "rotated-key", "alg" => "RS256"})
    url = "https://keys.test/#{System.unique_integer([:positive])}"
    opts = [app_id: @app_id, now: @now, req: FakeReq, openid_keys_url: url, openid_refetch_seconds: 0]

    Process.put(:keys_response, {:ok, %Req.Response{status: 200, body: %{"keys" => ctx.jwks}}})
    assert :ok = JwtVerifier.verify(request(token(ctx.private_key, valid_claims())), opts)
    assert_received {:keys_request, ^url}

    Process.put(
      :keys_response,
      {:ok, %Req.Response{status: 200, body: %{"keys" => [rotated_public | ctx.jwks]}}}
    )

    rotated_request = request(token(rotated, valid_claims(), "rotated-key"))
    assert :ok = JwtVerifier.verify(rotated_request, opts)
    assert_received {:keys_request, ^url}

    assert :ok = JwtVerifier.verify(rotated_request, opts)
    assert :ok = JwtVerifier.verify(request(token(ctx.private_key, valid_claims())), opts)
    refute_received {:keys_request, _}
  end

  test "limits refetches caused by unknown key IDs", ctx do
    start_supervised!(JwtVerifier)
    Process.put(:test_pid, self())
    Process.put(:keys_response, {:ok, %Req.Response{status: 200, body: %{"keys" => ctx.jwks}}})
    url = "https://keys.test/#{System.unique_integer([:positive])}"
    opts = [app_id: @app_id, now: @now, req: FakeReq, openid_keys_url: url]

    assert :ok = JwtVerifier.verify(request(token(ctx.private_key, valid_claims())), opts)
    assert_received {:keys_request, ^url}

    unknown = request(token(ctx.other_key, valid_claims(), "unknown-key"))
    assert {:error, :invalid_signature} = JwtVerifier.verify(unknown, opts)
    refute_received {:keys_request, _}
  end

  test "limits refetches caused by unknown key IDs while the key endpoint fails", ctx do
    start_supervised!(JwtVerifier)
    Process.put(:test_pid, self())
    url = "https://keys.test/#{System.unique_integer([:positive])}"
    opts = [app_id: @app_id, now: @now, req: FakeReq, openid_keys_url: url]
    now = System.system_time(:second)

    # Valid cached keys whose last fetch is older than the refetch interval.
    :ets.insert(:jido_chat_teams_openid_keys_cache, {url, ctx.jwks, now + 3_600, now - 120})
    Process.put(:keys_response, {:ok, %Req.Response{status: 503, body: "down"}})

    unknown = request(token(ctx.other_key, valid_claims(), "unknown-key"))
    assert {:error, {:openid_keys_error, 503, "down"}} = JwtVerifier.verify(unknown, opts)
    assert_received {:keys_request, ^url}

    assert {:error, :invalid_signature} = JwtVerifier.verify(unknown, opts)
    assert {:error, :invalid_signature} = JwtVerifier.verify(unknown, opts)
    refute_received {:keys_request, _}

    # The cached keys still verify tokens signed with a known key.
    assert :ok = JwtVerifier.verify(request(token(ctx.private_key, valid_claims())), opts)
    refute_received {:keys_request, _}
  end

  test "fetches the keys on every verification without the cache process", ctx do
    Process.put(:test_pid, self())
    Process.put(:keys_response, {:ok, %Req.Response{status: 200, body: %{"keys" => ctx.jwks}}})
    url = "https://keys.test/#{System.unique_integer([:positive])}"
    opts = [app_id: @app_id, now: @now, req: FakeReq, openid_keys_url: url]
    request = request(token(ctx.private_key, valid_claims()))

    assert :ets.whereis(:jido_chat_teams_openid_keys_cache) == :undefined
    assert :ok = JwtVerifier.verify(request, opts)
    assert :ok = JwtVerifier.verify(request, opts)
    assert_received {:keys_request, ^url}
    assert_received {:keys_request, ^url}
    assert :ok = JwtVerifier.clear_cache()
  end

  defp valid_claims do
    %{
      "iss" => "https://api.botframework.com",
      "aud" => @app_id,
      "exp" => @now + 600,
      "nbf" => @now - 10,
      "serviceurl" => @service_url
    }
  end

  defp token(private_key, claims, kid \\ "test-key") do
    private_key
    |> JOSE.JWT.sign(%{"alg" => "RS256", "kid" => kid}, claims)
    |> JOSE.JWS.compact()
    |> elem(1)
  end

  defp request(token) do
    %{
      headers: %{"authorization" => "Bearer #{token}"},
      payload: %{"serviceUrl" => @service_url}
    }
  end
end
