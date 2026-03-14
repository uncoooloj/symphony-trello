defmodule SymphonyElixir.Config.Schema do
  @moduledoc false

  use Ecto.Schema

  import Ecto.Changeset

  alias SymphonyElixir.Linear.Constants, as: LinearConstants
  alias SymphonyElixir.PathSafety
  alias SymphonyElixir.Tracker.ProviderKind

  @primary_key false
  @trello_provider ProviderKind.trello()
  @memory_provider ProviderKind.memory()

  @type t :: %__MODULE__{}

  defmodule StringOrMap do
    @moduledoc false
    @behaviour Ecto.Type

    @spec type() :: :map
    def type, do: :map

    @spec embed_as(term()) :: :self
    def embed_as(_format), do: :self

    @spec equal?(term(), term()) :: boolean()
    def equal?(left, right), do: left == right

    @spec cast(term()) :: {:ok, String.t() | map()} | :error
    def cast(value) when is_binary(value) or is_map(value), do: {:ok, value}
    def cast(_value), do: :error

    @spec load(term()) :: {:ok, String.t() | map()} | :error
    def load(value) when is_binary(value) or is_map(value), do: {:ok, value}
    def load(_value), do: :error

    @spec dump(term()) :: {:ok, String.t() | map()} | :error
    def dump(value) when is_binary(value) or is_map(value), do: {:ok, value}
    def dump(_value), do: :error
  end

  defmodule Tracker do
    @moduledoc false
    use Ecto.Schema
    import Ecto.Changeset

    @primary_key false

    defmodule Routing do
      @moduledoc false
      use Ecto.Schema
      import Ecto.Changeset

      @primary_key false

      embedded_schema do
        field(:assignee, :string)
      end

      @spec changeset(%__MODULE__{}, map()) :: Ecto.Changeset.t()
      def changeset(schema, attrs) do
        cast(schema, attrs, [:assignee], empty_values: [])
      end
    end

    defmodule Linear do
      @moduledoc false
      use Ecto.Schema
      import Ecto.Changeset

      @primary_key false

      embedded_schema do
        field(:endpoint, :string, default: LinearConstants.graphql_endpoint())
        field(:api_key, :string)
        field(:project_slug, :string)
        field(:active_states, {:array, :string}, default: ["Todo", "In Progress"])
        field(:terminal_states, {:array, :string}, default: ["Closed", "Cancelled", "Canceled", "Duplicate", "Done"])
      end

      @spec changeset(%__MODULE__{}, map()) :: Ecto.Changeset.t()
      def changeset(schema, attrs) do
        cast(schema, attrs, [:endpoint, :api_key, :project_slug, :active_states, :terminal_states], empty_values: [])
      end
    end

    defmodule Trello do
      @moduledoc false
      use Ecto.Schema
      import Ecto.Changeset

      @primary_key false

      defmodule Lists do
        @moduledoc false
        use Ecto.Schema
        import Ecto.Changeset

        @primary_key false

        embedded_schema do
          field(:inbox, :string, default: "Inbox")
          field(:triaged, :string, default: "Triaged")
          field(:ready, :string, default: "Ready for AI")
          field(:running, :string, default: "AI In Progress")
          field(:review, :string, default: "Human Review")
          field(:done, :string, default: "Done")
          field(:blocked, :string, default: "Blocked")
          field(:failed, :string, default: "Failed")
        end

        @spec changeset(%__MODULE__{}, map()) :: Ecto.Changeset.t()
        def changeset(schema, attrs) do
          cast(schema, attrs, [:inbox, :triaged, :ready, :running, :review, :done, :blocked, :failed], empty_values: [])
        end
      end

      defmodule Fields do
        @moduledoc false
        use Ecto.Schema
        import Ecto.Changeset

        @primary_key false
        @cast_fields [
          :repo,
          :priority,
          :task_type,
          :complexity,
          :execution_mode,
          :base_branch,
          :owner_team,
          :pr_url,
          :run_id,
          :last_status
        ]

        embedded_schema do
          field(:repo, :string, default: "Repo")
          field(:priority, :string, default: "Priority")
          field(:task_type, :string, default: "Task Type")
          field(:complexity, :string, default: "Complexity")
          field(:execution_mode, :string, default: "Execution Mode")
          field(:base_branch, :string, default: "Base Branch")
          field(:owner_team, :string, default: "Owner Team")
          field(:pr_url, :string, default: "PR URL")
          field(:run_id, :string, default: "Run ID")
          field(:last_status, :string, default: "Last Status")
        end

        @spec changeset(%__MODULE__{}, map()) :: Ecto.Changeset.t()
        def changeset(schema, attrs) do
          cast(schema, attrs, @cast_fields, empty_values: [])
        end
      end

      embedded_schema do
        field(:api_key, :string)
        field(:app_secret, :string)
        field(:token, :string)
        field(:board_id, :string)
        field(:member, :string)
        field(:webhook_callback_url, :string)
        field(:webhook_description, :string, default: "Symphony Trello Board Webhook")
        embeds_one(:lists, Lists, on_replace: :update, defaults_to_struct: true)
        embeds_one(:fields, Fields, on_replace: :update, defaults_to_struct: true)
      end

      @spec changeset(%__MODULE__{}, map()) :: Ecto.Changeset.t()
      def changeset(schema, attrs) do
        schema
        |> cast(
          attrs,
          [:api_key, :app_secret, :token, :board_id, :member, :webhook_callback_url, :webhook_description],
          empty_values: []
        )
        |> cast_embed(:lists, with: &Lists.changeset/2)
        |> cast_embed(:fields, with: &Fields.changeset/2)
      end
    end

    embedded_schema do
      field(:provider, :string, default: ProviderKind.to_string(ProviderKind.linear()))
      field(:kind, :string)
      field(:endpoint, :string, default: LinearConstants.graphql_endpoint())
      field(:api_key, :string)
      field(:project_slug, :string)
      field(:assignee, :string)
      field(:active_states, {:array, :string}, default: ["Todo", "In Progress"])
      field(:terminal_states, {:array, :string}, default: ["Closed", "Cancelled", "Canceled", "Duplicate", "Done"])
      field(:board_id, :string)
      field(:app_secret, :string)
      field(:token, :string)
      field(:member, :string)
      embeds_one(:routing, Routing, on_replace: :update, defaults_to_struct: true)
      embeds_one(:linear, Linear, on_replace: :update, defaults_to_struct: true)
      embeds_one(:trello, Trello, on_replace: :update, defaults_to_struct: true)
    end

    @spec changeset(%__MODULE__{}, map()) :: Ecto.Changeset.t()
    def changeset(schema, attrs) do
      schema
      |> cast(
        attrs,
        [
          :provider,
          :kind,
          :endpoint,
          :api_key,
          :project_slug,
          :assignee,
          :active_states,
          :terminal_states,
          :board_id,
          :app_secret,
          :token,
          :member
        ],
        empty_values: []
      )
      |> cast_embed(:routing, with: &Routing.changeset/2)
      |> cast_embed(:linear, with: &Linear.changeset/2)
      |> cast_embed(:trello, with: &Trello.changeset/2)
    end
  end

  defmodule Polling do
    @moduledoc false
    use Ecto.Schema
    import Ecto.Changeset

    @primary_key false
    embedded_schema do
      field(:interval_ms, :integer, default: 30_000)
    end

    @spec changeset(%__MODULE__{}, map()) :: Ecto.Changeset.t()
    def changeset(schema, attrs) do
      schema
      |> cast(attrs, [:interval_ms], empty_values: [])
      |> validate_number(:interval_ms, greater_than: 0)
    end
  end

  defmodule Workspace do
    @moduledoc false
    use Ecto.Schema
    import Ecto.Changeset

    @primary_key false
    embedded_schema do
      field(:root, :string, default: Path.join(System.tmp_dir!(), "symphony_workspaces"))
    end

    @spec changeset(%__MODULE__{}, map()) :: Ecto.Changeset.t()
    def changeset(schema, attrs) do
      schema
      |> cast(attrs, [:root], empty_values: [])
    end
  end

  defmodule Worker do
    @moduledoc false
    use Ecto.Schema
    import Ecto.Changeset

    @primary_key false
    embedded_schema do
      field(:ssh_hosts, {:array, :string}, default: [])
      field(:max_concurrent_agents_per_host, :integer)
    end

    @spec changeset(%__MODULE__{}, map()) :: Ecto.Changeset.t()
    def changeset(schema, attrs) do
      schema
      |> cast(attrs, [:ssh_hosts, :max_concurrent_agents_per_host], empty_values: [])
      |> validate_number(:max_concurrent_agents_per_host, greater_than: 0)
    end
  end

  defmodule Agent do
    @moduledoc false
    use Ecto.Schema
    import Ecto.Changeset

    alias SymphonyElixir.Config.Schema

    @primary_key false
    embedded_schema do
      field(:max_concurrent_agents, :integer, default: 10)
      field(:max_turns, :integer, default: 20)
      field(:max_retry_backoff_ms, :integer, default: 300_000)
      field(:max_concurrent_agents_by_state, :map, default: %{})
    end

    @spec changeset(%__MODULE__{}, map()) :: Ecto.Changeset.t()
    def changeset(schema, attrs) do
      schema
      |> cast(
        attrs,
        [:max_concurrent_agents, :max_turns, :max_retry_backoff_ms, :max_concurrent_agents_by_state],
        empty_values: []
      )
      |> validate_number(:max_concurrent_agents, greater_than: 0)
      |> validate_number(:max_turns, greater_than: 0)
      |> validate_number(:max_retry_backoff_ms, greater_than: 0)
      |> update_change(:max_concurrent_agents_by_state, &Schema.normalize_state_limits/1)
      |> Schema.validate_state_limits(:max_concurrent_agents_by_state)
    end
  end

  defmodule Codex do
    @moduledoc false
    use Ecto.Schema
    import Ecto.Changeset

    @primary_key false
    embedded_schema do
      field(:command, :string, default: "codex app-server")

      field(:approval_policy, StringOrMap,
        default: %{
          "reject" => %{
            "sandbox_approval" => true,
            "rules" => true,
            "mcp_elicitations" => true
          }
        }
      )

      field(:thread_sandbox, :string, default: "workspace-write")
      field(:turn_sandbox_policy, :map)
      field(:turn_timeout_ms, :integer, default: 3_600_000)
      field(:read_timeout_ms, :integer, default: 5_000)
      field(:stall_timeout_ms, :integer, default: 300_000)
    end

    @spec changeset(%__MODULE__{}, map()) :: Ecto.Changeset.t()
    def changeset(schema, attrs) do
      schema
      |> cast(
        attrs,
        [
          :command,
          :approval_policy,
          :thread_sandbox,
          :turn_sandbox_policy,
          :turn_timeout_ms,
          :read_timeout_ms,
          :stall_timeout_ms
        ],
        empty_values: []
      )
      |> validate_required([:command])
      |> validate_number(:turn_timeout_ms, greater_than: 0)
      |> validate_number(:read_timeout_ms, greater_than: 0)
      |> validate_number(:stall_timeout_ms, greater_than_or_equal_to: 0)
    end
  end

  defmodule Hooks do
    @moduledoc false
    use Ecto.Schema
    import Ecto.Changeset

    @primary_key false
    embedded_schema do
      field(:after_create, :string)
      field(:before_run, :string)
      field(:after_run, :string)
      field(:before_remove, :string)
      field(:timeout_ms, :integer, default: 60_000)
    end

    @spec changeset(%__MODULE__{}, map()) :: Ecto.Changeset.t()
    def changeset(schema, attrs) do
      schema
      |> cast(attrs, [:after_create, :before_run, :after_run, :before_remove, :timeout_ms], empty_values: [])
      |> validate_number(:timeout_ms, greater_than: 0)
    end
  end

  defmodule Observability do
    @moduledoc false
    use Ecto.Schema
    import Ecto.Changeset

    @primary_key false
    embedded_schema do
      field(:dashboard_enabled, :boolean, default: true)
      field(:refresh_ms, :integer, default: 1_000)
      field(:render_interval_ms, :integer, default: 16)
    end

    @spec changeset(%__MODULE__{}, map()) :: Ecto.Changeset.t()
    def changeset(schema, attrs) do
      schema
      |> cast(attrs, [:dashboard_enabled, :refresh_ms, :render_interval_ms], empty_values: [])
      |> validate_number(:refresh_ms, greater_than: 0)
      |> validate_number(:render_interval_ms, greater_than: 0)
    end
  end

  defmodule Server do
    @moduledoc false
    use Ecto.Schema
    import Ecto.Changeset

    @primary_key false
    embedded_schema do
      field(:port, :integer)
      field(:host, :string, default: "127.0.0.1")
    end

    @spec changeset(%__MODULE__{}, map()) :: Ecto.Changeset.t()
    def changeset(schema, attrs) do
      schema
      |> cast(attrs, [:port, :host], empty_values: [])
      |> validate_number(:port, greater_than_or_equal_to: 0)
    end
  end

  embedded_schema do
    embeds_one(:tracker, Tracker, on_replace: :update, defaults_to_struct: true)
    embeds_one(:polling, Polling, on_replace: :update, defaults_to_struct: true)
    embeds_one(:workspace, Workspace, on_replace: :update, defaults_to_struct: true)
    embeds_one(:worker, Worker, on_replace: :update, defaults_to_struct: true)
    embeds_one(:agent, Agent, on_replace: :update, defaults_to_struct: true)
    embeds_one(:codex, Codex, on_replace: :update, defaults_to_struct: true)
    embeds_one(:hooks, Hooks, on_replace: :update, defaults_to_struct: true)
    embeds_one(:observability, Observability, on_replace: :update, defaults_to_struct: true)
    embeds_one(:server, Server, on_replace: :update, defaults_to_struct: true)
  end

  @spec parse(map()) :: {:ok, %__MODULE__{}} | {:error, {:invalid_workflow_config, String.t()}}
  def parse(config) when is_map(config) do
    config
    |> normalize_keys()
    |> normalize_tracker_config()
    |> drop_nil_values()
    |> changeset()
    |> apply_action(:validate)
    |> case do
      {:ok, settings} ->
        {:ok, finalize_settings(settings)}

      {:error, changeset} ->
        {:error, {:invalid_workflow_config, format_errors(changeset)}}
    end
  end

  @spec resolve_turn_sandbox_policy(%__MODULE__{}, Path.t() | nil) :: map()
  def resolve_turn_sandbox_policy(settings, workspace \\ nil) do
    case settings.codex.turn_sandbox_policy do
      %{} = policy ->
        policy

      _ ->
        workspace
        |> default_workspace_root(settings.workspace.root)
        |> expand_local_workspace_root()
        |> default_turn_sandbox_policy()
    end
  end

  @spec resolve_runtime_turn_sandbox_policy(%__MODULE__{}, Path.t() | nil, keyword()) ::
          {:ok, map()} | {:error, term()}
  def resolve_runtime_turn_sandbox_policy(settings, workspace \\ nil, opts \\ []) do
    case settings.codex.turn_sandbox_policy do
      %{} = policy ->
        {:ok, policy}

      _ ->
        workspace
        |> default_workspace_root(settings.workspace.root)
        |> default_runtime_turn_sandbox_policy(opts)
    end
  end

  @spec normalize_issue_state(String.t()) :: String.t()
  def normalize_issue_state(state_name) when is_binary(state_name) do
    String.downcase(state_name)
  end

  @doc false
  @spec normalize_state_limits(nil | map()) :: map()
  def normalize_state_limits(nil), do: %{}

  def normalize_state_limits(limits) when is_map(limits) do
    Enum.reduce(limits, %{}, fn {state_name, limit}, acc ->
      Map.put(acc, normalize_issue_state(to_string(state_name)), limit)
    end)
  end

  @doc false
  @spec validate_state_limits(Ecto.Changeset.t(), atom()) :: Ecto.Changeset.t()
  def validate_state_limits(changeset, field) do
    validate_change(changeset, field, fn ^field, limits ->
      Enum.flat_map(limits, fn {state_name, limit} ->
        cond do
          to_string(state_name) == "" ->
            [{field, "state names must not be blank"}]

          not is_integer(limit) or limit <= 0 ->
            [{field, "limits must be positive integers"}]

          true ->
            []
        end
      end)
    end)
  end

  @spec parse_provider_kind(term()) :: {:ok, SymphonyElixir.Tracker.WorkItem.provider_kind()} | :error
  def parse_provider_kind(value) do
    ProviderKind.parse(value)
  end

  defp changeset(attrs) do
    %__MODULE__{}
    |> cast(attrs, [])
    |> cast_embed(:tracker, with: &Tracker.changeset/2)
    |> cast_embed(:polling, with: &Polling.changeset/2)
    |> cast_embed(:workspace, with: &Workspace.changeset/2)
    |> cast_embed(:worker, with: &Worker.changeset/2)
    |> cast_embed(:agent, with: &Agent.changeset/2)
    |> cast_embed(:codex, with: &Codex.changeset/2)
    |> cast_embed(:hooks, with: &Hooks.changeset/2)
    |> cast_embed(:observability, with: &Observability.changeset/2)
    |> cast_embed(:server, with: &Server.changeset/2)
  end

  defp finalize_settings(settings) do
    tracker = finalize_tracker(settings.tracker)

    workspace = %{
      settings.workspace
      | root: resolve_path_value(settings.workspace.root, Path.join(System.tmp_dir!(), "symphony_workspaces"))
    }

    codex = %{
      settings.codex
      | approval_policy: normalize_keys(settings.codex.approval_policy),
        turn_sandbox_policy: normalize_optional_map(settings.codex.turn_sandbox_policy)
    }

    %{settings | tracker: tracker, workspace: workspace, codex: codex}
  end

  defp normalize_keys(value) when is_map(value) do
    Enum.reduce(value, %{}, fn {key, raw_value}, normalized ->
      Map.put(normalized, normalize_key(key), normalize_keys(raw_value))
    end)
  end

  defp normalize_keys(value) when is_list(value), do: Enum.map(value, &normalize_keys/1)
  defp normalize_keys(value), do: value

  defp normalize_optional_map(nil), do: nil
  defp normalize_optional_map(value) when is_map(value), do: normalize_keys(value)

  defp normalize_key(value) when is_atom(value), do: Atom.to_string(value)
  defp normalize_key(value), do: to_string(value)

  defp drop_nil_values(value) when is_map(value) do
    Enum.reduce(value, %{}, fn {key, nested}, acc ->
      case drop_nil_values(nested) do
        nil -> acc
        normalized -> Map.put(acc, key, normalized)
      end
    end)
  end

  defp drop_nil_values(value) when is_list(value), do: Enum.map(value, &drop_nil_values/1)
  defp drop_nil_values(value), do: value

  defp normalize_tracker_config(%{"tracker" => tracker} = config) when is_map(tracker) do
    provider = Map.get(tracker, "provider") || Map.get(tracker, "kind")
    routing = merge_missing_keys(ensure_map(Map.get(tracker, "routing")), %{"assignee" => Map.get(tracker, "assignee")})

    linear =
      merge_missing_keys(
        ensure_map(Map.get(tracker, "linear")),
        %{
          "endpoint" => Map.get(tracker, "endpoint"),
          "api_key" => Map.get(tracker, "api_key"),
          "project_slug" => Map.get(tracker, "project_slug"),
          "active_states" => Map.get(tracker, "active_states"),
          "terminal_states" => Map.get(tracker, "terminal_states")
        }
      )

    trello =
      ensure_map(Map.get(tracker, "trello"))
      |> merge_missing_keys(%{
        "api_key" => Map.get(tracker, "api_key"),
        "app_secret" => Map.get(tracker, "app_secret"),
        "token" => Map.get(tracker, "token"),
        "board_id" => Map.get(tracker, "board_id"),
        "member" => Map.get(tracker, "member")
      })
      |> maybe_put_nested("lists", Map.get(tracker, "lists"))
      |> maybe_put_nested("fields", Map.get(tracker, "fields"))

    normalized_tracker =
      tracker
      |> Map.put("provider", normalize_provider_setting(provider))
      |> Map.put("routing", routing)
      |> Map.put("linear", linear)
      |> Map.put("trello", trello)

    Map.put(config, "tracker", normalized_tracker)
  end

  defp normalize_tracker_config(config), do: config

  defp merge_missing_keys(target, defaults) when is_map(target) and is_map(defaults) do
    Enum.reduce(defaults, target, fn {key, value}, acc ->
      if Map.get(acc, key) in [nil, ""] do
        Map.put(acc, key, value)
      else
        acc
      end
    end)
  end

  defp maybe_put_nested(target, _key, nil), do: target

  defp maybe_put_nested(target, key, value) when is_map(target) do
    case Map.get(target, key) do
      nil -> Map.put(target, key, value)
      _ -> target
    end
  end

  defp ensure_map(value) when is_map(value), do: value
  defp ensure_map(_value), do: %{}

  defp finalize_tracker(tracker) do
    provider = tracker.provider || tracker.kind || ProviderKind.linear()
    provider_kind = normalize_provider_value(provider)
    provider_name = normalize_provider_setting(provider)
    routing = finalize_routing(tracker)
    linear = finalize_linear(tracker)
    trello = finalize_trello(tracker)

    %{
      endpoint: endpoint,
      api_key: api_key,
      project_slug: project_slug,
      board_id: board_id,
      token: token,
      member: member,
      active_states: active_states,
      terminal_states: terminal_states
    } = provider_projection(provider_kind, routing, linear, trello)

    %{
      tracker
      | provider: provider_name,
        kind: provider_name,
        endpoint: endpoint,
        api_key: api_key,
        project_slug: project_slug,
        assignee: routing.assignee,
        active_states: active_states,
        terminal_states: terminal_states,
        board_id: board_id,
        token: token,
        member: member,
        routing: routing,
        linear: linear,
        trello: trello
    }
  end

  defp finalize_routing(tracker) do
    %{
      tracker.routing
      | assignee:
          resolve_secret_setting(
            tracker.routing.assignee || tracker.assignee,
            System.get_env("LINEAR_ASSIGNEE")
          )
    }
  end

  defp finalize_linear(tracker) do
    %{
      tracker.linear
      | endpoint: tracker.linear.endpoint || tracker.endpoint || LinearConstants.graphql_endpoint(),
        api_key: resolve_secret_setting(tracker.linear.api_key || tracker.api_key, System.get_env("LINEAR_API_KEY")),
        project_slug: normalize_secret_value(tracker.linear.project_slug || tracker.project_slug),
        active_states: tracker.linear.active_states,
        terminal_states: tracker.linear.terminal_states
    }
  end

  defp finalize_trello(tracker) do
    %{
      tracker.trello
      | api_key: resolve_secret_setting(tracker.trello.api_key || tracker.api_key, System.get_env("TRELLO_API_KEY")),
        app_secret:
          resolve_secret_setting(
            tracker.trello.app_secret || tracker.app_secret,
            System.get_env("TRELLO_APP_SECRET")
          ),
        token: resolve_secret_setting(tracker.trello.token || tracker.token, System.get_env("TRELLO_TOKEN")),
        board_id: resolve_secret_setting(tracker.trello.board_id || tracker.board_id, System.get_env("TRELLO_BOARD_ID")),
        member: resolve_secret_setting(tracker.trello.member || tracker.member, System.get_env("TRELLO_MEMBER")),
        webhook_callback_url:
          resolve_secret_setting(
            tracker.trello.webhook_callback_url,
            System.get_env("TRELLO_WEBHOOK_CALLBACK_URL")
          ),
        webhook_description: normalize_secret_value(tracker.trello.webhook_description) || tracker.trello.webhook_description
    }
  end

  defp provider_projection(@trello_provider, _routing, _linear, trello) do
    %{
      endpoint: nil,
      api_key: trello.api_key,
      project_slug: nil,
      board_id: trello.board_id,
      token: trello.token,
      member: trello.member,
      active_states: Enum.filter([trello.lists.ready, trello.lists.running], &is_binary/1),
      terminal_states: Enum.filter([trello.lists.done, trello.lists.failed], &is_binary/1)
    }
  end

  defp provider_projection(@memory_provider, _routing, _linear, _trello) do
    %{
      endpoint: nil,
      api_key: nil,
      project_slug: nil,
      board_id: nil,
      token: nil,
      member: nil,
      active_states: [],
      terminal_states: []
    }
  end

  defp provider_projection(_provider_kind, routing, linear, _trello) do
    %{
      endpoint: linear.endpoint,
      api_key: linear.api_key,
      project_slug: linear.project_slug,
      board_id: nil,
      token: nil,
      member: routing.assignee,
      active_states: linear.active_states,
      terminal_states: linear.terminal_states
    }
  end

  defp normalize_provider_value(value), do: ProviderKind.normalize(value)

  defp normalize_provider_setting(value) do
    case parse_provider_kind(value) do
      {:ok, provider} ->
        ProviderKind.to_string(provider)

      :error when is_binary(value) ->
        case String.trim(value) do
          "" -> ProviderKind.to_string(ProviderKind.linear())
          trimmed -> trimmed
        end

      :error ->
        ProviderKind.to_string(ProviderKind.linear())
    end
  end

  defp resolve_secret_setting(nil, fallback), do: normalize_secret_value(fallback)

  defp resolve_secret_setting(value, fallback) when is_binary(value) do
    case resolve_env_value(value, fallback) do
      resolved when is_binary(resolved) -> normalize_secret_value(resolved)
      resolved -> resolved
    end
  end

  defp resolve_path_value(value, default) when is_binary(value) do
    case normalize_path_token(value) do
      :missing ->
        default

      "" ->
        default

      path ->
        path
    end
  end

  defp resolve_env_value(value, fallback) when is_binary(value) do
    case env_reference_name(value) do
      {:ok, env_name} ->
        case System.get_env(env_name) do
          nil -> fallback
          "" -> nil
          env_value -> env_value
        end

      :error ->
        value
    end
  end

  defp normalize_path_token(value) when is_binary(value) do
    case env_reference_name(value) do
      {:ok, env_name} -> resolve_env_token(env_name)
      :error -> value
    end
  end

  defp env_reference_name("$" <> env_name) do
    if String.match?(env_name, ~r/^[A-Za-z_][A-Za-z0-9_]*$/) do
      {:ok, env_name}
    else
      :error
    end
  end

  defp env_reference_name(_value), do: :error

  defp resolve_env_token(env_name) do
    case System.get_env(env_name) do
      nil -> :missing
      env_value -> env_value
    end
  end

  defp normalize_secret_value(value) when is_binary(value) do
    if value == "", do: nil, else: value
  end

  defp normalize_secret_value(_value), do: nil

  defp default_turn_sandbox_policy(workspace) do
    %{
      "type" => "workspaceWrite",
      "writableRoots" => [workspace],
      "readOnlyAccess" => %{"type" => "fullAccess"},
      "networkAccess" => false,
      "excludeTmpdirEnvVar" => false,
      "excludeSlashTmp" => false
    }
  end

  defp default_runtime_turn_sandbox_policy(workspace_root, opts) when is_binary(workspace_root) do
    if Keyword.get(opts, :remote, false) do
      {:ok, default_turn_sandbox_policy(workspace_root)}
    else
      with expanded_workspace_root <- expand_local_workspace_root(workspace_root),
           {:ok, canonical_workspace_root} <- PathSafety.canonicalize(expanded_workspace_root) do
        {:ok, default_turn_sandbox_policy(canonical_workspace_root)}
      end
    end
  end

  defp default_runtime_turn_sandbox_policy(workspace_root, _opts) do
    {:error, {:unsafe_turn_sandbox_policy, {:invalid_workspace_root, workspace_root}}}
  end

  defp default_workspace_root(workspace, _fallback) when is_binary(workspace) and workspace != "",
    do: workspace

  defp default_workspace_root(nil, fallback), do: fallback
  defp default_workspace_root("", fallback), do: fallback
  defp default_workspace_root(workspace, _fallback), do: workspace

  defp expand_local_workspace_root(workspace_root)
       when is_binary(workspace_root) and workspace_root != "" do
    Path.expand(workspace_root)
  end

  defp expand_local_workspace_root(_workspace_root) do
    Path.expand(Path.join(System.tmp_dir!(), "symphony_workspaces"))
  end

  defp format_errors(changeset) do
    changeset
    |> traverse_errors(&translate_error/1)
    |> flatten_errors()
    |> Enum.join(", ")
  end

  defp flatten_errors(errors, prefix \\ nil)

  defp flatten_errors(errors, prefix) when is_map(errors) do
    Enum.flat_map(errors, fn {key, value} ->
      next_prefix =
        case prefix do
          nil -> to_string(key)
          current -> current <> "." <> to_string(key)
        end

      flatten_errors(value, next_prefix)
    end)
  end

  defp flatten_errors(errors, prefix) when is_list(errors) do
    Enum.map(errors, &(prefix <> " " <> &1))
  end

  defp translate_error({message, options}) do
    Enum.reduce(options, message, fn {key, value}, acc ->
      String.replace(acc, "%{#{key}}", error_value_to_string(value))
    end)
  end

  defp error_value_to_string(value) when is_atom(value), do: Atom.to_string(value)
  defp error_value_to_string(value), do: inspect(value)
end
