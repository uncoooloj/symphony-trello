defmodule SymphonyElixir.Tracker do
  @moduledoc """
  Adapter boundary for issue tracker reads and writes.
  """

  alias SymphonyElixir.Config
  alias SymphonyElixir.Linear.Constants, as: LinearConstants
  alias SymphonyElixir.Tracker.ProviderKind
  alias SymphonyElixir.Tracker.WorkItem

  @linear_provider ProviderKind.linear()
  @trello_provider ProviderKind.trello()
  @memory_provider ProviderKind.memory()

  @callback fetch_candidate_issues() :: {:ok, [term()]} | {:error, term()}
  @callback fetch_issues_by_states([String.t()]) :: {:ok, [term()]} | {:error, term()}
  @callback fetch_issue_states_by_ids([String.t()]) :: {:ok, [term()]} | {:error, term()}
  @callback create_comment(String.t(), String.t()) :: :ok | {:error, term()}
  @callback update_issue_state(String.t(), String.t()) :: :ok | {:error, term()}

  @spec capabilities() :: [SymphonyElixir.Tracker.Provider.capability()]
  def capabilities do
    provider().capabilities()
  end

  @spec fetch_candidate_items() :: {:ok, [WorkItem.t()]} | {:error, term()}
  def fetch_candidate_items do
    provider().fetch_candidate_items()
  end

  @spec fetch_items_by_external_states([String.t()]) :: {:ok, [WorkItem.t()]} | {:error, term()}
  def fetch_items_by_external_states(states) do
    provider().fetch_items_by_external_states(states)
  end

  @spec fetch_item_states_by_ids([String.t()]) :: {:ok, [WorkItem.t()]} | {:error, term()}
  def fetch_item_states_by_ids(item_ids) do
    provider().fetch_item_states_by_ids(item_ids)
  end

  @spec get_item(String.t()) :: {:ok, WorkItem.t()} | {:error, term()}
  def get_item(item_id) do
    provider().get_item(item_id)
  end

  @spec move_item(String.t(), String.t()) :: :ok | {:error, term()}
  def move_item(item_id, state_name) do
    provider().move_item(item_id, state_name)
  end

  @spec tool_adapter() :: module()
  def tool_adapter do
    provider()
  end

  @spec fetch_candidate_issues() :: {:ok, [term()]} | {:error, term()}
  def fetch_candidate_issues do
    fetch_candidate_items()
  end

  @spec fetch_issues_by_states([String.t()]) :: {:ok, [term()]} | {:error, term()}
  def fetch_issues_by_states(states) do
    fetch_items_by_external_states(states)
  end

  @spec fetch_issue_states_by_ids([String.t()]) :: {:ok, [term()]} | {:error, term()}
  def fetch_issue_states_by_ids(issue_ids) do
    fetch_item_states_by_ids(issue_ids)
  end

  @spec create_comment(String.t(), String.t()) :: :ok | {:error, term()}
  def create_comment(issue_id, body) do
    provider().create_comment(issue_id, body)
  end

  @spec update_issue_state(String.t(), String.t()) :: :ok | {:error, term()}
  def update_issue_state(issue_id, state_name) do
    move_item(issue_id, state_name)
  end

  @spec provider() :: module()
  def provider do
    case Config.tracker_provider() do
      @memory_provider -> SymphonyElixir.Tracker.Memory
      @trello_provider -> SymphonyElixir.Trello.Provider
      _ -> SymphonyElixir.Linear.Adapter
    end
  end

  @spec adapter() :: module()
  def adapter do
    provider()
  end

  @spec project_url() :: String.t() | nil
  def project_url do
    Config.settings!().tracker
    |> project_url_for_provider(Config.tracker_provider())
  end

  defp project_url_for_provider(settings, @linear_provider) do
    case settings.linear.project_slug do
      project_slug when is_binary(project_slug) and project_slug != "" ->
        LinearConstants.project_issues_url(project_slug)

      _ ->
        nil
    end
  end

  defp project_url_for_provider(_settings, @trello_provider) do
    case SymphonyElixir.Trello.Provider.board_context() do
      {:ok, %{board_url: board_url}} when is_binary(board_url) and board_url != "" -> board_url
      _ -> nil
    end
  end

  defp project_url_for_provider(_settings, _provider), do: nil
end
