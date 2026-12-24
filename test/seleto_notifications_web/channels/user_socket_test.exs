defmodule SeletoNotificationsWeb.UserSocketTest do
  use SeletoNotificationsWeb.ChannelCase, async: true

  alias SeletoNotificationsWeb.UserSocket

  @company "7d0b8f0e-3c1a-4a55-9a9e-3f1d5d2f0a01"

  test "a valid token connects and assigns the company id" do
    assert {:ok, socket} = connect(UserSocket, %{"token" => company_token(@company)})
    assert socket.assigns.company_id == @company
  end

  test "a candidate token connects with no company id" do
    assert {:ok, socket} = connect(UserSocket, %{"token" => candidate_token()})
    assert socket.assigns.company_id == nil
  end

  test "a refresh-typed token is refused" do
    token = company_token(@company, %{"typ" => "refresh"})
    assert :error = connect(UserSocket, %{"token" => token})
  end

  test "an access-typed token connects" do
    token = company_token(@company, %{"typ" => "access"})
    assert {:ok, socket} = connect(UserSocket, %{"token" => token})
    assert socket.assigns.company_id == @company
  end

  test "an expired token is refused" do
    token = sign(%{"companyId" => @company, "exp" => in_seconds(-10)})
    assert :error = connect(UserSocket, %{"token" => token})
  end

  test "a token without an expiry is refused" do
    assert :error = connect(UserSocket, %{"token" => sign(%{"companyId" => @company})})
  end

  test "a token signed with another secret is refused" do
    token =
      sign(
        %{"companyId" => @company, "exp" => in_seconds(300)},
        "another-secret-another-secret-0000"
      )

    assert :error = connect(UserSocket, %{"token" => token})
  end

  test "an unsigned token (alg none) is refused" do
    token = unsigned(%{"companyId" => @company, "exp" => in_seconds(300)})
    assert :error = connect(UserSocket, %{"token" => token})
  end

  test "a token declaring another HMAC algorithm is refused, even with the right secret" do
    signer = Joken.Signer.create("HS384", secret())
    claims = %{"companyId" => @company, "exp" => in_seconds(300)}
    {:ok, token, _claims} = Joken.encode_and_sign(claims, signer)

    assert :error = connect(UserSocket, %{"token" => token})
  end

  test "a malformed token is refused" do
    assert :error = connect(UserSocket, %{"token" => "garbage"})
    assert :error = connect(UserSocket, %{"token" => "a.b.c"})
  end

  test "a missing token is refused" do
    assert :error = connect(UserSocket, %{})
  end
end
