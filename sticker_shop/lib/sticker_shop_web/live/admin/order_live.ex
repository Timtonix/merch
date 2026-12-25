defmodule StickerShopWeb.Admin.OrderLive do
  use StickerShopWeb, :live_view

  import StickerShopWeb.Admin.FormParsers

  alias StickerShop.Catalog
  alias StickerShop.CustomStickers
  alias StickerShop.Orders
  alias StickerShop.Orders.{Order, OrderNotifier}
  alias StickerShop.Promotions

  alias StickerShopWeb.Admin.{
    CatalogComponents,
    CatalogHandlers,
    MerchComponents,
    MerchModalComponent,
    OrdersComponents,
    PromoHandlers,
    PromosComponents,
    StickerModalComponent
  }

  @orders_page_size 25

  @impl true
  def mount(_params, _session, socket) do
    categories = Catalog.list_categories()
    stickers = Catalog.list_stickers()
    merch_items = Catalog.list_merch_items()
    all_tags = Catalog.list_all_tags()

    socket =
      socket
      |> assign(:page_title, "Administration · Merch")
      |> assign(:current_scope, nil)
      |> assign(:tab, :orders)
      |> assign(:status_filter, :pending)
      |> assign(:orders_limit, @orders_page_size)
      |> assign(:has_more_orders, false)
      |> refresh_stats()
      |> assign(:admin_order_search, "")
      |> refresh_orders(:pending)
      |> assign(:categories, categories)
      |> assign(:categories_by_slug, Map.new(categories, &{&1.slug, &1}))
      |> assign(:stickers, stickers)
      |> assign(:merch_items, merch_items)
      |> assign(:filtered_merch_items, merch_items)
      |> assign(:admin_merch_filter, "all")
      |> assign(:admin_merch_search, "")
      |> assign(:filtered_admin_stickers, stickers)
      |> assign(:admin_sticker_search, "")
      |> assign(:admin_sticker_category, "all")
      |> assign(:all_tags, all_tags)
      |> assign(:active_admin_sticker, nil)
      |> assign(:active_blocking_orders_count, 0)
      |> assign(:active_merch_orders, [])
      |> assign(:active_order_item_preview, nil)
      |> assign(:active_admin_image_preview, nil)
      |> assign(:edit_sticker_form, nil)
      |> assign(:bonus_stickers, Catalog.list_bonus_stickers())
      |> assign(:pending_custom_submissions, CustomStickers.list_pending_publications())
      |> assign(:promotions, Promotions.list_promotions())
      |> assign(:promo_tiers, [%{"min_qty" => "1", "discount_percent" => "20"}])
      |> assign(:promo_selected_sticker_ids, [])
      |> assign(:detected_image_ratio, nil)
      |> CatalogHandlers.assign_new_sticker_form(%{})
      |> CatalogHandlers.assign_new_merch_form(%{})
      |> CatalogHandlers.assign_new_category_form(%{})
      |> CatalogHandlers.assign_new_bonus_form(%{})
      |> PromoHandlers.assign_new_promo_form(%{})
      |> allow_upload(:sticker_image,
        accept: ~w(.svg .png .jpg .jpeg .webp),
        max_entries: 1,
        max_file_size: 15_000_000
      )
      |> allow_upload(:merch_cover_image,
        accept: ~w(.svg .png .jpg .jpeg .webp),
        max_entries: 1,
        max_file_size: 15_000_000
      )
      |> allow_upload(:edit_merch_cover_image,
        accept: ~w(.svg .png .jpg .jpeg .webp),
        max_entries: 1,
        max_file_size: 15_000_000
      )
      |> allow_upload(:merch_images,
        accept: ~w(.svg .png .jpg .jpeg .webp),
        max_entries: 25,
        max_file_size: 15_000_000
      )
      |> allow_upload(:new_variant_images,
        accept: ~w(.svg .png .jpg .jpeg .webp),
        max_entries: 20,
        max_file_size: 15_000_000
      )
      |> allow_upload(:new_extra_images,
        accept: ~w(.svg .png .jpg .jpeg .webp),
        max_entries: 15,
        max_file_size: 15_000_000
      )
      |> allow_upload(:bonus_image,
        accept: ~w(.svg .png .jpg .jpeg .webp),
        max_entries: 1,
        max_file_size: 15_000_000
      )

    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    tab =
      case params["tab"] do
        "stickers" -> :stickers
        "merch" -> :merch
        "promos" -> :promos
        _ -> :orders
      end

    filter =
      case params["status"] do
        "all" -> :all
        "printed" -> :printed
        "fulfilled" -> :fulfilled
        "cancelled" -> :cancelled
        "unpaid" -> :unpaid
        "paid" -> :paid
        "merch" -> :merch
        "preorder" -> :preorder
        "postal" -> :postal
        _ -> :pending
      end

    socket =
      socket
      |> assign(:tab, tab)
      |> assign(:status_filter, filter)
      |> assign(:orders_limit, @orders_page_size)
      |> refresh_orders(filter)

    socket =
      if tab == :stickers do
        assign(socket, :pending_custom_submissions, CustomStickers.list_pending_publications())
      else
        socket
      end

    {:noreply, socket}
  end

  @impl true
  def handle_event("switch_tab", %{"tab" => tab}, socket) do
    {:noreply, push_patch(socket, to: ~p"/admin?tab=#{tab}")}
  end

  def handle_event("filter_status", %{"status" => status}, socket) do
    {:noreply, push_patch(socket, to: ~p"/admin?tab=orders&status=#{status}")}
  end

  def handle_event("admin_search_orders", %{"query" => query}, socket) do
    {:noreply,
     socket
     |> assign(:admin_order_search, query)
     |> assign(:orders_limit, @orders_page_size)
     |> refresh_orders(socket.assigns.status_filter)}
  end

  def handle_event("clear_order_search", _params, socket) do
    {:noreply,
     socket
     |> assign(:admin_order_search, "")
     |> assign(:orders_limit, @orders_page_size)
     |> refresh_orders(socket.assigns.status_filter)}
  end

  def handle_event("load_more_orders", _params, socket) do
    new_limit = socket.assigns.orders_limit + @orders_page_size

    {:noreply,
     socket
     |> assign(:orders_limit, new_limit)
     |> refresh_orders(socket.assigns.status_filter)}
  end

  def handle_event("update_status", %{"order_id" => id, "status" => status}, socket) do
    with {order_id, ""} <- Integer.parse(id),
         order when not is_nil(order) <- Enum.find(socket.assigns.orders, &(&1.id == order_id)),
         {:ok, status_atom} <- parse_order_status(status),
         {:ok, _updated} <- Orders.update_order_status(order, status_atom) do
      extra_msg =
        cond do
          status_atom == :printed and order.status != :printed and Order.postal?(order) ->
            " (email de préparation envoyé à #{order.customer_email})"

          status_atom == :printed and order.status != :printed ->
            " (email d'impression envoyé à #{order.customer_email})"

          status_atom == :fulfilled and order.status != :fulfilled and Order.postal?(order) ->
            " (email d'expédition envoyé à #{order.customer_email})"

          true ->
            ""
        end

      {:noreply,
       socket
       |> put_flash(
         :info,
         "Statut de la commande ##{order_id} mis à jour : #{status_atom}#{extra_msg}."
       )
       |> refresh_all()}
    else
      {:error, :sticker_deleted} ->
        {:noreply,
         put_flash(
           socket,
           :error,
           "Impossible de réactiver cette commande : un article a été supprimé du catalogue."
         )}

      {:error, {:out_of_stock, item_name}} ->
        {:noreply,
         put_flash(
           socket,
           :error,
           "Impossible de réactiver : stock insuffisant pour « #{item_name} »."
         )}

      _ ->
        {:noreply, put_flash(socket, :error, "Impossible de mettre à jour le statut.")}
    end
  end

  def handle_event("toggle_paid", %{"order_id" => id}, socket) do
    with {order_id, ""} <- Integer.parse(id),
         order when not is_nil(order) <- Enum.find(socket.assigns.orders, &(&1.id == order_id)),
         {:ok, updated} <- Orders.toggle_order_paid(order) do
      msg =
        if updated.paid do
          "Commande ##{order_id} marquée comme payée ✓"
        else
          "Paiement annulé pour la commande ##{order_id}."
        end

      {:noreply,
       socket
       |> put_flash(:info, msg)
       |> refresh_all()}
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Impossible de mettre à jour le paiement.")}
    end
  end

  def handle_event("set_payment_method", %{"order_id" => id, "method" => method}, socket)
      when method in ["cash", "wero", "rib"] do
    with {order_id, ""} <- Integer.parse(id),
         order when not is_nil(order) <- Enum.find(socket.assigns.orders, &(&1.id == order_id)),
         {:ok, _updated} <- Orders.update_order_payment(order, %{payment_method: method}) do
      {:noreply,
       socket
       |> put_flash(
         :info,
         "Moyen de paiement de la commande ##{order_id} : #{payment_method_label(method)}."
       )
       |> refresh_all()}
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Impossible de changer le moyen de paiement.")}
    end
  end

  def handle_event("resend_email", %{"order_id" => id, "type" => type}, socket) do
    with {order_id, ""} <- Integer.parse(id),
         order when not is_nil(order) <- Enum.find(socket.assigns.orders, &(&1.id == order_id)) do
      result =
        case type do
          "printed" -> OrderNotifier.deliver_order_printed(order)
          "shipped" -> OrderNotifier.deliver_order_shipped(order)
          _ -> OrderNotifier.deliver_order_confirmation(order)
        end

      case result do
        {:ok, _} ->
          {:noreply,
           put_flash(
             socket,
             :info,
             "Email (#{type}) renvoyé à #{order.customer_email} pour la commande ##{order.id}."
           )}

        {:error, reason} ->
          {:noreply,
           put_flash(
             socket,
             :error,
             "Erreur lors de l'envoi de l'email : #{inspect(reason)}"
           )}
      end
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Commande introuvable.")}
    end
  end

  def handle_event("update_order_shipping", %{"order_id" => id} = params, socket) do
    with {order_id, ""} <- Integer.parse(id),
         order when not is_nil(order) <- Enum.find(socket.assigns.orders, &(&1.id == order_id)),
         {:ok, shipping_attrs} <- build_shipping_update_attrs(order, params),
         {:ok, _updated} <- Orders.update_order_shipping(order, shipping_attrs) do
      {:noreply,
       socket
       |> put_flash(:info, "Envoi postal mis à jour pour la commande ##{order_id}.")
       |> refresh_all()}
    else
      {:error, %Ecto.Changeset{}} ->
        {:noreply, put_flash(socket, :error, "Valeurs d'envoi postal invalides.")}

      {:error, msg} when is_binary(msg) ->
        {:noreply, put_flash(socket, :error, msg)}

      _ ->
        {:noreply, put_flash(socket, :error, "Impossible de mettre à jour l'envoi postal.")}
    end
  end

  def handle_event("ship_order", %{"order_id" => id} = params, socket) do
    with {order_id, ""} <- Integer.parse(id),
         order when not is_nil(order) <- Enum.find(socket.assigns.orders, &(&1.id == order_id)) do
      opts =
        case Map.fetch(params, "tracking_number") do
          {:ok, tn} -> [tracking_number: tn]
          :error -> []
        end

      case Orders.update_order_status(order, :fulfilled, opts) do
        {:ok, _updated} ->
          {:noreply,
           socket
           |> put_flash(
             :info,
             "Commande ##{order_id} marquée comme expédiée (email envoyé à #{order.customer_email})."
           )
           |> refresh_all()}

        _ ->
          {:noreply, put_flash(socket, :error, "Impossible de marquer la commande expédiée.")}
      end
    else
      _ -> {:noreply, put_flash(socket, :error, "Commande introuvable.")}
    end
  end

  def handle_event("mark_pending_printed", _params, socket) do
    pending_orders = Orders.list_pending_sticker_orders()
    ids = Enum.map(pending_orders, & &1.id)

    case ids do
      [] ->
        {:noreply,
         put_flash(socket, :info, "Aucune commande de stickers en attente d'impression.")}

      _ ->
        {count, _} = Orders.mark_orders_as_printed(ids)

        {:noreply,
         socket
         |> put_flash(
           :info,
           "#{count} commande(s) marquée(s) comme imprimée(s) et notification(s) email envoyée(s)."
         )
         |> refresh_all()}
    end
  end

  def handle_event(
        "open_order_item_preview",
        %{"order_id" => raw_oid, "item_id" => raw_iid},
        socket
      ) do
    with {oid, ""} <- Integer.parse(raw_oid),
         {iid, ""} <- Integer.parse(raw_iid),
         order when not is_nil(order) <- Enum.find(socket.assigns.orders, &(&1.id == oid)),
         item when not is_nil(item) <- Enum.find(order.order_items, &(&1.id == iid)) do
      full_sticker =
        if item.sticker_id, do: Catalog.get_sticker(item.sticker_id) || item.sticker, else: nil

      {:noreply,
       assign(socket, :active_order_item_preview, %{
         order: order,
         item: item,
         sticker: full_sticker
       })}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("close_order_item_preview", _params, socket) do
    {:noreply, assign(socket, :active_order_item_preview, nil)}
  end

  @catalog_events [
    "approve_custom_sticker",
    "reject_custom_sticker",
    "validate_category",
    "save_category",
    "update_category_password",
    "delete_category",
    "validate_bonus",
    "cancel_bonus_upload",
    "save_bonus_sticker",
    "toggle_bonus_sticker",
    "delete_bonus_sticker",
    "optimize_all_uploads",
    "admin_filter_stickers",
    "admin_search_stickers",
    "open_admin_sticker_modal",
    "close_admin_sticker_modal",
    "navigate_admin_sticker",
    "toggle_sticker",
    "delete_sticker",
    "set_sticker_category",
    "start_edit_sticker",
    "validate_edit_sticker",
    "cancel_edit_sticker",
    "toggle_new_sticker_tag",
    "toggle_edit_sticker_tag",
    "auto_ratio_edit_sticker",
    "apply_edit_sticker_size_preset",
    "update_sticker",
    "validate_merch",
    "validate_merch_uploads",
    "admin_filter_merch",
    "admin_search_merch",
    "open_admin_image_preview",
    "close_admin_image_preview",
    "cancel_merch_cover_upload",
    "cancel_edit_merch_cover_upload",
    "cancel_merch_upload",
    "save_merch",
    "update_merch_cover",
    "cancel_variant_upload",
    "add_merch_variants",
    "move_variant",
    "rename_variant",
    "toggle_variant_sold",
    "delete_variant",
    "cancel_extra_image_upload",
    "add_merch_extra_images",
    "remove_merch_extra_image",
    "cancel_upload",
    "detect_image_ratio",
    "validate_sticker",
    "apply_new_sticker_size_preset",
    "save_sticker"
  ]
  @promo_events [
    "validate_promo",
    "add_promo_tier",
    "remove_promo_tier",
    "apply_progressive_preset",
    "select_promo_tag",
    "toggle_promo_sticker",
    "save_promo",
    "toggle_promo",
    "delete_promo"
  ]

  def handle_event(event, params, socket) when event in @catalog_events do
    CatalogHandlers.handle_event(event, params, socket)
  end

  def handle_event(event, params, socket) when event in @promo_events do
    PromoHandlers.handle_event(event, params, socket)
  end

  @impl true
  def handle_info(:refresh_admin_orders, socket) do
    {:noreply, refresh_all(socket)}
  end

  def handle_info(_msg, socket), do: {:noreply, socket}

  defp parse_order_status("pending"), do: {:ok, :pending}
  defp parse_order_status("confirmed"), do: {:ok, :confirmed}
  defp parse_order_status("printed"), do: {:ok, :printed}
  defp parse_order_status("fulfilled"), do: {:ok, :fulfilled}
  defp parse_order_status("cancelled"), do: {:ok, :cancelled}
  defp parse_order_status(_), do: :error

  defp refresh_stats(socket) do
    stats = Orders.dashboard_stats()

    socket
    |> assign(:all_orders_count, stats.all_orders_count)
    |> assign(:pending_orders_count, stats.pending_orders_count)
    |> assign(:printed_orders_count, stats.printed_orders_count)
    |> assign(:fulfilled_orders_count, stats.fulfilled_orders_count)
    |> assign(:cancelled_orders_count, stats.cancelled_orders_count)
    |> assign(:unpaid_orders_count, stats.unpaid_orders_count)
    |> assign(:paid_orders_count, stats.paid_orders_count)
    |> assign(:merch_orders_count, stats.merch_orders_count)
    |> assign(:pending_merch_orders_count, stats.pending_merch_orders_count)
    |> assign(:pending_sticker_orders_count, stats.pending_sticker_orders_count)
    |> assign(:preorder_orders_count, stats.preorder_orders_count)
    |> assign(:postal_orders_count, stats.postal_orders_count)
    |> assign(:payment_summary, stats.payment_summary)
    |> assign(:cost_summary, stats.cost_summary)
    |> assign(:pending_stickers_count, stats.pending_stickers_count)
    |> assign(:estimated_pages, stats.estimated_pages)
  end

  defp refresh_all(socket) do
    socket
    |> refresh_stats()
    |> refresh_orders(socket.assigns.status_filter)
  end

  defp refresh_orders(socket, filter) do
    search = Map.get(socket.assigns, :admin_order_search, "")
    limit = Map.get(socket.assigns, :orders_limit, @orders_page_size)

    base_criteria =
      case filter do
        :all -> []
        :unpaid -> [payment: :unpaid]
        :paid -> [payment: :paid]
        :merch -> [type: :merch]
        :preorder -> [type: :preorder]
        :postal -> [type: :postal]
        status when is_atom(status) -> [status: status]
      end

    criteria =
      base_criteria ++
        [search: search, limit: limit + 1]

    rows = Orders.list_orders(criteria)
    has_more = length(rows) > limit
    orders = Enum.take(rows, limit)

    socket
    |> assign(:orders, orders)
    |> assign(:filtered_orders, orders)
    |> assign(:has_more_orders, has_more)
  end

  defp build_shipping_update_attrs(order, params) do
    attrs =
      if Map.has_key?(params, "tracking_number") do
        %{"tracking_number" => Map.get(params, "tracking_number")}
      else
        %{}
      end

    cond do
      Map.has_key?(params, "shipping_cents") ->
        case Integer.parse(to_string(params["shipping_cents"])) do
          {cents, ""} when cents >= 0 -> {:ok, Map.put(attrs, "shipping_cents", cents)}
          _ -> {:error, "Montant de frais de port invalide."}
        end

      Map.has_key?(params, "shipping_euros") ->
        case parse_optional_non_neg_price_cents(params["shipping_euros"]) do
          {:ok, nil} -> {:ok, Map.put(attrs, "shipping_cents", order.shipping_cents || 0)}
          {:ok, cents} -> {:ok, Map.put(attrs, "shipping_cents", cents)}
          {:error, msg} -> {:error, msg}
        end

      true ->
        {:ok, Map.put(attrs, "shipping_cents", order.shipping_cents || 0)}
    end
  end
end
