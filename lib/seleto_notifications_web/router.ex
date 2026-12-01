defmodule SeletoNotificationsWeb.Router do
  use SeletoNotificationsWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", SeletoNotificationsWeb do
    pipe_through :api

    get "/health", HealthController, :index
  end
end
