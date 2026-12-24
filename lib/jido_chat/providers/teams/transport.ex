defmodule Jido.Chat.Teams.Transport do
  @moduledoc """
  Transport contract for Microsoft Bot Connector activity operations.
  """

  alias Jido.Chat.Teams.ConversationRef

  @typedoc "A Bot Connector response body, or the failure reason."
  @type api_result :: {:ok, map()} | {:error, term()}

  @doc "Sends an Activity to the conversation."
  @callback send_activity(ConversationRef.t(), map(), keyword()) :: api_result()

  @doc "Sends an Activity as a reply to the Activity with the given ID."
  @callback reply_to_activity(ConversationRef.t(), String.t(), map(), keyword()) :: api_result()

  @doc "Replaces the Activity with the given ID."
  @callback update_activity(ConversationRef.t(), String.t(), map(), keyword()) :: api_result()

  @doc "Deletes the Activity with the given ID. A success returns `{:ok, map()}`."
  @callback delete_activity(ConversationRef.t(), String.t(), keyword()) :: api_result()

  @doc "Downloads the bytes of an inbound attachment URL."
  @callback download_media(String.t(), keyword()) :: {:ok, binary()} | {:error, term()}
end
