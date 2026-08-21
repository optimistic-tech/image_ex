defmodule ImageExWeb.Router do
  use ImageExWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/api", ImageExWeb do
    pipe_through :api
  end
end
