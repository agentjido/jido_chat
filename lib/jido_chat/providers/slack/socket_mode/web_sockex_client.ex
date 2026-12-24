defmodule Jido.Chat.Slack.SocketMode.WebSockexClient do
  @moduledoc """
  WebSocket client implementation for Slack Socket Mode backed by `WebSockex`.
  """

  @compile {:no_warn_undefined, WebSockex}

  if Code.ensure_loaded?(WebSockex), do: @behaviour(WebSockex)

  require Logger

  alias Jido.Chat.Providers.Dependencies

  @behaviour Jido.Chat.Slack.SocketMode.SocketClient

  @doc "Opens an asynchronous Socket Mode connection that sends frames to `owner`."
  @spec connect(String.t(), pid(), keyword()) :: {:ok, pid()} | {:error, term()}
  def connect(url, owner, opts \\ [])
      when is_binary(url) and is_pid(owner) and is_list(opts) do
    with :ok <- Dependencies.slack_socket() do
      WebSockex.start(url, __MODULE__, %{owner: owner}, connection_options(url, opts))
    end
  end

  @doc "Opens the same connection as `connect/3`, linked to the caller, for use under a supervisor."
  @spec start_link(String.t(), pid(), keyword()) :: {:ok, pid()} | {:error, term()}
  def start_link(url, owner, opts \\ [])
      when is_binary(url) and is_pid(owner) and is_list(opts) do
    with :ok <- Dependencies.slack_socket() do
      WebSockex.start_link(url, __MODULE__, %{owner: owner}, connection_options(url, opts))
    end
  end

  # A `wss` connection verifies the server certificate against the OS CA store and
  # checks the host name, whatever the installed WebSockex defaults are. Callers can
  # still pass their own `:ssl_options`, or `insecure: true` for a test server.
  @doc false
  @spec connection_options(String.t(), keyword()) :: keyword()
  def connection_options(url, opts) when is_binary(url) and is_list(opts) do
    opts
    |> Keyword.drop([:headers])
    |> Keyword.put_new(:insecure, false)
    |> put_verified_ssl_options(URI.parse(url))
    |> Keyword.put_new(:async, true)
    |> Keyword.put_new(:handle_initial_conn_failure, true)
    |> maybe_put_extra_headers(normalize_headers(opts[:headers]))
  end

  defp put_verified_ssl_options(opts, %URI{scheme: "wss"}) do
    if opts[:insecure] == true do
      opts
    else
      Keyword.put_new_lazy(opts, :ssl_options, fn ->
        [
          verify: :verify_peer,
          cacerts: :public_key.cacerts_get(),
          depth: 4,
          customize_hostname_check: [match_fun: :public_key.pkix_verify_hostname_match_fun(:https)]
        ]
      end)
    end
  end

  defp put_verified_ssl_options(opts, _uri), do: opts

  @doc "Sends one text frame on an open socket."
  @spec send_text(term(), String.t()) :: :ok | {:error, term()}
  def send_text(socket, payload) when is_binary(payload),
    do: cast(socket, {:send_text, payload})

  @doc "Closes an open socket."
  @spec close(term()) :: :ok | {:error, term()}
  def close(socket), do: cast(socket, :close)

  defp cast(socket, message) do
    with :ok <- Dependencies.slack_socket() do
      WebSockex.cast(socket, message)
    end
  end

  @doc false
  @spec handle_connect(term(), map()) :: {:ok, map()}
  def handle_connect(_conn, state) do
    Process.flag(:sensitive, true)
    send(state.owner, {:socket_mode, self(), :connected})
    {:ok, Map.put_new_lazy(state, :owner_monitor, fn -> Process.monitor(state.owner) end)}
  end

  @doc false
  @spec handle_frame(term(), map()) :: {:ok, map()}
  def handle_frame({:text, payload}, state) do
    send(state.owner, {:socket_mode, self(), {:text, payload}})
    {:ok, state}
  end

  def handle_frame({:binary, payload}, state) do
    send(state.owner, {:socket_mode, self(), {:binary, payload}})
    {:ok, state}
  end

  def handle_frame(_frame, state), do: {:ok, state}

  @doc false
  @spec handle_cast(term(), map()) :: {:reply, {:text, String.t()}, map()} | {:close, map()} | {:ok, map()}
  def handle_cast({:send_text, payload}, state), do: {:reply, {:text, payload}, state}

  def handle_cast(:close, state), do: {:close, state}

  def handle_cast(_message, state), do: {:ok, state}

  @doc false
  @spec handle_disconnect(map(), map()) :: {:ok, map()}
  def handle_disconnect(status, state) do
    Process.flag(:sensitive, true)
    reason = if is_atom(status.reason), do: status.reason, else: :connection_failure
    send(state.owner, {:socket_mode, self(), {:disconnected, reason}})
    {:ok, state}
  end

  @doc false
  @spec handle_ping(:ping | {:ping, binary()}, map()) :: {:reply, :pong | {:pong, binary()}, map()}
  def handle_ping(:ping, state), do: {:reply, :pong, state}
  def handle_ping({:ping, payload}, state), do: {:reply, {:pong, payload}, state}

  @doc false
  @spec handle_pong(term(), term()) :: {:ok, term()}
  def handle_pong(_frame, state), do: {:ok, state}

  @doc false
  @spec handle_info(term(), term()) :: {:ok, term()} | {:close, term()}
  def handle_info({:DOWN, ref, :process, _, _}, %{owner_monitor: ref} = state), do: {:close, state}

  def handle_info(message, state) do
    Logger.error("No handle_info/2 clause in #{__MODULE__} provided for #{inspect(message)}")
    {:ok, state}
  end

  @doc false
  @spec format_status(term(), list()) :: keyword()
  def format_status(_reason, [_dictionary, _state]), do: [data: [{"State", :redacted}]]

  @doc false
  @spec terminate(term(), term()) :: :ok
  def terminate(_reason, _state), do: :ok

  @doc false
  @spec code_change(term(), term(), term()) :: {:ok, term()}
  def code_change(_old_vsn, state, _extra), do: {:ok, state}

  @doc """
  Returns a child specification that starts `start_link/3`.

  Options are `:url`, `:owner`, and the `connect/3` options.
  """
  @spec child_spec(keyword()) :: Supervisor.child_spec()
  def child_spec(opts) when is_list(opts) do
    {url, opts} = Keyword.pop!(opts, :url)
    {owner, opts} = Keyword.pop!(opts, :owner)
    %{id: __MODULE__, start: {__MODULE__, :start_link, [url, owner, opts]}}
  end

  defp normalize_headers(nil), do: []

  defp normalize_headers(headers) when is_map(headers) do
    Enum.map(headers, fn {key, value} -> {to_string(key), to_string(value)} end)
  end

  defp normalize_headers(headers) when is_list(headers) do
    Enum.map(headers, fn {key, value} -> {to_string(key), to_string(value)} end)
  end

  defp maybe_put_extra_headers(opts, []), do: opts
  defp maybe_put_extra_headers(opts, headers), do: Keyword.put(opts, :extra_headers, headers)
end
