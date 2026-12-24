defmodule SeletoNotifications.PipelineTest do
  use SeletoNotifications.DataCase

  import SeletoNotifications.MessageHelper
  import Swoosh.TestAssertions

  @moduletag :capture_log

  alias SeletoNotifications.{FailingAdapter, Pipeline, ProcessedEvent}

    setup :share_mailbox

  setup do
    start_supervised!({Pipeline, name: PipelineUnderTest, producer: {Broadway.DummyProducer, []}})
    :ok
  end

  defp event(event_type), do: message(%{"eventType" => event_type})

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
