defmodule StickerShopWeb.Plugs.AdminAuth do
  @moduledoc """
  Plug d'authentification HTTP Basic Auth pour l'espace administration.
  Refuse l'accès (503) en production si `ADMIN_PASSWORD` n'est pas configuré,
  et applique un rate limit sur les échecs d'authentification.
  """

  alias StickerShop.RateLimiter

  def init(opts), do: opts

  def call(conn, opts) do
    env = Keyword.get(opts, :env, Application.get_env(:sticker_shop, :env, :dev))
    username = Keyword.get(opts, :username) || System.get_env("ADMIN_USERNAME") || "admin"

    password =
      if Keyword.has_key?(opts, :password) do
        Keyword.get(opts, :password)
      else
        System.get_env("ADMIN_PASSWORD")
      end

    if env == :prod and (is_nil(password) or String.trim(password) == "") do
      conn
      |> Plug.Conn.send_resp(503, "Admin non configuré")
      |> Plug.Conn.halt()
    else
      effective_password =
        if is_binary(password) and password != "", do: password, else: "stickers123"

      authenticate(conn, username, effective_password)
    end
  end

  defp authenticate(conn, username, password) do
    case Plug.BasicAuth.parse_basic_auth(conn) do
      {user, pass} ->
        if Plug.Crypto.secure_compare(user, username) and
             Plug.Crypto.secure_compare(pass, password) do
          if Map.has_key?(conn.private, :plug_session) do
            Plug.Conn.put_session(conn, :admin_authenticated, true)
          else
            conn
          end
        else
          handle_auth_failure(conn)
        end

      :error ->
        handle_auth_failure(conn)
    end
  end

  defp handle_auth_failure(conn) do
    case RateLimiter.allow?(:admin_auth, client_ip(conn), 10, 600_000) do
      :ok ->
        conn
        |> Plug.BasicAuth.request_basic_auth()
        |> Plug.Conn.halt()

      {:error, :rate_limited} ->
        conn
        |> Plug.Conn.send_resp(429, "Trop de tentatives. Réessayez plus tard.")
        |> Plug.Conn.halt()
    end
  end

  defp client_ip(conn) do
    case Plug.Conn.get_req_header(conn, "x-forwarded-for") do
      [forwarded | _] ->
        forwarded
        |> String.split(",")
        |> List.first()
        |> String.trim()

      _ ->
        conn.remote_ip
        |> :inet.ntoa()
        |> to_string()
    end
  end
end
