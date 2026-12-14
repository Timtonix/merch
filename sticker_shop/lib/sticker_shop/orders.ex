defmodule StickerShop.Orders do
  @moduledoc """
  Customer orders and their line items. Checkout snapshots sticker prices
  onto each `OrderItem` so later catalog edits do not change past totals.
  """

  import Ecto.Query, warn: false
  alias Ecto.Multi
  alias StickerShop.Repo
  alias StickerShop.Catalog
  alias StickerShop.Catalog.Formats
  alias StickerShop.Catalog.Sticker
  alias StickerShop.Orders.{Order, OrderItem, OrderNotifier}
  alias StickerShop.Printing.SheetPacker
  alias StickerShop.Promotions

  @usable_a4_area_mm2 202.0 * 286.0

  def list_orders(criteria \\ []) do
    base_query =
      from o in Order,
        order_by: [desc: o.inserted_at],
        preload: [order_items: :sticker]

    Enum.reduce(criteria, base_query, fn
      {:status, status}, query
      when status in [:pending, :confirmed, :printed, :fulfilled, :cancelled] ->
        from q in query, where: q.status == ^status

      {:payment, :unpaid}, query ->
        from q in query, where: q.paid == false and q.status != :cancelled

      {:payment, :paid}, query ->
        from q in query, where: q.paid == true and q.status != :cancelled

      _, query ->
        query
    end)
    |> Repo.all()
  end

  def list_pending_orders do
    Repo.all(
      from o in Order,
        where: o.status == :pending,
        order_by: [asc: o.inserted_at],
        preload: [order_items: :sticker]
    )
  end

  def list_orders_by_ids(ids) when is_list(ids) do
    Repo.all(
      from o in Order,
        where: o.id in ^ids,
        order_by: [asc: o.inserted_at],
        preload: [order_items: :sticker]
    )
  end

  def total_stickers_count(%Order{} = order) do
    Enum.reduce(order.order_items, 0, &(&1.quantity + &2))
  end

  def count_stickers_in_orders(orders) when is_list(orders) do
    Enum.reduce(orders, 0, fn order, acc ->
      total_stickers_count(order) + acc
    end)
  end

  def mark_orders_as_printed(ids) when is_list(ids) do
    orders_to_notify =
      Repo.all(
        from o in Order,
          where: o.id in ^ids and o.status != :printed,
          order_by: [asc: o.id],
          preload: [order_items: :sticker]
      )

    now = DateTime.utc_now() |> DateTime.truncate(:second)

    {count, result} =
      from(o in Order, where: o.id in ^ids)
      |> Repo.update_all(set: [status: :printed, updated_at: now])

    Enum.each(orders_to_notify, fn order ->
      OrderNotifier.deliver_order_printed(%{order | status: :printed, updated_at: now})
    end)

    {count, result}
  end

  def get_order!(id) do
    Order
    |> Repo.get!(id)
    |> Repo.preload(order_items: :sticker)
  end

  @doc """
  Creates an order from customer details and a list of cart lines.

  Each line is a map with `:sticker_id` and `:quantity`. Unit prices are
  taken from the current catalog, not from the client.
  """
  def create_order(attrs, items) when is_list(items) do
    Multi.new()
    |> Multi.run(:validated_items, fn _repo, _changes ->
      build_order_items(items)
    end)
    |> Multi.run(:reserve_stock, fn repo, %{validated_items: validated_items} ->
      reserve_items_stock(repo, validated_items)
    end)
    |> Multi.insert(:order, fn %{validated_items: validated_items} ->
      raw_promo_code = Map.get(attrs, :promo_code) || Map.get(attrs, "promo_code")

      eval =
        Promotions.evaluate_cart(
          validated_items,
          Promotions.list_active_promotions(),
          raw_promo_code
        )

      %Order{}
      |> Order.changeset(attrs)
      |> Ecto.Changeset.put_change(:status, :pending)
      |> Ecto.Changeset.put_change(:subtotal_cents, eval.subtotal_cents)
      |> Ecto.Changeset.put_change(:discount_cents, eval.discount_cents)
      |> Ecto.Changeset.put_change(:total_cents, eval.total_cents)
      |> Ecto.Changeset.put_change(:promo_code, eval.promo_label)
    end)
    |> Multi.insert_all(:order_items, OrderItem, fn %{
                                                      order: order,
                                                      validated_items: validated_items
                                                    } ->
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      Enum.map(validated_items, fn item ->
        %{
          order_id: order.id,
          sticker_id: item.sticker_id,
          format: item.format,
          width_mm: item.width_mm,
          height_mm: item.height_mm,
          quantity: item.quantity,
          unit_price_cents: item.unit_price_cents,
          inserted_at: now,
          updated_at: now
        }
      end)
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{order: order}} ->
        full_order = get_order!(order.id)
        OrderNotifier.deliver_order_confirmation(full_order)
        {:ok, full_order}

      {:error, :order, changeset, _} ->
        {:error, changeset}

      {:error, :validated_items, reason, _} ->
        {:error, reason}

      {:error, :reserve_stock, reason, _} ->
        {:error, reason}
    end
  end

  def update_order_status(%Order{} = order, status) do
    previous_status = order.status

    case order
         |> Order.changeset(%{status: status})
         |> Repo.update() do
      {:ok, updated} ->
        updated = Repo.preload(updated, order_items: :sticker)

        if status == :cancelled and previous_status != :cancelled do
          restore_order_stock(updated)
        end

        if status == :printed and previous_status != :printed do
          OrderNotifier.deliver_order_printed(updated)
        end

        {:ok, updated}

      error ->
        error
    end
  end

  def toggle_order_paid(%Order{} = order) do
    new_paid = not order.paid
    paid_at = if new_paid, do: DateTime.utc_now() |> DateTime.truncate(:second), else: nil

    update_order_payment(order, %{paid: new_paid, paid_at: paid_at})
  end

  def update_order_payment(%Order{} = order, attrs) do
    case order
         |> Order.payment_changeset(attrs)
         |> Repo.update() do
      {:ok, updated} ->
        {:ok, Repo.preload(updated, order_items: :sticker)}

      error ->
        error
    end
  end

  def payment_summary(orders) when is_list(orders) do
    non_cancelled = Enum.reject(orders, &(&1.status == :cancelled))
    {paid_orders, unpaid_orders} = Enum.split_with(non_cancelled, & &1.paid)

    paid_cents = Enum.reduce(paid_orders, 0, &(&1.total_cents + &2))
    unpaid_cents = Enum.reduce(unpaid_orders, 0, &(&1.total_cents + &2))
    total_cents = paid_cents + unpaid_cents
    paid_percent = if total_cents > 0, do: round(paid_cents * 100 / total_cents), else: 0

    by_method =
      Enum.reduce(paid_orders, %{"cash" => 0, "wero" => 0, "rib" => 0, "other" => 0}, fn o, acc ->
        key =
          if o.payment_method in Order.payment_methods(), do: o.payment_method, else: "other"

        Map.update!(acc, key, &(&1 + o.total_cents))
      end)

    %{
      paid_cents: paid_cents,
      unpaid_cents: unpaid_cents,
      total_cents: total_cents,
      paid_count: length(paid_orders),
      unpaid_count: length(unpaid_orders),
      paid_percent: paid_percent,
      by_method: by_method
    }
  end

  def sheet_cost_cents do
    Application.get_env(:sticker_shop, :sheet_cost_cents, 140)
  end

  def cost_summary(orders, opts \\ []) when is_list(orders) do
    unit_cost_cents = Keyword.get(opts, :sheet_cost_cents, sheet_cost_cents())
    non_cancelled = Enum.reject(orders, &(&1.status == :cancelled))

    pending_orders = Enum.filter(non_cancelled, &(&1.status in [:pending, :confirmed]))
    printed_orders = Enum.filter(non_cancelled, &(&1.status in [:printed, :fulfilled]))

    pending_pages = SheetPacker.estimate_pages_for_orders(pending_orders)
    printed_pages = SheetPacker.estimate_pages_for_orders(printed_orders)
    total_pages = pending_pages + printed_pages

    pending_cost_cents = pending_pages * unit_cost_cents
    printed_cost_cents = printed_pages * unit_cost_cents

    merch_cost_cents =
      Enum.reduce(non_cancelled, 0, fn order, acc ->
        order_merch =
          Enum.reduce(order.order_items || [], 0, fn item, item_acc ->
            if item.sticker && Sticker.merch_item?(item.sticker) do
              item_acc + item.quantity * (item.sticker.unit_cost_cents || 0)
            else
              item_acc
            end
          end)

        acc + order_merch
      end)

    total_cost_cents = pending_cost_cents + printed_cost_cents + merch_cost_cents

    revenue_cents = Enum.reduce(non_cancelled, 0, &(&1.total_cents + &2))

    paid_cents =
      non_cancelled
      |> Enum.filter(& &1.paid)
      |> Enum.reduce(0, &(&1.total_cents + &2))

    net_profit_cents = revenue_cents - total_cost_cents
    cash_balance_cents = paid_cents - total_cost_cents

    margin_percent =
      if revenue_cents > 0, do: round(net_profit_cents * 100 / revenue_cents), else: 0

    %{
      sheet_cost_cents: unit_cost_cents,
      pending_pages: pending_pages,
      pending_cost_cents: pending_cost_cents,
      printed_pages: printed_pages,
      printed_cost_cents: printed_cost_cents,
      merch_cost_cents: merch_cost_cents,
      total_pages: total_pages,
      total_cost_cents: total_cost_cents,
      revenue_cents: revenue_cents,
      paid_cents: paid_cents,
      net_profit_cents: net_profit_cents,
      cash_balance_cents: cash_balance_cents,
      margin_percent: margin_percent
    }
  end

  def estimated_order_cost_cents(order, opts \\ [])

  def estimated_order_cost_cents(%Order{status: :cancelled}, _opts), do: 0

  def estimated_order_cost_cents(%Order{} = order, opts) do
    unit_cost_cents = Keyword.get(opts, :sheet_cost_cents, sheet_cost_cents())
    items = order.order_items || []

    if items == [] do
      0
    else
      {sticker_area_mm2, merch_cost} =
        Enum.reduce(items, {0.0, 0}, fn item, {area_acc, merch_acc} ->
          if item.sticker && Sticker.merch_item?(item.sticker) do
            {area_acc, merch_acc + item.quantity * (item.sticker.unit_cost_cents || 0)}
          else
            item_area_mm2 =
              if item.format == "poster_a4" do
                @usable_a4_area_mm2
              else
                {def_w, def_h} =
                  Formats.dimensions_for(item.sticker, item.format || Formats.default_id())

                w = (item.width_mm || def_w || 60) * 1.0
                h = (item.height_mm || def_h || 60) * 1.0
                (w + 2.0) * (h + 2.0)
              end

            {area_acc + item_area_mm2 * item.quantity, merch_acc}
          end
        end)

      round(sticker_area_mm2 / @usable_a4_area_mm2 * unit_cost_cents) + merch_cost
    end
  end

  defp reserve_items_stock(repo, validated_items) do
    validated_items
    |> Enum.group_by(& &1.sticker_id)
    |> Enum.reduce_while({:ok, :reserved}, fn {sticker_id, lines}, acc ->
      sticker = hd(lines).sticker
      total_qty = Enum.reduce(lines, 0, &(&1.quantity + &2))

      if is_integer(sticker.stock_quantity) do
        {updated_count, _} =
          repo.update_all(
            from(s in Sticker, where: s.id == ^sticker_id and s.stock_quantity >= ^total_qty),
            inc: [stock_quantity: -total_qty]
          )

        if updated_count == 1 do
          {:cont, acc}
        else
          {:halt, {:error, {:out_of_stock, sticker.name}}}
        end
      else
        {:cont, acc}
      end
    end)
  end

  defp restore_order_stock(%Order{order_items: items}) when is_list(items) do
    Enum.each(items, fn item ->
      if item.sticker && is_integer(item.sticker.stock_quantity) do
        Repo.update_all(
          from(s in Sticker, where: s.id == ^item.sticker_id and not is_nil(s.stock_quantity)),
          inc: [stock_quantity: item.quantity]
        )
      end
    end)
  end

  defp restore_order_stock(_), do: :ok

  def change_order(%Order{} = order, attrs \\ %{}) do
    Order.changeset(order, attrs)
  end

  def line_total_cents(%OrderItem{} = item) do
    item.quantity * item.unit_price_cents
  end

  defp build_order_items([]), do: {:error, :empty_cart}

  defp build_order_items(items) do
    items
    |> Enum.reduce_while({:ok, []}, fn item, {:ok, acc} ->
      case normalize_item(item) do
        {:ok, normalized} -> {:cont, {:ok, [normalized | acc]}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
    |> case do
      {:ok, normalized} -> {:ok, Enum.reverse(normalized)}
      {:error, reason} -> {:error, reason}
    end
  end

  defp normalize_item(item) when is_map(item) do
    sticker_id = fetch_item_value(item, :sticker_id)
    quantity = fetch_item_value(item, :quantity)
    raw_format = fetch_item_value(item, :format) || Formats.default_id()

    with {:ok, quantity} <- parse_positive_integer(quantity),
         %Sticker{} = sticker when sticker.active or sticker.custom <-
           Catalog.get_sticker(sticker_id) do
      format = Formats.get_for_sticker(sticker, raw_format)
      unit_price_cents = Formats.price_for_sticker(sticker, format.id)

      {:ok,
       %{
         sticker: sticker,
         sticker_id: sticker.id,
         format: format.id,
         width_mm: format.width_mm,
         height_mm: format.height_mm,
         quantity: quantity,
         unit_price_cents: unit_price_cents,
         line_total: quantity * unit_price_cents
       }}
    else
      nil -> {:error, :sticker_not_found}
      %Sticker{} -> {:error, :sticker_unavailable}
      {:error, reason} -> {:error, reason}
    end
  end

  defp fetch_item_value(item, key) do
    Map.get(item, key) || Map.get(item, Atom.to_string(key))
  end

  defp parse_positive_integer(value) when is_integer(value) and value > 0, do: {:ok, value}

  defp parse_positive_integer(value) when is_binary(value) do
    case Integer.parse(value) do
      {int, ""} when int > 0 -> {:ok, int}
      _ -> {:error, :invalid_quantity}
    end
  end

  defp parse_positive_integer(_), do: {:error, :invalid_quantity}
end
