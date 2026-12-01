defmodule SeletoNotifications.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      SeletoNotificationsWeb.Telemetry,
      SeletoNotifications.Repo,
      {DNSCluster,
       query: Application.get_env(:seleto_notifications, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: SeletoNotifications.PubSub},
      # Start a worker by calling: SeletoNotifications.Worker.start_link(arg)
      # {SeletoNotifications.Worker, arg},
      # Start to serve requests, typically the last entry
      SeletoNotificationsWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: SeletoNotifications.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    SeletoNotificationsWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
