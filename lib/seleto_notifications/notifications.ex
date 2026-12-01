defmodule SeletoNotifications.Notifications do
  @moduledoc """
  Handles one SQS message body: decodes it, and for a known event type emails the
  candidate at most once per outbox id.
  """

  require Logger
  require OpenTelemetry.Tracer, as: Tracer

  alias SeletoNotifications.{Mailer, ProcessedEvent, Repo}
  alias SeletoNotifications.Notifications.Email

  @consumer "candidate-email"
  @consumer_span "sqs process candidate-notification"
  @event_type "application.step_changed"
  @status_event "application_status_changed"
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
        traced(outbox_id, traceparent, fn -> deliver_once(outbox_id, payload) end)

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

  # The span's parent is the producer span carried in the message body. A missing or
  # invalid traceparent leaves the extracted context without a span, so the span is a root.
  defp traced(outbox_id, traceparent, fun) do
    token = traceparent |> parent_context() |> OpenTelemetry.Ctx.attach()

    try do
      Tracer.with_span @consumer_span,
                       %{
                         kind: :consumer,
                         attributes: %{
                           "messaging.system": "aws_sqs",
                           "messaging.destination.name": "seleto-candidate-notifications",
                           "outbox.id": outbox_id
                         }
                       } do
        fun.()
      end
    after
      OpenTelemetry.Ctx.detach(token)
    end
  end

  defp parent_context(traceparent) when is_binary(traceparent) do
    :otel_propagator_text_map.extract_to(OpenTelemetry.Ctx.new(), [{"traceparent", traceparent}])
  end

  defp parent_context(_), do: OpenTelemetry.Ctx.new()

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
        broadcast_status_change(outbox_id, payload)
        :ok

      {:error, reason} ->
        Logger.warning("sending outbox #{outbox_id} failed: #{inspect(reason)}")
        {:error, reason}
    end
  end

  # Runs after the transaction committed. Rows without a company or person (older outbox
  # rows) are not broadcast, and a broadcast failure never fails the message.
  defp broadcast_status_change(outbox_id, %{"companyId" => company_id} = payload) do
    with {:ok, company_id} <- Ecto.UUID.cast(company_id),
         {:ok, person_id} <- Ecto.UUID.cast(payload["personId"]) do
      SeletoNotificationsWeb.Endpoint.broadcast("company:#{company_id}", @status_event, %{
        applicationId: payload["applicationId"],
        vacancyId: payload["vacancyId"],
        personId: person_id,
        previousStatus: payload["previousStatus"],
        status: payload["status"],
        outboxId: outbox_id
      })
    end

    :ok
  catch
    kind, reason ->
      Logger.warning("broadcasting outbox #{outbox_id} failed: #{inspect({kind, reason})}")
      :ok
  end

  defp broadcast_status_change(_outbox_id, _payload), do: :ok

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
