defmodule StickerShopWeb.Admin.PrintSheetControllerTest do
  use StickerShopWeb.ConnCase, async: true

  alias StickerShop.Catalog
  alias StickerShop.Orders

  setup do
    {:ok, sticker} =
      Catalog.create_sticker(%{
        name: "Phoenix",
        unit_price_cents: 200,
        image_path: "/images/stickers/phoenix.svg",
        width_mm: 60,
        height_mm: 60
      })

    {:ok, order1} =
      Orders.create_order(
        %{customer_name: "Alice", customer_email: "alice@example.com"},
        [%{sticker_id: sticker.id, quantity: 3}]
      )

    {:ok, order2} =
      Orders.create_order(
        %{customer_name: "Bob", customer_email: "bob@example.com"},
        [%{sticker_id: sticker.id, quantity: 9}]
      )

    %{sticker: sticker, order1: order1, order2: order2}
  end

  test "GET /admin/print-sheet requires authentication", %{conn: conn} do
    conn = get(conn, ~p"/admin/print-sheet")
    assert response(conn, 401)
  end

  test "GET /admin/print-sheet renders multi-order A4 imposition sheet", %{
    conn: conn,
    order1: order1,
    order2: order2
  } do
    conn =
      conn
      |> admin_conn()
      |> get(~p"/admin/print-sheet")

    html = response(conn, 200)

    # Verifies A4 sheet markup (0 padding CSS + lien PDF natif)
    assert html =~ "sheet-page"
    assert html =~ "width: 210mm"
    assert html =~ "297mm"
    assert html =~ "12 STICKERS"
    assert html =~ "##{order1.id}"
    assert html =~ "##{order2.id}"
    assert html =~ "download-pdf-btn"
    assert html =~ "/admin/print-sheet/pdf"
    assert html =~ "p-0 box-border"
    refute html =~ "flex-col items-center justify-center p-1"
    assert html =~ "window.print()"
    assert html =~ "/images/stickers/phoenix.svg"
    # Bonus actifs par défaut sur une feuille pleine de 12 stickers
    assert html =~ "toggle-bonus-btn"
    assert html =~ "/images/insantifa.png"
    assert html =~ "(+4 BONUS)"

    # Désactivation des bonus via ?bonus=false
    conn_no_bonus =
      build_conn()
      |> admin_conn()
      |> get(~p"/admin/print-sheet?bonus=false")

    html_no_bonus = response(conn_no_bonus, 200)
    refute html_no_bonus =~ "/images/insantifa.png"
    refute html_no_bonus =~ "BONUS)"
  end

  test "GET /admin/print-sheet/pdf requires authentication", %{conn: conn} do
    conn = get(conn, ~p"/admin/print-sheet/pdf")
    assert response(conn, 401)
  end

  test "GET /admin/print-sheet/pdf returns a downloadable A4 PDF binary", %{
    conn: conn,
    order1: order1
  } do
    conn =
      conn
      |> admin_conn()
      |> get(~p"/admin/print-sheet/pdf")

    assert conn.status == 200
    assert get_resp_header(conn, "content-type") == ["application/pdf"]
    assert [disposition] = get_resp_header(conn, "content-disposition")
    assert disposition =~ "attachment;"
    assert disposition =~ ".pdf"
    assert String.starts_with?(conn.resp_body, "%PDF-1.4\n")

    # Single order PDF
    conn_single =
      build_conn()
      |> admin_conn()
      |> get(~p"/admin/print-sheet/pdf?order_id=#{order1.id}")

    assert conn_single.status == 200
    assert [single_disp] = get_resp_header(conn_single, "content-disposition")
    assert single_disp =~ "planche-commande-#{order1.id}-a4.pdf"
    assert String.starts_with?(conn_single.resp_body, "%PDF-1.4\n")
  end

  test "GET /admin/print-sheet?order_id=ID renders a single order sheet", %{
    conn: conn,
    order1: order1
  } do
    conn =
      conn
      |> admin_conn()
      |> get(~p"/admin/print-sheet?order_id=#{order1.id}")

    html = response(conn, 200)
    assert html =~ "sheet-page"
    assert html =~ "##{order1.id}"
    assert html =~ "3 STICKERS"
  end

  test "POST /admin/print-sheet/mark-printed marks orders and redirects to admin", %{
    conn: conn,
    order1: order1,
    order2: order2
  } do
    conn =
      conn
      |> admin_conn()
      |> post(~p"/admin/print-sheet/mark-printed", %{"order_ids" => [order1.id, order2.id]})

    assert redirected_to(conn) == ~p"/admin"
    assert Orders.get_order!(order1.id).status == :printed
    assert Orders.get_order!(order2.id).status == :printed
  end

  test "POST /admin/print-sheet/mark-printed without order_ids redirects cleanly", %{conn: conn} do
    conn =
      conn
      |> admin_conn()
      |> post(~p"/admin/print-sheet/mark-printed", %{})

    assert redirected_to(conn) == ~p"/admin"
  end

  test "GET /admin/print-sheet excludes pending merch-only orders", %{conn: conn} do
    {:ok, tote} =
      Catalog.create_sticker(%{
        name: "Tote Exclude Test",
        product_type: "merch",
        unit_price_cents: 1500,
        image_path: "/images/hero_logo.png"
      })

    {:ok, merch_order} =
      Orders.create_order(
        %{customer_name: "Merch Only", customer_email: "merchonly@example.com"},
        [%{sticker_id: tote.id, quantity: 1}]
      )

    conn =
      conn
      |> admin_conn()
      |> get(~p"/admin/print-sheet")

    html = response(conn, 200)
    refute html =~ ~s(name="order_ids[]" value="#{merch_order.id}")
  end
end
