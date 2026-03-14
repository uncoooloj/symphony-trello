defmodule SymphonyElixir.Trello.Client do
  @moduledoc """
  Thin Trello REST client used by the Trello tracker provider.
  """

  require Logger

  alias SymphonyElixir.Config

  @base_url "https://api.trello.com/1"
  @client_identifier "symphony-elixir"

  @type response :: {:ok, map() | [map()]} | {:error, term()}

  @spec get_board(String.t()) :: response()
  def get_board(board_id), do: request(:get, "/boards/#{board_id}")

  @spec get_board_lists(String.t()) :: response()
  def get_board_lists(board_id), do: request(:get, "/boards/#{board_id}/lists")

  @spec create_board_list(String.t(), String.t(), String.t() | integer()) :: response()
  def create_board_list(board_id, name, pos \\ "bottom") do
    request(:post, "/boards/#{board_id}/lists", params: %{name: name, pos: pos})
  end

  @spec get_board_labels(String.t()) :: response()
  def get_board_labels(board_id), do: request(:get, "/boards/#{board_id}/labels")

  @spec create_board_label(String.t(), String.t(), String.t() | nil) :: response()
  def create_board_label(board_id, name, color) do
    request(:post, "/boards/#{board_id}/labels", params: %{name: name, color: color || "null"})
  end

  @spec get_board_custom_fields(String.t()) :: response()
  def get_board_custom_fields(board_id), do: request(:get, "/boards/#{board_id}/customFields")

  @spec get_board_cards(String.t()) :: response()
  def get_board_cards(board_id) do
    request(:get, "/boards/#{board_id}/cards",
      params: %{
        fields: "id,name,desc,idList,url,shortLink,idShort,dateLastActivity,idMembers,labels",
        customFieldItems: true
      }
    )
  end

  @spec get_card(String.t()) :: response()
  def get_card(card_id) do
    request(:get, "/cards/#{card_id}",
      params: %{
        fields: "id,name,desc,idList,url,shortLink,idShort,dateLastActivity,idMembers,labels",
        customFieldItems: true
      }
    )
  end

  @spec get_card_actions(String.t(), String.t()) :: response()
  def get_card_actions(card_id, filter \\ "commentCard") do
    request(:get, "/cards/#{card_id}/actions",
      params: %{filter: filter, limit: 1000, fields: "data,date,id,type"}
    )
  end

  @spec add_comment(String.t(), String.t()) :: response()
  def add_comment(card_id, text) do
    request(:post, "/cards/#{card_id}/actions/comments", params: %{text: text})
  end

  @spec update_comment(String.t(), String.t(), String.t()) :: response()
  def update_comment(card_id, action_id, text) do
    request(:put, "/cards/#{card_id}/actions/#{action_id}/comments", params: %{text: text})
  end

  @spec move_card(String.t(), String.t()) :: response()
  def move_card(card_id, list_id) do
    request(:put, "/cards/#{card_id}", params: %{idList: list_id})
  end

  @spec create_card(map()) :: response()
  def create_card(attrs) when is_map(attrs) do
    request(:post, "/cards", params: attrs)
  end

  @spec set_custom_field_item(String.t(), String.t(), map()) :: response()
  def set_custom_field_item(card_id, custom_field_id, payload) when is_map(payload) do
    request(:put, "/cards/#{card_id}/customField/#{custom_field_id}/item", json: payload)
  end

  @spec add_attachment(String.t(), String.t(), String.t() | nil) :: response()
  def add_attachment(card_id, url, name \\ nil) do
    request(:post, "/cards/#{card_id}/attachments", params: %{url: url, name: name})
  end

  @spec get_member(String.t()) :: response()
  def get_member(member_id), do: request(:get, "/members/#{member_id}")

  @spec get_me() :: response()
  def get_me, do: request(:get, "/members/me")

  @spec create_custom_field(map()) :: response()
  def create_custom_field(payload) when is_map(payload) do
    request(:post, "/customFields", json: payload)
  end

  @spec add_custom_field_option(String.t(), map()) :: response()
  def add_custom_field_option(custom_field_id, payload) when is_map(payload) do
    request(:post, "/customFields/#{custom_field_id}/options", json: payload)
  end

  @spec get_token_webhooks(String.t()) :: response()
  def get_token_webhooks(token) do
    request(:get, "/tokens/#{token}/webhooks")
  end

  @spec create_token_webhook(String.t(), map()) :: response()
  def create_token_webhook(token, attrs) when is_map(attrs) do
    request(:post, "/tokens/#{token}/webhooks", params: attrs)
  end

  @spec request(atom(), String.t(), keyword()) :: response()
  def request(method, path, opts \\ []) when method in [:get, :post, :put, :delete] do
    trello = Config.settings!().tracker.trello

    req =
      Req.new(
        base_url: @base_url,
        params: [key: trello.api_key, token: trello.token],
        headers: [{"x-trello-client-identifier", @client_identifier}, {"accept", "application/json"}]
      )

    request_opts =
      [method: method, url: path]
      |> maybe_put_request_opt(:params, Keyword.get(opts, :params))
      |> maybe_put_request_opt(:json, Keyword.get(opts, :json))

    case Req.request(req, request_opts) do
      {:ok, %Req.Response{status: status, body: body}} when status in 200..299 ->
        {:ok, body}

      {:ok, %Req.Response{status: status, body: body}} ->
        Logger.warning("Trello request failed method=#{method} path=#{path} status=#{status}")
        {:error, {:trello_api_status, status, body}}

      {:error, reason} ->
        Logger.warning("Trello request failed method=#{method} path=#{path} reason=#{inspect(reason)}")
        {:error, {:trello_api_request, reason}}
    end
  end

  defp maybe_put_request_opt(opts, _key, nil), do: opts
  defp maybe_put_request_opt(opts, :params, value), do: Keyword.put(opts, :params, normalize_params(value))
  defp maybe_put_request_opt(opts, key, value), do: Keyword.put(opts, key, value)

  defp normalize_params(params) when is_list(params) do
    Enum.reject(params, fn {_key, value} -> is_nil(value) end)
  end

  defp normalize_params(params) when is_map(params) do
    params
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)
    |> Enum.map(fn {key, value} -> {key, value} end)
  end
end
