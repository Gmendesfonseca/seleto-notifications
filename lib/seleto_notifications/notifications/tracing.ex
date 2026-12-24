defmodule SeletoNotifications.Notifications.Tracing do
  @moduledoc false

  require OpenTelemetry.Tracer, as: Tracer

  @consumer_span "sqs process candidate-notification"
  @default_queue "seleto-candidate-notifications"

  # The span's parent is the producer span carried in the message body. A missing or
  # invalid traceparent leaves the extracted context without a span, so the span is a root.
  def with_consumer_span(outbox_id, traceparent, fun) do
    token = traceparent |> parent_context() |> OpenTelemetry.Ctx.attach()

    try do
      Tracer.with_span @consumer_span,
                       %{
                         kind: :consumer,
                         attributes: %{
                           "messaging.system": "aws_sqs",
                           "messaging.destination.name": queue_name(),
                           "outbox.id": outbox_id
                         }
                       } do
        fun.()
      end
    after
      OpenTelemetry.Ctx.detach(token)
    end
  end

  defp queue_name do
    case Application.get_env(:seleto_notifications, :sqs) do
      nil -> @default_queue
      sqs -> sqs |> Keyword.fetch!(:queue_url) |> String.split("/", trim: true) |> List.last()
    end
  end

  defp parent_context(traceparent) when is_binary(traceparent) do
    :otel_propagator_text_map.extract_to(OpenTelemetry.Ctx.new(), [{"traceparent", traceparent}])
  end

  defp parent_context(_), do: OpenTelemetry.Ctx.new()
end
