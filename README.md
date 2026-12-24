# seleto-notifications

[![CI](https://github.com/Gmendesfonseca/seleto-notifications/actions/workflows/ci.yml/badge.svg)](https://github.com/Gmendesfonseca/seleto-notifications/actions/workflows/ci.yml)

An Elixir service that consumes candidate-notification events from Amazon SQS and
emails candidates when their application moves to a new step.

Where it fits: part of Seleto, alongside [seleto-backend](https://github.com/Gmendesfonseca/seleto-backend) and [seleto-mfe](https://github.com/Gmendesfonseca/seleto-mfe).

## Why

This service is the only sender of candidate emails since M10: the backend writes an
outbox row per event and its relay publishes it, and the email format is pinned byte
for byte in [docs/contract.md](docs/contract.md). See
[ADR 0005](https://github.com/Gmendesfonseca/seleto-backend/blob/main/docs/adr/0005-elixir-owns-notifications.md).

Elixir is a good fit for the consumer: Broadway gives back-pressure, batching
and acknowledgement handling, and the app is a Phoenix project so a later
milestone can add Phoenix Channels without restructuring.

## How it works

```
SQS queue ──► Broadway pipeline ──► Notifications.handle_message/1
                                      │  one Ecto transaction:
                                      │    1. insert (outbox_id, "candidate-email") into processed_events
                                      │    2. build the email and send it over SMTP
                                      ▼
                              ack (SQS deletes)  or  fail (SQS redelivers)
```

- **At least once, idempotent.** `processed_events` has the primary key
  `(outbox_id, consumer)`. A redelivered message hits the key, is treated as
  already done and is acknowledged without a second email.
- **Failure leaves no marker.** If the send fails, the transaction rolls back and
  the message is failed, not acked, so SQS redelivers it.
- **Unknown or malformed events are acknowledged and logged**, never retried
  forever. Pair the queue with a dead-letter queue if you need to inspect them.
- The email is built by the pure module
  `SeletoNotifications.Notifications.Email`; the HTML body escapes the whole
  sentence (`& < > " '` become `&#<charcode>;`).
- `GET /health` returns `200 {"status":"ok"}`.

## Contract summary

Full text in [docs/contract.md](docs/contract.md).

| | |
|---|---|
| Queue | `seleto-candidate-notifications`, region `us-east-1` |
| Event | `application.step_changed` with `outboxId`, `payload`, `traceparent` |
| Consumer name | `candidate-email` |
| Subject | `Your application for {vacancyTitle} was updated` |
| Headers | `X-Seleto-Outbox-Id`, `X-Seleto-Sender: elixir` |

## Configuration

| Variable | Purpose | Default |
|---|---|---|
| `SQS_QUEUE_URL` | queue to consume; the pipeline starts only when set | unset |
| `SQS_ENDPOINT` | SQS endpoint override (Floci locally) | AWS |
| `AWS_REGION` | region | `us-east-1` |
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` | credentials (`test` for Floci) | unset |
| `SMTP_HOST`, `SMTP_PORT` | SMTP relay | `localhost`, `1025` |
| `SMTP_USERNAME`, `SMTP_PASSWORD` | optional SMTP auth | unset |
| `FROM_EMAIL` | sender address | `noreply@seleto.example` |
| `OTEL_EXPORTER_OTLP_ENDPOINT` | OTLP/HTTP collector, for example `http://jaeger:4318`; tracing is a no-op when unset | unset |
| `OTEL_SERVICE_NAME` | service name on exported spans | `seleto-notifications` |
| `JWT_SECRET` | HS256 secret shared with the backend, used to verify socket tokens; required in the prod release | unset (every socket connection is refused) |
| `SOCKET_ALLOWED_ORIGINS` | comma-separated origins allowed to open `/socket` | Phoenix default (the endpoint host) |
| `DATABASE_URL` | Postgres (prod release) | required |
| `SECRET_KEY_BASE` | Phoenix secret (prod release) | required |

## Live status

After a status change is processed for the first time, the service pushes it to the
company's open sessions over a Phoenix Channel.

- **Connect:** `ws://localhost:14000/socket/websocket?vsn=2.0.0&token=<jwt>` (Phoenix v2
  JSON serializer). The token is the backend's HS256 JWT, verified with `JWT_SECRET`.
  Expired, unsigned (`alg: none`), wrongly signed, malformed or missing tokens are
  refused, as is any origin outside `SOCKET_ALLOWED_ORIGINS`. The `companyId` claim becomes
  the socket's company (null for candidate accounts).
- **Topic:** `company:<companyId>`. Join succeeds only when the token's `companyId`
  equals the topic id; otherwise the join reply is `{"reason": "forbidden"}`. A candidate
  token cannot join any topic. No other topics exist.
- **Event:** `application_status_changed`, sent once per outbox id, only when the message
  was processed for the first time (marker inserted, email sent, transaction committed):

  ```json
  {
    "applicationId": "uuid", "vacancyId": "uuid", "personId": "uuid",
    "previousStatus": "applied", "status": "interview", "outboxId": "uuid"
  }
  ```

  Messages without `companyId` and `personId` in the payload (older outbox rows) still
  send the email and broadcast nothing. A duplicate delivery does not broadcast again, and
  a broadcast failure never fails or retries the SQS message.

## Tracing

Each message is processed inside a `CONSUMER` span named
`sqs process candidate-notification`. Its parent is the context in the body's
`traceparent` (W3C format); a null or invalid value starts a new root trace. The span
carries `messaging.system=aws_sqs`, `messaging.destination.name` (the last path segment of
`SQS_QUEUE_URL`, `seleto-candidate-notifications` when unset) and `outbox.id`. The SMTP send is a `CLIENT` child span named `smtp send`.

Spans are exported over OTLP/HTTP when `OTEL_EXPORTER_OTLP_ENDPOINT` is set. Without it
the SDK exports nothing and never tries to connect, so local runs and tests need no
collector. To see traces, point it at any OTLP/HTTP collector such as Jaeger (port `4318`)
on the same compose network.

## Run it locally

Only Docker is needed; Elixir and Erlang are not installed on the host.

```sh
docker compose up -d --build   # Postgres, Floci, Mailpit, queue bootstrap, the service
scripts/smoke.sh               # sends one message twice, expects exactly one email
docker compose down -v         # stop and remove the volumes
```

Local ports, all bound to 127.0.0.1: service `14000`, Mailpit UI `18025`, Floci
`16566` (it does not use 4566 so it can coexist with other emulators). The service
runs the migrations on start.

## Test it

```sh
scripts/mix.sh test                       # runs mix inside the pinned Elixir image
scripts/mix.sh format --check-formatted
scripts/mix.sh compile --warnings-as-errors
```

`scripts/mix.sh` starts the compose Postgres, then runs `mix` in
`hexpm/elixir:1.18.4-erlang-27.3.4.16-debian-bookworm-20260824-slim`, with deps and
build output in a named volume. Set `COMPOSE_PROJECT_NAME` to isolate a run.

The ExUnit chaos tests (tagged `:chaos`, part of the default run) kill the Broadway
producer, each processor, the PubSub process and a channel process, and assert the
supervisors recover. A processor killed mid-send (a deliberately slow test mailer
blocks the first delivery) leaves no marker and no email; `Broadway.DummyProducer`
never redelivers, so the test sends the same body again, as SQS does after the
visibility timeout, and asserts exactly one email and one broadcast.

The tests cover the email builder (the contract example and the escaping of
`& < > " '`), the handler (same message twice gives one email and one marker, a
send failure leaves no marker), the Broadway pipeline (acked, ignored, failed) and the
trace spans (parent taken from `traceparent`, root when null or invalid, attributes).

## Pinned versions

Elixir 1.18.4 / OTP 27.3.4.16, Phoenix 1.7.24, Broadway 1.3.1, broadway_sqs 1.0.1,
Swoosh 1.29.3 with gen_smtp 1.3.0, Ecto SQL 3.14.0, Postgres 17.11, Floci 2.5.0,
Mailpit v1.21.8, AWS CLI 2.40.3, opentelemetry_api 1.5.0, opentelemetry 1.7.0,
opentelemetry_exporter 1.11.0, joken 2.7.0, jose 1.11.12. Hex dependencies are pinned in `mix.exs` and
`mix.lock`.

## License

MIT, see [LICENSE](LICENSE).
