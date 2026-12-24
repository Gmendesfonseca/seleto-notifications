defmodule SeletoNotifications.MessageHelper do
  @moduledoc "SQS message bodies and mailbox setup shared by the handler tests."

  @outbox_id "5b0c6f6e-6b4e-4d52-9d2c-0a8e2f6f1a11"

  def outbox_id, do: @outbox_id

  @doc "A `step_changed` body. Older outbox rows carry no `companyId` or `personId`."
  def message(overrides \\ %{}, payload_overrides \\ %{}) do
    payload = %{
      "applicationId" => "a1111111-1111-4111-8111-111111111111",
      "vacancyId" => "b2222222-2222-4222-8222-222222222222",
      "previousStatus" => "applied",
      "status" => "interview",
      "candidateEmail" => "ana@candidates.example.com",
      "candidateName" => "Ana Ribeiro",
      "vacancyTitle" => "Senior Backend Engineer"
    }

    %{
      "outboxId" => @outbox_id,
      "eventType" => "application.step_changed",
      "payload" => Map.merge(payload, payload_overrides),
      "traceparent" => nil
    }
    |> Map.merge(overrides)
    |> Jason.encode!()
  end

  @doc "Delivers emails sent from other processes to the test process mailbox."
  def share_mailbox(_context) do
    Application.put_env(:swoosh, :shared_test_process, self())
    ExUnit.Callbacks.on_exit(fn -> Application.delete_env(:swoosh, :shared_test_process) end)
  end
end
