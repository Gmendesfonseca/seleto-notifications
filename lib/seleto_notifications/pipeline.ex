defmodule SeletoNotifications.Pipeline do
  @moduledoc """
  Broadway pipeline over the candidate notification queue.

  Successful and ignored messages are acknowledged. A failed message is left
  un-acked, so SQS redelivers it after the visibility timeout.
  """

  use Broadway

  alias Broadway.Message
  alias SeletoNotifications.Notifications

  def start_link(opts) do
    Broadway.start_link(__MODULE__,
      name: Keyword.get(opts, :name, __MODULE__),
      producer: [module: Keyword.fetch!(opts, :producer), concurrency: 1],
      processors: [default: [concurrency: 4]]
    )
  end

  @impl true
  def handle_message(_processor, %Message{data: body} = message, _context) do
    case Notifications.handle_message(body) do
      {:error, reason} -> Message.failed(message, reason)
      _ok_or_ignored -> message
    end
  end
end
