defmodule SymphonyElixir.Tracker.ToolAdapter do
  @moduledoc """
  Provider-facing behaviour for generic task tools exposed to Codex.
  """

  @callback task_get(map(), keyword()) :: {:ok, map()} | {:error, term()}
  @callback task_move(map(), keyword()) :: {:ok, map()} | {:error, term()}
  @callback task_upsert_workpad(map(), keyword()) :: {:ok, map()} | {:error, term()}
  @callback task_set_field(map(), keyword()) :: {:ok, map()} | {:error, term()}
  @callback task_attach_link(map(), keyword()) :: {:ok, map()} | {:error, term()}
  @callback task_create_followup(map(), keyword()) :: {:ok, map()} | {:error, term()}
end
