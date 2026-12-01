defmodule SeletoNotifications.Notifications.EmailTest do
  use ExUnit.Case, async: true

  alias SeletoNotifications.Notifications.Email

  @outbox_id "5b0c6f6e-6b4e-4d52-9d2c-0a8e2f6f1a11"

  defp payload(overrides \\ %{}) do
    Map.merge(
      %{
        "applicationId" => "0b1b3a7e-0a39-4b83-b0a6-5b4a1ad1c001",
        "vacancyId" => "9a4c3a0e-39c6-4a7d-8d70-7c1f3d6a2002",
        "previousStatus" => "applied",
        "status" => "interview",
        "candidateEmail" => "ana@candidates.example.com",
        "candidateName" => "Ana Ribeiro",
        "vacancyTitle" => "Senior Backend Engineer"
      },
      overrides
    )
  end

  test "builds the contract example" do
    email = Email.build(@outbox_id, payload(), "noreply@seleto.example")

    assert email.subject == "Your application for Senior Backend Engineer was updated"
    assert email.from == {"", "noreply@seleto.example"}
    assert email.to == [{"", "ana@candidates.example.com"}]

    assert email.text_body ==
             ~s(Hi Ana Ribeiro, your application for Senior Backend Engineer moved from "applied" to "interview".)

    assert email.html_body ==
             "<p>Hi Ana Ribeiro, your application for Senior Backend Engineer moved from &#34;applied&#34; to &#34;interview&#34;.</p>"

    assert email.headers == %{
             "X-Seleto-Outbox-Id" => @outbox_id,
             "X-Seleto-Sender" => "elixir"
           }
  end

  test "escapes & < > \" ' in every interpolated value of the html body only" do
    email =
      Email.build(
        @outbox_id,
        payload(%{
          "candidateName" => ~s(Ana <b>"O'Neil"</b> & Co),
          "vacancyTitle" => ~s(R&D <Lead> "Core" 'Platform')
        }),
        "noreply@seleto.example"
      )

    assert email.html_body ==
             "<p>Hi Ana &#60;b&#62;&#34;O&#39;Neil&#34;&#60;/b&#62; &#38; Co, your application for " <>
               "R&#38;D &#60;Lead&#62; &#34;Core&#34; &#39;Platform&#39; moved from &#34;applied&#34; to &#34;interview&#34;.</p>"

    assert email.subject ==
             ~s(Your application for R&D <Lead> "Core" 'Platform' was updated)

    assert email.text_body ==
             ~s(Hi Ana <b>"O'Neil"</b> & Co, your application for R&D <Lead> "Core" 'Platform' moved from "applied" to "interview".)
  end
end
