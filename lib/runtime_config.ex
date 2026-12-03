defmodule Social.RuntimeConfig do
  # use Bonfire.Common.Localise

  @behaviour Bonfire.Common.ConfigModule
  def config_module, do: true

  @doc """
  Sets runtime configuration for the extension (typically by reading ENV variables).
  """
  def config do
    # config :social,
    #   modularity: System.get_env("ENABLE_social") || :disabled
  end
end
