defmodule SymphonyElixirWeb.ProviderWebhookController do
  @moduledoc """
  Provider-agnostic webhook endpoint used to accelerate orchestrator refreshes.
  """

  use Phoenix.Controller, formats: [:json]

  alias Plug.Conn
  alias SymphonyElixir.{Config, Orchestrator}
  alias SymphonyElixir.Tracker.ProviderKind
  alias SymphonyElixir.Trello.Webhook, as: TrelloWebhook

  @trello_provider ProviderKind.trello()

  @spec head(Conn.t(), map()) :: Conn.t()
  def head(conn, %{"provider" => provider_name}) do
    case resolve_provider(provider_name) do
      {:ok, @trello_provider} ->
        send_resp(conn, 200, "")

      {:ok, _provider} ->
        provider_webhooks_not_supported(conn, provider_name)

      {:error, :provider_mismatch} ->
        provider_mismatch(conn, provider_name)

      {:error, :unsupported_provider} ->
        provider_not_found(conn, provider_name)
    end
  end

  def head(conn, _params), do: provider_not_found(conn, nil)

  @spec create(Conn.t(), map()) :: Conn.t()
  def create(conn, %{"provider" => provider_name}) do
    case resolve_provider(provider_name) do
      {:ok, @trello_provider} ->
        handle_trello_webhook(conn)

      {:ok, _provider} ->
        provider_webhooks_not_supported(conn, provider_name)

      {:error, :provider_mismatch} ->
        provider_mismatch(conn, provider_name)

      {:error, :unsupported_provider} ->
        provider_not_found(conn, provider_name)
    end
  end

  def create(conn, _params), do: provider_not_found(conn, nil)

  defp resolve_provider(provider_name) when is_binary(provider_name) do
    with {:ok, provider} <- parse_provider(provider_name),
         :ok <- ensure_active_provider(provider) do
      {:ok, provider}
    end
  end

  defp resolve_provider(_provider_name), do: {:error, :unsupported_provider}

  defp parse_provider(provider_name) do
    case ProviderKind.parse(provider_name) do
      {:ok, provider} -> {:ok, provider}
      :error -> {:error, :unsupported_provider}
    end
  end

  defp ensure_active_provider(provider) do
    if Config.tracker_provider() == provider do
      :ok
    else
      {:error, :provider_mismatch}
    end
  end

  defp handle_trello_webhook(conn) do
    trello = Config.settings!().tracker.trello
    signature = Plug.Conn.get_req_header(conn, "x-trello-webhook") |> List.first()
    raw_body = conn.private[:raw_body] || ""

    if TrelloWebhook.valid_signature?(raw_body, trello.webhook_callback_url, trello.app_secret, signature) do
      case Orchestrator.request_refresh() do
        :unavailable ->
          conn
          |> put_status(503)
          |> json(%{error: %{code: "orchestrator_unavailable", message: "Orchestrator is unavailable"}})

        _payload ->
          conn
          |> put_status(202)
          |> json(%{ok: true})
      end
    else
      conn
      |> put_status(403)
      |> json(%{error: %{code: "invalid_signature", message: "Invalid Trello webhook signature"}})
    end
  end

  defp provider_webhooks_not_supported(conn, provider_name) do
    conn
    |> put_status(501)
    |> json(%{
      error: %{
        code: "provider_webhooks_not_supported",
        message: "Webhook handling is not implemented for provider #{inspect(provider_name)}."
      }
    })
  end

  defp provider_mismatch(conn, provider_name) do
    conn
    |> put_status(409)
    |> json(%{
      error: %{
        code: "provider_mismatch",
        message: "Webhook route provider #{inspect(provider_name)} does not match the configured tracker provider."
      }
    })
  end

  defp provider_not_found(conn, provider_name) do
    conn
    |> put_status(404)
    |> json(%{
      error: %{
        code: "provider_not_found",
        message: "Unsupported webhook provider #{inspect(provider_name)}."
      }
    })
  end
end
