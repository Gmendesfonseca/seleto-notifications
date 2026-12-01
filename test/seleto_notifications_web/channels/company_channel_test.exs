defmodule SeletoNotificationsWeb.CompanyChannelTest do
  use SeletoNotificationsWeb.ChannelCase, async: true

  alias SeletoNotificationsWeb.UserSocket

  @company_a "7d0b8f0e-3c1a-4a55-9a9e-3f1d5d2f0a01"
  @company_b "9c2e1b7a-52d4-4f0e-8a77-0b6e7f3c1b02"

  defp socket_for(token) do
    {:ok, socket} = connect(UserSocket, %{"token" => token})
    socket
  end

  test "company A joins company:A" do
    socket = socket_for(company_token(@company_a))
    assert {:ok, _reply, _socket} = subscribe_and_join(socket, "company:#{@company_a}", %{})
  end

  test "company A joining company:B is forbidden" do
    socket = socket_for(company_token(@company_a))

    assert {:error, %{reason: "forbidden"}} =
             subscribe_and_join(socket, "company:#{@company_b}", %{})
  end

  test "a candidate token is forbidden from every company topic" do
    socket = socket_for(candidate_token())

    assert {:error, %{reason: "forbidden"}} =
             subscribe_and_join(socket, "company:#{@company_a}", %{})
  end

  test "there is no other topic" do
    socket = socket_for(company_token(@company_a))

    assert_raise RuntimeError, ~r/no channel found/, fn ->
      subscribe_and_join(socket, "room:lobby", %{})
    end
  end
end
