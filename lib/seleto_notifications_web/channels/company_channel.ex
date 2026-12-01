defmodule SeletoNotificationsWeb.CompanyChannel do
  use Phoenix.Channel

  @impl true
  def join("company:" <> company_id, _params, socket) do
    if is_binary(socket.assigns.company_id) and socket.assigns.company_id == company_id do
      {:ok, socket}
    else
      {:error, %{reason: "forbidden"}}
    end
  end
end
