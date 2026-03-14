defmodule SymphonyElixir.Linear.Issue do
  @moduledoc false

  alias SymphonyElixir.Tracker.WorkItem

  @deprecated "Use SymphonyElixir.Tracker.WorkItem instead."
  @type t :: WorkItem.t()

  @spec label_names(t()) :: [String.t()]
  def label_names(%WorkItem{} = issue) do
    WorkItem.label_names(issue)
  end
end
