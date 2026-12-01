defmodule SeletoNotificationsWeb.HealthController do
  use SeletoNotificationsWeb, :controller

  def index(conn, _params), do: json(conn, %{status: "ok"})
end
