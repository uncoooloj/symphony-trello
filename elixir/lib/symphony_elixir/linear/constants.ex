defmodule SymphonyElixir.Linear.Constants do
  @moduledoc false

  @scheme "https"
  @domain "linear.app"
  @app_base_url "#{@scheme}://#{@domain}"
  @api_base_url "#{@scheme}://api.#{@domain}"
  @graphql_path "/graphql"

  @spec app_base_url() :: String.t()
  def app_base_url, do: @app_base_url

  @spec api_base_url() :: String.t()
  def api_base_url, do: @api_base_url

  @spec graphql_endpoint() :: String.t()
  def graphql_endpoint, do: @api_base_url <> @graphql_path

  @spec project_issues_url(String.t()) :: String.t()
  def project_issues_url(project_slug) when is_binary(project_slug) do
    @app_base_url <> "/project/" <> project_slug <> "/issues"
  end
end
