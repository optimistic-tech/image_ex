defmodule ImageExWeb.Router do
  use ImageExWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/api", ImageExWeb do
    pipe_through :api
    get "/:file_id/:filter", ImageProcessorController, :serve
    get "/:file_id", ImageProcessorController, :serve
  end
end
