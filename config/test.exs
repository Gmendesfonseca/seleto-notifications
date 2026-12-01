import Config

config :seleto_notifications, SeletoNotifications.Repo,
  username: "postgres",
  password: "postgres",
  hostname: System.get_env("DB_HOST", "localhost"),
  database: "seleto_notifications_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

config :seleto_notifications, SeletoNotificationsWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "uTc58HTY93a5zt4P1IWyIgDRa+a8X+UTDqhIIsqvm05gTk9O1xiFdYBRIv3OSqAJ",
  server: false

config :logger, level: :warning

config :phoenix, :plug_init_mode, :runtime

config :seleto_notifications, SeletoNotifications.Mailer, adapter: Swoosh.Adapters.Test
config :seleto_notifications, from_email: "noreply@seleto.example"

# Spans are captured in memory by the tests that assert on them; nothing is exported.
config :opentelemetry,
  span_processor: :simple,
  traces_exporter: :none
