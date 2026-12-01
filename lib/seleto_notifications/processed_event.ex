defmodule SeletoNotifications.ProcessedEvent do
  @moduledoc "Marker that a consumer already handled an outbox event."

  use Ecto.Schema

  @primary_key false
  schema "processed_events" do
    field :outbox_id, Ecto.UUID, primary_key: true
    field :consumer, :string, primary_key: true
    field :inserted_at, :utc_datetime
  end
end
