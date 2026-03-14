defmodule Mix.Tasks.Trello.Bootstrap do
  @moduledoc """
  Bootstraps the configured Trello board with the lists, custom fields,
  and optional webhook required by Symphony.
  """

  use Mix.Task

  alias SymphonyElixir.Config
  alias SymphonyElixir.Trello.Bootstrap

  @shortdoc "Initialize the configured Trello board for Symphony"

  @impl Mix.Task
  def run(_args) do
    Mix.Task.run("app.config")

    case Config.validate!() do
      :ok ->
        :ok

      {:error, reason} ->
        Mix.raise(Config.format_error(reason))
    end

    case Application.ensure_all_started(:req) do
      {:ok, _started} ->
        :ok

      {:error, reason} ->
        Mix.raise("Unable to start Trello bootstrap dependencies: #{inspect(reason)}")
    end

    case Bootstrap.run() do
      {:ok, manifest} ->
        Mix.shell().info("Trello bootstrap complete for board #{get_in(manifest, ["board", "name"])}")

      {:error, :custom_fields_unavailable} ->
        Mix.raise("Custom Fields Power-Up is not enabled on the configured Trello board.")

      {:error, reason} ->
        Mix.raise("Trello bootstrap failed: #{inspect(reason)}")
    end
  end
end
