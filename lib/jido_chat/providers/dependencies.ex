defmodule Jido.Chat.Providers.Dependencies do
  @moduledoc false

  @doc false
  @spec req(module()) :: :ok | {:error, {:not_attempted, {:missing_dependency, atom()}}}
  def req(module \\ Req)
  def req(Req), do: check(req: Req)
  def req(_custom), do: :ok

  @doc false
  @spec discord_gateway() :: :ok | {:error, {:not_attempted, {:missing_dependency, atom()}}}
  def discord_gateway, do: check(mint: Mint.HTTP1, mint_web_socket: Mint.WebSocket)
  @doc false
  @spec slack_socket() :: :ok | {:error, {:not_attempted, {:missing_dependency, atom()}}}
  def slack_socket, do: check(websockex: WebSockex)
  @doc false
  @spec telegram() :: :ok | {:error, {:not_attempted, {:missing_dependency, atom()}}}
  def telegram, do: check(ex_gram: ExGram, req: Req)
  @doc false
  @spec teams() :: :ok | {:error, {:not_attempted, {:missing_dependency, atom()}}}
  def teams, do: check(jose: JOSE.JWT, req: Req)
  @doc false
  @spec whatsapp() :: :ok | {:error, {:not_attempted, {:missing_dependency, atom()}}}
  def whatsapp, do: check(amarula: Amarula)

  @doc false
  @spec check(keyword(module())) :: :ok | {:error, {:not_attempted, {:missing_dependency, atom()}}}
  def check(dependencies) do
    case Enum.find(dependencies, fn {_app, module} -> not Code.ensure_loaded?(module) end) do
      nil -> :ok
      {app, _module} -> {:error, {:not_attempted, {:missing_dependency, app}}}
    end
  end
end
