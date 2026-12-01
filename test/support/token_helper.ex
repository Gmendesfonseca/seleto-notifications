defmodule SeletoNotificationsWeb.TokenHelper do
  @moduledoc "Builds JWTs for socket tests."

  @secret "test-jwt-secret-test-jwt-secret-0000"

  def secret, do: @secret

  def sign(claims, secret \\ @secret) do
    signer = Joken.Signer.create("HS256", secret)
    {:ok, token, _claims} = Joken.encode_and_sign(claims, signer)
    token
  end

  def company_token(company_id, extra \\ %{}) do
    sign(Map.merge(%{"companyId" => company_id, "exp" => in_seconds(300)}, extra))
  end

  def candidate_token, do: sign(%{"companyId" => nil, "exp" => in_seconds(300)})

  def in_seconds(n), do: System.os_time(:second) + n

  def unsigned(claims) do
    encode = &Base.url_encode64(&1, padding: false)
    encode.(~s({"alg":"none","typ":"JWT"})) <> "." <> encode.(Jason.encode!(claims)) <> "."
  end
end
