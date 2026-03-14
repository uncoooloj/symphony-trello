defmodule SymphonyElixir.Trello.Provider do
  @moduledoc """
  Trello-backed tracker provider and tool adapter.
  """

  @behaviour SymphonyElixir.Tracker
  @behaviour SymphonyElixir.Tracker.Provider
  @behaviour SymphonyElixir.Tracker.ToolAdapter

  alias SymphonyElixir.Config
  alias SymphonyElixir.Tracker.Manifest
  alias SymphonyElixir.Tracker.ProviderKind
  alias SymphonyElixir.Tracker.WorkItem
  alias SymphonyElixir.Trello.Client

  @workpad_marker "## Symphony Workpad"
  @manifest_file "trello-board.json"

  @priority_ranks %{
    "urgent" => 1,
    "high" => 2,
    "medium" => 3,
    "low" => 4
  }

  @spec capabilities() :: [SymphonyElixir.Tracker.Provider.capability()]
  def capabilities do
    [:comments, :editable_comments, :custom_fields, :attachments, :webhooks, :assignees, :followups]
  end

  @spec fetch_candidate_issues() :: {:ok, [WorkItem.t()]} | {:error, term()}
  def fetch_candidate_issues, do: fetch_candidate_items()

  @spec fetch_candidate_items() :: {:ok, [WorkItem.t()]} | {:error, term()}
  def fetch_candidate_items do
    with {:ok, context} <- board_context(),
         {:ok, cards} <- Client.get_board_cards(context.board_id) do
      {:ok,
       cards
       |> Enum.map(&normalize_card(&1, context))
       |> Enum.filter(&WorkItem.active?/1)}
    end
  end

  @spec fetch_issues_by_states([String.t()]) :: {:ok, [WorkItem.t()]} | {:error, term()}
  def fetch_issues_by_states(states), do: fetch_items_by_external_states(states)

  @spec fetch_items_by_external_states([String.t()]) :: {:ok, [WorkItem.t()]} | {:error, term()}
  def fetch_items_by_external_states(states) when is_list(states) do
    wanted_states = MapSet.new(Enum.map(states, &normalize_string/1))

    with {:ok, context} <- board_context(),
         {:ok, cards} <- Client.get_board_cards(context.board_id) do
      {:ok,
       cards
       |> Enum.map(&normalize_card(&1, context))
       |> Enum.filter(fn %WorkItem{external_state: state} ->
         MapSet.member?(wanted_states, normalize_string(state))
       end)}
    end
  end

  @spec fetch_issue_states_by_ids([String.t()]) :: {:ok, [WorkItem.t()]} | {:error, term()}
  def fetch_issue_states_by_ids(item_ids), do: fetch_item_states_by_ids(item_ids)

  @spec fetch_item_states_by_ids([String.t()]) :: {:ok, [WorkItem.t()]} | {:error, term()}
  def fetch_item_states_by_ids(item_ids) when is_list(item_ids) do
    case board_context() do
      {:ok, context} ->
        items =
          item_ids
          |> Enum.uniq()
          |> Enum.map(&fetch_item_state(&1, context))
          |> Enum.reject(&is_nil/1)

        {:ok, items}

      error ->
        error
    end
  end

  @spec get_item(String.t()) :: {:ok, WorkItem.t()} | {:error, term()}
  def get_item(item_id) when is_binary(item_id) do
    with {:ok, context} <- board_context(),
         {:ok, card} <- Client.get_card(item_id) do
      {:ok, normalize_card(card, context)}
    end
  end

  @spec update_issue_state(String.t(), String.t()) :: :ok | {:error, term()}
  def update_issue_state(item_id, state_name), do: move_item(item_id, state_name)

  @spec move_item(String.t(), String.t()) :: :ok | {:error, term()}
  def move_item(item_id, state_name) when is_binary(item_id) and is_binary(state_name) do
    with {:ok, context} <- board_context(),
         {:ok, list_id} <- list_id_for_state(context, state_name),
         {:ok, _card} <- Client.move_card(item_id, list_id) do
      :ok
    end
  end

  @spec create_comment(String.t(), String.t()) :: :ok | {:error, term()}
  def create_comment(item_id, body) when is_binary(item_id) and is_binary(body) do
    case Client.add_comment(item_id, body) do
      {:ok, _action} -> :ok
      {:error, reason} -> {:error, reason}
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
    marker = Map.get(arguments, "marker", @workpad_marker)
    comment_body = ensure_workpad_marker(body, marker)

    with {:ok, existing_comment_id} <- existing_workpad_comment_id(item_id, marker) do
      upsert_workpad_comment(item_id, existing_comment_id, comment_body)
    end
  end

  def task_upsert_workpad(_arguments, _opts), do: {:error, :missing_body}

  @spec task_set_field(map(), keyword()) :: {:ok, map()} | {:error, term()}
  def task_set_field(%{"itemId" => item_id, "field" => field_name, "value" => value}, _opts) do
    with {:ok, context} <- board_context(),
         {:ok, custom_field} <- resolve_custom_field(context, field_name),
         {:ok, payload} <- custom_field_payload(custom_field, value),
         {:ok, _result} <- Client.set_custom_field_item(item_id, custom_field["id"], payload) do
      {:ok, %{"itemId" => item_id, "field" => field_name, "value" => value}}
    end
  end

  def task_set_field(_arguments, _opts), do: {:error, :missing_field}

  @spec task_attach_link(map(), keyword()) :: {:ok, map()} | {:error, term()}
  def task_attach_link(%{"itemId" => item_id, "url" => url} = arguments, _opts) do
    title = Map.get(arguments, "title")

    with {:ok, _attachment} <- Client.add_attachment(item_id, url, title) do
      {:ok, %{"itemId" => item_id, "url" => url, "title" => title}}
    end
  end

  def task_attach_link(_arguments, _opts), do: {:error, :missing_url}

  @spec task_create_followup(map(), keyword()) :: {:ok, map()} | {:error, term()}
  def task_create_followup(%{"itemId" => item_id, "title" => title} = arguments, _opts) do
    description = Map.get(arguments, "description", "")

    with {:ok, context} <- board_context(),
         {:ok, %WorkItem{} = parent} <- get_item(item_id),
         {:ok, inbox_list_id} <- list_id_for_state(context, context.lists.inbox),
         {:ok, card} <-
           Client.create_card(%{
             idList: inbox_list_id,
             name: title,
             desc: build_followup_description(parent, description)
           }) do
      {:ok,
       %{
         "parentItemId" => item_id,
         "task" => %{
           "id" => card["id"],
           "identifier" => "TR-" <> card["shortLink"],
           "title" => card["name"],
           "url" => card["url"]
         }
       }}
    end
  end

  def task_create_followup(_arguments, _opts), do: {:error, :missing_title}

  @spec board_context() :: {:ok, map()} | {:error, term()}
  def board_context do
    board_id = Config.settings!().tracker.trello.board_id

    with {:ok, board} <- Client.get_board(board_id),
         {:ok, lists} <- Client.get_board_lists(board_id),
         {:ok, custom_fields} <- Client.get_board_custom_fields(board_id),
         {:ok, member_id} <- resolve_member_id() do
      {:ok,
       %{
         board_id: board_id,
         board_url: board["url"],
         lists: Config.settings!().tracker.trello.lists,
         fields: Config.settings!().tracker.trello.fields,
         list_name_by_id: Map.new(lists, &{&1["id"], &1["name"]}),
         list_id_by_name: Map.new(lists, &{normalize_string(&1["name"]), &1["id"]}),
         custom_fields: custom_fields,
         member_id: member_id,
         manifest: load_manifest()
       }}
    end
  end

  defp resolve_member_id do
    case Config.settings!().tracker.trello.member do
      nil ->
        {:ok, nil}

      "" ->
        {:ok, nil}

      "me" ->
        with {:ok, member} <- Client.get_me() do
          {:ok, member["id"]}
        end

      member_id ->
        {:ok, member_id}
    end
  end

  defp normalize_card(card, context) do
    list_name = Map.get(context.list_name_by_id, card["idList"])
    short_link = card["shortLink"] || card["id"]

    %WorkItem{
      provider: ProviderKind.trello(),
      id: card["id"],
      identifier: "TR-" <> short_link,
      title: card["name"],
      description: card["desc"],
      priority: card_priority(card, context),
      external_state: list_name,
      canonical_status: canonical_status_for_list(list_name, context.lists),
      state: list_name,
      branch_name: "trello/#{short_link}-#{slug(card["name"])}",
      url: card["url"],
      labels:
        card
        |> Map.get("labels", [])
        |> Enum.map(&normalize_string(&1["name"]))
        |> Enum.reject(&(&1 in [nil, ""])),
      blocked_by: [],
      assigned_to_worker: assigned_to_worker?(card, context.member_id),
      created_at: nil,
      updated_at: parse_datetime(card["dateLastActivity"]),
      tracker_meta: %{
        "board_id" => context.board_id,
        "board_url" => context.board_url,
        "short_link" => short_link,
        "list_id" => card["idList"]
      }
    }
  end

  defp card_priority(card, context) do
    custom_field_items = Map.get(card, "customFieldItems", [])
    field = Enum.find(context.custom_fields, &field_name_matches?(&1, context.fields.priority))

    case field do
      %{"id" => field_id} ->
        custom_field_items
        |> Enum.find(&(&1["idCustomField"] == field_id))
        |> priority_from_custom_field_item(field)

      _ ->
        nil
    end
  end

  defp canonical_status_for_list(list_name, lists) do
    normalized_name = normalize_string(list_name)

    cond do
      normalized_name == normalize_string(lists.ready) -> :queued
      normalized_name == normalize_string(lists.running) -> :running
      normalized_name == normalize_string(lists.review) -> :awaiting_review
      normalized_name == normalize_string(lists.done) -> :done
      normalized_name == normalize_string(lists.failed) -> :failed
      true -> :blocked
    end
  end

  defp assigned_to_worker?(_card, nil), do: true

  defp assigned_to_worker?(card, member_id) when is_binary(member_id) do
    card
    |> Map.get("idMembers", [])
    |> Enum.member?(member_id)
  end

  defp resolve_custom_field(context, field_name) do
    normalized_name = normalize_string(field_name)

    context.custom_fields
    |> Enum.find(fn custom_field ->
      field_name_matches?(custom_field, field_name) or
        field_name_matches?(custom_field, field_lookup_alias(context.fields, normalized_name))
    end)
    |> case do
      nil -> {:error, :custom_field_not_found}
      custom_field -> {:ok, custom_field}
    end
  end

  defp field_lookup_alias(fields, "repo"), do: fields.repo
  defp field_lookup_alias(fields, "priority"), do: fields.priority
  defp field_lookup_alias(fields, "task_type"), do: fields.task_type
  defp field_lookup_alias(fields, "complexity"), do: fields.complexity
  defp field_lookup_alias(fields, "execution_mode"), do: fields.execution_mode
  defp field_lookup_alias(fields, "base_branch"), do: fields.base_branch
  defp field_lookup_alias(fields, "owner_team"), do: fields.owner_team
  defp field_lookup_alias(fields, "pr_url"), do: fields.pr_url
  defp field_lookup_alias(fields, "run_id"), do: fields.run_id
  defp field_lookup_alias(fields, "last_status"), do: fields.last_status
  defp field_lookup_alias(_fields, _name), do: nil

  defp field_name_matches?(%{"name" => name}, configured_name) when is_binary(configured_name) do
    normalize_string(name) == normalize_string(configured_name)
  end

  defp field_name_matches?(_, _), do: false

  defp custom_field_payload(%{"type" => "list"} = custom_field, value) do
    option_text = to_string(value)

    case Enum.find(custom_field_options(custom_field), fn option ->
           normalize_string(get_in(option, ["value", "text"])) == normalize_string(option_text)
         end) do
      %{"id" => option_id} -> {:ok, %{"idValue" => option_id}}
      _ -> {:error, :custom_field_option_not_found}
    end
  end

  defp custom_field_payload(%{"type" => "number"}, value), do: {:ok, %{"value" => %{"number" => to_string(value)}}}
  defp custom_field_payload(%{"type" => "checkbox"}, value), do: {:ok, %{"value" => %{"checked" => to_string(value)}}}
  defp custom_field_payload(%{"type" => "date"}, value), do: {:ok, %{"value" => %{"date" => to_string(value)}}}
  defp custom_field_payload(_custom_field, value), do: {:ok, %{"value" => %{"text" => to_string(value)}}}

  defp custom_field_options(%{"display" => %{"options" => options}}) when is_list(options), do: options
  defp custom_field_options(%{"options" => options}) when is_list(options), do: options
  defp custom_field_options(_custom_field), do: []

  defp list_id_for_state(context, state_name) do
    case Map.get(context.list_id_by_name, normalize_string(state_name)) do
      list_id when is_binary(list_id) -> {:ok, list_id}
      _ -> {:error, :list_not_found}
    end
  end

  defp existing_workpad_comment_id(item_id, marker) do
    with {:ok, actions} <- Client.get_card_actions(item_id) do
      actions
      |> Enum.find(fn action ->
        normalize_string(action["type"]) == "commentcard" and
          String.contains?(get_in(action, ["data", "text"]) || "", marker)
      end)
      |> case do
        %{"id" => action_id} -> {:ok, action_id}
        _ -> {:ok, nil}
      end
    end
  end

  defp ensure_workpad_marker(body, marker) when is_binary(body) and is_binary(marker) do
    if String.contains?(body, marker) do
      body
    else
      marker <> "\n\n" <> body
    end
  end

  defp build_followup_description(parent, description) do
    [
      description,
      "",
      "Follow-up from #{parent.identifier}",
      parent.url || ""
    ]
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.join("\n")
  end

  defp load_manifest do
    path = Manifest.path_for(@manifest_file)

    case File.read(path) do
      {:ok, payload} ->
        case Jason.decode(payload) do
          {:ok, manifest} when is_map(manifest) -> manifest
          _ -> %{}
        end

      _ ->
        %{}
    end
  end

  defp work_item_payload(%WorkItem{} = item) do
    item
    |> Map.from_struct()
    |> Map.new(fn {key, value} -> {to_string(key), value} end)
  end

  defp parse_datetime(nil), do: nil

  defp parse_datetime(value) when is_binary(value) do
    case DateTime.from_iso8601(value) do
      {:ok, datetime, _offset} -> datetime
      _ -> nil
    end
  end

  defp normalize_string(value) when is_binary(value) do
    value
    |> String.trim()
    |> String.downcase()
  end

  defp normalize_string(_value), do: nil

  defp fetch_item_state(item_id, context) do
    case Client.get_card(item_id) do
      {:ok, card} -> normalize_card(card, context)
      _ -> nil
    end
  end

  defp upsert_workpad_comment(item_id, nil, comment_body) do
    with {:ok, action} <- Client.add_comment(item_id, comment_body) do
      {:ok, %{"itemId" => item_id, "commentId" => action["id"], "body" => comment_body}}
    end
  end

  defp upsert_workpad_comment(item_id, action_id, comment_body) do
    with {:ok, _action} <- Client.update_comment(item_id, action_id, comment_body) do
      {:ok, %{"itemId" => item_id, "commentId" => action_id, "body" => comment_body}}
    end
  end

  defp priority_from_custom_field_item(%{"idValue" => option_id}, field) when is_binary(option_id) do
    field
    |> custom_field_options()
    |> Enum.find(&(&1["id"] == option_id))
    |> priority_from_option()
  end

  defp priority_from_custom_field_item(_custom_field_item, _field), do: nil

  defp priority_from_option(%{"value" => %{"text" => option_text}}) do
    Map.get(@priority_ranks, normalize_string(option_text))
  end

  defp priority_from_option(_option), do: nil

  defp slug(nil), do: "task"

  defp slug(value) do
    value
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/u, "-")
    |> String.trim("-")
    |> case do
      "" -> "task"
      slug -> slug
    end
  end
end
