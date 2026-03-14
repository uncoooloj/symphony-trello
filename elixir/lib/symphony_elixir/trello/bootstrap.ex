defmodule SymphonyElixir.Trello.Bootstrap do
  @moduledoc """
  Idempotent Trello board bootstrap for Symphony.
  """

  alias SymphonyElixir.Config
  alias SymphonyElixir.Tracker.Manifest
  alias SymphonyElixir.Trello.Client

  @manifest_file "trello-board.json"

  @custom_field_specs [
    %{key: "repo", name: "Repo", type: "text", display_cardFront: true},
    %{key: "priority", name: "Priority", type: "list", display_cardFront: true, options: ["low", "medium", "high", "urgent"]},
    %{key: "task_type", name: "Task Type", type: "list", display_cardFront: true, options: ["bug", "feature", "refactor", "chore"]},
    %{key: "complexity", name: "Complexity", type: "list", display_cardFront: true, options: ["xs", "s", "m", "l", "xl"]},
    %{key: "execution_mode", name: "Execution Mode", type: "list", display_cardFront: true, options: ["suggest", "implement"]},
    %{key: "base_branch", name: "Base Branch", type: "text", display_cardFront: false},
    %{key: "owner_team", name: "Owner Team", type: "text", display_cardFront: false},
    %{key: "pr_url", name: "PR URL", type: "text", display_cardFront: false},
    %{key: "run_id", name: "Run ID", type: "text", display_cardFront: false},
    %{key: "last_status", name: "Last Status", type: "text", display_cardFront: true}
  ]

  @spec run() :: {:ok, map()} | {:error, term()}
  def run do
    trello = Config.settings!().tracker.trello

    with {:ok, board} <- Client.get_board(trello.board_id),
         {:ok, lists} <- ensure_lists(trello.board_id),
         {:ok, custom_fields} <- ensure_custom_fields(trello.board_id),
         {:ok, webhook} <- ensure_webhook(trello) do
      manifest = build_manifest(board, lists, custom_fields, webhook)
      path = Manifest.path_for(@manifest_file)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, Jason.encode!(manifest, pretty: true))
      {:ok, manifest}
    end
  end

  defp ensure_lists(board_id) do
    with {:ok, existing_lists} <- Client.get_board_lists(board_id) do
      desired_lists = desired_lists()

      Enum.reduce_while(desired_lists, {:ok, %{}}, fn list_name, {:ok, acc} ->
        existing =
          Enum.find(existing_lists, fn list ->
            normalize_string(list["name"]) == normalize_string(list_name)
          end)

        case existing || create_list(board_id, list_name) do
          %{} = list ->
            {:cont, {:ok, Map.put(acc, list_name, %{"id" => list["id"], "name" => list["name"]})}}

          {:error, reason} ->
            {:halt, {:error, {:trello_bootstrap_list_failed, list_name, reason}}}
        end
      end)
    end
  end

  defp ensure_custom_fields(board_id) do
    with {:ok, existing_custom_fields} <- Client.get_board_custom_fields(board_id) do
      Enum.reduce_while(@custom_field_specs, {:ok, %{}}, fn spec, {:ok, acc} ->
        case ensure_custom_field(board_id, existing_custom_fields, spec) do
          {:ok, field} ->
            {:cont, {:ok, Map.put(acc, spec.key, field)}}

          {:error, reason} ->
            {:halt, {:error, {:trello_bootstrap_custom_field_failed, spec.name, reason}}}
        end
      end)
    else
      {:error, {:trello_api_status, 403, _body}} ->
        {:error, :custom_fields_unavailable}

      other ->
        other
    end
  end

  defp ensure_custom_field(board_id, existing_custom_fields, spec) do
    field =
      Enum.find(existing_custom_fields, fn custom_field ->
        normalize_string(custom_field["name"]) == normalize_string(spec.name) and
          custom_field["type"] == spec.type
      end)

    with {:ok, field} <- create_custom_field_if_missing(board_id, field, spec),
         {:ok, field} <- ensure_custom_field_options(field, spec[:options] || []) do
      {:ok, field}
    end
  end

  defp create_custom_field_if_missing(_board_id, %{} = field, _spec), do: {:ok, field}

  defp create_custom_field_if_missing(board_id, nil, spec) do
    payload = %{
      "idModel" => board_id,
      "modelType" => "board",
      "name" => spec.name,
      "type" => spec.type,
      "display_cardFront" => spec.display_cardFront,
      "options" =>
        Enum.map(spec[:options] || [], fn option ->
          %{"value" => %{"text" => option}, "color" => "none"}
        end)
    }

    case Client.create_custom_field(payload) do
      {:ok, created} ->
        {:ok, created}

      {:error, {:trello_api_status, 403, _body}} ->
        {:error, :custom_fields_unavailable}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp ensure_custom_field_options(field, desired_options) do
    existing_options = Map.get(field, "options", [])

    with :ok <-
           Enum.reduce_while(desired_options, :ok, fn option, :ok ->
             if Enum.any?(existing_options, fn existing ->
                  normalize_string(get_in(existing, ["value", "text"])) == normalize_string(option)
                end) do
               {:cont, :ok}
             else
               case Client.add_custom_field_option(field["id"], %{
                      "value" => %{"text" => option},
                      "color" => "none"
                    }) do
                 {:ok, _option} ->
                   {:cont, :ok}

                 {:error, reason} ->
                   {:halt, {:error, {:trello_bootstrap_custom_field_option_failed, option, reason}}}
               end
             end
           end) do
      refresh_custom_field(field)
    end
  end

  defp refresh_custom_field(field) do
    case Client.get_board_custom_fields(Config.settings!().tracker.trello.board_id) do
      {:ok, custom_fields} ->
        {:ok, Enum.find(custom_fields, &(&1["id"] == field["id"])) || field}

      _ ->
        {:ok, field}
    end
  end

  defp ensure_webhook(%{token: token, board_id: board_id, webhook_callback_url: callback_url} = trello)
       when is_binary(callback_url) and callback_url != "" do
    with {:ok, webhooks} <- Client.get_token_webhooks(token) do
      case Enum.find(webhooks, fn webhook ->
             webhook["idModel"] == board_id and webhook["callbackURL"] == callback_url
           end) do
        nil ->
          Client.create_token_webhook(token, %{
            idModel: board_id,
            callbackURL: callback_url,
            description: trello.webhook_description
          })

        webhook ->
          {:ok, webhook}
      end
    end
  end

  defp ensure_webhook(_trello), do: {:ok, nil}

  defp desired_lists do
    trello_lists = Config.settings!().tracker.trello.lists

    [
      trello_lists.inbox,
      trello_lists.triaged,
      trello_lists.ready,
      trello_lists.running,
      trello_lists.review,
      trello_lists.done,
      trello_lists.blocked,
      trello_lists.failed
    ]
  end

  defp build_manifest(board, lists, custom_fields, webhook) do
    %{
      "board" => %{
        "id" => board["id"],
        "name" => board["name"],
        "url" => board["url"]
      },
      "lists" => lists,
      "custom_fields" =>
        Map.new(custom_fields, fn {key, field} ->
          {key,
           %{
             "id" => field["id"],
             "name" => field["name"],
             "type" => field["type"],
             "options" =>
               Enum.map(Map.get(field, "options", []), fn option ->
                 %{
                   "id" => option["id"],
                   "text" => get_in(option, ["value", "text"])
                 }
               end)
           }}
        end),
      "webhook" => webhook,
      "generated_at" => DateTime.utc_now() |> DateTime.to_iso8601()
    }
  end

  defp normalize_string(value) when is_binary(value) do
    value
    |> String.trim()
    |> String.downcase()
  end

  defp normalize_string(_value), do: nil

  defp create_list(board_id, list_name) do
    case Client.create_board_list(board_id, list_name) do
      {:ok, created} -> created
      {:error, reason} -> {:error, reason}
    end
  end
end
