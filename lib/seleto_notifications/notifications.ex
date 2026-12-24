defmodule SeletoNotifications.Notifications do
  @moduledoc """
  Handles one SQS message body: decodes it, and for a known event type emails the
  candidate at most once per outbox id.
  """

  require Logger
  require OpenTelemetry.Tracer, as: Tracer

  alias SeletoNotifications.{Mailer, ProcessedEvent, Repo}
  alias SeletoNotifications.Notifications.{Email, StatusBroadcast, Tracing}

  @consumer "candidate-email"
  @event_type "application.step_changed"
  @required_payload ~w(candidateEmail candidateName vacancyTitle previousStatus status)

  @doc """
  Returns `:ok` when the email was sent or was already sent, `:ignored` when the
  message must be acknowledged without effect, and `{:error, reason}` when the
  message must be redelivered.
  """
  @spec handle_message(binary()) :: :ok | :ignored | {:error, term()}
  def handle_message(body) do
    case decode(body) do
      {:ok, outbox_id, payload, traceparent} ->
        Tracing.with_consumer_span(outbox_id, traceparent, fn ->
          deliver_once(outbox_id, payload)
        end)

      :ignore ->
        :ignored
    end
  end

  defp decode(body) do
    with {:ok, %{"eventType" => event_type, "outboxId" => outbox_id} = event} <-
           Jason.decode(body),
         {:event_type, @event_type} <- {:event_type, event_type},
         {:ok, uuid} <- Ecto.UUID.cast(outbox_id),
         %{} = payload <- event["payload"],
         true <- Enum.all?(@required_payload, &is_binary(payload[&1])) do
      {:ok, uuid, payload, event["traceparent"]}
    else
      {:event_type, other} ->
        Logger.info("ignoring unknown event type #{inspect(other)}")
        :ignore

      _invalid ->
        Logger.error("ignoring malformed notification message")
        :ignore
    end
  end

  defp deliver_once(outbox_id, payload) do
    result =
      Repo.transaction(fn ->
        {inserted, _} =
          Repo.insert_all(
            ProcessedEvent,
            [
              %{outbox_id: outbox_id, consumer: @consumer, inserted_at: DateTime.utc_now(:second)}
            ],
            on_conflict: :nothing,
            conflict_target: [:outbox_id, :consumer]
          )

        if inserted == 1, do: send_email(outbox_id, payload), else: :duplicate
      end)

    case result do
      {:ok, :duplicate} ->
        Logger.info("outbox #{outbox_id} already processed")
        :ok

      {:ok, :sent} ->
        StatusBroadcast.publish(outbox_id, payload)
        :ok

      {:error, reason} ->
        Logger.warning("sending outbox #{outbox_id} failed: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp send_email(outbox_id, payload) do
    from_email = Application.fetch_env!(:seleto_notifications, :from_email)

    result =
      Tracer.with_span "smtp send", %{kind: :client} do
        Mailer.deliver(Email.build(outbox_id, payload, from_email))
      end

    case result do
      {:ok, _} -> :sent
      {:error, reason} -> Repo.rollback(reason)
    end
  end
end
