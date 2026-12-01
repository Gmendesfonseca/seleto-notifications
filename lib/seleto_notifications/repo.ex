defmodule SeletoNotifications.Repo do
  use Ecto.Repo,
    otp_app: :seleto_notifications,
    adapter: Ecto.Adapters.Postgres
end
