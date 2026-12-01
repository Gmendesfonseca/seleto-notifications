defmodule SeletoNotificationsWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :seleto_notifications

  if code_reloading? do
    plug Phoenix.CodeReloader
    plug Phoenix.Ecto.CheckRepoStatus, otp_app: :seleto_notifications
  end

  socket "/socket", SeletoNotificationsWeb.UserSocket,
    websocket: true,
    longpoll: false

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()

  plug Plug.Head
  plug SeletoNotificationsWeb.Router
end
