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

## Email (both senders must produce exactly this)
- From: config `FROM_EMAIL`. To: `payload.candidateEmail`.
- Subject: `Your application for {vacancyTitle} was updated`
- Text: `Hi {candidateName}, your application for {vacancyTitle} moved from "{previousStatus}" to "{status}".`
- HTML: `<p>Hi {candidateName}, your application for {vacancyTitle} moved from "{previousStatus}" to "{status}".</p>` where each interpolated value AND the literal quotes are HTML-escaped by replacing each of `& < > " '` with `&#<charcode>;` (so `"` becomes `&#34;`). This is what the Nest processor does today: it escapes the whole sentence.
- Headers: `X-Seleto-Outbox-Id: {outboxId}` and `X-Seleto-Sender: nest` or `elixir`.

## Ownership flag (backend)
`NOTIFICATIONS_OWNER` = `nest` (default) | `both` | `elixir`.
- `nest`: relay enqueues to BullMQ only (today's behaviour).
- `both`: relay enqueues to BullMQ and sends to SQS; both senders email (migration/parity window only).
- `elixir`: relay sends to SQS only.
The outbox row is marked published only after every target for the current mode accepted the message.

## Parity check (demo)
With `NOTIFICATIONS_OWNER=both`, Mailpit holds two messages for the seeded outbox id, one per `X-Seleto-Sender`, with identical Subject, To, text and HTML bodies.
