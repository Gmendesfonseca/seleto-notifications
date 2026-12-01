defmodule SeletoNotifications.MixProject do
  use Mix.Project

  def project do
    [
      app: :seleto_notifications,
      version: "0.1.0",
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      releases: releases(),
      deps: deps()
    ]
  end

  def application do
    [
      mod: {SeletoNotifications.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      {:phoenix, "== 1.7.24"},
      {:phoenix_ecto, "== 4.7.0"},
      {:ecto_sql, "== 3.14.0"},
      {:postgrex, "== 0.22.4"},
      {:telemetry_metrics, "== 1.2.0"},
      {:telemetry_poller, "== 1.3.0"},
      {:jason, "== 1.4.5"},
      {:dns_cluster, "== 0.3.1"},
      {:bandit, "== 1.14.1"},
      {:broadway, "== 1.3.1"},
      {:broadway_sqs, "== 1.0.1"},
      {:swoosh, "== 1.29.3"},
      {:gen_smtp, "== 1.3.0"},
      # Transitive pins: newest releases were under the two-week cool-down when the lock was made.
      {:db_connection, "== 2.10.2"},
      {:plug, "== 1.20.3"},
      {:finch, "== 0.24.0"},
      {:opentelemetry_api, "== 1.5.0"},
      {:opentelemetry, "== 1.7.0"},
      {:opentelemetry_exporter, "== 1.11.0"},
      {:joken, "== 2.7.0"},
      {:jose, "== 1.11.12"}
    ]
  end

  defp releases do
    [
      seleto_notifications: [
        applications: [opentelemetry_exporter: :permanent, opentelemetry: :temporary]
      ]
    ]
  end

  defp aliases do
    [
      setup: ["deps.get", "ecto.setup"],
      "ecto.setup": ["ecto.create", "ecto.migrate"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],
      test: ["ecto.create --quiet", "ecto.migrate --quiet", "test"]
    ]
  end
end
