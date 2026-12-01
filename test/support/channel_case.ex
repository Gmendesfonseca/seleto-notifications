defmodule SeletoNotificationsWeb.ChannelCase do
  @moduledoc "Setup for socket and channel tests."

  use ExUnit.CaseTemplate

  using do
    quote do
      import Phoenix.ChannelTest
      import SeletoNotificationsWeb.TokenHelper

      @endpoint SeletoNotificationsWeb.Endpoint
    end
  end

  setup tags do
    SeletoNotifications.DataCase.setup_sandbox(tags)
    :ok
  end
end
