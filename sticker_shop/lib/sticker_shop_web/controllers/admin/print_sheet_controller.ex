defmodule StickerShopWeb.Admin.PrintSheetController do
  use StickerShopWeb, :controller

  alias StickerShop.Catalog
  alias StickerShop.Orders
  alias StickerShop.Printing.{PdfGenerator, SheetPacker}

  def sheet(conn, params) do
    {orders, order_id_param} = load_orders(params)
    fill_bonus = parse_bonus_param(params)
    active_bonus = Catalog.list_active_bonus_stickers()
    bonus_stickers = if fill_bonus, do: active_bonus, else: []

    packed =
      SheetPacker.pack_orders(orders,
        fill_bonus: fill_bonus,
        bonus_stickers: bonus_stickers
      )

    conn
    |> put_layout(false)
    |> render(:sheet,
      orders: orders,
      packed: packed,
      fill_bonus: fill_bonus,
      has_active_bonus: active_bonus != [],
      order_id_param: order_id_param,
      order_ids: Enum.map(orders, & &1.id)
    )
  end

  def pdf(conn, params) do
    {orders, order_id_param} = load_orders(params)
    fill_bonus = parse_bonus_param(params)
    bonus_stickers = if fill_bonus, do: Catalog.list_active_bonus_stickers(), else: []

    packed =
      SheetPacker.pack_orders(orders,
        fill_bonus: fill_bonus,
        bonus_stickers: bonus_stickers
      )

    {:ok, pdf_binary} = PdfGenerator.generate(packed, orders)

    filename =
      case order_id_param do
        nil -> "planche-stickers-a4-#{Date.utc_today()}.pdf"
        id -> "planche-commande-#{id}-a4.pdf"
      end

    send_download(conn, {:binary, pdf_binary},
      filename: filename,
      content_type: "application/pdf",
      disposition: :attachment
    )
  end

  def mark_printed(conn, %{"order_ids" => ids}) do
    order_ids =
      ids
      |> Enum.map(fn id ->
        case Integer.parse(to_string(id)) do
          {int, ""} -> int
          _ -> nil
        end
      end)
      |> Enum.reject(&is_nil/1)

    case order_ids do
      [] ->
        conn
        |> put_flash(:info, "Aucune commande sélectionnée.")
        |> redirect(to: ~p"/admin")

      _ ->
        {count, _} = Orders.mark_orders_as_printed(order_ids)

        conn
        |> put_flash(:info, "#{count} commande(s) marquée(s) comme imprimée(s).")
        |> redirect(to: ~p"/admin")
    end
  end

  def mark_printed(conn, _params) do
    conn
    |> put_flash(:info, "Aucune commande sélectionnée.")
    |> redirect(to: ~p"/admin")
  end

  defp parse_bonus_param(params) do
    params["bonus"] not in ["false", "0"]
  end

  defp load_orders(params) do
    case params["order_id"] do
      nil ->
        {Orders.list_pending_sticker_orders(), nil}

      id ->
        case Integer.parse(id) do
          {order_id, ""} -> {[Orders.get_order!(order_id)], order_id}
          _ -> {Orders.list_pending_sticker_orders(), nil}
        end
    end
  end
end
