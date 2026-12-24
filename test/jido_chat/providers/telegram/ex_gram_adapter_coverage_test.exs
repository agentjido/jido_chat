defmodule Jido.Chat.Telegram.ExGramAdapterCoverageTest do
  # ExGram reads its configured base URL from the application environment.
  use ExUnit.Case, async: false
  alias Jido.Chat.Telegram.{ExGramAdapter, TestHTTP}

  setup do
    previous = Application.fetch_env(:ex_gram, :base_url)

    on_exit(fn ->
      case previous do
        {:ok, value} -> Application.put_env(:ex_gram, :base_url, value)
        :error -> Application.delete_env(:ex_gram, :base_url)
      end
    end)
  end

  test "requests without options, or with unsupported options, use the configured ExGram base URL" do
    for call <- [
          fn -> ExGramAdapter.request(:post, "/botfixture/getMe", %{}) end,
          fn -> ExGramAdapter.request(:post, "/botfixture/getMe", %{}, :not_options) end
        ] do
      {result, wire} =
        TestHTTP.serve(200, ~s({"ok":true,"result":{"id":7}}), fn url ->
          Application.put_env(:ex_gram, :base_url, url)
          call.()
        end)

      assert result == {:ok, %{id: 7}}
      assert wire =~ "POST /botfixture/getMe HTTP/1.1"
    end
  end
end
