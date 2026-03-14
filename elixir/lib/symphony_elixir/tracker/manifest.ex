defmodule SymphonyElixir.Tracker.Manifest do
  @moduledoc """
  Small file-backed store for provider bootstrap metadata.
  """

  @default_root ".symphony/providers"

  @spec root() :: String.t()
  def root do
    Application.get_env(:symphony_elixir, :provider_manifest_root, @default_root)
    |> Path.expand()
  end

  @spec path_for(String.t()) :: String.t()
  def path_for(file_name) when is_binary(file_name) do
    Path.join(root(), file_name)
  end
end
