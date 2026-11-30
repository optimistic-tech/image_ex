defmodule ImageExWeb.Router do
  use ImageExWeb, :router

  @doc """
  Accepts an optional `:encoding_policy` tuple of module and function.

  The function receives `{width, height}` or `nil` and returns a map with
  `:format` (`:avif` or `:webp`) and `:quality` (an integer from 1 to 100).
  """
  def call(conn, opts) do
    conn = Plug.Conn.put_private(conn, :image_ex_encoding_policy, opts[:encoding_policy])
    super(conn, opts)
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/api", ImageExWeb do
    pipe_through :api
    get "/:file_id/:filter", ImageProcessorController, :serve
    get "/:file_id", ImageProcessorController, :serve
  end
end
