defmodule StickerShopWeb.Plugs.AdminAuthTest do
  use StickerShopWeb.ConnCase, async: false

  @moduletag :phase3

  alias StickerShopWeb.Plugs.AdminAuth

  test "uses non-prod fallback credentials when ADMIN_PASSWORD is not configured", %{conn: conn} do
    auth_header = "Basic " <> Base.encode64("admin:stickers123")

    conn_ok =
      conn
      |> put_req_header("authorization", auth_header)
      |> AdminAuth.call(AdminAuth.init([]))

    refute conn_ok.halted

    conn_bad =
      build_conn()
      |> put_req_header("authorization", "Basic " <> Base.encode64("admin:wrong"))
      |> AdminAuth.call(AdminAuth.init([]))

    assert conn_bad.halted
    assert conn_bad.status == 401
  end

  test "returns 503 in prod mode if ADMIN_PASSWORD is missing, and enforces configured password",
       %{
         conn: conn
       } do
    opts_missing = AdminAuth.init(env: :prod, username: "admin", password: nil)

    conn_503 =
      conn
      |> put_req_header("authorization", "Basic " <> Base.encode64("admin:stickers123"))
      |> AdminAuth.call(opts_missing)

    assert conn_503.halted
    assert conn_503.status == 503

    opts_prod = AdminAuth.init(env: :prod, username: "boss", password: "super-strong-password")

    conn_ok =
      build_conn()
      |> put_req_header("authorization", "Basic " <> Base.encode64("boss:super-strong-password"))
      |> AdminAuth.call(opts_prod)

    refute conn_ok.halted

    conn_bad =
      build_conn()
      |> put_req_header("authorization", "Basic " <> Base.encode64("boss:stickers123"))
      |> AdminAuth.call(opts_prod)

    assert conn_bad.halted
    assert conn_bad.status == 401
  end
end
