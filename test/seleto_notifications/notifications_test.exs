defmodule SeletoNotifications.NotificationsTest do
  use SeletoNotifications.DataCase

  @moduletag :capture_log

  import Swoosh.TestAssertions

  alias SeletoNotifications.{FailingAdapter, Notifications, ProcessedEvent}

  @outbox_id "5b0c6f6e-6b4e-4d52-9d2c-0a8e2f6f1a11"

  defp body(overrides \\ %{}) do
    Map.merge(
      %{
        "outboxId" => @outbox_id,
        "eventType" => "application.step_changed",
        "payload" => %{
          "applicationId" => "0b1b3a7e-0a39-4b83-b0a6-5b4a1ad1c001",
          "vacancyId" => "9a4c3a0e-39c6-4a7d-8d70-7c1f3d6a2002",
          "previousStatus" => "applied",
          "status" => "interview",
          "candidateEmail" => "ana@candidates.example.com",
          "candidateName" => "Ana Ribeiro",
          "vacancyTitle" => "Senior Backend Engineer"
        },
        "traceparent" => nil
      },
      overrides
    )
    |> Jason.encode!()
  end

  defp markers, do: Repo.all(ProcessedEvent)

  defp use_mailer(adapter) do
    original = Application.fetch_env!(:seleto_notifications, SeletoNotifications.Mailer)
    Application.put_env(:seleto_notifications, SeletoNotifications.Mailer, adapter: adapter)

    on_exit(fn ->
      Application.put_env(:seleto_notifications, SeletoNotifications.Mailer, original)
    end)
  end

  test "sends the email and records one marker" do
    assert :ok = Notifications.handle_message(body())

    assert_email_sent(
      subject: "Your application for Senior Backend Engineer was updated",
      to: "ana@candidates.example.com",
      from: "noreply@seleto.example"
    )

    assert [%ProcessedEvent{outbox_id: @outbox_id, consumer: "candidate-email"}] = markers()
  end

  test "delivering the same message twice sends one email and keeps one marker" do
    assert :ok = Notifications.handle_message(body())
    assert :ok = Notifications.handle_message(body())

    assert_email_sent()
    refute_email_sent()
    assert [_one] = markers()
  end

  test "a send failure rolls the marker back and reports an error" do
    use_mailer(FailingAdapter)

    assert {:error, :smtp_unavailable} = Notifications.handle_message(body())
    assert markers() == []
  end

  test "a redelivery after a send failure sends the email" do
    use_mailer(FailingAdapter)
    assert {:error, _} = Notifications.handle_message(body())

    use_mailer(Swoosh.Adapters.Test)

    assert :ok = Notifications.handle_message(body())
    assert_email_sent()
    assert [_one] = markers()
  end

  test "an unknown event type is ignored without email or marker" do
    assert :ignored = Notifications.handle_message(body(%{"eventType" => "vacancy.archived"}))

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
             Notifications.handle_message(body(%{"payload" => %{"status" => "interview"}}))

    refute_email_sent()
    assert markers() == []
  end
end
