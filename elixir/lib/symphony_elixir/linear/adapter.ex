defmodule SymphonyElixir.Linear.Adapter do
  @moduledoc """
  Linear-backed tracker adapter.
  """

  @behaviour SymphonyElixir.Tracker
  @behaviour SymphonyElixir.Tracker.Provider
  @behaviour SymphonyElixir.Tracker.ToolAdapter

  alias SymphonyElixir.Linear.Client
  alias SymphonyElixir.Tracker.WorkItem

  @create_comment_mutation """
  mutation SymphonyCreateComment($issueId: String!, $body: String!) {
    commentCreate(input: {issueId: $issueId, body: $body}) {
      success
    }
  }
  """

  @update_state_mutation """
  mutation SymphonyUpdateIssueState($issueId: String!, $stateId: String!) {
    issueUpdate(id: $issueId, input: {stateId: $stateId}) {
      success
    }
  }
  """

  @state_lookup_query """
  query SymphonyResolveStateId($issueId: String!, $stateName: String!) {
    issue(id: $issueId) {
      team {
        states(filter: {name: {eq: $stateName}}, first: 1) {
          nodes {
            id
          }
        }
      }
    }
  }
  """

  @update_comment_mutation """
  mutation SymphonyUpdateComment($commentId: String!, $body: String!) {
    commentUpdate(id: $commentId, input: {body: $body}) {
      success
    }
  }
  """

  @issue_by_id_query """
  query SymphonyLinearIssueById($issueId: String!, $relationFirst: Int!) {
    issue(id: $issueId) {
      id
      identifier
      title
      description
      priority
      state {
        name
      }
      branchName
      url
      assignee {
        id
      }
      labels {
        nodes {
          name
        }
      }
      inverseRelations(first: $relationFirst) {
        nodes {
          type
          issue {
            id
            identifier
            state {
              name
            }
          }
        }
      }
      createdAt
      updatedAt
    }
  }
  """

  @spec fetch_candidate_issues() :: {:ok, [term()]} | {:error, term()}
  def fetch_candidate_issues, do: fetch_candidate_items()

  @spec capabilities() :: [SymphonyElixir.Tracker.Provider.capability()]
  def capabilities do
    [:comments, :attachments, :followups]
  end

  @spec fetch_candidate_items() :: {:ok, [WorkItem.t()]} | {:error, term()}
  def fetch_candidate_items, do: client_module().fetch_candidate_issues()

  @spec fetch_issues_by_states([String.t()]) :: {:ok, [term()]} | {:error, term()}
  def fetch_issues_by_states(states), do: fetch_items_by_external_states(states)

  @spec fetch_items_by_external_states([String.t()]) :: {:ok, [WorkItem.t()]} | {:error, term()}
  def fetch_items_by_external_states(states), do: client_module().fetch_issues_by_states(states)

  @spec fetch_issue_states_by_ids([String.t()]) :: {:ok, [term()]} | {:error, term()}
  def fetch_issue_states_by_ids(issue_ids), do: fetch_item_states_by_ids(issue_ids)

  @spec fetch_item_states_by_ids([String.t()]) :: {:ok, [WorkItem.t()]} | {:error, term()}
  def fetch_item_states_by_ids(issue_ids), do: client_module().fetch_issue_states_by_ids(issue_ids)

  @spec get_item(String.t()) :: {:ok, WorkItem.t()} | {:error, term()}
  def get_item(item_id) when is_binary(item_id) do
    with {:ok, response} <- client_module().graphql(@issue_by_id_query, %{issueId: item_id, relationFirst: 50}),
         issue when is_map(issue) <- get_in(response, ["data", "issue"]),
         %WorkItem{} = work_item <- Client.normalize_issue_for_test(issue) do
      {:ok, work_item}
    else
      nil -> {:error, :not_found}
      {:error, reason} -> {:error, reason}
      _ -> {:error, :not_found}
    end
  end

  @spec create_comment(String.t(), String.t()) :: :ok | {:error, term()}
  def create_comment(issue_id, body) when is_binary(issue_id) and is_binary(body) do
    with {:ok, response} <- client_module().graphql(@create_comment_mutation, %{issueId: issue_id, body: body}),
         true <- get_in(response, ["data", "commentCreate", "success"]) == true do
      :ok
    else
      false -> {:error, :comment_create_failed}
      {:error, reason} -> {:error, reason}
      _ -> {:error, :comment_create_failed}
    end
  end

  @spec update_issue_state(String.t(), String.t()) :: :ok | {:error, term()}
  def update_issue_state(issue_id, state_name)
      when is_binary(issue_id) and is_binary(state_name) do
    move_item(issue_id, state_name)
  end

  @spec move_item(String.t(), String.t()) :: :ok | {:error, term()}
  def move_item(issue_id, state_name)
      when is_binary(issue_id) and is_binary(state_name) do
    with {:ok, state_id} <- resolve_state_id(issue_id, state_name),
         {:ok, response} <-
           client_module().graphql(@update_state_mutation, %{issueId: issue_id, stateId: state_id}),
         true <- get_in(response, ["data", "issueUpdate", "success"]) == true do
      :ok
    else
      false -> {:error, :issue_update_failed}
      {:error, reason} -> {:error, reason}
      _ -> {:error, :issue_update_failed}
    end
  end

  @spec task_get(map(), keyword()) :: {:ok, map()} | {:error, term()}
  def task_get(%{"itemId" => item_id}, _opts) do
    with {:ok, %WorkItem{} = item} <- get_item(item_id) do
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
  def task_upsert_workpad(%{"itemId" => item_id, "body" => body} = arguments, _opts) do
    case Map.get(arguments, "commentId") do
      comment_id when is_binary(comment_id) and comment_id != "" ->
        with {:ok, response} <- client_module().graphql(@update_comment_mutation, %{commentId: comment_id, body: body}),
             true <- get_in(response, ["data", "commentUpdate", "success"]) == true do
          {:ok, %{"itemId" => item_id, "commentId" => comment_id, "body" => body}}
        else
          false -> {:error, :comment_update_failed}
          {:error, reason} -> {:error, reason}
          _ -> {:error, :comment_update_failed}
        end

      _ ->
        with :ok <- create_comment(item_id, body) do
          {:ok, %{"itemId" => item_id, "body" => body}}
        end
    end
  end

  def task_upsert_workpad(_arguments, _opts), do: {:error, :missing_body}

  @spec task_set_field(map(), keyword()) :: {:ok, map()} | {:error, term()}
  def task_set_field(%{"itemId" => item_id, "field" => "state", "value" => state_name}, opts) do
    task_move(%{"itemId" => item_id, "state" => state_name}, opts)
  end

  def task_set_field(%{"field" => _field}, _opts), do: {:error, :unsupported_field}
  def task_set_field(_arguments, _opts), do: {:error, :missing_field}

  @spec task_attach_link(map(), keyword()) :: {:ok, map()} | {:error, term()}
  def task_attach_link(%{"itemId" => item_id, "url" => url} = arguments, _opts) do
    title = Map.get(arguments, "title", url)
    body = "[#{title}](#{url})"

    with :ok <- create_comment(item_id, body) do
      {:ok, %{"itemId" => item_id, "url" => url, "title" => title}}
    end
  end

  def task_attach_link(_arguments, _opts), do: {:error, :missing_url}

  @spec task_create_followup(map(), keyword()) :: {:ok, map()} | {:error, term()}
  def task_create_followup(_arguments, _opts), do: {:error, :unsupported_operation}

  defp client_module do
    Application.get_env(:symphony_elixir, :linear_client_module, Client)
  end

  defp resolve_state_id(issue_id, state_name) do
    with {:ok, response} <-
           client_module().graphql(@state_lookup_query, %{issueId: issue_id, stateName: state_name}),
         state_id when is_binary(state_id) <-
           get_in(response, ["data", "issue", "team", "states", "nodes", Access.at(0), "id"]) do
      {:ok, state_id}
    else
      {:error, reason} -> {:error, reason}
      _ -> {:error, :state_not_found}
    end
  end

  defp work_item_payload(%WorkItem{} = item) do
    item
    |> Map.from_struct()
    |> Map.new(fn {key, value} -> {to_string(key), value} end)
  end
end
