defmodule SeletoNotifications.Notifications.StatusBroadcast do
  @moduledoc false

  require Logger

  @status_event "application_status_changed"

  # Rows without a company or person (older outbox rows) are not broadcast, and a
  # broadcast failure never fails the message.
  def publish(outbox_id, %{"companyId" => company_id} = payload) do
    with {:ok, company_id} <- Ecto.UUID.cast(company_id),
         {:ok, person_id} <- Ecto.UUID.cast(payload["personId"]) do
      broadcast(company_id, outbox_id, %{
        applicationId: payload["applicationId"],
        vacancyId: payload["vacancyId"],
        personId: person_id,
        previousStatus: payload["previousStatus"],
        status: payload["status"],
        outboxId: outbox_id
      })
    end

    :ok
  end

  def publish(_outbox_id, _payload), do: :ok

  defp broadcast(company_id, outbox_id, message) do
    SeletoNotificationsWeb.Endpoint.broadcast("company:#{company_id}", @status_event, message)
  catch
    kind, reason ->
      Logger.warning("broadcasting outbox #{outbox_id} failed: #{inspect({kind, reason})}")
  end
end
