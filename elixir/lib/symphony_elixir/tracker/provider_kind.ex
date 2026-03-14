defmodule SymphonyElixir.Tracker.ProviderKind do
  @moduledoc """
  Canonical provider kinds used internally across tracker config and dispatch.
  """

  @type t :: :linear | :trello | :memory

  @linear :linear
  @trello :trello
  @memory :memory

  @all [@linear, @trello, @memory]
  @string_by_provider %{
    @linear => "linear",
    @trello => "trello",
    @memory => "memory"
  }

  @spec linear() :: t()
  def linear, do: @linear

  @spec trello() :: t()
  def trello, do: @trello

  @spec memory() :: t()
  def memory, do: @memory

  @spec all() :: [t()]
  def all, do: @all

  @spec parse(term()) :: {:ok, t()} | :error
  def parse(value) when is_atom(value) and value in @all, do: {:ok, value}

  def parse(value) when is_binary(value) do
    value
    |> String.trim()
    |> String.downcase()
    |> case do
      "linear" -> {:ok, @linear}
      "trello" -> {:ok, @trello}
      "memory" -> {:ok, @memory}
      _ -> :error
    end
  end

  def parse(_value), do: :error

  @spec normalize(term(), t()) :: t()
  def normalize(value, default \\ @linear) do
    case parse(value) do
      {:ok, provider} -> provider
      :error -> default
    end
  end

  @spec to_string(t()) :: String.t()
  def to_string(provider) when provider in @all do
    Map.fetch!(@string_by_provider, provider)
  end
end
