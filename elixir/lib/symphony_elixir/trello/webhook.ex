defmodule SymphonyElixir.Trello.Webhook do
  @moduledoc """
  Trello webhook signature verification.
  """

  @spec valid_signature?(binary(), String.t(), String.t(), String.t() | nil) :: boolean()
  def valid_signature?(raw_body, callback_url, app_secret, header_value)
      when is_binary(raw_body) and is_binary(callback_url) and is_binary(app_secret) do
    digest =
      :crypto.mac(:hmac, :sha, app_secret, raw_body <> callback_url)
      |> Base.encode64()

    Plug.Crypto.secure_compare(digest, header_value || "")
  rescue
    _error -> false
  end
end
