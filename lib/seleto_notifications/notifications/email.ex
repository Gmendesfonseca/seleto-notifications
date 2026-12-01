defmodule SeletoNotifications.Notifications.Email do
  @moduledoc """
  Builds the candidate notification email. Pure: no I/O, no configuration reads.

  The output must match the other sender of this email byte for byte, so the
  HTML body escapes the whole sentence (values and literal quotes) the same way.
  """

  import Swoosh.Email

  @sender "elixir"

  @spec build(String.t(), map(), String.t()) :: Swoosh.Email.t()
  def build(outbox_id, payload, from_email) do
    %{
      "candidateName" => name,
      "vacancyTitle" => title,
      "previousStatus" => previous,
      "status" => status,
      "candidateEmail" => to
    } = payload

    text =
      ~s(Hi #{name}, your application for #{title} moved from "#{previous}" to "#{status}".)

    new()
    |> from(from_email)
    |> to(to)
    |> subject("Your application for #{title} was updated")
    |> text_body(text)
    |> html_body("<p>#{escape_html(text)}</p>")
    |> header("X-Seleto-Outbox-Id", outbox_id)
    |> header("X-Seleto-Sender", @sender)
  end

  defp escape_html(text) do
    String.replace(text, ~r/[&<>"']/, fn <<char>> -> "&##{char};" end)
  end
end
