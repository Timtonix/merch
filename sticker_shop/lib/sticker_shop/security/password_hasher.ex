defmodule StickerShop.Security.PasswordHasher do
  @moduledoc """
  PBKDF2-HMAC-SHA256 password hashing and constant-time verification using
  Erlang's built-in `:crypto` and `Plug.Crypto` (zero external dependencies).
  """

  @prefix "pbkdf2$v1$"
  @iterations 100_000
  @key_len 32
  @salt_len 16

  @doc """
  Returns true if `value` is already encoded in our `pbkdf2$v1$` format.
  """
  def hashed?(value) when is_binary(value), do: String.starts_with?(value, @prefix)
  def hashed?(_), do: false

  @doc """
  Hashes a plaintext password with a random 16-byte salt using PBKDF2-HMAC-SHA256.
  """
  def hash(plain) when is_binary(plain) do
    salt = :crypto.strong_rand_bytes(@salt_len)
    dk = :crypto.pbkdf2_hmac(:sha256, plain, salt, @iterations, @key_len)
    "#{@prefix}#{Base.encode64(salt)}$#{Base.encode64(dk)}"
  end

  @doc """
  Verifies a plaintext password against a stored PBKDF2 hash (or legacy plaintext
  value during migration) in constant time.
  """
  def verify(plain, stored) when is_binary(plain) and is_binary(stored) do
    cond do
      plain == "" or stored == "" ->
        false

      hashed?(stored) ->
        verify_pbkdf2(plain, stored)

      true ->
        Plug.Crypto.secure_compare(plain, stored)
    end
  end

  def verify(_, _), do: false

  defp verify_pbkdf2(plain, @prefix <> rest) do
    with [salt_b64, dk_b64] <- String.split(rest, "$", parts: 2),
         {:ok, salt} <- Base.decode64(salt_b64),
         {:ok, expected_dk} <- Base.decode64(dk_b64),
         true <- byte_size(expected_dk) > 0 do
      dk = :crypto.pbkdf2_hmac(:sha256, plain, salt, @iterations, byte_size(expected_dk))
      Plug.Crypto.secure_compare(dk, expected_dk)
    else
      _ -> false
    end
  end
end
