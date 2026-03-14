defmodule SymphonyElixir.Tracker.WorkItem do
  @moduledoc """
  Canonical work item representation used by the orchestrator and provider adapters.
  """

  alias SymphonyElixir.Tracker.ProviderKind

  @type provider_kind :: ProviderKind.t()
  @type canonical_status :: :queued | :running | :awaiting_review | :blocked | :failed | :done

  @provider_kinds ProviderKind.all()
  @canonical_statuses [:queued, :running, :awaiting_review, :blocked, :failed, :done]
  @canonical_status_aliases %{
    "queued" => :queued,
    "running" => :running,
    "awaiting_review" => :awaiting_review,
    "awaiting-review" => :awaiting_review,
    "awaiting review" => :awaiting_review,
    "blocked" => :blocked,
    "failed" => :failed,
    "done" => :done
  }

  defstruct [
    :provider,
    :id,
    :identifier,
    :title,
    :description,
    :priority,
    :external_state,
    :canonical_status,
    :state,
    :branch_name,
    :url,
    :assignee_id,
    blocked_by: [],
    labels: [],
    assigned_to_worker: true,
    created_at: nil,
    updated_at: nil,
    tracker_meta: %{}
  ]

  @type t :: %__MODULE__{
          provider: provider_kind() | nil,
          id: String.t() | nil,
          identifier: String.t() | nil,
          title: String.t() | nil,
          description: String.t() | nil,
          priority: 1..4 | nil,
          external_state: String.t() | nil,
          canonical_status: canonical_status() | nil,
          state: String.t() | nil,
          branch_name: String.t() | nil,
          url: String.t() | nil,
          assignee_id: String.t() | nil,
          blocked_by: [map()],
          labels: [String.t()],
          assigned_to_worker: boolean(),
          created_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil,
          tracker_meta: map()
        }

  @spec provider_kinds() :: [provider_kind()]
  def provider_kinds, do: @provider_kinds

  @spec canonical_statuses() :: [canonical_status()]
  def canonical_statuses, do: @canonical_statuses

  @spec parse_provider(term()) :: {:ok, provider_kind()} | :error
  def parse_provider(value), do: ProviderKind.parse(value)

  @spec parse_canonical_status(term()) :: {:ok, canonical_status()} | :error
  def parse_canonical_status(value) when is_atom(value) and value in @canonical_statuses,
    do: {:ok, value}

  def parse_canonical_status(value) when is_binary(value) do
    value
    |> String.trim()
    |> String.downcase()
    |> then(&Map.fetch(@canonical_status_aliases, &1))
    |> case do
      {:ok, status} -> {:ok, status}
      :error -> :error
    end
  end

  def parse_canonical_status(_value), do: :error

  @spec normalize_state(String.t() | nil) :: String.t() | nil
  def normalize_state(value) when is_binary(value) do
    value
    |> String.trim()
    |> String.downcase()
  end

  def normalize_state(_value), do: nil

  @spec active?(t()) :: boolean()
  def active?(%__MODULE__{} = item), do: active_status?(canonical_status(item))

  @spec active_status?(canonical_status() | nil) :: boolean()
  def active_status?(status) when status in [:queued, :running], do: true
  def active_status?(_status), do: false

  @spec terminal?(t()) :: boolean()
  def terminal?(%__MODULE__{} = item), do: terminal_status?(canonical_status(item))

  @spec terminal_status?(canonical_status() | nil) :: boolean()
  def terminal_status?(status) when status in [:done, :failed], do: true
  def terminal_status?(_status), do: false

  @spec queued?(t()) :: boolean()
  def queued?(%__MODULE__{} = item) do
    canonical_status(item) == :queued
  end

  def queued?(_item), do: false

  @spec canonical_status(t()) :: canonical_status() | nil
  def canonical_status(%__MODULE__{canonical_status: status}) when status in @canonical_statuses,
    do: status

  def canonical_status(%__MODULE__{state: state}), do: infer_canonical_status(state)

  @spec with_external_state(t(), String.t() | nil) :: t()
  def with_external_state(%__MODULE__{} = item, state) do
    %{item | external_state: state, state: state}
  end

  @spec label_names(t()) :: [String.t()]
  def label_names(%__MODULE__{labels: labels}), do: labels

  defp infer_canonical_status(state) when is_binary(state) do
    case normalize_state(state) do
      value when value in ["todo", "backlog", "ready for ai"] -> :queued
      value when value in ["human review", "review"] -> :awaiting_review
      value when value in ["blocked"] -> :blocked
      value when value in ["failed"] -> :failed
      value when value in ["done", "closed", "cancelled", "canceled", "duplicate"] -> :done
      value when is_binary(value) and value != "" -> :running
      _ -> nil
    end
  end

  defp infer_canonical_status(_state), do: nil
end
