defmodule SymphonyElixir.Tracker.Provider do
  @moduledoc """
  Provider behaviour for tracker-backed work item reads and state transitions.
  """

  alias SymphonyElixir.Tracker.WorkItem

  @type capability ::
          :comments | :editable_comments | :custom_fields | :attachments | :webhooks | :assignees | :followups

  @callback capabilities() :: [capability()]
  @callback fetch_candidate_items() :: {:ok, [WorkItem.t()]} | {:error, term()}
  @callback fetch_items_by_external_states([String.t()]) :: {:ok, [WorkItem.t()]} | {:error, term()}
  @callback fetch_item_states_by_ids([String.t()]) :: {:ok, [WorkItem.t()]} | {:error, term()}
  @callback get_item(String.t()) :: {:ok, WorkItem.t()} | {:error, term()}
  @callback move_item(String.t(), String.t()) :: :ok | {:error, term()}
end
