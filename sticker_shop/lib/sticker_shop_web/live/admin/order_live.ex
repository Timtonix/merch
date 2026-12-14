defmodule StickerShopWeb.Admin.OrderLive do
  use StickerShopWeb, :live_view

  alias StickerShop.Catalog
  alias StickerShop.Catalog.{Category, Formats, ImageOptimizer, Sticker}
  alias StickerShop.CustomStickers
  alias StickerShop.Orders
  alias StickerShop.Orders.OrderNotifier
  alias StickerShop.Promotions
  alias StickerShop.Promotions.Promotion

  @default_slot_size 60

  @impl true
  def mount(_params, _session, socket) do
    categories = Catalog.list_categories()
    stickers = Catalog.list_stickers()
    all_tags = Catalog.list_all_tags()

    socket =
      socket
      |> assign(:page_title, "Administration · Merch")
      |> assign(:current_scope, nil)
      |> assign(:tab, :orders)
      |> assign(:status_filter, :pending)
      |> refresh_stats()
      |> assign(:admin_order_search, "")
      |> refresh_orders(:pending)
      |> assign(:categories, categories)
      |> assign(:categories_by_slug, Map.new(categories, &{&1.slug, &1}))
      |> assign(:stickers, stickers)
      |> assign(:merch_items, Catalog.list_merch_items())
      |> assign(:filtered_admin_stickers, stickers)
      |> assign(:admin_sticker_search, "")
      |> assign(:admin_sticker_category, "all")
      |> assign(:all_tags, all_tags)
      |> assign(:active_admin_sticker, nil)
      |> assign(:edit_sticker_form, nil)
      |> assign(:bonus_stickers, Catalog.list_bonus_stickers())
      |> assign(:pending_custom_submissions, CustomStickers.list_pending_publications())
      |> assign(:promotions, Promotions.list_promotions())
      |> assign(:promo_tiers, [%{"min_qty" => "1", "discount_percent" => "20"}])
      |> assign(:promo_selected_sticker_ids, [])
      |> assign(:detected_image_ratio, nil)
      |> assign_new_sticker_form(%{})
      |> assign_new_merch_form(%{})
      |> assign_new_category_form(%{})
      |> assign_new_bonus_form(%{})
      |> assign_new_promo_form(%{})
      |> allow_upload(:sticker_image,
        accept: ~w(.svg .png .jpg .jpeg .webp),
        max_entries: 1,
        max_file_size: 15_000_000
      )
      |> allow_upload(:merch_images,
        accept: ~w(.svg .png .jpg .jpeg .webp),
        max_entries: 5,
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
        _ -> :pending
      end

    socket =
      socket
      |> assign(:tab, tab)
      |> assign(:status_filter, filter)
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
    filtered = visible_orders(socket.assigns.orders, query)

    {:noreply,
     socket
     |> assign(:admin_order_search, query)
     |> assign(:filtered_orders, filtered)}
  end

  def handle_event("clear_order_search", _params, socket) do
    {:noreply,
     socket
     |> assign(:admin_order_search, "")
     |> assign(:filtered_orders, socket.assigns.orders)}
  end

  def handle_event("update_status", %{"order_id" => id, "status" => status}, socket) do
    with {order_id, ""} <- Integer.parse(id),
         order when not is_nil(order) <- Enum.find(socket.assigns.orders, &(&1.id == order_id)),
         status_atom when status_atom in [:pending, :confirmed, :printed, :fulfilled, :cancelled] <-
           String.to_existing_atom(status),
         {:ok, _updated} <- Orders.update_order_status(order, status_atom) do
      extra_msg =
        if status_atom == :printed and order.status != :printed do
          " (email d'impression envoyé à #{order.customer_email})"
        else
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

  def handle_event("mark_pending_printed", _params, socket) do
    pending_orders = Orders.list_pending_orders()
    ids = Enum.map(pending_orders, & &1.id)

    case ids do
      [] ->
        {:noreply,
         put_flash(socket, :info, "Aucune commande en attente à marquer comme imprimée.")}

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

  def handle_event("approve_custom_sticker", %{"custom_id" => raw_id} = params, socket) do
    with {custom_id, ""} <- Integer.parse(raw_id),
         {:ok, updated_cs} <- CustomStickers.approve_publication(custom_id, params) do
      cat_label =
        sticker_category_badge(socket.assigns.categories_by_slug, updated_cs.sticker.category)

      {:noreply,
       socket
       |> put_flash(
         :info,
         "Sticker « #{updated_cs.sticker.name} » publié dans « #{cat_label} » !"
       )
       |> refresh_stickers()}
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Impossible de publier ce sticker.")}
    end
  end

  def handle_event("reject_custom_sticker", %{"custom_id" => raw_id}, socket) do
    with {custom_id, ""} <- Integer.parse(raw_id),
         {:ok, _updated} <- CustomStickers.reject_publication(custom_id) do
      {:noreply,
       socket
       |> put_flash(
         :info,
         "Proposition refusée (le créateur peut toujours le commander en privé)."
       )
       |> refresh_stickers()}
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Proposition introuvable.")}
    end
  end

  # --- Gestion des Catégories ---

  def handle_event("validate_category", %{"new_category" => params}, socket) do
    {:noreply, assign_new_category_form(socket, params)}
  end

  def handle_event("save_category", %{"new_category" => params}, socket) do
    case Catalog.create_category(params) do
      {:ok, category} ->
        mode_label = if Category.protected?(category), do: "privée 🔒", else: "publique"

        {:noreply,
         socket
         |> put_flash(:info, "Catégorie « #{category.name} » (#{mode_label}) créée !")
         |> refresh_categories()
         |> assign_new_category_form(%{})}

      {:error, changeset} ->
        msg =
          changeset
          |> Ecto.Changeset.traverse_errors(fn {m, _} -> m end)
          |> Enum.map(fn {k, v} -> "#{k}: #{Enum.join(v, ", ")}" end)
          |> Enum.join(" · ")

        {:noreply,
         socket
         |> put_flash(:error, "Impossible de créer la catégorie (#{msg}).")
         |> assign_new_category_form(params)}
    end
  end

  def handle_event(
        "update_category_password",
        %{"category_id" => raw_id, "password" => pwd},
        socket
      ) do
    with {id, ""} <- Integer.parse(raw_id),
         %Category{} = cat <- Catalog.get_category(id),
         {:ok, updated} <- Catalog.update_category(cat, %{password: pwd}) do
      status =
        if Category.protected?(updated),
          do: "protégée par mot de passe 🔒",
          else: "publique (sans mot de passe)"

      {:noreply,
       socket
       |> put_flash(:info, "Catégorie « #{updated.name} » désormais #{status}.")
       |> refresh_categories()}
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Impossible de modifier la catégorie.")}
    end
  end

  def handle_event("delete_category", %{"id" => raw_id}, socket) do
    with {id, ""} <- Integer.parse(raw_id),
         %Category{} = cat <- Catalog.get_category(id) do
      case Catalog.delete_category(cat) do
        {:ok, deleted} ->
          {:noreply,
           socket
           |> put_flash(
             :info,
             "Catégorie « #{deleted.name} » supprimée (ses stickers ont été basculés en Général)."
           )
           |> refresh_categories()
           |> refresh_stickers()}

        {:error, :cannot_delete_default} ->
          {:noreply,
           put_flash(
             socket,
             :error,
             "La catégorie par défaut Général ne peut pas être supprimée."
           )}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Erreur lors de la suppression de la catégorie.")}
      end
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Catégorie introuvable.")}
    end
  end

  # --- Gestion des Stickers Bonus (remplissage marges A4) ---

  def handle_event("validate_bonus", %{"new_bonus" => params}, socket) do
    {:noreply, assign_new_bonus_form(socket, params)}
  end

  def handle_event("cancel_bonus_upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :bonus_image, ref)}
  end

  def handle_event("save_bonus_sticker", %{"new_bonus" => params}, socket) do
    uploaded_files =
      consume_uploaded_entries(socket, :bonus_image, fn %{path: path}, entry ->
        ext = Path.extname(entry.client_name) |> String.downcase()
        timestamp = System.system_time(:millisecond)
        random_suffix = Base.url_encode64(:crypto.strong_rand_bytes(6), padding: false)
        clean_ext = if ext in ~w(.svg .png .jpg .jpeg .webp), do: ext, else: ".png"
        filename = "bonus_#{timestamp}_#{random_suffix}#{clean_ext}"

        ImageOptimizer.save_uploaded_sticker(path, filename)
      end)

    image_path = List.first(uploaded_files)

    with name when is_binary(name) and byte_size(name) > 0 <- String.trim(params["name"] || ""),
         {width_mm, ""} <- Integer.parse(params["width_mm"] || "80"),
         {height_mm, ""} <- Integer.parse(params["height_mm"] || "18"),
         true <- not is_nil(image_path) do
      attrs = %{
        name: name,
        image_path: image_path,
        width_mm: width_mm,
        height_mm: height_mm,
        active: true
      }

      case Catalog.create_bonus_sticker(attrs) do
        {:ok, created} ->
          {:noreply,
           socket
           |> put_flash(
             :info,
             "Sticker bonus « #{created.name} » (#{created.width_mm}×#{created.height_mm} mm) ajouté !"
           )
           |> assign(:bonus_stickers, Catalog.list_bonus_stickers())
           |> assign_new_bonus_form(%{})}

        {:error, _changeset} ->
          remove_uploaded_file(image_path)

          {:noreply,
           socket
           |> put_flash(:error, "Vérifie le nom et les dimensions (entre 10 et 200 mm).")
           |> assign_new_bonus_form(params)}
      end
    else
      false ->
        {:noreply,
         socket
         |> put_flash(:error, "Merci de téléverser une image pour le sticker bonus.")
         |> assign_new_bonus_form(params)}

      _ ->
        remove_uploaded_file(image_path)

        {:noreply,
         socket
         |> put_flash(:error, "Vérifie les informations du sticker bonus (nom et dimensions).")
         |> assign_new_bonus_form(params)}
    end
  end

  def handle_event("toggle_bonus_sticker", %{"id" => raw_id}, socket) do
    with {id, ""} <- Integer.parse(raw_id),
         bonus when not is_nil(bonus) <- Catalog.get_bonus_sticker(id),
         {:ok, updated} <- Catalog.toggle_bonus_sticker_active(bonus) do
      status_label = if updated.active, do: "activé", else: "désactivé"

      {:noreply,
       socket
       |> put_flash(:info, "Sticker bonus « #{updated.name} » #{status_label}.")
       |> assign(:bonus_stickers, Catalog.list_bonus_stickers())}
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Impossible de modifier ce sticker bonus.")}
    end
  end

  def handle_event("delete_bonus_sticker", %{"id" => raw_id}, socket) do
    with {id, ""} <- Integer.parse(raw_id),
         bonus when not is_nil(bonus) <- Catalog.get_bonus_sticker(id),
         {:ok, deleted} <- Catalog.delete_bonus_sticker(bonus) do
      remove_uploaded_file(deleted.image_path)

      {:noreply,
       socket
       |> put_flash(:info, "Sticker bonus « #{deleted.name} » supprimé.")
       |> assign(:bonus_stickers, Catalog.list_bonus_stickers())}
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Sticker bonus introuvable.")}
    end
  end

  # --- Optimisation & Miniatures WebP ---

  def handle_event("optimize_all_uploads", _params, socket) do
    {:ok, stats} = ImageOptimizer.optimize_all_uploads()

    {:noreply,
     put_flash(
       socket,
       :info,
       "Optimisation terminée : #{stats.thumbnails_created} miniature(s) WebP générée(s), #{stats.optimized} image(s) lourde(s) compressée(s)."
     )}
  end

  # --- Gestion des Stickers (Grille compacte + Popup & Tags) ---

  def handle_event("admin_filter_stickers", %{"category" => cat}, socket) do
    filtered =
      filter_admin_stickers(
        socket.assigns.stickers,
        cat,
        socket.assigns.admin_sticker_search
      )

    {:noreply,
     socket
     |> assign(:admin_sticker_category, cat)
     |> assign(:filtered_admin_stickers, filtered)}
  end

  def handle_event("admin_search_stickers", %{"query" => query}, socket) do
    filtered =
      filter_admin_stickers(
        socket.assigns.stickers,
        socket.assigns.admin_sticker_category,
        query
      )

    {:noreply,
     socket
     |> assign(:admin_sticker_search, query)
     |> assign(:filtered_admin_stickers, filtered)}
  end

  def handle_event("open_admin_sticker_modal", %{"id" => raw_id}, socket) do
    open_admin_sticker_modal(raw_id, socket)
  end

  def handle_event("close_admin_sticker_modal", _params, socket) do
    {:noreply,
     socket
     |> assign(:active_admin_sticker, nil)
     |> assign(:edit_sticker_form, nil)}
  end

  def handle_event("navigate_admin_sticker", %{"dir" => dir}, socket)
      when dir in ["prev", "next"] do
    list = socket.assigns.filtered_admin_stickers
    active = socket.assigns.active_admin_sticker

    if is_nil(active) or length(list) <= 1 do
      {:noreply, socket}
    else
      total = length(list)
      idx = Enum.find_index(list, &(&1.id == active.id)) || 0
      step = if dir == "prev", do: -1, else: 1
      next_idx = Integer.mod(idx + step, total)
      next_sticker = Enum.at(list, next_idx)

      {:noreply, assign_admin_modal_sticker(socket, next_sticker)}
    end
  end

  def handle_event("toggle_sticker", %{"id" => id}, socket) do
    with {sticker_id, ""} <- Integer.parse(id),
         sticker when not is_nil(sticker) <- Catalog.get_sticker(sticker_id),
         {:ok, updated} <- Catalog.toggle_sticker_active(sticker) do
      status_label = if updated.active, do: "activé", else: "désactivé"

      {:noreply,
       socket
       |> put_flash(:info, "Sticker « #{updated.name} » #{status_label}.")
       |> refresh_stickers()}
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Erreur lors de la modification du sticker.")}
    end
  end

  def handle_event("delete_sticker", %{"id" => id}, socket) do
    with {sticker_id, ""} <- Integer.parse(id),
         sticker when not is_nil(sticker) <- Catalog.get_sticker(sticker_id) do
      case Catalog.delete_sticker(sticker) do
        {:ok, deleted_sticker} ->
          remove_uploaded_file(deleted_sticker.image_path)
          Enum.each(deleted_sticker.extra_images || [], &remove_uploaded_file/1)

          msg =
            if Sticker.merch_item?(deleted_sticker),
              do: "Article supprimé du catalogue.",
              else: "Sticker supprimé du catalogue."

          {:noreply,
           socket
           |> put_flash(:info, msg)
           |> assign(:active_admin_sticker, nil)
           |> assign(:edit_sticker_form, nil)
           |> refresh_stickers()}

        {:error, _changeset} ->
          {:noreply,
           put_flash(
             socket,
             :error,
             "Impossible de supprimer ce sticker car des commandes y sont associées. Tu peux le désactiver."
           )}
      end
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Sticker introuvable.")}
    end
  end

  def handle_event("set_sticker_category", %{"id" => id, "category" => category_slug}, socket) do
    with {sticker_id, ""} <- Integer.parse(id),
         sticker when not is_nil(sticker) <- Catalog.get_sticker(sticker_id),
         %Category{} = cat <- Map.get(socket.assigns.categories_by_slug, category_slug),
         {:ok, updated} <- Catalog.update_sticker(sticker, %{category: cat.slug}) do
      label = category_badge_label(cat)

      {:noreply,
       socket
       |> put_flash(:info, "Catégorie de « #{updated.name} » mise à jour : #{label}.")
       |> refresh_stickers()}
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Impossible de modifier la catégorie.")}
    end
  end

  def handle_event("start_edit_sticker", %{"id" => raw_id}, socket) do
    open_admin_sticker_modal(raw_id, socket)
  end

  def handle_event("validate_edit_sticker", %{"edit_sticker" => params}, socket) do
    {:noreply, assign(socket, :edit_sticker_form, to_form(params, as: :edit_sticker))}
  end

  def handle_event("cancel_edit_sticker", _params, socket) do
    {:noreply,
     socket
     |> assign(:active_admin_sticker, nil)
     |> assign(:edit_sticker_form, nil)}
  end

  def handle_event("toggle_new_sticker_tag", %{"tag" => tag}, socket) do
    params = socket.assigns.new_sticker_form.params
    updated_tags = toggle_tag_in_string(Map.get(params, "tags", ""), tag)
    {:noreply, assign_new_sticker_form(socket, Map.put(params, "tags", updated_tags))}
  end

  def handle_event("toggle_edit_sticker_tag", %{"tag" => tag}, socket) do
    if socket.assigns.edit_sticker_form do
      params = socket.assigns.edit_sticker_form.params
      updated_tags = toggle_tag_in_string(Map.get(params, "tags", ""), tag)
      updated_params = Map.put(params, "tags", updated_tags)
      {:noreply, assign(socket, :edit_sticker_form, to_form(updated_params, as: :edit_sticker))}
    else
      {:noreply, socket}
    end
  end

  def handle_event("auto_ratio_edit_sticker", %{"id" => raw_id}, socket) do
    with {sticker_id, ""} <- Integer.parse(raw_id),
         %{} = sticker <- Catalog.get_sticker(sticker_id),
         {:ok, {img_w, img_h}} <- ImageOptimizer.detect_trimmed_dimensions(sticker.image_path) do
      cur_params =
        if socket.assigns.edit_sticker_form do
          socket.assigns.edit_sticker_form.params
        else
          %{}
        end

      cur_w =
        case Integer.parse(to_string(Map.get(cur_params, "width_mm", sticker.width_mm))) do
          {w, ""} when w >= 10 -> w
          _ -> sticker.width_mm
        end

      new_h = round(cur_w * img_h / img_w) |> max(10) |> min(286)
      updated_params = Map.put(cur_params, "height_mm", Integer.to_string(new_h))

      {:noreply,
       socket
       |> assign(:edit_sticker_form, to_form(updated_params, as: :edit_sticker))
       |> put_flash(
         :info,
         "Hauteur ajustée automatiquement à #{new_h} mm selon le ratio réel de l'image."
       )}
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Impossible de détecter les dimensions de l'image.")}
    end
  end

  def handle_event("apply_edit_sticker_size_preset", %{"max_mm" => raw_mm}, socket) do
    with {max_mm, ""} <- Integer.parse(raw_mm),
         true <- max_mm in [40, 60, 80, 100, 120],
         %{} = sticker <- socket.assigns.active_admin_sticker,
         %{} = form <- socket.assigns.edit_sticker_form do
      cur_params = form.params

      ratio =
        case ImageOptimizer.detect_trimmed_dimensions(sticker.image_path) do
          {:ok, {img_w, img_h}} when img_w > 0 and img_h > 0 ->
            img_w / img_h

          _ ->
            current_form_ratio(cur_params, sticker.width_mm / max(sticker.height_mm, 1))
        end

      {w, h} = scale_to_max_side(ratio, max_mm)

      updated_params =
        cur_params
        |> Map.put("width_mm", Integer.to_string(w))
        |> Map.put("height_mm", Integer.to_string(h))

      {:noreply, assign(socket, :edit_sticker_form, to_form(updated_params, as: :edit_sticker))}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("update_sticker", %{"sticker_id" => raw_id, "edit_sticker" => params}, socket) do
    with {sticker_id, ""} <- Integer.parse(raw_id),
         %{} = sticker <- Catalog.get_sticker(sticker_id),
         name when is_binary(name) and byte_size(name) > 0 <- String.trim(params["name"] || ""),
         {:ok, price_cents} <- parse_price_cents(params["price_euros"]) do
      attrs_result =
        if Sticker.merch_item?(sticker) do
          with {:ok, unit_cost_cents} <- parse_optional_price_cents(params["unit_cost_euros"]),
               {:ok, stock_qty} <- parse_optional_stock(params["stock_quantity"]) do
            {:ok,
             %{
               name: name,
               product_type:
                 if(params["product_type"] in ["art", "merch"],
                   do: params["product_type"],
                   else: sticker.product_type
                 ),
               unit_price_cents: price_cents,
               unit_cost_cents: unit_cost_cents,
               stock_quantity: stock_qty,
               preorder: params["preorder"] == "true",
               preorder_note: String.trim(params["preorder_note"] || ""),
               dimensions_label: String.trim(params["dimensions_label"] || ""),
               technique: String.trim(params["technique"] || ""),
               edition_label: String.trim(params["edition_label"] || ""),
               description: String.trim(params["description"] || ""),
               tags: Sticker.parse_tags(params["tags"] || "")
             }}
          end
        else
          with {width_mm, ""} <- Integer.parse(params["width_mm"] || ""),
               {height_mm, ""} <- Integer.parse(params["height_mm"] || "") do
            {:ok,
             %{
               name: name,
               unit_price_cents: price_cents,
               width_mm: width_mm,
               height_mm: height_mm,
               single_size_only: params["single_size_only"] == "true",
               tags: Sticker.parse_tags(params["tags"] || "")
             }}
          else
            _ -> {:error, "Vérifie le nom, le prix et les dimensions saisis."}
          end
        end

      with {:ok, attrs} <- attrs_result,
           {:ok, updated} <- Catalog.update_sticker(sticker, attrs) do
        {:noreply,
         socket
         |> put_flash(
           :info,
           "« #{updated.name} » mis à jour (#{Catalog.format_price_cents(updated.unit_price_cents)})."
         )
         |> assign(:active_admin_sticker, nil)
         |> assign(:edit_sticker_form, nil)
         |> refresh_stickers()}
      else
        {:error, reason} when is_binary(reason) ->
          {:noreply,
           socket
           |> put_flash(:error, reason)
           |> assign(:edit_sticker_form, to_form(params, as: :edit_sticker))}

        {:error, changeset} ->
          msg =
            changeset
            |> Ecto.Changeset.traverse_errors(fn {m, _} -> m end)
            |> Enum.map(fn {k, v} -> "#{k}: #{Enum.join(v, ", ")}" end)
            |> Enum.join(" · ")

          {:noreply,
           socket
           |> put_flash(:error, "Impossible de modifier cet article (#{msg}).")
           |> assign(:edit_sticker_form, to_form(params, as: :edit_sticker))}
      end
    else
      {:error, reason} ->
        {:noreply,
         socket
         |> put_flash(:error, reason)
         |> assign(:edit_sticker_form, to_form(params, as: :edit_sticker))}

      _ ->
        {:noreply,
         socket
         |> put_flash(:error, "Vérifie le nom et le prix saisis.")
         |> assign(:edit_sticker_form, to_form(params, as: :edit_sticker))}
    end
  end

  def handle_event("validate_merch", %{"new_merch" => params}, socket) do
    {:noreply, assign_new_merch_form(socket, params)}
  end

  def handle_event("cancel_merch_upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :merch_images, ref)}
  end

  def handle_event("save_merch", %{"new_merch" => params}, socket) do
    uploaded_files =
      consume_uploaded_entries(socket, :merch_images, fn %{path: path}, entry ->
        ext = Path.extname(entry.client_name) |> String.downcase()
        timestamp = System.system_time(:millisecond)
        random_suffix = Base.url_encode64(:crypto.strong_rand_bytes(6), padding: false)
        clean_ext = if ext in ~w(.svg .png .jpg .jpeg .webp), do: ext, else: ".png"
        filename = "merch_#{timestamp}_#{random_suffix}#{clean_ext}"

        ImageOptimizer.save_uploaded_sticker(path, filename)
      end)

    main_image = List.first(uploaded_files)
    extra_images = Enum.drop(uploaded_files, 1)

    product_type =
      if params["product_type"] in ["art", "merch"], do: params["product_type"], else: "art"

    with name when is_binary(name) and byte_size(name) > 0 <- String.trim(params["name"] || ""),
         {:ok, price_cents} <- parse_price_cents(params["price_euros"]),
         {:ok, unit_cost_cents} <- parse_optional_price_cents(params["unit_cost_euros"]),
         {:ok, stock_qty} <- parse_optional_stock(params["stock_quantity"]),
         true <- not is_nil(main_image) do
      attrs = %{
        name: name,
        product_type: product_type,
        unit_price_cents: price_cents,
        unit_cost_cents: unit_cost_cents,
        stock_quantity: stock_qty,
        preorder: params["preorder"] == "true",
        preorder_note: String.trim(params["preorder_note"] || ""),
        dimensions_label: String.trim(params["dimensions_label"] || ""),
        technique: String.trim(params["technique"] || ""),
        edition_label: String.trim(params["edition_label"] || ""),
        description: String.trim(params["description"] || ""),
        tags: Sticker.parse_tags(params["tags"] || ""),
        image_path: main_image,
        extra_images: extra_images,
        width_mm: 200,
        height_mm: 200,
        single_size_only: true,
        category: "general",
        active: true
      }

      case Catalog.create_sticker(attrs) do
        {:ok, created} ->
          {:noreply,
           socket
           |> put_flash(:info, "Pièce « #{created.name} » ajoutée à la galerie !")
           |> refresh_stickers()
           |> assign_new_merch_form(%{})}

        {:error, _changeset} ->
          Enum.each(uploaded_files, &remove_uploaded_file/1)

          {:noreply,
           socket
           |> put_flash(:error, "Impossible de créer la pièce. Vérifie les champs.")
           |> assign_new_merch_form(params)}
      end
    else
      false ->
        {:noreply,
         socket
         |> put_flash(:error, "Ajoute au moins une photo pour la pièce.")
         |> assign_new_merch_form(params)}

      {:error, reason} ->
        Enum.each(uploaded_files, &remove_uploaded_file/1)

        {:noreply,
         socket
         |> put_flash(:error, reason)
         |> assign_new_merch_form(params)}

      _ ->
        Enum.each(uploaded_files, &remove_uploaded_file/1)

        {:noreply,
         socket
         |> put_flash(:error, "Vérifie le nom et le prix de la pièce.")
         |> assign_new_merch_form(params)}
    end
  end

  def handle_event("cancel_upload", %{"ref" => ref}, socket) do
    {:noreply,
     socket
     |> assign(:detected_image_ratio, nil)
     |> cancel_upload(:sticker_image, ref)}
  end

  def handle_event("detect_image_ratio", %{"width" => w, "height" => h}, socket)
      when is_number(w) and is_number(h) and w > 0 and h > 0 do
    ratio = w / h
    {suggested_w, suggested_h} = suggest_dimensions_from_ratio(ratio)

    updated_params =
      socket.assigns.new_sticker_form.params
      |> Map.put("width_mm", Integer.to_string(suggested_w))
      |> Map.put("height_mm", Integer.to_string(suggested_h))

    {:noreply,
     socket
     |> assign(:detected_image_ratio, Float.round(ratio, 3))
     |> assign_new_sticker_form(updated_params)}
  end

  def handle_event("detect_image_ratio", _params, socket), do: {:noreply, socket}

  def handle_event("validate_sticker", %{"new_sticker" => params}, socket) do
    ratio = socket.assigns.detected_image_ratio
    prev_params = socket.assigns.new_sticker_form.params
    keep_ratio? = Map.get(params, "keep_ratio") == "true"

    adjusted_params =
      if keep_ratio? and is_float(ratio) and ratio > 0 do
        adjust_dimensions_by_ratio(params, prev_params, ratio)
      else
        params
      end

    {:noreply, assign_new_sticker_form(socket, adjusted_params)}
  end

  def handle_event("apply_new_sticker_size_preset", %{"max_mm" => raw_mm}, socket) do
    with {max_mm, ""} <- Integer.parse(raw_mm),
         true <- max_mm in [40, 60, 80, 100, 120] do
      cur_params = socket.assigns.new_sticker_form.params

      ratio =
        socket.assigns.detected_image_ratio ||
          current_form_ratio(cur_params, 1.0)

      {w, h} = scale_to_max_side(ratio, max_mm)

      updated_params =
        cur_params
        |> Map.put("width_mm", Integer.to_string(w))
        |> Map.put("height_mm", Integer.to_string(h))

      {:noreply, assign_new_sticker_form(socket, updated_params)}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("save_sticker", %{"new_sticker" => params}, socket) do
    uploaded_files =
      consume_uploaded_entries(socket, :sticker_image, fn %{path: path}, entry ->
        ext = Path.extname(entry.client_name) |> String.downcase()
        timestamp = System.system_time(:millisecond)
        random_suffix = Base.url_encode64(:crypto.strong_rand_bytes(6), padding: false)
        clean_ext = if ext in ~w(.svg .png .jpg .jpeg .webp), do: ext, else: ".png"
        filename = "sticker_#{timestamp}_#{random_suffix}#{clean_ext}"

        ImageOptimizer.save_uploaded_sticker(path, filename)
      end)

    image_path = List.first(uploaded_files)

    requested_cat = params["category"] || "general"

    category =
      if Map.has_key?(socket.assigns.categories_by_slug, requested_cat) do
        requested_cat
      else
        "general"
      end

    with {:ok, price_cents} <- parse_price_cents(params["price_euros"]),
         name when is_binary(name) and byte_size(name) > 0 <- String.trim(params["name"] || ""),
         {width_mm, ""} <- Integer.parse(params["width_mm"] || "#{@default_slot_size}"),
         {height_mm, ""} <- Integer.parse(params["height_mm"] || "#{@default_slot_size}"),
         true <- not is_nil(image_path) do
      attrs = %{
        name: name,
        category: category,
        unit_price_cents: price_cents,
        image_path: image_path,
        width_mm: width_mm,
        height_mm: height_mm,
        single_size_only: params["single_size_only"] == "true",
        tags: Sticker.parse_tags(params["tags"] || ""),
        active: true
      }

      case Catalog.create_sticker(attrs) do
        {:ok, new_sticker} ->
          {:noreply,
           socket
           |> put_flash(:info, "Nouveau sticker « #{new_sticker.name} » ajouté au catalogue !")
           |> refresh_stickers()
           |> assign(:detected_image_ratio, nil)
           |> assign_new_sticker_form(%{})}

        {:error, changeset} ->
          remove_uploaded_file(image_path)

          {:noreply,
           socket
           |> put_flash(
             :error,
             "Erreur dans les champs du sticker : #{inspect(changeset.errors)}"
           )
           |> assign_new_sticker_form(params)}
      end
    else
      false ->
        {:noreply,
         socket
         |> put_flash(:error, "Merci de téléverser un fichier image (SVG, PNG ou JPG).")
         |> assign_new_sticker_form(params)}

      {:error, reason} ->
        remove_uploaded_file(image_path)

        {:noreply,
         socket
         |> put_flash(:error, reason)
         |> assign_new_sticker_form(params)}

      _ ->
        remove_uploaded_file(image_path)

        {:noreply,
         socket
         |> put_flash(:error, "Vérifie les informations saisies (nom, prix et dimensions).")
         |> assign_new_sticker_form(params)}
    end
  end

  # --- Gestion des Promos, Tarifs Dégressifs & Codes ---

  def handle_event("validate_promo", %{"new_promo" => params}, socket) do
    tiers = extract_tiers_from_params(params["tiers"], socket.assigns.promo_tiers)

    {:noreply,
     socket
     |> assign(:promo_tiers, tiers)
     |> assign_new_promo_form(params)}
  end

  def handle_event("add_promo_tier", _params, socket) do
    tiers = socket.assigns.promo_tiers

    last_qty =
      tiers
      |> Enum.map(fn t ->
        case Integer.parse(to_string(Map.get(t, "min_qty", "0"))) do
          {n, ""} -> n
          _ -> 0
        end
      end)
      |> Enum.max(fn -> 0 end)

    new_tier = %{
      "min_qty" => Integer.to_string(max(1, last_qty + 5)),
      "discount_percent" => "20"
    }

    {:noreply, assign(socket, :promo_tiers, tiers ++ [new_tier])}
  end

  def handle_event("remove_promo_tier", %{"index" => raw_idx}, socket) do
    tiers = socket.assigns.promo_tiers

    case Integer.parse(raw_idx) do
      {idx, ""} when length(tiers) > 1 ->
        {:noreply, assign(socket, :promo_tiers, List.delete_at(tiers, idx))}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("apply_progressive_preset", _params, socket) do
    preset = [
      %{"min_qty" => "5", "discount_percent" => "20"},
      %{"min_qty" => "10", "discount_percent" => "35"},
      %{"min_qty" => "20", "discount_percent" => "50"}
    ]

    {:noreply, assign(socket, :promo_tiers, preset)}
  end

  def handle_event("select_promo_tag", %{"tag" => tag}, socket) do
    params =
      socket.assigns.new_promo_form.params
      |> Map.put("scope_type", "tag")
      |> Map.put("target_tag", tag)

    {:noreply, assign_new_promo_form(socket, params)}
  end

  def handle_event("toggle_promo_sticker", %{"id" => raw_id}, socket) do
    case Integer.parse(raw_id) do
      {id, ""} ->
        ids = socket.assigns.promo_selected_sticker_ids

        updated =
          if id in ids do
            List.delete(ids, id)
          else
            ids ++ [id]
          end

        {:noreply, assign(socket, :promo_selected_sticker_ids, updated)}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("save_promo", %{"new_promo" => params}, socket) do
    tiers = extract_tiers_from_params(params["tiers"], socket.assigns.promo_tiers)
    auto_apply = params["auto_apply"] == "true"

    attrs = %{
      name: params["name"],
      code: if(auto_apply, do: nil, else: params["code"]),
      auto_apply: auto_apply,
      scope_type: params["scope_type"] || "tag",
      target_tag: params["target_tag"],
      target_sticker_ids: socket.assigns.promo_selected_sticker_ids,
      tiers: tiers,
      active: true
    }

    case Promotions.create_promotion(attrs) do
      {:ok, promo} ->
        kind_label = if promo.auto_apply, do: "Automatique", else: "Code #{promo.code}"

        {:noreply,
         socket
         |> put_flash(:info, "Offre « #{promo.name} » (#{kind_label}) créée !")
         |> assign(:promotions, Promotions.list_promotions())
         |> assign(:promo_tiers, [%{"min_qty" => "1", "discount_percent" => "20"}])
         |> assign(:promo_selected_sticker_ids, [])
         |> assign_new_promo_form(%{})}

      {:error, changeset} ->
        msg =
          changeset
          |> Ecto.Changeset.traverse_errors(fn {m, _} -> m end)
          |> Enum.map(fn {k, v} -> "#{k}: #{Enum.join(v, ", ")}" end)
          |> Enum.join(" · ")

        {:noreply,
         socket
         |> put_flash(:error, "Impossible de créer l'offre (#{msg}).")
         |> assign(:promo_tiers, tiers)
         |> assign_new_promo_form(params)}
    end
  end

  def handle_event("toggle_promo", %{"id" => raw_id}, socket) do
    with {id, ""} <- Integer.parse(raw_id),
         promo when not is_nil(promo) <- Promotions.get_promotion(id),
         {:ok, updated} <- Promotions.toggle_promotion_active(promo) do
      status = if updated.active, do: "activée", else: "désactivée"

      {:noreply,
       socket
       |> put_flash(:info, "Offre « #{updated.name} » #{status}.")
       |> assign(:promotions, Promotions.list_promotions())}
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Impossible de modifier cette offre.")}
    end
  end

  def handle_event("delete_promo", %{"id" => raw_id}, socket) do
    with {id, ""} <- Integer.parse(raw_id),
         promo when not is_nil(promo) <- Promotions.get_promotion(id),
         {:ok, deleted} <- Promotions.delete_promotion(promo) do
      {:noreply,
       socket
       |> put_flash(:info, "Offre « #{deleted.name} » supprimée.")
       |> assign(:promotions, Promotions.list_promotions())}
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Offre introuvable.")}
    end
  end

  def effective_payment_method(order) do
    cond do
      order.payment_method in ["cash", "wero", "rib"] ->
        order.payment_method

      is_binary(order.notes) and String.contains?(String.downcase(order.notes), "wero") ->
        "wero"

      is_binary(order.notes) and String.contains?(String.downcase(order.notes), "cash") ->
        "cash"

      is_binary(order.notes) and
          (String.contains?(String.downcase(order.notes), "virement") or
             String.contains?(String.downcase(order.notes), "rib")) ->
        "rib"

      true ->
        nil
    end
  end

  def payment_method_label("cash"), do: "Cash"
  def payment_method_label("wero"), do: "Wero"
  def payment_method_label("rib"), do: "Virement"
  def payment_method_label(_), do: "Autre"

  def promo_scope_description(%Promotion{scope_type: "tag", target_tag: tag}, _stickers) do
    "Tag ##{tag}"
  end

  def promo_scope_description(
        %Promotion{scope_type: "stickers", target_sticker_ids: ids},
        _stickers
      ) do
    "#{length(ids || [])} sticker(s) sélectionné(s)"
  end

  def promo_scope_description(_, _stickers), do: "Toute la boutique"

  def promo_matching_stickers_count(promo, stickers) do
    Enum.count(stickers, &Promotion.applies_to_sticker?(promo, &1))
  end

  def format_tiers_summary(tiers) when is_list(tiers) do
    Enum.map(tiers, fn t ->
      "#{t["min_qty"]}+ → -#{t["discount_percent"]}%"
    end)
  end

  def active_promotions_count(promotions) when is_list(promotions) do
    Enum.count(promotions, & &1.active)
  end

  def form_max_side_mm(form) do
    with {w, ""} when w > 0 <- Integer.parse(to_string(form[:width_mm].value || "")),
         {h, ""} when h > 0 <- Integer.parse(to_string(form[:height_mm].value || "")) do
      max(w, h)
    else
      _ -> nil
    end
  end

  def item_format_label(item) do
    format = Formats.get(item.format)
    dims = Formats.format_dimensions_label(item.width_mm, item.height_mm)
    "#{Map.get(format, :short_label, format.label)} (#{dims})"
  end

  def format_label(format_id) do
    format = Formats.get(format_id)
    "#{Map.get(format, :short_label, format.label)} (#{format.dimensions_label})"
  end

  def status_label(:pending), do: "En attente"
  def status_label(:confirmed), do: "Confirmée"
  def status_label(:printed), do: "Imprimée"
  def status_label(:fulfilled), do: "Livrée"
  def status_label(:cancelled), do: "Annulée"
  def status_label(other), do: to_string(other)

  def category_select_options(categories) do
    Enum.map(categories, fn cat ->
      suffix = if Category.protected?(cat), do: " (protégé par code 🔒)", else: " (public)"
      {"#{cat.name}#{suffix}", cat.slug}
    end)
  end

  def category_badge_label(%Category{} = cat) do
    if Category.protected?(cat), do: "#{cat.name} 🔒", else: cat.name
  end

  def sticker_category_badge(categories_by_slug, slug) do
    case Map.get(categories_by_slug, slug) do
      %Category{} = cat -> category_badge_label(cat)
      _ -> String.capitalize(to_string(slug))
    end
  end

  def sticker_category_protected?(categories_by_slug, slug) do
    case Map.get(categories_by_slug, slug) do
      %Category{} = cat -> Category.protected?(cat)
      _ -> false
    end
  end

  defp remove_uploaded_file(image_path) when is_binary(image_path) do
    ImageOptimizer.remove_uploaded_sticker(image_path)
  end

  defp remove_uploaded_file(_), do: :ok

  defp refresh_categories(socket) do
    categories = Catalog.list_categories()

    socket
    |> assign(:categories, categories)
    |> assign(:categories_by_slug, Map.new(categories, &{&1.slug, &1}))
  end

  defp open_admin_sticker_modal(raw_id, socket) do
    with {sticker_id, ""} <- Integer.parse(raw_id),
         %{} = sticker <- Catalog.get_sticker(sticker_id) do
      {:noreply, assign_admin_modal_sticker(socket, sticker)}
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Sticker introuvable.")}
    end
  end

  defp assign_admin_modal_sticker(socket, %{} = sticker) do
    edit_params = %{
      "name" => sticker.name,
      "product_type" => sticker.product_type || "sticker",
      "price_euros" => format_price_input(sticker.unit_price_cents),
      "unit_cost_euros" =>
        if(is_integer(sticker.unit_cost_cents),
          do: format_price_input(sticker.unit_cost_cents),
          else: ""
        ),
      "stock_quantity" =>
        if(is_integer(sticker.stock_quantity),
          do: Integer.to_string(sticker.stock_quantity),
          else: ""
        ),
      "preorder" => to_string(sticker.preorder || false),
      "preorder_note" => sticker.preorder_note || "",
      "dimensions_label" => sticker.dimensions_label || "",
      "technique" => sticker.technique || "",
      "edition_label" => sticker.edition_label || "",
      "description" => sticker.description || "",
      "width_mm" => Integer.to_string(sticker.width_mm),
      "height_mm" => Integer.to_string(sticker.height_mm),
      "single_size_only" => to_string(sticker.single_size_only),
      "tags" => Sticker.format_tags(sticker.tags || [])
    }

    socket
    |> assign(:active_admin_sticker, sticker)
    |> assign(:edit_sticker_form, to_form(edit_params, as: :edit_sticker))
  end

  defp refresh_stickers(socket) do
    stickers = Catalog.list_stickers()
    merch_items = Catalog.list_merch_items()
    all_tags = Catalog.list_all_tags()
    pending_custom_submissions = CustomStickers.list_pending_publications()

    filtered =
      filter_admin_stickers(
        stickers,
        socket.assigns.admin_sticker_category,
        socket.assigns.admin_sticker_search
      )

    active_sticker =
      case socket.assigns.active_admin_sticker do
        nil -> nil
        cur -> Enum.find(stickers ++ merch_items, &(&1.id == cur.id))
      end

    socket
    |> assign(:stickers, stickers)
    |> assign(:merch_items, merch_items)
    |> assign(:all_tags, all_tags)
    |> assign(:pending_custom_submissions, pending_custom_submissions)
    |> assign(:filtered_admin_stickers, filtered)
    |> assign(:active_admin_sticker, active_sticker)
  end

  defp filter_admin_stickers(stickers, category, search_query) do
    query =
      search_query
      |> to_string()
      |> String.trim()
      |> String.downcase()

    Enum.filter(stickers, fn s ->
      cat_ok = category == "all" or s.category == category

      search_ok =
        query == "" or
          String.contains?(String.downcase(s.name), query) or
          Enum.any?(s.tags || [], &String.contains?(String.downcase(&1), query))

      cat_ok and search_ok
    end)
  end

  defp toggle_tag_in_string(current_str, tag) do
    normalized = Sticker.normalize_tag(tag)
    existing = Sticker.parse_tags(current_str || "")

    updated =
      cond do
        is_nil(normalized) -> existing
        normalized in existing -> List.delete(existing, normalized)
        true -> existing ++ [normalized]
      end

    Sticker.format_tags(updated)
  end

  defp assign_new_sticker_form(socket, params) do
    default_params = %{
      "name" => "",
      "category" => "general",
      "price_euros" => "0.20",
      "width_mm" => Integer.to_string(@default_slot_size),
      "height_mm" => Integer.to_string(@default_slot_size),
      "single_size_only" => "false",
      "keep_ratio" => "true",
      "tags" => ""
    }

    form_params = Map.merge(default_params, params)
    assign(socket, :new_sticker_form, to_form(form_params, as: :new_sticker))
  end

  defp assign_new_merch_form(socket, params) do
    default_params = %{
      "name" => "",
      "product_type" => "art",
      "price_euros" => "15.00",
      "unit_cost_euros" => "",
      "stock_quantity" => "",
      "preorder" => "false",
      "preorder_note" => "",
      "dimensions_label" => "",
      "technique" => "",
      "edition_label" => "",
      "description" => "",
      "tags" => ""
    }

    form_params = Map.merge(default_params, params)
    assign(socket, :new_merch_form, to_form(form_params, as: :new_merch))
  end

  defp parse_optional_price_cents(nil), do: {:ok, nil}

  defp parse_optional_price_cents(str) when is_binary(str) do
    if String.trim(str) == "" do
      {:ok, nil}
    else
      parse_price_cents(str)
    end
  end

  defp parse_optional_stock(nil), do: {:ok, nil}

  defp parse_optional_stock(str) when is_binary(str) do
    trimmed = String.trim(str)

    if trimmed == "" do
      {:ok, nil}
    else
      case Integer.parse(trimmed) do
        {qty, ""} when qty >= 0 -> {:ok, qty}
        _ -> {:error, "Stock invalide (entier >= 0 ou vide pour illimité)."}
      end
    end
  end

  defp assign_new_promo_form(socket, params) do
    default_params = %{
      "name" => "",
      "code" => "",
      "auto_apply" => "false",
      "scope_type" => "tag",
      "target_tag" => ""
    }

    form_params = Map.merge(default_params, params)
    assign(socket, :new_promo_form, to_form(form_params, as: :new_promo))
  end

  defp extract_tiers_from_params(tiers_param, _fallback) when is_map(tiers_param) do
    tiers_param
    |> Enum.sort_by(fn {k, _v} ->
      case Integer.parse(to_string(k)) do
        {idx, ""} -> idx
        _ -> 999
      end
    end)
    |> Enum.map(fn {_k, v} ->
      %{
        "min_qty" => to_string(Map.get(v, "min_qty", "")),
        "discount_percent" => to_string(Map.get(v, "discount_percent", ""))
      }
    end)
  end

  defp extract_tiers_from_params(tiers_param, _fallback) when is_list(tiers_param) do
    Enum.map(tiers_param, fn v ->
      %{
        "min_qty" => to_string(Map.get(v, "min_qty") || Map.get(v, :min_qty) || ""),
        "discount_percent" =>
          to_string(Map.get(v, "discount_percent") || Map.get(v, :discount_percent) || "")
      }
    end)
  end

  defp extract_tiers_from_params(_, fallback), do: fallback

  defp suggest_dimensions_from_ratio(ratio) do
    if ratio >= 0.92 and ratio <= 1.08 do
      {60, 60}
    else
      w = round(:math.sqrt(3600.0 * ratio)) |> max(15) |> min(200)
      h = round(:math.sqrt(3600.0 / ratio)) |> max(15) |> min(200)
      {w, h}
    end
  end

  defp scale_to_max_side(ratio, max_side_mm)
       when is_number(ratio) and ratio > 0 and is_integer(max_side_mm) do
    if ratio >= 1.0 do
      {max_side_mm, round(max_side_mm / ratio) |> max(10) |> min(202)}
    else
      {round(max_side_mm * ratio) |> max(10) |> min(202), max_side_mm}
    end
  end

  defp current_form_ratio(params, fallback_ratio) do
    with {w, ""} when w > 0 <- Integer.parse(to_string(Map.get(params, "width_mm", ""))),
         {h, ""} when h > 0 <- Integer.parse(to_string(Map.get(params, "height_mm", ""))) do
      w / h
    else
      _ -> fallback_ratio
    end
  end

  defp adjust_dimensions_by_ratio(params, prev_params, ratio) do
    new_w_str = Map.get(params, "width_mm", "")
    new_h_str = Map.get(params, "height_mm", "")
    old_w_str = Map.get(prev_params, "width_mm", "")
    old_h_str = Map.get(prev_params, "height_mm", "")

    cond do
      new_w_str != old_w_str ->
        case Integer.parse(new_w_str) do
          {w, ""} when w >= 10 ->
            new_h = round(w / ratio) |> max(10) |> min(286)
            Map.put(params, "height_mm", Integer.to_string(new_h))

          _ ->
            params
        end

      new_h_str != old_h_str ->
        case Integer.parse(new_h_str) do
          {h, ""} when h >= 10 ->
            new_w = round(h * ratio) |> max(10) |> min(286)
            Map.put(params, "width_mm", Integer.to_string(new_w))

          _ ->
            params
        end

      true ->
        params
    end
  end

  defp format_price_input(cents) when is_integer(cents) do
    :erlang.float_to_binary(cents / 100.0, decimals: 2)
  end

  defp assign_new_category_form(socket, params) do
    default_params = %{
      "name" => "",
      "password" => ""
    }

    form_params = Map.merge(default_params, params)
    assign(socket, :new_category_form, to_form(form_params, as: :new_category))
  end

  defp assign_new_bonus_form(socket, params) do
    default_params = %{
      "name" => "",
      "width_mm" => "80",
      "height_mm" => "18"
    }

    form_params = Map.merge(default_params, params)
    assign(socket, :new_bonus_form, to_form(form_params, as: :new_bonus))
  end

  defp refresh_stats(socket) do
    all_orders = Orders.list_orders()
    pending_orders = Enum.filter(all_orders, &(&1.status == :pending))
    printed_orders = Enum.filter(all_orders, &(&1.status == :printed))
    fulfilled_orders = Enum.filter(all_orders, &(&1.status == :fulfilled))
    cancelled_orders = Enum.filter(all_orders, &(&1.status == :cancelled))
    pending_stickers_count = Orders.count_stickers_in_orders(pending_orders)
    payment_summary = Orders.payment_summary(all_orders)
    cost_summary = Orders.cost_summary(all_orders)

    socket
    |> assign(:all_orders_count, length(all_orders))
    |> assign(:pending_orders_count, length(pending_orders))
    |> assign(:printed_orders_count, length(printed_orders))
    |> assign(:fulfilled_orders_count, length(fulfilled_orders))
    |> assign(:cancelled_orders_count, length(cancelled_orders))
    |> assign(:unpaid_orders_count, payment_summary.unpaid_count)
    |> assign(:paid_orders_count, payment_summary.paid_count)
    |> assign(:payment_summary, payment_summary)
    |> assign(:cost_summary, cost_summary)
    |> assign(:pending_stickers_count, pending_stickers_count)
    |> assign(:estimated_pages, cost_summary.pending_pages)
  end

  defp refresh_all(socket) do
    socket
    |> refresh_stats()
    |> refresh_orders(socket.assigns.status_filter)
  end

  defp refresh_orders(socket, filter) do
    orders =
      case filter do
        :all -> Orders.list_orders()
        :unpaid -> Orders.list_orders(payment: :unpaid)
        :paid -> Orders.list_orders(payment: :paid)
        status when is_atom(status) -> Orders.list_orders(status: status)
      end

    search = Map.get(socket.assigns, :admin_order_search, "")

    socket
    |> assign(:orders, orders)
    |> assign(:filtered_orders, visible_orders(orders, search))
  end

  defp visible_orders(orders, query) do
    q = query |> to_string() |> String.trim() |> String.downcase()

    if q == "" do
      orders
    else
      clean_id = String.trim_leading(q, "#")

      Enum.filter(orders, fn o ->
        Integer.to_string(o.id) == clean_id or
          String.contains?(String.downcase(o.customer_name || ""), q) or
          String.contains?(String.downcase(o.customer_email || ""), q) or
          String.contains?(String.downcase(o.notes || ""), q)
      end)
    end
  end

  defp parse_price_cents(nil), do: {:error, "Le prix est requis"}

  defp parse_price_cents(price_str) when is_binary(price_str) do
    cleaned =
      price_str
      |> String.trim()
      |> String.replace("€", "")
      |> String.replace(",", ".")
      |> String.trim()

    case Float.parse(cleaned) do
      {euros, ""} when euros > 0 ->
        {:ok, round(euros * 100)}

      _ ->
        case Integer.parse(cleaned) do
          {euros, ""} when euros > 0 -> {:ok, euros * 100}
          _ -> {:error, "Format de prix invalide (ex: 3.50 ou 4)"}
        end
    end
  end
end
