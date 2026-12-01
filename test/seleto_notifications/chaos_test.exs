defmodule SeletoNotifications.ChaosTest do
  @moduledoc """
  Supervision and redelivery under process kills.

  SQS redelivery is simulated: `Broadway.DummyProducer` never redelivers, so a test that
  kills a processor mid-message sends the same body again with `Broadway.test_message/2`,
  which is what SQS does once the visibility timeout expires on an un-acked message.
  """

  use ExUnit.Case, async: false

  import Phoenix.ChannelTest, only: [connect: 2, subscribe_and_join: 3]
  import Swoosh.TestAssertions

  @moduletag :capture_log
  @moduletag :chaos

  alias SeletoNotifications.{Repo, Pipeline, ProcessedEvent, SlowAdapter}
  alias SeletoNotificationsWeb.{Endpoint, UserSocket}

  @endpoint SeletoNotificationsWeb.Endpoint
  @name ChaosPipeline
  @outbox_id "5b0c6f6e-6b4e-4d52-9d2c-0a8e2f6f1a11"
  @company "7d0b8f0e-3c1a-4a55-9a9e-3f1d5d2f0a01"

  # A process killed mid-transaction takes its connection down with it, which the SQL
  # sandbox cannot model, so these tests use the real pool and clean the table themselves.
  setup do
    Ecto.Adapters.SQL.Sandbox.mode(Repo, :auto)
    Repo.delete_all(ProcessedEvent)

    on_exit(fn ->
      Repo.delete_all(ProcessedEvent)
      Ecto.Adapters.SQL.Sandbox.mode(Repo, :manual)
    end)

    Application.put_env(:swoosh, :shared_test_process, self())
    on_exit(fn -> Application.delete_env(:swoosh, :shared_test_process) end)

    start_supervised!({Pipeline, name: @name, producer: {Broadway.DummyProducer, []}})
    :ok
  end

  defp body(outbox_id \\ @outbox_id) do
    Jason.encode!(%{
      "outboxId" => outbox_id,
      "eventType" => "application.step_changed",
      "payload" => %{
        "applicationId" => "a1111111-1111-4111-8111-111111111111",
        "vacancyId" => "b2222222-2222-4222-8222-222222222222",
        "personId" => "c3333333-3333-4333-8333-333333333333",
        "companyId" => @company,
        "previousStatus" => "applied",
        "status" => "interview",
        "candidateEmail" => "ana@candidates.example.com",
        "candidateName" => "Ana Ribeiro",
        "vacancyTitle" => "Senior Backend Engineer"
      }
    })
  end

  defp processor_name(index), do: :"#{@name}.Broadway.Processor_default_#{index}"
  defp producer_name, do: hd(Broadway.producer_names(@name))

  defp kill_and_await_restart(name) do
    old = Process.whereis(name)
    ref = Process.monitor(old)
    Process.exit(old, :kill)
    assert_receive {:DOWN, ^ref, :process, ^old, :killed}

    wait_until(fn ->
      new = Process.whereis(name)
      is_pid(new) and new != old
    end)
  end

  defp wait_until(fun, attempts \\ 100) do
    cond do
      fun.() -> :ok
      attempts == 0 -> flunk("condition not met in time")
      true -> Process.sleep(20) && wait_until(fun, attempts - 1)
    end
  end

  defp process_one(outbox_id) do
    ref = Broadway.test_message(@name, body(outbox_id))
    assert_receive {:ack, ^ref, [_success], []}, 2_000
  end

  test "a killed producer is restarted and the pipeline keeps processing" do
    kill_and_await_restart(producer_name())

    process_one(@outbox_id)
    assert_email_sent()
  end

  test "a killed processor is restarted and the pipeline keeps processing" do
    for index <- 0..3, do: kill_and_await_restart(processor_name(index))

    process_one(@outbox_id)
    assert_email_sent()
  end

  test "a processor killed mid-send is redelivered and the email goes out exactly once" do
    original = Application.fetch_env!(:seleto_notifications, SeletoNotifications.Mailer)

    Application.put_env(:seleto_notifications, SeletoNotifications.Mailer,
      adapter: SlowAdapter,
      slow: {self(), :atomics.new(1, [])}
    )

    on_exit(fn ->
      Application.put_env(:seleto_notifications, SeletoNotifications.Mailer, original)
    end)

    Endpoint.subscribe("company:#{@company}")
    _lost_ack = Broadway.test_message(@name, body())
    assert_receive {:sending, processor}, 2_000

    ref = Process.monitor(processor)
    Process.exit(processor, :kill)
    assert_receive {:DOWN, ^ref, :process, ^processor, :killed}

    assert Repo.all(ProcessedEvent) == []
    refute_email_sent()
    refute_receive %Phoenix.Socket.Broadcast{}, 100

    process_one(@outbox_id)

    assert_email_sent()
    refute_email_sent()
    assert [_one] = Repo.all(ProcessedEvent)
    assert_receive %Phoenix.Socket.Broadcast{event: "application_status_changed"}
    refute_receive %Phoenix.Socket.Broadcast{}, 100

    # The duplicate that SQS may still deliver is a no-op.
    process_one(@outbox_id)
    refute_email_sent()
    refute_receive %Phoenix.Socket.Broadcast{}, 100
  end

  test "after the PubSub process is killed a new subscriber still receives broadcasts" do
    for partition <- 0..(System.schedulers_online() - 1),
        Process.whereis(:"Elixir.SeletoNotifications.PubSub.PIDPartition#{partition}") do
      kill_and_await_restart(:"Elixir.SeletoNotifications.PubSub.PIDPartition#{partition}")
    end

    Endpoint.subscribe("company:#{@company}")
    process_one(@outbox_id)

    assert_receive %Phoenix.Socket.Broadcast{event: "application_status_changed"}, 2_000
  end

  test "after a channel process is killed a new join still receives broadcasts" do
    token = SeletoNotificationsWeb.TokenHelper.company_token(@company)
    {:ok, socket} = connect(UserSocket, %{"token" => token})
    {:ok, _reply, first} = subscribe_and_join(socket, "company:#{@company}", %{})

    Process.unlink(first.channel_pid)
    ref = Process.monitor(first.channel_pid)
    Process.exit(first.channel_pid, :kill)
    assert_receive {:DOWN, ^ref, :process, _, :killed}

    {:ok, _reply, _second} = subscribe_and_join(socket, "company:#{@company}", %{})
    process_one(@outbox_id)

    assert_receive %Phoenix.Socket.Message{event: "application_status_changed"}, 2_000
  end
end
