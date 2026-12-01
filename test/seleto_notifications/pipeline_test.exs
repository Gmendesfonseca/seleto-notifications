defmodule SeletoNotifications.PipelineTest do
  use SeletoNotifications.DataCase

  import Swoosh.TestAssertions

  @moduletag :capture_log

  alias SeletoNotifications.{FailingAdapter, Pipeline, ProcessedEvent}

  @outbox_id "5b0c6f6e-6b4e-4d52-9d2c-0a8e2f6f1a11"

  setup do
    Application.put_env(:swoosh, :shared_test_process, self())
    on_exit(fn -> Application.delete_env(:swoosh, :shared_test_process) end)

    start_supervised!({Pipeline, name: PipelineUnderTest, producer: {Broadway.DummyProducer, []}})
    :ok
  end

  defp event(event_type) do
    Jason.encode!(%{
      "outboxId" => @outbox_id,
      "eventType" => event_type,
      "payload" => %{
        "previousStatus" => "applied",
        "status" => "interview",
        "candidateEmail" => "ana@candidates.example.com",
        "candidateName" => "Ana Ribeiro",
        "vacancyTitle" => "Senior Backend Engineer"
      }
    })
  end

  test "acknowledges a processed message" do
    ref = Broadway.test_message(PipelineUnderTest, event("application.step_changed"))

    assert_receive {:ack, ^ref, [_success], []}
    assert_email_sent()
    assert [%ProcessedEvent{}] = Repo.all(ProcessedEvent)
  end

  test "acknowledges an unknown event type" do
    ref = Broadway.test_message(PipelineUnderTest, event("vacancy.archived"))

    assert_receive {:ack, ^ref, [_success], []}
    refute_email_sent()
  end

  test "fails the message, so SQS redelivers it, when the send fails" do
    original = Application.fetch_env!(:seleto_notifications, SeletoNotifications.Mailer)

    Application.put_env(:seleto_notifications, SeletoNotifications.Mailer,
      adapter: FailingAdapter
    )

    on_exit(fn ->
      Application.put_env(:seleto_notifications, SeletoNotifications.Mailer, original)
    end)

    ref = Broadway.test_message(PipelineUnderTest, event("application.step_changed"))

    assert_receive {:ack, ^ref, [], [_failed]}
    assert Repo.all(ProcessedEvent) == []
  end
end
