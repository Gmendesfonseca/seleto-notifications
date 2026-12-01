# Candidate notifications contract: SQS transport and email format

## Transport
- AWS SQS standard queue `seleto-candidate-notifications`, region `us-east-1`.
- Locally: Floci (`floci/floci`, pinned tag) on an endpoint URL from config (`SQS_ENDPOINT`). Host port 4566 is taken by another project: never bind it. Demo uses `127.0.0.1:15566`.
- Dummy credentials for the emulator (`AWS_ACCESS_KEY_ID=test`, `AWS_SECRET_ACCESS_KEY=test`).

## Message body (JSON, UTF-8), identical to the backend's `NotificationJobData`
```json
{
  "outboxId": "uuid of the outbox row",
  "eventType": "application.step_changed",
  "payload": {
    "applicationId": "uuid", "vacancyId": "uuid",
    "previousStatus": "applied", "status": "interview",
    "candidateEmail": "ana@candidates.example.com", "candidateName": "Ana Ribeiro",
    "vacancyTitle": "Senior Backend Engineer"
  },
  "traceparent": "00-<trace>-<span>-01 or null"
}
```
Unknown `eventType` values are acknowledged and ignored (logged), never retried forever.

## Delivery semantics
- At least once. The consumer is idempotent per `(outboxId, consumer)`; consumer name for the Elixir service is `candidate-email`, and it keeps its own `processed_events` table in its own database (`seleto_notifications`). It never reads or writes the backend's tables.
- Marker insert and send share one DB transaction: a failed send rolls back the marker and leaves the SQS message un-acked so it is redelivered.

## Email
- From: config `FROM_EMAIL`. To: `payload.candidateEmail`.
- Subject: `Your application for {vacancyTitle} was updated`
- Text: `Hi {candidateName}, your application for {vacancyTitle} moved from "{previousStatus}" to "{status}".`
- HTML: `<p>Hi {candidateName}, your application for {vacancyTitle} moved from "{previousStatus}" to "{status}".</p>` where each interpolated value AND the literal quotes are HTML-escaped by replacing each of `& < > " '` with `&#<charcode>;` (so `"` becomes `&#34;`). This is what the Nest processor does today: it escapes the whole sentence.
- Headers: `X-Seleto-Outbox-Id: {outboxId}` and `X-Seleto-Sender: elixir`.

## Ownership (M10)
`NOTIFICATIONS_OWNER` is removed. The backend outbox relay sends every row to SQS only, and this service is the only sender of candidate emails (header `X-Seleto-Sender: elixir`).

## Trace propagation across SQS (M10)
- The body keeps `traceparent` (W3C, `00-<32 hex>-<16 hex>-<2 hex>` or null): the context of the relay's PRODUCER span `outbox.relay publish`.
- This service exports OTLP/HTTP traces when `OTEL_EXPORTER_OTLP_ENDPOINT` is set (for example `http://jaeger:4318`), with `OTEL_SERVICE_NAME` defaulting to `seleto-notifications`. When unset, tracing is a no-op and nothing connects.
- For each message it starts a CONSUMER span `sqs process candidate-notification`, parented on the `traceparent` context (a new root when null or invalid), with attributes `messaging.system=aws_sqs`, `messaging.destination.name=seleto-candidate-notifications`, `outbox.id=<outboxId>`. The SMTP send is a CLIENT child span `smtp send`.
