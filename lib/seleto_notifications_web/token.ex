defmodule SeletoNotificationsWeb.Token do
  @moduledoc """
  Verifies the HS256 JWTs issued by the backend. The signer is pinned to HS256, so tokens
  declaring any other algorithm (including `none`) fail verification. An expiry claim is
  required.
  """

  @spec verify(term()) :: {:ok, map()} | :error
  def verify(token) when is_binary(token) do
    with secret when is_binary(secret) and secret != "" <-
           Application.get_env(:seleto_notifications, :jwt_secret),
         signer = Joken.Signer.create("HS256", secret),
         {:ok, %{"exp" => exp} = claims} when is_number(exp) <- Joken.verify(token, signer),
         true <- exp > System.os_time(:second) do
      {:ok, claims}
    else
      _ -> :error
    end
  end

  def verify(_token), do: :error
end
