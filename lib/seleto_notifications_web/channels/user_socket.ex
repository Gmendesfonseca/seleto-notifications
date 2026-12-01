defmodule SeletoNotificationsWeb.UserSocket do
  use Phoenix.Socket

  alias SeletoNotificationsWeb.Token

  channel "company:*", SeletoNotificationsWeb.CompanyChannel

  @impl true
  def connect(%{"token" => token}, socket, _connect_info) do
    case Token.verify(token) do
      {:ok, claims} -> {:ok, assign(socket, :company_id, company_id(claims))}
      :error -> :error
    end
  end

  def connect(_params, _socket, _connect_info), do: :error

  defp company_id(%{"companyId" => id}) when is_binary(id), do: id
  defp company_id(_claims), do: nil

  @impl true
  def id(_socket), do: nil
end
