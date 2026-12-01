import Config

if System.get_env("PHX_SERVER") do
  config :seleto_notifications, SeletoNotificationsWeb.Endpoint, server: true
end

if config_env() != :test do
  config :seleto_notifications, :jwt_secret, System.get_env("JWT_SECRET")

  if origins = System.get_env("SOCKET_ALLOWED_ORIGINS") do
    config :seleto_notifications, SeletoNotificationsWeb.Endpoint,
      check_origin: origins |> String.split(",", trim: true) |> Enum.map(&String.trim/1)
  end

  config :seleto_notifications,
         :from_email,
         System.get_env("FROM_EMAIL", "noreply@seleto.example")

  smtp_auth =
    case {System.get_env("SMTP_USERNAME"), System.get_env("SMTP_PASSWORD")} do
      {user, password} when is_binary(user) and is_binary(password) ->
        [username: user, password: password, auth: :always, tls: :if_available]

      _ ->
        [auth: :never, tls: :never]
    end

  config :seleto_notifications,
         SeletoNotifications.Mailer,
         [
           adapter: Swoosh.Adapters.SMTP,
           relay: System.get_env("SMTP_HOST", "localhost"),
           port: String.to_integer(System.get_env("SMTP_PORT", "1025")),
           ssl: false
         ] ++ smtp_auth

  if queue_url = System.get_env("SQS_QUEUE_URL") do
    config :seleto_notifications, :sqs,
      queue_url: queue_url,
      config:
        [
          region: System.get_env("AWS_REGION", "us-east-1"),
          endpoint: System.get_env("SQS_ENDPOINT"),
          access_key_id: System.get_env("AWS_ACCESS_KEY_ID"),
          secret_access_key: System.get_env("AWS_SECRET_ACCESS_KEY")
        ]
        |> Enum.reject(fn {_key, value} -> is_nil(value) end)
  end
end

# Tracing is on only when an OTLP endpoint is configured; otherwise the SDK is a no-op
# and nothing tries to connect.
if config_env() != :test do
  config :opentelemetry,
    resource: %{service: %{name: System.get_env("OTEL_SERVICE_NAME", "seleto-notifications")}}

  if System.get_env("OTEL_EXPORTER_OTLP_ENDPOINT", "") != "" do
    config :opentelemetry, traces_exporter: :otlp
    config :opentelemetry_exporter, otlp_protocol: :http_protobuf
  else
    config :opentelemetry, traces_exporter: :none
  end
end

if config_env() == :prod do
  database_url =
    System.get_env("DATABASE_URL") ||
      raise "environment variable DATABASE_URL is missing, for example ecto://USER:PASS@HOST/DATABASE"

  config :seleto_notifications, SeletoNotifications.Repo,
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE", "10"))

  System.get_env("JWT_SECRET") ||
    raise "environment variable JWT_SECRET is missing: it must match the backend's signing secret"

  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise "environment variable SECRET_KEY_BASE is missing, generate one with: mix phx.gen.secret"

  config :seleto_notifications, SeletoNotificationsWeb.Endpoint,
    url: [host: System.get_env("PHX_HOST", "localhost"), port: 443, scheme: "https"],
    http: [ip: {0, 0, 0, 0, 0, 0, 0, 0}, port: String.to_integer(System.get_env("PORT", "4000"))],
    secret_key_base: secret_key_base
end
