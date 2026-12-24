defmodule SeletoNotifications.BroadcastTest do
  use SeletoNotifications.DataCase

  import SeletoNotifications.MessageHelper
  import Swoosh.TestAssertions

  @moduletag :capture_log

  alias SeletoNotifications.{Notifications, ProcessedEvent}

  @outbox_id outbox_id()
  @company "7d0b8f0e-3c1a-4a55-9a9e-3f1d5d2f0a01"

  setup :share_mailbox

  defp with_company do
    message(%{}, %{"companyId" => @company, "personId" => "c3333333-3333-4333-8333-333333333333"})
  end

  test "broadcasts the exact event to the company topic after the first processing" do
    SeletoNotificationsWeb.Endpoint.subscribe("company:#{@company}")

    assert :ok = Notifications.handle_message(with_company())

    assert_receive %Phoenix.Socket.Broadcast{
      topic: "company:" <> @company,
      event: "application_status_changed",
      payload: payload
    }

    assert payload == %{
             applicationId: "a1111111-1111-4111-8111-111111111111",
             vacancyId: "b2222222-2222-4222-8222-222222222222",
             personId: "c3333333-3333-4333-8333-333333333333",
             previousStatus: "applied",
             status: "interview",
             outboxId: @outbox_id
           }

    assert_email_sent()
  end

  test "a duplicate delivery broadcasts nothing" do
    assert :ok = Notifications.handle_message(with_company())
    SeletoNotificationsWeb.Endpoint.subscribe("company:#{@company}")

    assert :ok = Notifications.handle_message(with_company())

    refute_receive %Phoenix.Socket.Broadcast{}, 100
    assert [_one] = Repo.all(ProcessedEvent)
  end

  test "a payload without companyId still emails and broadcasts nothing" do
    SeletoNotificationsWeb.Endpoint.subscribe("company:#{@company}")

    assert :ok = Notifications.handle_message(message())

    assert_email_sent()
    refute_receive %Phoenix.Socket.Broadcast{}, 100
  end

  for {label, value} <- [empty: "", null: nil] do
    test "a #{label} companyId still emails and broadcasts nothing" do
      SeletoNotificationsWeb.Endpoint.subscribe("company:")

      body =
        message(%{}, %{
          "companyId" => unquote(value),
          "personId" => "c3333333-3333-4333-8333-333333333333"
        })

      assert :ok = Notifications.handle_message(body)

      assert_email_sent()
      refute_receive %Phoenix.Socket.Broadcast{}, 100
    end
  end

  test "a failing send broadcasts nothing" do
    original = Application.fetch_env!(:seleto_notifications, SeletoNotifications.Mailer)

    Application.put_env(:seleto_notifications, SeletoNotifications.Mailer,
      adapter: SeletoNotifications.FailingAdapter
    )

    on_exit(fn ->
      Application.put_env(:seleto_notifications, SeletoNotifications.Mailer, original)
    end)

    SeletoNotificationsWeb.Endpoint.subscribe("company:#{@company}")

    assert {:error, _} = Notifications.handle_message(with_company())
    refute_receive %Phoenix.Socket.Broadcast{}, 100
  end

  test "a broadcast failure does not fail the message" do
    :ok = Supervisor.terminate_child(SeletoNotifications.Supervisor, Phoenix.PubSub.Supervisor)

    on_exit(fn ->
      Supervisor.restart_child(SeletoNotifications.Supervisor, Phoenix.PubSub.Supervisor)
    end)

    assert :ok = Notifications.handle_message(with_company())
    assert_email_sent()
    assert [_one] = Repo.all(ProcessedEvent)
  end
end
