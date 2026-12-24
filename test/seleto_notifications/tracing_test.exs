defmodule SeletoNotifications.TracingTest do
  use SeletoNotifications.DataCase

  @moduletag :capture_log

  require Record

  Record.defrecordp(
    :span,
    Record.extract(:span, from_lib: "opentelemetry/include/otel_span.hrl")
  )

  alias SeletoNotifications.Notifications

  @outbox_id "5b0c6f6e-6b4e-4d52-9d2c-0a8e2f6f1a11"
  @trace_id "4bf92f3577b34da6a3ce929d0e0e4736"
  @parent_span_id "00f067aa0ba902b7"
  @consumer_name "sqs process candidate-notification"

  setup do
    :otel_simple_processor.set_exporter(:otel_exporter_pid, self())
    :ok
  end

  defp body(traceparent) do
    Jason.encode!(%{
      "outboxId" => @outbox_id,
      "eventType" => "application.step_changed",
      "payload" => %{
        "previousStatus" => "applied",
        "status" => "interview",
        "candidateEmail" => "ana@candidates.example.com",
        "candidateName" => "Ana Ribeiro",
        "vacancyTitle" => "Senior Backend Engineer"
      },
      "traceparent" => traceparent
    })
  end

  defp collect_spans(acc \\ []) do
    receive do
      {:span, record} -> collect_spans([record | acc])
    after
      100 -> Enum.reverse(acc)
    end
  end

  defp named(spans, name), do: Enum.find(spans, &(span(&1, :name) == name))

  defp attrs(record), do: record |> span(:attributes) |> :otel_attributes.map()

  defp hex(int, width),
    do: int |> Integer.to_string(16) |> String.downcase() |> String.pad_leading(width, "0")

  test "continues the trace from the message traceparent" do
    assert :ok = Notifications.handle_message(body("00-#{@trace_id}-#{@parent_span_id}-01"))

    spans = collect_spans()
    consumer = named(spans, @consumer_name)
    smtp = named(spans, "smtp send")

    assert hex(span(consumer, :trace_id), 32) == @trace_id
    assert hex(span(consumer, :parent_span_id), 16) == @parent_span_id
    assert span(consumer, :kind) == :consumer

    assert attrs(consumer) == %{
             "messaging.system": "aws_sqs",
             "messaging.destination.name": "seleto-candidate-notifications",
             "outbox.id": @outbox_id
           }

    assert span(smtp, :kind) == :client
    assert span(smtp, :trace_id) == span(consumer, :trace_id)
    assert span(smtp, :parent_span_id) == span(consumer, :span_id)
  end

  test "names the span destination after the configured queue" do
    Application.put_env(:seleto_notifications, :sqs,
      queue_url: "http://localhost:4566/000000000000/staging-notifications"
    )

    on_exit(fn -> Application.delete_env(:seleto_notifications, :sqs) end)

    assert :ok = Notifications.handle_message(body(nil))

    consumer = collect_spans() |> named(@consumer_name)

    assert attrs(consumer)[:"messaging.destination.name"] == "staging-notifications"
  end

  for {label, traceparent} <- [{"null", nil}, {"invalid", "not-a-traceparent"}] do
    test "starts a root span when the traceparent is #{label}" do
      assert :ok = Notifications.handle_message(body(unquote(traceparent)))

      consumer = collect_spans() |> named(@consumer_name)

      assert span(consumer, :parent_span_id) == :undefined
      assert hex(span(consumer, :trace_id), 32) != @trace_id
      assert attrs(consumer)[:"outbox.id"] == @outbox_id
    end
  end
end
