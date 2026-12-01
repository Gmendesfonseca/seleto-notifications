defmodule SeletoNotifications.FailingAdapter do
  @moduledoc "Swoosh adapter that always fails, to simulate an SMTP outage."

  @behaviour Swoosh.Adapter

  @impl true
  def validate_config(_config), do: :ok

  @impl true
  def deliver(_email, _config), do: {:error, :smtp_unavailable}
end
