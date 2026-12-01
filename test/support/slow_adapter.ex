defmodule SeletoNotifications.SlowAdapter do
  @moduledoc """
  Swoosh adapter for chaos tests. The first delivery announces itself to the test process
  and then blocks, so the test can kill the sending process mid-flight. Later deliveries
  go through the regular test adapter.
  """

  @behaviour Swoosh.Adapter

  @impl true
  def validate_config(_config), do: :ok

  @impl true
  def deliver(email, config) do
    {test_pid, calls} = Keyword.fetch!(config, :slow)

    if :atomics.add_get(calls, 1, 1) == 1 do
      send(test_pid, {:sending, self()})
      Process.sleep(:infinity)
    end

    Swoosh.Adapters.Test.deliver(email, config)
  end
end
