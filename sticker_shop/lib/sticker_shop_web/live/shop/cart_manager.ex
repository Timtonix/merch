defmodule StickerShopWeb.Shop.CartManager do
  @moduledoc """
  Handles cart mutations, localStorage sync/restoration, promo application,
  catalog stream filtering, and order placement for `ShopLive`.
  """

  import Phoenix.Component
  import Phoenix.LiveView
  import StickerShopWeb.Shop.Helpers

  alias StickerShop.Catalog
  alias StickerShop.Catalog.{Formats, Sticker}
  alias StickerShop.Orders
  alias StickerShop.Promotions
  alias StickerShop.Promotions.Promotion

  def apply_filter(socket, category, search_query) do
    filtered =
      filter_stickers(
        socket.assigns.all_stickers,
        category,
        socket.assigns.unlocked_categories,
        socket.assigns.categories_by_slug,
        search_query
      )

    socket
    |> assign(:selected_category, category)
    |> assign(:search_query, search_query)
    |> assign(:filtered_sticker_ids, Enum.map(filtered, & &1.id))
    |> stream(:stickers, filtered, reset: true)
  end

  def bump_quantity(socket, raw_id, format_id, delta) do
    max_q = max_quantity()

    with {id, ""} <- Integer.parse(raw_id),
         %{} = sticker <- Map.get(socket.assigns.stickers_by_id, id) do
      key = {id, format_id}
      stock_cap = Map.get(sticker, :stock_quantity)

      if delta > 0 and is_integer(stock_cap) and stock_cap <= 0 do
        put_flash(socket, :error, "« #{sticker.name} » est épuisé.")
      else
        max_allowed =
          if is_integer(stock_cap), do: min(max_q, max(stock_cap, 0)), else: max_q

        quantities =
          Map.update(socket.assigns.quantities, key, min(max(delta, 0), max_allowed), fn qty ->
            (qty + delta) |> max(0) |> min(max_allowed)
          end)

        socket
        |> assign(:quantities, quantities)
        |> assign_cart(cart_lines(socket.assigns.stickers_by_id, quantities))
        |> push_cart_sync()
        |> assign(:placed_order, nil)
        |> maybe_stream_insert_catalog_sticker(sticker)
      end
    else
      _ -> socket
    end
  end

  def remove_line(socket, raw_id, format_id) do
    with {id, ""} <- Integer.parse(raw_id),
         %{} = sticker <- Map.get(socket.assigns.stickers_by_id, id) do
      quantities = Map.delete(socket.assigns.quantities, {id, format_id})

      socket
      |> assign(:quantities, quantities)
      |> assign_cart(cart_lines(socket.assigns.stickers_by_id, quantities))
      |> push_cart_sync()
      |> maybe_stream_insert_catalog_sticker(sticker)
    else
      _ -> socket
    end
  end

  def restore_cart(socket, raw_items, params) do
    if socket.assigns.quantities != %{} do
      socket
    else
      {quantities, stickers_by_id} =
        raw_items
        |> Enum.take(50)
        |> Enum.reduce({%{}, socket.assigns.stickers_by_id}, fn item, {q_acc, s_acc} ->
          restore_cart_line(item, q_acc, s_acc)
        end)

      raw_promo = Map.get(params, "promo_code")
      active_promotions = Promotions.list_active_promotions()
      raw_lines = cart_lines(stickers_by_id, quantities)

      {applied_code, promo_input, promo_feedback} =
        case Promotion.normalize_code(raw_promo) do
          nil ->
            {nil, "", nil}

          normalized ->
            eval = Promotions.evaluate_cart(raw_lines, active_promotions, normalized)

            if eval.code_status == :valid do
              {eval.code_promo.code, eval.code_promo.code,
               {:ok, promo_applied_feedback(eval.code_promo, eval)}}
            else
              {nil, "", nil}
            end
        end

      socket
      |> assign(:stickers_by_id, stickers_by_id)
      |> assign(:quantities, quantities)
      |> assign(:active_promotions, active_promotions)
      |> assign(:applied_promo_code, applied_code)
      |> assign(:promo_code_input, promo_input)
      |> assign(:promo_feedback, promo_feedback)
      |> assign_cart(raw_lines)
      |> push_cart_sync()
    end
  end

  def apply_promo_code(socket, raw_code) do
    active_promotions = Promotions.list_active_promotions()
    raw_lines = cart_lines(socket.assigns.stickers_by_id, socket.assigns.quantities)

    case Promotion.normalize_code(raw_code) do
      nil ->
        socket
        |> assign(:active_promotions, active_promotions)
        |> assign(:promo_code_input, "")
        |> assign(:applied_promo_code, nil)
        |> assign(:promo_feedback, nil)
        |> assign_cart(raw_lines)

      normalized ->
        eval = Promotions.evaluate_cart(raw_lines, active_promotions, normalized)

        if eval.code_status == :valid do
          feedback_msg = promo_applied_feedback(eval.code_promo, eval)

          socket
          |> assign(:active_promotions, active_promotions)
          |> assign(:promo_code_input, eval.code_promo.code)
          |> assign(:applied_promo_code, eval.code_promo.code)
          |> assign(:promo_feedback, {:ok, feedback_msg})
          |> assign_cart(raw_lines)
          |> push_cart_sync()
        else
          socket
          |> assign(:active_promotions, active_promotions)
          |> assign(:promo_code_input, String.trim(raw_code))
          |> assign(:applied_promo_code, nil)
          |> assign(:promo_feedback, {:error, "Code promo invalide ou expiré."})
          |> assign_cart(raw_lines)
          |> push_cart_sync()
        end
    end
  end

  def remove_promo_code(socket) do
    raw_lines = cart_lines(socket.assigns.stickers_by_id, socket.assigns.quantities)

    socket
    |> assign(:promo_code_input, "")
    |> assign(:applied_promo_code, nil)
    |> assign(:promo_feedback, nil)
    |> assign_cart(raw_lines)
    |> push_cart_sync()
  end

  def place_order(socket, params) do
    changeset = checkout_changeset(params)

    cond do
      socket.assigns.cart_count == 0 ->
        put_flash(socket, :error, "Ajoute au moins un sticker avant de commander.")

      not changeset.valid? ->
        assign(socket, :form, to_form(Map.put(changeset, :action, :validate), as: :checkout))

      true ->
        checkout = Ecto.Changeset.apply_changes(changeset)

        attrs = %{
          customer_name: "#{String.trim(checkout.first_name)} #{String.trim(checkout.last_name)}",
          customer_email: String.trim(checkout.email),
          payment_method: Map.get(checkout, :payment_method),
          promo_code: socket.assigns.applied_promo_code,
          notes: build_order_notes(checkout)
        }

        items =
          Enum.map(socket.assigns.cart_lines, fn line ->
            %{
              sticker_id: line.sticker.id,
              format: line.format.id,
              quantity: line.quantity
            }
          end)

        case Orders.create_order(attrs, items) do
          {:ok, order} ->
            all_stickers = Catalog.list_active_stickers()
            all_merch = Catalog.list_active_merch_items()
            active_promotions = Promotions.list_active_promotions()

            counts =
              compute_category_counts(
                all_stickers,
                socket.assigns.categories,
                socket.assigns.unlocked_categories,
                socket.assigns.categories_by_slug
              )

            custom_map =
              socket.assigns.my_custom_stickers
              |> Enum.filter(& &1.sticker)
              |> Map.new(&{&1.sticker.id, &1.sticker})

            stickers_by_id =
              Map.merge(custom_map, Map.new(all_stickers ++ all_merch, &{&1.id, &1}))

            socket
            |> assign(:all_stickers, all_stickers)
            |> assign(:all_merch, all_merch)
            |> assign(
              :filtered_merch,
              filter_merch_items(all_merch, socket.assigns.gallery_filter)
            )
            |> assign(:stickers_by_id, stickers_by_id)
            |> assign(:active_promotions, active_promotions)
            |> assign(:category_counts, counts)
            |> assign(:quantities, %{})
            |> assign(:applied_promo_code, nil)
            |> assign(:promo_code_input, "")
            |> assign(:promo_feedback, nil)
            |> assign_cart([])
            |> push_cart_sync()
            |> assign(:placed_order, order)
            |> assign(:active_sticker, nil)
            |> assign(:active_custom_sticker, nil)
            |> assign(:form, to_form(checkout_changeset(%{}), as: :checkout))
            |> apply_filter(socket.assigns.selected_category, socket.assigns.search_query)
            |> put_flash(
              :info,
              "Commande ##{order.id} enregistrée ! Un email récapitulatif t'a été envoyé."
            )

          {:error, %Ecto.Changeset{} = order_changeset} ->
            socket
            |> assign(:form, to_form(Map.put(changeset, :action, :validate), as: :checkout))
            |> put_flash(:error, checkout_error_message(order_changeset))

          {:error, :empty_cart} ->
            put_flash(socket, :error, "Ajoute au moins un sticker avant de commander.")

          {:error, {:out_of_stock, item_name}} ->
            all_merch = Catalog.list_active_merch_items()

            stickers_by_id =
              Map.merge(socket.assigns.stickers_by_id, Map.new(all_merch, &{&1.id, &1}))

            socket
            |> assign(:all_merch, all_merch)
            |> assign(
              :filtered_merch,
              filter_merch_items(all_merch, socket.assigns.gallery_filter)
            )
            |> assign(:stickers_by_id, stickers_by_id)
            |> put_flash(
              :error,
              "Stock insuffisant pour « #{item_name} ». Ajuste la quantité dans ton panier."
            )

          {:error, :sticker_unavailable} ->
            put_flash(socket, :error, "Un sticker du panier n'est plus disponible.")

          {:error, _reason} ->
            put_flash(socket, :error, "Impossible d'enregistrer la commande.")
        end
    end
  end

  def assign_cart(socket, raw_lines) do
    active_promotions = Map.get(socket.assigns, :active_promotions, [])
    applied_code = Map.get(socket.assigns, :applied_promo_code)
    eval = Promotions.evaluate_cart(raw_lines, active_promotions, applied_code)

    socket
    |> assign(:cart_lines, eval.lines)
    |> assign(:cart_count, Enum.reduce(eval.lines, 0, &(&1.quantity + &2)))
    |> assign(:cart_subtotal_cents, eval.subtotal_cents)
    |> assign(:cart_discount_cents, eval.discount_cents)
    |> assign(:cart_total_cents, eval.total_cents)
    |> assign(:cart_promo_label, eval.promo_label)
    |> assign(:cart_upsell_hints, eval.upsell_hints)
    |> assign(:eligible_qty_by_promo_id, eval.eligible_qty_by_promo_id)
  end

  def push_cart_sync(socket) do
    items =
      socket.assigns.quantities
      |> Enum.filter(fn {_key, qty} -> qty > 0 end)
      |> Enum.map(fn {{sticker_id, format_id}, qty} ->
        %{sticker_id: sticker_id, format: format_id, quantity: qty}
      end)

    push_event(socket, "cart_updated", %{
      items: items,
      promo_code: socket.assigns.applied_promo_code
    })
  end

  def maybe_stream_insert_catalog_sticker(socket, %{custom: true}), do: socket

  def maybe_stream_insert_catalog_sticker(socket, %{product_type: t}) when t != "sticker",
    do: socket

  def maybe_stream_insert_catalog_sticker(socket, sticker) do
    if socket.assigns.live_action != :customizer and
         sticker.id in socket.assigns.filtered_sticker_ids do
      stream_insert(socket, :stickers, sticker)
    else
      socket
    end
  end

  defp restore_cart_line(item, q_acc, s_acc) when is_map(item) do
    max_q = max_quantity()
    raw_id = Map.get(item, "sticker_id") || Map.get(item, :sticker_id)
    raw_qty = Map.get(item, "quantity") || Map.get(item, :quantity)
    raw_fmt = Map.get(item, "format") || Map.get(item, :format) || Formats.default_id()

    with {id, ""} <- Integer.parse(to_string(raw_id)),
         {qty, ""} when qty > 0 <- Integer.parse(to_string(raw_qty)),
         %Sticker{} = sticker when sticker.active or sticker.custom <-
           Map.get(s_acc, id) || Catalog.get_sticker(id),
         false <- Sticker.out_of_stock?(sticker) do
      fmt = Formats.get_for_sticker(sticker, to_string(raw_fmt))
      stock_cap = Map.get(sticker, :stock_quantity)

      clamped_qty =
        if is_integer(stock_cap),
          do: min(qty, min(max_q, stock_cap)),
          else: min(qty, max_q)

      if clamped_qty > 0 do
        {Map.put(q_acc, {id, fmt.id}, clamped_qty), Map.put(s_acc, id, sticker)}
      else
        {q_acc, s_acc}
      end
    else
      _ -> {q_acc, s_acc}
    end
  end

  defp restore_cart_line(_, q_acc, s_acc), do: {q_acc, s_acc}
end
