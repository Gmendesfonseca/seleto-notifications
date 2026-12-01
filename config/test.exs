import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :seleto_notifications, SeletoNotifications.Repo,
  username: "postgres",
  password: "postgres",
  hostname: System.get_env("DB_HOST", "localhost"),
  database: "seleto_notifications_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :seleto_notifications, SeletoNotificationsWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "uTc58HTY93a5zt4P1IWyIgDRa+a8X+UTDqhIIsqvm05gTk9O1xiFdYBRIv3OSqAJ",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

config :seleto_notifications, SeletoNotifications.Mailer, adapter: Swoosh.Adapters.Test
config :seleto_notifications, from_email: "noreply@seleto.example", start_pipeline: false
