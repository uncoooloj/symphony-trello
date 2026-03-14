defmodule SymphonyElixir.Tracker.ProviderConfig do
  @moduledoc """
  Provider-specific config requirement metadata used for validation and error formatting.
  """

  alias SymphonyElixir.Tracker.ProviderKind

  @linear_provider ProviderKind.linear()
  @trello_provider ProviderKind.trello()
  @memory_provider ProviderKind.memory()

  @type requirement_key :: :api_key | :project_slug | :token | :board_id | :app_secret

  @type requirement :: %{
          key: requirement_key(),
          path: [atom()],
          env: String.t() | nil,
          reason: String.t() | nil,
          required_if: atom() | nil
        }

  @linear_requirements [
    %{key: :api_key, path: [:tracker, :linear, :api_key], env: "LINEAR_API_KEY", reason: nil, required_if: nil},
    %{key: :project_slug, path: [:tracker, :linear, :project_slug], env: nil, reason: nil, required_if: nil}
  ]

  @trello_requirements [
    %{key: :api_key, path: [:tracker, :trello, :api_key], env: "TRELLO_API_KEY", reason: nil, required_if: nil},
    %{key: :token, path: [:tracker, :trello, :token], env: "TRELLO_TOKEN", reason: nil, required_if: nil},
    %{key: :board_id, path: [:tracker, :trello, :board_id], env: "TRELLO_BOARD_ID", reason: nil, required_if: nil},
    %{
      key: :app_secret,
      path: [:tracker, :trello, :app_secret],
      env: "TRELLO_APP_SECRET",
      reason: "when Trello webhook acceleration is enabled",
      required_if: :trello_webhooks_enabled
    }
  ]

  @spec requirements(ProviderKind.t()) :: [requirement()]
  def requirements(@linear_provider), do: @linear_requirements
  def requirements(@trello_provider), do: @trello_requirements
  def requirements(@memory_provider), do: []

  @spec missing_requirement(ProviderKind.t(), term()) :: requirement() | nil
  def missing_requirement(provider, settings) do
    provider
    |> requirements()
    |> Enum.filter(&required?(&1, settings))
    |> Enum.find(&missing?(&1, settings))
  end

  @spec format_missing_requirement(ProviderKind.t(), requirement()) :: String.t()
  def format_missing_requirement(_provider, requirement) do
    path = format_path(requirement.path)

    base =
      case requirement.env do
        env when is_binary(env) ->
          "Invalid WORKFLOW.md config: missing `#{path}` or `#{env}`."

        _ ->
          "Invalid WORKFLOW.md config: missing `#{path}`."
      end

    case requirement.reason do
      reason when is_binary(reason) -> String.replace_trailing(base, ".", " #{reason}.")
      _ -> base
    end
  end

  defp required?(%{required_if: nil}, _settings), do: true

  defp required?(%{required_if: :trello_webhooks_enabled}, settings) do
    case get_path(settings, [:tracker, :trello, :webhook_callback_url]) do
      value when is_binary(value) -> String.trim(value) != ""
      _ -> false
    end
  end

  defp required?(_requirement, _settings), do: true

  defp missing?(requirement, settings) do
    settings
    |> get_path(requirement.path)
    |> blank?()
  end

  defp blank?(value) when is_binary(value), do: String.trim(value) == ""
  defp blank?(nil), do: true
  defp blank?(_value), do: false

  defp get_path(settings, path) when is_list(path) do
    Enum.reduce_while(path, settings, fn key, current ->
      case current do
        %{} = map ->
          {:cont, Map.get(map, key)}

        _ ->
          {:halt, nil}
      end
    end)
  end

  defp format_path(path) do
    path
    |> Enum.map(&Atom.to_string/1)
    |> Enum.join(".")
  end
end
