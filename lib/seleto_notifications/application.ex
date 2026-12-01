defmodule SeletoNotifications.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children =
      [
        SeletoNotificationsWeb.Telemetry,
        SeletoNotifications.Repo,
        {DNSCluster,
         query: Application.get_env(:seleto_notifications, :dns_cluster_query) || :ignore},
        {Phoenix.PubSub, name: SeletoNotifications.PubSub},
        SeletoNotificationsWeb.Endpoint
      ]
      |> Kernel.++(pipeline_children())

    opts = [strategy: :one_for_one, name: SeletoNotifications.Supervisor]
    Supervisor.start_link(children, opts)
  end

  defp pipeline_children do
    case Application.get_env(:seleto_notifications, :sqs) do
      nil -> []
      sqs -> [{SeletoNotifications.Pipeline, producer: {BroadwaySQS.Producer, sqs}}]
    end
  end

  @impl true
  def config_change(changed, _new, removed) do
    SeletoNotificationsWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
