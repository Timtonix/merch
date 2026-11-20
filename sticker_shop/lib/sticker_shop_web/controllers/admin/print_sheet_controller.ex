defmodule StickerShopWeb.Admin.PrintSheetController do
  use StickerShopWeb, :controller

  alias StickerShop.Orders
  alias StickerShop.Printing.{PdfGenerator, SheetPacker}

  def sheet(conn, params) do
    {orders, order_id_param} = load_orders(params)
    packed = SheetPacker.pack_orders(orders)

    conn
    |> put_layout(false)
    |> render(:sheet,
      orders: orders,
      packed: packed,
      order_id_param: order_id_param,
      order_ids: Enum.map(orders, & &1.id)
    )
  end

  def pdf(conn, params) do
    {orders, order_id_param} = load_orders(params)
    packed = SheetPacker.pack_orders(orders)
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

  defp load_orders(params) do
    case params["order_id"] do
      nil ->
        {Orders.list_pending_orders(), nil}

      id ->
        case Integer.parse(id) do
          {order_id, ""} -> {[Orders.get_order!(order_id)], order_id}
          _ -> {Orders.list_pending_orders(), nil}
        end
    end
  end
end
