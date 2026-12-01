defmodule SeletoNotificationsWeb.HealthControllerTest do
  use SeletoNotificationsWeb.ConnCase, async: true

  test "GET /health returns 200", %{conn: conn} do
    conn = get(conn, ~p"/health")
    assert json_response(conn, 200) == %{"status" => "ok"}
  end
end
