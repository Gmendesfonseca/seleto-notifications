defmodule SeletoNotifications.Repo.Migrations.CreateProcessedEvents do
  use Ecto.Migration

  def change do
    create table(:processed_events, primary_key: false) do
      add :outbox_id, :uuid, null: false, primary_key: true
      add :consumer, :text, null: false, primary_key: true
      add :inserted_at, :utc_datetime, null: false, default: fragment("now()")
    end
  end
end
