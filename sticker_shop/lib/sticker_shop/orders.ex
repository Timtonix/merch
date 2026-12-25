defmodule StickerShop.Orders do
  @moduledoc """
  Customer orders and their line items. Checkout snapshots sticker prices
  onto each `OrderItem` so later catalog edits do not change past totals.
  """

  import Ecto.Query, warn: false
  alias Ecto.Multi
  alias StickerShop.Repo
  alias StickerShop.Catalog
  alias StickerShop.Catalog.{Formats, ProductVariant, Sticker}
  alias StickerShop.Orders.{Order, OrderItem, OrderNotifier, PrintBatch}
  alias StickerShop.Printing.SheetPacker
  alias StickerShop.Promotions

  @usable_a4_area_mm2 202.0 * 286.0

  def has_merch?(%Order{order_items: items}) when is_list(items) do
    Enum.any?(items, &OrderItem.merch_item?/1)
  end

  def has_merch?(_), do: false

  def has_stickers?(%Order{order_items: items}) when is_list(items) do
    Enum.any?(items, &(not OrderItem.merch_item?(&1)))
  end

  def has_stickers?(_), do: false

  def has_preorder?(%Order{order_items: items}) when is_list(items) do
    Enum.any?(items, &(&1.sticker && &1.sticker.preorder))
  end

  def has_preorder?(_), do: false

  def shipping_stickers_cents do
    Application.get_env(:sticker_shop, :shipping_stickers_cents, 152)
  end

  def shipping_merch_cents do
    Application.get_env(:sticker_shop, :shipping_merch_cents, 310)
  end

  def shipping_rates do
    %{
      stickers_cents: shipping_stickers_cents(),
      merch_cents: shipping_merch_cents()
    }
  end

  @doc """
  Estimates postal shipping cost based on delivery method and items content.
  Returns `0` for pickup orders or empty carts.
  """
  def estimate_shipping_cents("postal", items) when is_list(items) and items != [] do
    has_merch? =
      Enum.any?(items, fn
        %OrderItem{} = item -> OrderItem.merch_item?(item)
        %{sticker: %Sticker{} = sticker} -> Sticker.merch_item?(sticker)
        _ -> false
      end)

    if has_merch?, do: shipping_merch_cents(), else: shipping_stickers_cents()
  end

  def estimate_shipping_cents(_, _), do: 0

  def order_content_type(%Order{} = order) do
    case {has_stickers?(order), has_merch?(order)} do
      {true, true} -> :mixed
      {false, true} -> :merch_only
      _ -> :stickers_only
    end
  end

  def list_orders(criteria \\ []) do
    base_query =
      from o in Order,
        order_by: [desc: o.inserted_at, desc: o.id],
        preload: [order_items: [:sticker, :variant]]

    Enum.reduce(criteria, base_query, fn
      {:status, status}, query
      when status in [:pending, :confirmed, :printed, :fulfilled, :cancelled] ->
        from q in query, where: q.status == ^status

      {:payment, :unpaid}, query ->
        from q in query, where: q.paid == false and q.status != :cancelled

      {:payment, :paid}, query ->
        from q in query, where: q.paid == true and q.status != :cancelled

      {:type, :merch}, query ->
        merch_ids =
          from oi in OrderItem,
            left_join: s in assoc(oi, :sticker),
            where: coalesce(s.product_type, oi.product_type) in ["art", "merch"],
            select: oi.order_id

        from q in query, where: q.id in subquery(merch_ids)

      {:type, :preorder}, query ->
        preorder_ids =
          from oi in OrderItem,
            join: s in assoc(oi, :sticker),
            where: s.preorder == true,
            select: oi.order_id

        from q in query, where: q.id in subquery(preorder_ids)

      {:type, :postal}, query ->
        from q in query, where: q.delivery_method == "postal"

      {:search, raw_query}, query when is_binary(raw_query) ->
        apply_order_search(query, raw_query)

      {:limit, n}, query when is_integer(n) and n > 0 ->
        from q in query, limit: ^n

      {:offset, n}, query when is_integer(n) and n >= 0 ->
        from q in query, offset: ^n

      _, query ->
        query
    end)
    |> Repo.all()
  end

  defp apply_order_search(query, raw_query) do
    trimmed = String.trim(raw_query)

    if trimmed == "" do
      query
    else
      escaped =
        trimmed
        |> String.replace("\\", "\\\\")
        |> String.replace("%", "\\%")
        |> String.replace("_", "\\_")

      like = "%#{escaped}%"
      clean_id = String.trim_leading(trimmed, "#")

      case Integer.parse(clean_id) do
        {order_id, ""} ->
          from q in query,
            where:
              q.id == ^order_id or ilike(q.customer_name, ^like) or
                ilike(q.customer_email, ^like) or ilike(coalesce(q.notes, ""), ^like) or
                ilike(coalesce(q.shipping_city, ""), ^like) or
                ilike(coalesce(q.shipping_postal_code, ""), ^like) or
                ilike(coalesce(q.shipping_address, ""), ^like) or
                ilike(coalesce(q.tracking_number, ""), ^like)

        _ ->
          from q in query,
            where:
              ilike(q.customer_name, ^like) or ilike(q.customer_email, ^like) or
                ilike(coalesce(q.notes, ""), ^like) or
                ilike(coalesce(q.shipping_city, ""), ^like) or
                ilike(coalesce(q.shipping_postal_code, ""), ^like) or
                ilike(coalesce(q.shipping_address, ""), ^like) or
                ilike(coalesce(q.tracking_number, ""), ^like)
      end
    end
  end

  def list_pending_orders do
    Repo.all(
      from o in Order,
        where: o.status == :pending,
        order_by: [asc: o.inserted_at],
        preload: [order_items: [:sticker, :variant]]
    )
  end

  def list_pending_sticker_orders do
    sticker_order_ids =
      from oi in OrderItem,
        join: s in assoc(oi, :sticker),
        where: s.product_type == "sticker",
        select: oi.order_id

    Repo.all(
      from o in Order,
        where: o.status == :pending and o.id in subquery(sticker_order_ids),
        order_by: [asc: o.inserted_at],
        preload: [order_items: [:sticker, :variant]]
    )
  end

  def list_orders_for_sticker(sticker_id) when is_integer(sticker_id) do
    Repo.all(
      from oi in OrderItem,
        join: o in assoc(oi, :order),
        where: oi.sticker_id == ^sticker_id and o.status != :cancelled,
        order_by: [desc: o.inserted_at, desc: o.id],
        preload: [:order, :variant]
    )
  end

  def list_orders_by_ids(ids) when is_list(ids) do
    Repo.all(
      from o in Order,
        where: o.id in ^ids,
        order_by: [asc: o.inserted_at],
        preload: [order_items: [:sticker, :variant]]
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
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    unit_cost = sheet_cost_cents()

    {:ok, {count, result, printed_orders}} =
      Repo.transaction(fn ->
        orders_to_print =
          Repo.all(
            from o in Order,
              where: o.id in ^ids and o.status in [:pending, :confirmed],
              order_by: [asc: o.id],
              lock: "FOR UPDATE"
          )
          |> Repo.preload(order_items: [:sticker, :variant])

        if orders_to_print == [] do
          {0, nil, []}
        else
          target_ids = Enum.map(orders_to_print, & &1.id)
          pages = SheetPacker.estimate_pages_for_orders(orders_to_print)
          stickers_count = count_sticker_only_items(orders_to_print)

          set_fields =
            if pages > 0 do
              batch =
                Repo.insert!(%PrintBatch{
                  pages_count: pages,
                  sheet_cost_cents: unit_cost,
                  total_cost_cents: pages * unit_cost,
                  stickers_count: stickers_count,
                  printed_at: now
                })

              [status: :printed, print_batch_id: batch.id, updated_at: now]
            else
              [status: :printed, updated_at: now]
            end

          {updated_count, res} =
            from(o in Order, where: o.id in ^target_ids)
            |> Repo.update_all(set: set_fields)

          {updated_count, res, orders_to_print}
        end
      end)

    Enum.each(printed_orders, fn order ->
      OrderNotifier.deliver_order_printed(%{order | status: :printed, updated_at: now})
    end)

    {count, result}
  end

  def get_order!(id) do
    Order
    |> Repo.get!(id)
    |> Repo.preload(order_items: [:sticker, :variant])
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

      raw_delivery = Map.get(attrs, :delivery_method) || Map.get(attrs, "delivery_method")

      delivery_method =
        case raw_delivery do
          m when is_binary(m) ->
            if String.trim(String.downcase(m)) == "postal", do: "postal", else: "pickup"

          _ ->
            "pickup"
        end

      shipping_cents = estimate_shipping_cents(delivery_method, validated_items)

      %Order{}
      |> Order.changeset(attrs)
      |> Ecto.Changeset.put_change(:status, :pending)
      |> Ecto.Changeset.put_change(:subtotal_cents, eval.subtotal_cents)
      |> Ecto.Changeset.put_change(:discount_cents, eval.discount_cents)
      |> Ecto.Changeset.put_change(:shipping_cents, shipping_cents)
      |> Ecto.Changeset.put_change(:total_cents, eval.total_cents + shipping_cents)
      |> Ecto.Changeset.put_change(:promo_code, eval.promo_label)
    end)
    |> Multi.insert_all(:order_items, OrderItem, fn %{
                                                      order: order,
                                                      validated_items: validated_items
                                                    } ->
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      Enum.map(validated_items, fn item ->
        unit_cost_cents =
          if Sticker.merch_item?(item.sticker), do: item.sticker.unit_cost_cents, else: nil

        %{
          order_id: order.id,
          sticker_id: item.sticker_id,
          sticker_name: item.sticker.name,
          product_type: item.sticker.product_type || "sticker",
          variant_id: item.variant_id,
          variant_label: item.variant_label,
          variant_image_path: item.variant_image_path,
          format: item.format,
          width_mm: item.width_mm,
          height_mm: item.height_mm,
          quantity: item.quantity,
          unit_price_cents: item.unit_price_cents,
          unit_cost_cents: unit_cost_cents,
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
        Catalog.broadcast_catalog_updated()
        {:ok, full_order}

      {:error, :order, changeset, _} ->
        {:error, changeset}

      {:error, :validated_items, reason, _} ->
        {:error, reason}

      {:error, :reserve_stock, reason, _} ->
        {:error, reason}
    end
  end

  def update_order_status(order, status, opts \\ [])

  def update_order_status(%Order{id: order_id}, status, opts) do
    result =
      Repo.transaction(fn ->
        locked_order =
          Repo.one!(from o in Order, where: o.id == ^order_id, lock: "FOR UPDATE")
          |> Repo.preload(order_items: [:sticker, :variant])

        previous_status = locked_order.status

        update_attrs =
          if Keyword.has_key?(opts, :tracking_number) and Order.postal?(locked_order) do
            %{status: status, tracking_number: Keyword.get(opts, :tracking_number)}
          else
            %{status: status}
          end

        changeset = Order.changeset(locked_order, update_attrs)

        changeset =
          if status == :printed and previous_status != :printed and
               is_nil(locked_order.print_batch_id) do
            pages = SheetPacker.estimate_pages_for_orders([locked_order])

            if pages > 0 do
              unit_cost = sheet_cost_cents()
              now = DateTime.utc_now() |> DateTime.truncate(:second)

              batch =
                Repo.insert!(%PrintBatch{
                  pages_count: pages,
                  sheet_cost_cents: unit_cost,
                  total_cost_cents: pages * unit_cost,
                  stickers_count: count_sticker_only_items([locked_order]),
                  printed_at: now
                })

              Ecto.Changeset.put_change(changeset, :print_batch_id, batch.id)
            else
              changeset
            end
          else
            changeset
          end

        case Repo.update(changeset) do
          {:ok, updated} ->
            cond do
              status == :cancelled and previous_status != :cancelled ->
                restore_order_stock(Repo, locked_order)

              previous_status == :cancelled and status != :cancelled ->
                case reserve_order_items_stock(Repo, locked_order.order_items) do
                  {:ok, :reserved} -> :ok
                  {:error, reason} -> Repo.rollback(reason)
                end

              true ->
                :ok
            end

            {updated, previous_status}

          {:error, err} ->
            Repo.rollback(err)
        end
      end)

    case result do
      {:ok, {updated, previous_status}} ->
        updated = Repo.preload(updated, order_items: [:sticker, :variant])

        if (status == :cancelled and previous_status != :cancelled) or
             (previous_status == :cancelled and status != :cancelled) do
          Catalog.broadcast_catalog_updated()
        end

        if status == :printed and previous_status != :printed do
          OrderNotifier.deliver_order_printed(updated)
        end

        if status == :fulfilled and previous_status != :fulfilled and Order.postal?(updated) do
          OrderNotifier.deliver_order_shipped(updated)
        end

        {:ok, updated}

      {:error, reason} ->
        {:error, reason}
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
        {:ok, Repo.preload(updated, order_items: [:sticker, :variant])}

      error ->
        error
    end
  end

  def update_order_shipping(%Order{} = order, attrs) do
    changeset = Order.shipping_changeset(order, attrs)

    changeset =
      if changeset.valid? do
        items_net =
          if is_integer(order.subtotal_cents) and order.subtotal_cents > 0 do
            max(order.subtotal_cents - (order.discount_cents || 0), 0)
          else
            max((order.total_cents || 0) - (order.shipping_cents || 0), 0)
          end

        new_shipping = Ecto.Changeset.get_field(changeset, :shipping_cents) || 0
        Ecto.Changeset.put_change(changeset, :total_cents, items_net + new_shipping)
      else
        changeset
      end

    case Repo.update(changeset) do
      {:ok, updated} ->
        {:ok, Repo.preload(updated, order_items: [:sticker, :variant])}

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
    pending_cost_cents = pending_pages * unit_cost_cents

    {batched_orders, legacy_printed_orders} =
      Enum.split_with(printed_orders, &(not is_nil(&1.print_batch_id)))

    batch_ids =
      batched_orders
      |> Enum.map(& &1.print_batch_id)
      |> Enum.uniq()

    batches =
      if batch_ids == [] do
        []
      else
        Repo.all(from pb in PrintBatch, where: pb.id in ^batch_ids)
      end

    batched_pages = Enum.reduce(batches, 0, &(&1.pages_count + &2))

    batched_cost_cents =
      if Keyword.has_key?(opts, :sheet_cost_cents) do
        batched_pages * unit_cost_cents
      else
        Enum.reduce(batches, 0, &(&1.total_cost_cents + &2))
      end

    legacy_pages = SheetPacker.estimate_pages_for_orders(legacy_printed_orders)
    legacy_cost_cents = legacy_pages * unit_cost_cents

    printed_pages = batched_pages + legacy_pages
    printed_cost_cents = batched_cost_cents + legacy_cost_cents
    total_pages = pending_pages + printed_pages

    merch_cost_cents =
      Enum.reduce(non_cancelled, 0, fn order, acc ->
        order_merch =
          Enum.reduce(order.order_items || [], 0, fn item, item_acc ->
            if OrderItem.merch_item?(item) do
              unit_cost =
                Map.get(item, :unit_cost_cents) ||
                  (item.sticker && item.sticker.unit_cost_cents) || 0

              item_acc + item.quantity * unit_cost
            else
              item_acc
            end
          end)

        acc + order_merch
      end)

    shipping_cost_cents =
      non_cancelled
      |> Enum.reduce(0, &((&1.shipping_cents || 0) + &2))

    total_cost_cents =
      pending_cost_cents + printed_cost_cents + merch_cost_cents + shipping_cost_cents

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
      shipping_cost_cents: shipping_cost_cents,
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
          if OrderItem.merch_item?(item) do
            unit_cost =
              Map.get(item, :unit_cost_cents) ||
                (item.sticker && item.sticker.unit_cost_cents) || 0

            {area_acc, merch_acc + item.quantity * unit_cost}
          else
            item_area_mm2 =
              if item.format == "poster_a4" do
                @usable_a4_area_mm2
              else
                {def_w, def_h} =
                  if item.sticker do
                    Formats.dimensions_for(item.sticker, item.format || Formats.default_id())
                  else
                    {item.width_mm || 60, item.height_mm || 60}
                  end

                w = (item.width_mm || def_w || 60) * 1.0
                h = (item.height_mm || def_h || 60) * 1.0
                (w + 2.0) * (h + 2.0)
              end

            {area_acc + item_area_mm2 * item.quantity, merch_acc}
          end
        end)

      round(sticker_area_mm2 / @usable_a4_area_mm2 * unit_cost_cents) +
        merch_cost +
        (order.shipping_cents || 0)
    end
  end

  defp reserve_items_stock(repo, validated_items) do
    with {:ok, :reserved} <- reserve_variant_stock(repo, validated_items) do
      reserve_sticker_stock(repo, validated_items)
    end
  end

  defp reserve_variant_stock(repo, validated_items) do
    validated_items
    |> Enum.filter(&(not is_nil(&1.variant_id)))
    |> Enum.group_by(& &1.variant_id)
    |> Enum.reduce_while({:ok, :reserved}, fn {variant_id, lines}, acc ->
      first = hd(lines)
      total_qty = Enum.reduce(lines, 0, &(&1.quantity + &2))

      {updated_count, _} =
        repo.update_all(
          from(v in ProductVariant,
            where: v.id == ^variant_id and v.stock_quantity >= ^total_qty
          ),
          inc: [stock_quantity: -total_qty]
        )

      if updated_count == 1 do
        {:cont, acc}
      else
        {:halt, {:error, {:out_of_stock, "#{first.sticker.name} (#{first.variant_label})"}}}
      end
    end)
  end

  defp reserve_sticker_stock(repo, validated_items) do
    validated_items
    |> Enum.filter(&is_nil(&1.variant_id))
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

  defp reserve_order_items_stock(repo, order_items) when is_list(order_items) do
    order_items
    |> Enum.reduce_while({:ok, []}, fn item, {:ok, acc} ->
      sticker =
        if is_nil(item.sticker_id) do
          nil
        else
          repo.get(Sticker, item.sticker_id)
        end

      if is_nil(sticker) do
        {:halt, {:error, :sticker_deleted}}
      else
        entry = %{
          sticker: sticker,
          sticker_id: item.sticker_id,
          variant_id: item.variant_id,
          variant_label: item.variant_label,
          quantity: item.quantity
        }

        {:cont, {:ok, [entry | acc]}}
      end
    end)
    |> case do
      {:ok, validated_like} -> reserve_items_stock(repo, Enum.reverse(validated_like))
      {:error, reason} -> {:error, reason}
    end
  end

  defp restore_order_stock(repo, %Order{order_items: items}) when is_list(items) do
    Enum.each(items, fn item ->
      cond do
        is_nil(item.sticker_id) ->
          :ok

        not is_nil(item.variant_id) ->
          repo.update_all(
            from(v in ProductVariant, where: v.id == ^item.variant_id),
            inc: [stock_quantity: item.quantity]
          )

        item.sticker && is_integer(item.sticker.stock_quantity) ->
          repo.update_all(
            from(s in Sticker, where: s.id == ^item.sticker_id and not is_nil(s.stock_quantity)),
            inc: [stock_quantity: item.quantity]
          )

        true ->
          :ok
      end
    end)
  end

  defp restore_order_stock(_repo, _), do: :ok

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
      {:ok, normalized} ->
        merged = merge_duplicate_items(Enum.reverse(normalized))
        revalidate_merged_stock(merged)

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp merge_duplicate_items(items) do
    {merged_map, order_keys} =
      Enum.reduce(items, {%{}, []}, fn item, {map, keys} ->
        key = {item.sticker_id, item.format}

        case Map.get(map, key) do
          nil ->
            {Map.put(map, key, item), [key | keys]}

          existing ->
            new_qty = existing.quantity + item.quantity

            updated = %{
              existing
              | quantity: new_qty,
                line_total: new_qty * existing.unit_price_cents
            }

            {Map.put(map, key, updated), keys}
        end
      end)

    order_keys
    |> Enum.reverse()
    |> Enum.map(&Map.fetch!(merged_map, &1))
  end

  defp revalidate_merged_stock(items) do
    Enum.reduce_while(items, {:ok, []}, fn item, {:ok, acc} ->
      case check_variant_availability(item.sticker, item.variant, item.quantity) do
        :ok -> {:cont, {:ok, [item | acc]}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
    |> case do
      {:ok, ok_items} -> {:ok, Enum.reverse(ok_items)}
      {:error, reason} -> {:error, reason}
    end
  end

  defp normalize_item(item) when is_map(item) do
    sticker_id = fetch_item_value(item, :sticker_id)
    quantity = fetch_item_value(item, :quantity)
    raw_format = fetch_item_value(item, :format) || Formats.default_id()
    raw_variant_id = fetch_item_value(item, :variant_id)
    raw_custom_price = fetch_item_value(item, :custom_price_cents)

    with {:ok, quantity} <- parse_positive_integer(quantity),
         %Sticker{} = sticker when sticker.active or sticker.custom <-
           Catalog.get_sticker(sticker_id),
         {:ok, variant} <- resolve_variant(sticker, raw_variant_id, raw_format),
         :ok <- check_variant_availability(sticker, variant, quantity),
         {:ok, unit_price_cents} <- resolve_item_price(sticker, raw_format, raw_custom_price) do
      format = Formats.get_for_sticker(sticker, raw_format)
      format_id = if variant, do: ProductVariant.format_key(variant), else: format.id

      {:ok,
       %{
         sticker: sticker,
         sticker_id: sticker.id,
         variant: variant,
         variant_id: variant && variant.id,
         variant_label: variant && variant.label,
         variant_image_path: variant && variant.image_path,
         format: format_id,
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

  defp resolve_variant(%Sticker{} = sticker, raw_variant_id, raw_format) do
    parsed_vid =
      case parse_positive_integer(raw_variant_id) do
        {:ok, id} ->
          id

        _ ->
          case ProductVariant.parse_format_key(to_string(raw_format)) do
            {:ok, id} -> id
            _ -> nil
          end
      end

    cond do
      is_integer(parsed_vid) ->
        case Enum.find(Sticker.loaded_variants(sticker), &(&1.id == parsed_vid)) ||
               Catalog.get_variant(parsed_vid) do
          %ProductVariant{sticker_id: sid} = v when sid == sticker.id -> {:ok, v}
          _ -> {:error, :variant_not_found}
        end

      sticker.unique_variants ->
        {:error, :variant_required}

      true ->
        {:ok, nil}
    end
  end

  defp check_variant_availability(_sticker, nil, _quantity), do: :ok

  defp check_variant_availability(sticker, %ProductVariant{} = variant, quantity) do
    if (variant.stock_quantity || 0) >= quantity do
      :ok
    else
      {:error, {:out_of_stock, "#{sticker.name} (#{variant.label})"}}
    end
  end

  defp resolve_item_price(%Sticker{pay_what_you_want: true} = sticker, _raw_format, raw_custom) do
    min_c = Sticker.effective_min_price_cents(sticker)

    chosen =
      case parse_optional_non_neg_int(raw_custom) do
        nil -> sticker.unit_price_cents
        val -> val
      end

    cond do
      chosen < min_c -> {:error, {:price_below_minimum, sticker.name, min_c}}
      chosen > 100_000 -> {:error, :invalid_price}
      true -> {:ok, chosen}
    end
  end

  defp resolve_item_price(%Sticker{} = sticker, raw_format, _raw_custom) do
    format = Formats.get_for_sticker(sticker, raw_format)
    {:ok, Formats.price_for_sticker(sticker, format.id)}
  end

  defp parse_optional_non_neg_int(nil), do: nil
  defp parse_optional_non_neg_int(v) when is_integer(v) and v >= 0, do: v

  defp parse_optional_non_neg_int(v) when is_binary(v) do
    case Integer.parse(String.trim(v)) do
      {n, ""} when n >= 0 -> n
      _ -> nil
    end
  end

  defp parse_optional_non_neg_int(_), do: nil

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

  @doc """
  Computes admin dashboard metrics using SQL aggregations and persisted `PrintBatch`
  records, only loading pending or legacy unbatched orders for sheet packing.
  """
  def dashboard_stats do
    unit_cost_cents = sheet_cost_cents()

    status_counts =
      Repo.all(
        from o in Order,
          group_by: o.status,
          select: {o.status, count(o.id)}
      )
      |> Map.new()

    all_orders_count = Enum.reduce(status_counts, 0, fn {_k, v}, acc -> acc + v end)
    pending_orders_count = Map.get(status_counts, :pending, 0)
    printed_orders_count = Map.get(status_counts, :printed, 0)
    fulfilled_orders_count = Map.get(status_counts, :fulfilled, 0)
    cancelled_orders_count = Map.get(status_counts, :cancelled, 0)

    payment_rows =
      Repo.all(
        from o in Order,
          where: o.status != :cancelled,
          group_by: [o.paid, o.payment_method],
          select: {o.paid, o.payment_method, count(o.id), coalesce(sum(o.total_cents), 0)}
      )

    {paid_cents, unpaid_cents, paid_count, unpaid_count, by_method} =
      Enum.reduce(
        payment_rows,
        {0, 0, 0, 0, %{"cash" => 0, "wero" => 0, "rib" => 0, "other" => 0}},
        fn {paid, method, cnt, sum_val}, {p_cents, u_cents, p_cnt, u_cnt, methods} ->
          amount = to_int(sum_val)

          if paid do
            key = if method in Order.payment_methods(), do: method, else: "other"

            {p_cents + amount, u_cents, p_cnt + cnt, u_cnt,
             Map.update!(methods, key, &(&1 + amount))}
          else
            {p_cents, u_cents + amount, p_cnt, u_cnt + cnt, methods}
          end
        end
      )

    revenue_cents = paid_cents + unpaid_cents
    paid_percent = if revenue_cents > 0, do: round(paid_cents * 100 / revenue_cents), else: 0

    payment_summary = %{
      paid_cents: paid_cents,
      unpaid_cents: unpaid_cents,
      total_cents: revenue_cents,
      paid_count: paid_count,
      unpaid_count: unpaid_count,
      paid_percent: paid_percent,
      by_method: by_method
    }

    pending_orders =
      Repo.all(
        from o in Order,
          where: o.status in [:pending, :confirmed],
          preload: [order_items: :sticker]
      )

    pending_stickers_count =
      pending_orders
      |> Enum.filter(&(&1.status == :pending))
      |> count_sticker_only_items()

    pending_pages = SheetPacker.estimate_pages_for_orders(pending_orders)
    pending_cost_cents = pending_pages * unit_cost_cents

    printed_batch_ids =
      Repo.all(
        from o in Order,
          where: o.status in [:printed, :fulfilled] and not is_nil(o.print_batch_id),
          distinct: true,
          select: o.print_batch_id
      )

    {batched_pages, batched_cost_cents} =
      if printed_batch_ids == [] do
        {0, 0}
      else
        {pages_val, cost_val} =
          Repo.one(
            from pb in PrintBatch,
              where: pb.id in ^printed_batch_ids,
              select: {coalesce(sum(pb.pages_count), 0), coalesce(sum(pb.total_cost_cents), 0)}
          )

        {to_int(pages_val), to_int(cost_val)}
      end

    legacy_printed_orders =
      Repo.all(
        from o in Order,
          where: o.status in [:printed, :fulfilled] and is_nil(o.print_batch_id),
          preload: [order_items: :sticker]
      )

    legacy_pages = SheetPacker.estimate_pages_for_orders(legacy_printed_orders)
    legacy_cost_cents = legacy_pages * unit_cost_cents

    printed_pages = batched_pages + legacy_pages
    printed_cost_cents = batched_cost_cents + legacy_cost_cents
    total_pages = pending_pages + printed_pages

    merch_cost_cents =
      Repo.one(
        from oi in OrderItem,
          join: o in assoc(oi, :order),
          left_join: s in assoc(oi, :sticker),
          where:
            o.status != :cancelled and
              coalesce(s.product_type, oi.product_type) in ["art", "merch"],
          select:
            coalesce(
              sum(oi.quantity * coalesce(oi.unit_cost_cents, coalesce(s.unit_cost_cents, 0))),
              0
            )
      )
      |> to_int()

    merch_orders_count =
      Repo.one(
        from o in Order,
          join: oi in assoc(o, :order_items),
          left_join: s in assoc(oi, :sticker),
          where: coalesce(s.product_type, oi.product_type) in ["art", "merch"],
          select: count(o.id, :distinct)
      )
      |> to_int()

    pending_merch_orders_count =
      Repo.one(
        from o in Order,
          join: oi in assoc(o, :order_items),
          left_join: s in assoc(oi, :sticker),
          where:
            o.status == :pending and
              coalesce(s.product_type, oi.product_type) in ["art", "merch"],
          select: count(o.id, :distinct)
      )
      |> to_int()

    pending_sticker_orders_count =
      Repo.one(
        from o in Order,
          join: oi in assoc(o, :order_items),
          left_join: s in assoc(oi, :sticker),
          where: o.status == :pending and coalesce(s.product_type, oi.product_type) == "sticker",
          select: count(o.id, :distinct)
      )
      |> to_int()

    preorder_orders_count =
      Repo.one(
        from o in Order,
          join: oi in assoc(o, :order_items),
          join: s in assoc(oi, :sticker),
          where: o.status != :cancelled and s.preorder == true,
          select: count(o.id, :distinct)
      )
      |> to_int()

    postal_orders_count =
      Repo.one(
        from o in Order,
          where: o.delivery_method == "postal",
          select: count(o.id)
      )
      |> to_int()

    shipping_cost_cents =
      Repo.one(
        from o in Order,
          where: o.status != :cancelled,
          select: coalesce(sum(o.shipping_cents), 0)
      )
      |> to_int()

    total_cost_cents =
      pending_cost_cents + printed_cost_cents + merch_cost_cents + shipping_cost_cents

    net_profit_cents = revenue_cents - total_cost_cents
    cash_balance_cents = paid_cents - total_cost_cents

    margin_percent =
      if revenue_cents > 0, do: round(net_profit_cents * 100 / revenue_cents), else: 0

    cost_summary = %{
      sheet_cost_cents: unit_cost_cents,
      pending_pages: pending_pages,
      pending_cost_cents: pending_cost_cents,
      printed_pages: printed_pages,
      printed_cost_cents: printed_cost_cents,
      merch_cost_cents: merch_cost_cents,
      shipping_cost_cents: shipping_cost_cents,
      total_pages: total_pages,
      total_cost_cents: total_cost_cents,
      revenue_cents: revenue_cents,
      paid_cents: paid_cents,
      net_profit_cents: net_profit_cents,
      cash_balance_cents: cash_balance_cents,
      margin_percent: margin_percent
    }

    %{
      all_orders_count: all_orders_count,
      pending_orders_count: pending_orders_count,
      printed_orders_count: printed_orders_count,
      fulfilled_orders_count: fulfilled_orders_count,
      cancelled_orders_count: cancelled_orders_count,
      unpaid_orders_count: unpaid_count,
      paid_orders_count: paid_count,
      merch_orders_count: merch_orders_count,
      pending_merch_orders_count: pending_merch_orders_count,
      pending_sticker_orders_count: pending_sticker_orders_count,
      preorder_orders_count: preorder_orders_count,
      postal_orders_count: postal_orders_count,
      pending_stickers_count: pending_stickers_count,
      estimated_pages: pending_pages,
      payment_summary: payment_summary,
      cost_summary: cost_summary
    }
  end

  defp count_sticker_only_items(orders) when is_list(orders) do
    Enum.reduce(orders, 0, fn order, acc ->
      order_count =
        Enum.reduce(order.order_items || [], 0, fn item, item_acc ->
          if OrderItem.merch_item?(item) do
            item_acc
          else
            item_acc + item.quantity
          end
        end)

      acc + order_count
    end)
  end

  defp to_int(%Decimal{} = val), do: Decimal.to_integer(val)
  defp to_int(val) when is_integer(val), do: val
  defp to_int(_), do: 0
end
