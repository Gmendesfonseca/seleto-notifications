defmodule SeletoNotifications.NotificationsTest do
  use SeletoNotifications.DataCase

  @moduletag :capture_log

  import SeletoNotifications.MessageHelper
  import Swoosh.TestAssertions

  alias SeletoNotifications.{FailingAdapter, Notifications, ProcessedEvent}

  @outbox_id outbox_id()

  defp markers, do: Repo.all(ProcessedEvent)

  defp use_mailer(adapter) do
    original = Application.fetch_env!(:seleto_notifications, SeletoNotifications.Mailer)
    Application.put_env(:seleto_notifications, SeletoNotifications.Mailer, adapter: adapter)

    on_exit(fn ->
      Application.put_env(:seleto_notifications, SeletoNotifications.Mailer, original)
    end)
  end

  test "sends the email and records one marker" do
    assert :ok = Notifications.handle_message(message())

    assert_email_sent(
      subject: "Your application for Senior Backend Engineer was updated",
      to: "ana@candidates.example.com",
      from: "noreply@seleto.example"
    )

    assert [%ProcessedEvent{outbox_id: @outbox_id, consumer: "candidate-email"}] = markers()
  end

  test "delivering the same message twice sends one email and keeps one marker" do
    assert :ok = Notifications.handle_message(message())
    assert :ok = Notifications.handle_message(message())

    assert_email_sent()
    refute_email_sent()
    assert [_one] = markers()
  end

  test "a send failure rolls the marker back and reports an error" do
    use_mailer(FailingAdapter)

    assert {:error, :smtp_unavailable} = Notifications.handle_message(message())
    assert markers() == []
  end

  test "a redelivery after a send failure sends the email" do
    use_mailer(FailingAdapter)
    assert {:error, _} = Notifications.handle_message(message())

    use_mailer(Swoosh.Adapters.Test)

    assert :ok = Notifications.handle_message(message())
    assert_email_sent()
    assert [_one] = markers()
  end

  test "an unknown event type is ignored without email or marker" do
    assert :ignored = Notifications.handle_message(message(%{"eventType" => "vacancy.archived"}))

    refute_email_sent()
    assert markers() == []
  end

  test "a body that is not valid JSON is ignored" do
    assert :ignored = Notifications.handle_message("not json")

    refute_email_sent()
    assert markers() == []
  end

  test "a payload missing required fields is ignored" do
    assert :ignored =
             Notifications.handle_message(message(%{"payload" => %{"status" => "interview"}}))

    refute_email_sent()
    assert markers() == []
  end
end
