defmodule SymphonyElixir.Tracker.Memory do
  @moduledoc """
  In-memory tracker adapter used for tests and local development.
  """

  @behaviour SymphonyElixir.Tracker
  @behaviour SymphonyElixir.Tracker.Provider
  @behaviour SymphonyElixir.Tracker.ToolAdapter

  alias SymphonyElixir.Tracker.WorkItem, as: Issue

  @spec fetch_candidate_issues() :: {:ok, [Issue.t()]} | {:error, term()}
  def fetch_candidate_issues do
    fetch_candidate_items()
  end

  @spec capabilities() :: [SymphonyElixir.Tracker.Provider.capability()]
  def capabilities do
    [:comments]
  end

  @spec fetch_candidate_items() :: {:ok, [Issue.t()]} | {:error, term()}
  def fetch_candidate_items do
    {:ok, issue_entries()}
  end

  @spec fetch_issues_by_states([String.t()]) :: {:ok, [Issue.t()]} | {:error, term()}
  def fetch_issues_by_states(state_names) do
    fetch_items_by_external_states(state_names)
  end

  @spec fetch_items_by_external_states([String.t()]) :: {:ok, [Issue.t()]} | {:error, term()}
  def fetch_items_by_external_states(state_names) do
    normalized_states =
      state_names
      |> Enum.map(&normalize_state/1)
      |> MapSet.new()

    {:ok,
     Enum.filter(issue_entries(), fn %Issue{state: state} ->
       MapSet.member?(normalized_states, normalize_state(state))
     end)}
  end

  @spec fetch_issue_states_by_ids([String.t()]) :: {:ok, [Issue.t()]} | {:error, term()}
  def fetch_issue_states_by_ids(issue_ids) do
    fetch_item_states_by_ids(issue_ids)
  end

  @spec fetch_item_states_by_ids([String.t()]) :: {:ok, [Issue.t()]} | {:error, term()}
  def fetch_item_states_by_ids(issue_ids) do
    wanted_ids = MapSet.new(issue_ids)

    {:ok,
     Enum.filter(issue_entries(), fn %Issue{id: id} ->
       MapSet.member?(wanted_ids, id)
     end)}
  end

  @spec get_item(String.t()) :: {:ok, Issue.t()} | {:error, term()}
  def get_item(item_id) when is_binary(item_id) do
    case Enum.find(issue_entries(), &(&1.id == item_id)) do
      %Issue{} = item -> {:ok, item}
      nil -> {:error, :not_found}
    end
  end

  @spec create_comment(String.t(), String.t()) :: :ok | {:error, term()}
  def create_comment(issue_id, body) do
    send_event({:memory_tracker_comment, issue_id, body})
    :ok
  end

  @spec update_issue_state(String.t(), String.t()) :: :ok | {:error, term()}
  def update_issue_state(issue_id, state_name) do
    move_item(issue_id, state_name)
  end

  @spec move_item(String.t(), String.t()) :: :ok | {:error, term()}
  def move_item(issue_id, state_name) do
    send_event({:memory_tracker_state_update, issue_id, state_name})
    :ok
  end

  @spec task_get(map(), keyword()) :: {:ok, map()} | {:error, term()}
  def task_get(%{"itemId" => item_id}, _opts) do
    with {:ok, %Issue{} = item} <- get_item(item_id) do
      {:ok, %{"task" => work_item_payload(item)}}
    end
  end

  def task_get(_arguments, _opts), do: {:error, :missing_item_id}

  @spec task_move(map(), keyword()) :: {:ok, map()} | {:error, term()}
  def task_move(%{"itemId" => item_id, "state" => state_name}, _opts) do
    with :ok <- move_item(item_id, state_name) do
      {:ok, %{"itemId" => item_id, "state" => state_name}}
    end
  end

  def task_move(_arguments, _opts), do: {:error, :missing_state}

  @spec task_upsert_workpad(map(), keyword()) :: {:ok, map()} | {:error, term()}
  def task_upsert_workpad(%{"itemId" => item_id, "body" => body}, _opts) do
    with :ok <- create_comment(item_id, body) do
      {:ok, %{"itemId" => item_id, "body" => body}}
    end
  end

  def task_upsert_workpad(_arguments, _opts), do: {:error, :missing_body}

  @spec task_set_field(map(), keyword()) :: {:ok, map()} | {:error, term()}
  def task_set_field(%{"itemId" => item_id, "field" => field, "value" => value}, _opts) do
    send_event({:memory_tracker_field_set, item_id, field, value})
    {:ok, %{"itemId" => item_id, "field" => field, "value" => value}}
  end

  def task_set_field(_arguments, _opts), do: {:error, :missing_field}

  @spec task_attach_link(map(), keyword()) :: {:ok, map()} | {:error, term()}
  def task_attach_link(%{"itemId" => item_id, "url" => url} = arguments, _opts) do
    title = Map.get(arguments, "title")
    send_event({:memory_tracker_link_attached, item_id, url, title})
    {:ok, %{"itemId" => item_id, "url" => url, "title" => title}}
  end

  def task_attach_link(_arguments, _opts), do: {:error, :missing_url}

  @spec task_create_followup(map(), keyword()) :: {:ok, map()} | {:error, term()}
  def task_create_followup(%{"itemId" => item_id, "title" => title} = arguments, _opts) do
    description = Map.get(arguments, "description")
    send_event({:memory_tracker_followup_created, item_id, title, description})
    {:ok, %{"parentItemId" => item_id, "title" => title, "description" => description}}
  end

  def task_create_followup(_arguments, _opts), do: {:error, :missing_title}

  defp configured_issues do
    Application.get_env(:symphony_elixir, :memory_tracker_issues, [])
  end

  defp issue_entries do
    Enum.filter(configured_issues(), &match?(%Issue{}, &1))
  end

  defp work_item_payload(%Issue{} = issue) do
    issue
    |> Map.from_struct()
    |> Map.new(fn {key, value} -> {to_string(key), value} end)
  end

  defp send_event(message) do
    case Application.get_env(:symphony_elixir, :memory_tracker_recipient) do
      pid when is_pid(pid) -> send(pid, message)
      _ -> :ok
    end
  end

  defp normalize_state(state) when is_binary(state) do
    state
    |> String.trim()
    |> String.downcase()
  end

  defp normalize_state(_state), do: ""
end
