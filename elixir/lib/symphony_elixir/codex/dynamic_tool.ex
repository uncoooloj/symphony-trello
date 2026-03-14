defmodule SymphonyElixir.Codex.DynamicTool do
  @moduledoc """
  Executes client-side tool calls requested by Codex app-server turns.
  """

  alias SymphonyElixir.Linear.Client
  alias SymphonyElixir.Tracker

  @linear_graphql_tool "linear_graphql"
  @task_get_tool "task_get"
  @task_move_tool "task_move"
  @task_upsert_workpad_tool "task_upsert_workpad"
  @task_set_field_tool "task_set_field"
  @task_attach_link_tool "task_attach_link"
  @task_create_followup_tool "task_create_followup"
  @linear_graphql_description """
  Execute a raw GraphQL query or mutation against Linear using Symphony's configured auth.
  """
  @task_get_description "Fetch the current tracker task by provider item ID."
  @task_move_description "Move the current tracker task to a new external state or list."
  @task_upsert_workpad_description "Create or update the provider-managed Symphony workpad for a tracker task."
  @task_set_field_description "Set a provider-specific custom field value on the current tracker task."
  @task_attach_link_description "Attach a URL to the current tracker task."
  @task_create_followup_description "Create a follow-up tracker task linked to the current task."
  @linear_graphql_input_schema %{
    "type" => "object",
    "additionalProperties" => false,
    "required" => ["query"],
    "properties" => %{
      "query" => %{
        "type" => "string",
        "description" => "GraphQL query or mutation document to execute against Linear."
      },
      "variables" => %{
        "type" => ["object", "null"],
        "description" => "Optional GraphQL variables object.",
        "additionalProperties" => true
      }
    }
  }
  @task_get_input_schema %{
    "type" => "object",
    "additionalProperties" => false,
    "required" => ["itemId"],
    "properties" => %{
      "itemId" => %{"type" => "string", "description" => "Provider-native tracker task ID."}
    }
  }
  @task_move_input_schema %{
    "type" => "object",
    "additionalProperties" => false,
    "required" => ["itemId", "state"],
    "properties" => %{
      "itemId" => %{"type" => "string"},
      "state" => %{"type" => "string", "description" => "Target external state or list name."}
    }
  }
  @task_upsert_workpad_input_schema %{
    "type" => "object",
    "additionalProperties" => false,
    "required" => ["itemId", "body"],
    "properties" => %{
      "itemId" => %{"type" => "string"},
      "body" => %{"type" => "string"},
      "marker" => %{"type" => "string"},
      "commentId" => %{"type" => "string"}
    }
  }
  @task_set_field_input_schema %{
    "type" => "object",
    "additionalProperties" => false,
    "required" => ["itemId", "field", "value"],
    "properties" => %{
      "itemId" => %{"type" => "string"},
      "field" => %{"type" => "string"},
      "value" => %{"type" => ["string", "number", "boolean", "object"]}
    }
  }
  @task_attach_link_input_schema %{
    "type" => "object",
    "additionalProperties" => false,
    "required" => ["itemId", "url"],
    "properties" => %{
      "itemId" => %{"type" => "string"},
      "url" => %{"type" => "string"},
      "title" => %{"type" => "string"}
    }
  }
  @task_create_followup_input_schema %{
    "type" => "object",
    "additionalProperties" => false,
    "required" => ["itemId", "title"],
    "properties" => %{
      "itemId" => %{"type" => "string"},
      "title" => %{"type" => "string"},
      "description" => %{"type" => "string"}
    }
  }

  @spec execute(String.t() | nil, term(), keyword()) :: map()
  def execute(tool, arguments, opts \\ []) do
    case tool do
      @linear_graphql_tool ->
        execute_linear_graphql(arguments, opts)

      @task_get_tool ->
        execute_task_tool(arguments, opts, Keyword.get(opts, :task_get_adapter, fn args, adapter_opts -> Tracker.tool_adapter().task_get(args, adapter_opts) end))

      @task_move_tool ->
        execute_task_tool(arguments, opts, Keyword.get(opts, :task_move_adapter, fn args, adapter_opts -> Tracker.tool_adapter().task_move(args, adapter_opts) end))

      @task_upsert_workpad_tool ->
        execute_task_tool(arguments, opts, Keyword.get(opts, :task_upsert_workpad_adapter, fn args, adapter_opts -> Tracker.tool_adapter().task_upsert_workpad(args, adapter_opts) end))

      @task_set_field_tool ->
        execute_task_tool(arguments, opts, Keyword.get(opts, :task_set_field_adapter, fn args, adapter_opts -> Tracker.tool_adapter().task_set_field(args, adapter_opts) end))

      @task_attach_link_tool ->
        execute_task_tool(arguments, opts, Keyword.get(opts, :task_attach_link_adapter, fn args, adapter_opts -> Tracker.tool_adapter().task_attach_link(args, adapter_opts) end))

      @task_create_followup_tool ->
        execute_task_tool(arguments, opts, Keyword.get(opts, :task_create_followup_adapter, fn args, adapter_opts -> Tracker.tool_adapter().task_create_followup(args, adapter_opts) end))

      other ->
        failure_response(%{
          "error" => %{
            "message" => "Unsupported dynamic tool: #{inspect(other)}.",
            "supportedTools" => supported_tool_names()
          }
        })
    end
  end

  @spec tool_specs() :: [map()]
  def tool_specs do
    [
      %{
        "name" => @task_get_tool,
        "description" => @task_get_description,
        "inputSchema" => @task_get_input_schema
      },
      %{
        "name" => @task_move_tool,
        "description" => @task_move_description,
        "inputSchema" => @task_move_input_schema
      },
      %{
        "name" => @task_upsert_workpad_tool,
        "description" => @task_upsert_workpad_description,
        "inputSchema" => @task_upsert_workpad_input_schema
      },
      %{
        "name" => @task_set_field_tool,
        "description" => @task_set_field_description,
        "inputSchema" => @task_set_field_input_schema
      },
      %{
        "name" => @task_attach_link_tool,
        "description" => @task_attach_link_description,
        "inputSchema" => @task_attach_link_input_schema
      },
      %{
        "name" => @task_create_followup_tool,
        "description" => @task_create_followup_description,
        "inputSchema" => @task_create_followup_input_schema
      },
      %{
        "name" => @linear_graphql_tool,
        "description" => @linear_graphql_description,
        "inputSchema" => @linear_graphql_input_schema
      }
    ]
  end

  defp execute_linear_graphql(arguments, opts) do
    linear_client = Keyword.get(opts, :linear_client, &Client.graphql/3)

    with {:ok, query, variables} <- normalize_linear_graphql_arguments(arguments),
         {:ok, response} <- linear_client.(query, variables, []) do
      graphql_response(response)
    else
      {:error, reason} ->
        failure_response(tool_error_payload(reason))
    end
  end

  defp execute_task_tool(arguments, opts, adapter) when is_function(adapter, 2) do
    case normalize_object_arguments(arguments) do
      {:ok, normalized_arguments} ->
        case adapter.(normalized_arguments, opts) do
          {:ok, response} -> graphql_response(response)
          {:error, reason} -> failure_response(generic_tool_error_payload(reason))
        end

      {:error, reason} ->
        failure_response(generic_tool_error_payload(reason))
    end
  end

  defp normalize_linear_graphql_arguments(arguments) when is_binary(arguments) do
    case String.trim(arguments) do
      "" -> {:error, :missing_query}
      query -> {:ok, query, %{}}
    end
  end

  defp normalize_linear_graphql_arguments(arguments) when is_map(arguments) do
    case normalize_query(arguments) do
      {:ok, query} ->
        case normalize_variables(arguments) do
          {:ok, variables} ->
            {:ok, query, variables}

          {:error, reason} ->
            {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp normalize_linear_graphql_arguments(_arguments), do: {:error, :invalid_arguments}

  defp normalize_object_arguments(arguments) when is_map(arguments), do: {:ok, arguments}
  defp normalize_object_arguments(_arguments), do: {:error, :invalid_arguments}

  defp normalize_query(arguments) do
    case Map.get(arguments, "query") || Map.get(arguments, :query) do
      query when is_binary(query) ->
        case String.trim(query) do
          "" -> {:error, :missing_query}
          trimmed -> {:ok, trimmed}
        end

      _ ->
        {:error, :missing_query}
    end
  end

  defp normalize_variables(arguments) do
    case Map.get(arguments, "variables") || Map.get(arguments, :variables) || %{} do
      variables when is_map(variables) -> {:ok, variables}
      _ -> {:error, :invalid_variables}
    end
  end

  defp graphql_response(response) do
    success =
      case response do
        %{"errors" => errors} when is_list(errors) and errors != [] -> false
        %{errors: errors} when is_list(errors) and errors != [] -> false
        _ -> true
      end

    dynamic_tool_response(success, encode_payload(response))
  end

  defp failure_response(payload) do
    dynamic_tool_response(false, encode_payload(payload))
  end

  defp dynamic_tool_response(success, output) when is_boolean(success) and is_binary(output) do
    %{
      "success" => success,
      "output" => output,
      "contentItems" => [
        %{
          "type" => "inputText",
          "text" => output
        }
      ]
    }
  end

  defp encode_payload(payload) when is_map(payload) or is_list(payload) do
    Jason.encode!(payload, pretty: true)
  end

  defp encode_payload(payload), do: inspect(payload)

  defp tool_error_payload(:missing_query) do
    %{
      "error" => %{
        "message" => "`linear_graphql` requires a non-empty `query` string."
      }
    }
  end

  defp tool_error_payload(:invalid_arguments) do
    %{
      "error" => %{
        "message" => "`linear_graphql` expects either a GraphQL query string or an object with `query` and optional `variables`."
      }
    }
  end

  defp tool_error_payload(:invalid_variables) do
    %{
      "error" => %{
        "message" => "`linear_graphql.variables` must be a JSON object when provided."
      }
    }
  end

  defp tool_error_payload(:missing_linear_api_token) do
    %{
      "error" => %{
        "message" => "Symphony is missing Linear auth. Set `linear.api_key` in `WORKFLOW.md` or export `LINEAR_API_KEY`."
      }
    }
  end

  defp tool_error_payload({:linear_api_status, status}) do
    %{
      "error" => %{
        "message" => "Linear GraphQL request failed with HTTP #{status}.",
        "status" => status
      }
    }
  end

  defp tool_error_payload({:linear_api_request, reason}) do
    %{
      "error" => %{
        "message" => "Linear GraphQL request failed before receiving a successful response.",
        "reason" => inspect(reason)
      }
    }
  end

  defp tool_error_payload(reason) do
    %{
      "error" => %{
        "message" => "Linear GraphQL tool execution failed.",
        "reason" => inspect(reason)
      }
    }
  end

  defp generic_tool_error_payload(:invalid_arguments) do
    %{"error" => %{"message" => "Generic task tools expect a JSON object of named arguments."}}
  end

  defp generic_tool_error_payload(:missing_item_id) do
    %{"error" => %{"message" => "Generic task tools require `itemId`."}}
  end

  defp generic_tool_error_payload(:missing_state) do
    %{"error" => %{"message" => "`task_move` requires a target `state`."}}
  end

  defp generic_tool_error_payload(:missing_body) do
    %{"error" => %{"message" => "`task_upsert_workpad` requires a `body` string."}}
  end

  defp generic_tool_error_payload(:missing_field) do
    %{"error" => %{"message" => "`task_set_field` requires `field` and `value`."}}
  end

  defp generic_tool_error_payload(:missing_url) do
    %{"error" => %{"message" => "`task_attach_link` requires a `url`."}}
  end

  defp generic_tool_error_payload(:missing_title) do
    %{"error" => %{"message" => "`task_create_followup` requires a `title`."}}
  end

  defp generic_tool_error_payload(:unsupported_field) do
    %{"error" => %{"message" => "The active tracker provider does not support setting that field."}}
  end

  defp generic_tool_error_payload(:unsupported_operation) do
    %{"error" => %{"message" => "The active tracker provider does not support that operation."}}
  end

  defp generic_tool_error_payload(:custom_field_not_found) do
    %{"error" => %{"message" => "The requested tracker field does not exist on the active provider."}}
  end

  defp generic_tool_error_payload(:custom_field_option_not_found) do
    %{"error" => %{"message" => "The requested tracker field value is not a valid option."}}
  end

  defp generic_tool_error_payload(:list_not_found) do
    %{"error" => %{"message" => "The requested tracker state or list could not be found."}}
  end

  defp generic_tool_error_payload(reason) do
    %{"error" => %{"message" => "Generic task tool execution failed.", "reason" => inspect(reason)}}
  end

  defp supported_tool_names do
    Enum.map(tool_specs(), & &1["name"])
  end
end
