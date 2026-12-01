# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :seleto_notifications,
  ecto_repos: [SeletoNotifications.Repo],
  generators: [timestamp_type: :utc_datetime]

# Configures the endpoint
config :seleto_notifications, SeletoNotificationsWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [json: SeletoNotificationsWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: SeletoNotifications.PubSub

# SMTP only: no HTTP client is needed for the mail adapter.
config :swoosh, :api_client, false

# Credentials come from AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY only, so skip the
# instance-metadata probes that otherwise slow every boot.
config :aws_credentials, credential_providers: [:aws_credentials_env]

# Configures Elixir's Logger
config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
