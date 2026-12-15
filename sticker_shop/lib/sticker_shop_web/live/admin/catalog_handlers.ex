defmodule StickerShopWeb.Admin.CatalogHandlers do
  @moduledoc false

  import Phoenix.Component
  import Phoenix.LiveView
  import StickerShopWeb.Admin.FormParsers

  alias StickerShop.Catalog
  alias StickerShop.Catalog.{Category, ImageOptimizer, Sticker}
  alias StickerShop.CustomStickers
  alias StickerShop.Orders

  @default_slot_size 60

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
     |> cancel_modal_uploads()
     |> assign(:active_admin_sticker, nil)
     |> assign(:active_blocking_orders_count, 0)
     |> assign(:active_merch_orders, [])
     |> assign(:edit_sticker_form, nil)}
  end

  def handle_event("navigate_admin_sticker", %{"dir" => dir}, socket)
      when dir in ["prev", "next"] do
    active = socket.assigns.active_admin_sticker

    list =
      if active && Sticker.merch_item?(active) do
        case socket.assigns[:filtered_merch_items] do
          items when is_list(items) and items != [] -> items
          _ -> socket.assigns.merch_items
        end
      else
        socket.assigns.filtered_admin_stickers
      end

    if is_nil(active) or length(list) <= 1 do
      {:noreply, socket}
    else
      total = length(list)
      idx = Enum.find_index(list, &(&1.id == active.id)) || 0
      step = if dir == "prev", do: -1, else: 1
      next_idx = Integer.mod(idx + step, total)
      next_sticker = Enum.at(list, next_idx)

      {:noreply,
       socket
       |> cancel_modal_uploads()
       |> assign_admin_modal_sticker(next_sticker)}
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
      variant_images = Enum.map(Sticker.loaded_variants(sticker), & &1.image_path)

      case Catalog.delete_sticker(sticker) do
        {:ok, deleted_sticker} ->
          remove_uploaded_file(deleted_sticker.image_path)
          Enum.each(deleted_sticker.extra_images || [], &remove_uploaded_file/1)
          Enum.each(variant_images, &remove_uploaded_file/1)

          msg =
            if Sticker.merch_item?(deleted_sticker),
              do: "Article supprimé du catalogue.",
              else: "Sticker supprimé du catalogue."

          send(self(), :refresh_admin_orders)

          {:noreply,
           socket
           |> cancel_modal_uploads()
           |> put_flash(:info, msg)
           |> assign(:active_admin_sticker, nil)
           |> assign(:active_blocking_orders_count, 0)
           |> assign(:active_merch_orders, [])
           |> assign(:edit_sticker_form, nil)
           |> refresh_stickers()}

        {:error, {:active_orders, count}} ->
          {:noreply,
           put_flash(
             socket,
             :error,
             "Impossible de supprimer cet article : #{count} commande(s) active(s) y sont encore associées. Désactive-le en attendant."
           )}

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
     |> cancel_modal_uploads()
     |> assign(:active_admin_sticker, nil)
     |> assign(:active_blocking_orders_count, 0)
     |> assign(:active_merch_orders, [])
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
               {:ok, min_price_cents} <-
                 parse_optional_non_neg_price_cents(params["min_price_euros"]),
               {:ok, stock_qty} <- parse_optional_stock(params["stock_quantity"]) do
            pay_what_you_want = params["pay_what_you_want"] == "true"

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
               pay_what_you_want: pay_what_you_want,
               min_price_cents: if(pay_what_you_want, do: min_price_cents, else: nil),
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

  def handle_event("validate_merch_uploads", _params, socket) do
    {:noreply, socket}
  end

  def handle_event("admin_filter_merch", %{"filter" => filter}, socket) do
    filtered =
      filter_admin_merch_items(
        socket.assigns.merch_items,
        filter,
        socket.assigns[:admin_merch_search] || ""
      )

    {:noreply,
     socket
     |> assign(:admin_merch_filter, filter)
     |> assign(:filtered_merch_items, filtered)}
  end

  def handle_event("admin_search_merch", %{"query" => query}, socket) do
    filtered =
      filter_admin_merch_items(
        socket.assigns.merch_items,
        socket.assigns[:admin_merch_filter] || "all",
        query
      )

    {:noreply,
     socket
     |> assign(:admin_merch_search, query)
     |> assign(:filtered_merch_items, filtered)}
  end

  def handle_event("open_admin_image_preview", %{"src" => src} = params, socket) do
    {:noreply,
     assign(socket, :active_admin_image_preview, %{
       src: src,
       title: Map.get(params, "title", "")
     })}
  end

  def handle_event("close_admin_image_preview", _params, socket) do
    {:noreply, assign(socket, :active_admin_image_preview, nil)}
  end

  def handle_event("cancel_merch_cover_upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :merch_cover_image, ref)}
  end

  def handle_event("cancel_edit_merch_cover_upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :edit_merch_cover_image, ref)}
  end

  def handle_event("cancel_merch_upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :merch_images, ref)}
  end

  def handle_event("update_merch_cover", %{"sticker_id" => raw_id}, socket) do
    with {sticker_id, ""} <- Integer.parse(raw_id),
         %Sticker{} = sticker <- Catalog.get_sticker(sticker_id) do
      cover_files =
        consume_uploaded_entries(socket, :edit_merch_cover_image, fn %{path: path}, entry ->
          ext = Path.extname(entry.client_name) |> String.downcase()
          timestamp = System.system_time(:millisecond)
          random_suffix = Base.url_encode64(:crypto.strong_rand_bytes(6), padding: false)
          clean_ext = if ext in ~w(.svg .png .jpg .jpeg .webp), do: ext, else: ".png"
          filename = "merch_cover_#{timestamp}_#{random_suffix}#{clean_ext}"

          ImageOptimizer.save_uploaded_merch_image(path, filename)
        end)

      case List.first(cover_files) do
        nil ->
          {:noreply, put_flash(socket, :error, "Sélectionne une photo de présentation.")}

        new_cover ->
          old_cover = sticker.image_path

          case Catalog.update_sticker(sticker, %{image_path: new_cover}) do
            {:ok, _updated} ->
              used_by_variant? =
                Enum.any?(Sticker.loaded_variants(sticker), &(&1.image_path == old_cover))

              if not used_by_variant? and old_cover != new_cover do
                remove_uploaded_file(old_cover)
              end

              {:noreply,
               socket
               |> put_flash(:info, "Photo de présentation mise à jour !")
               |> refresh_stickers()}

            {:error, _} ->
              remove_uploaded_file(new_cover)
              {:noreply, put_flash(socket, :error, "Impossible de mettre à jour la couverture.")}
          end
      end
    else
      _ -> {:noreply, put_flash(socket, :error, "Article introuvable.")}
    end
  end

  def handle_event("cancel_variant_upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :new_variant_images, ref)}
  end

  def handle_event("add_merch_variants", %{"sticker_id" => raw_id}, socket) do
    with {sticker_id, ""} <- Integer.parse(raw_id),
         %Sticker{} = sticker <- Catalog.get_sticker(sticker_id) do
      uploaded_files =
        consume_uploaded_entries(socket, :new_variant_images, fn %{path: path}, entry ->
          ext = Path.extname(entry.client_name) |> String.downcase()
          timestamp = System.system_time(:millisecond)
          random_suffix = Base.url_encode64(:crypto.strong_rand_bytes(6), padding: false)
          clean_ext = if ext in ~w(.svg .png .jpg .jpeg .webp), do: ext, else: ".png"
          filename = "merch_#{timestamp}_#{random_suffix}#{clean_ext}"

          ImageOptimizer.save_uploaded_merch_image(path, filename)
        end)

      if uploaded_files == [] do
        {:noreply, put_flash(socket, :error, "Sélectionne au moins une photo.")}
      else
        sticker =
          if not sticker.unique_variants do
            {:ok, updated} =
              Catalog.update_sticker(sticker, %{unique_variants: true, stock_quantity: nil})

            updated
          else
            sticker
          end

        case Catalog.create_variants_for_sticker(sticker, uploaded_files) do
          {:ok, created} ->
            {:noreply,
             socket
             |> put_flash(:info, "#{length(created)} tirage(s) ajouté(s) !")
             |> refresh_stickers()}

          {:error, _} ->
            Enum.each(uploaded_files, &remove_uploaded_file/1)
            {:noreply, put_flash(socket, :error, "Impossible d'ajouter ces tirages.")}
        end
      end
    else
      _ -> {:noreply, put_flash(socket, :error, "Article introuvable.")}
    end
  end

  def handle_event("cancel_extra_image_upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :new_extra_images, ref)}
  end

  def handle_event("add_merch_extra_images", %{"sticker_id" => raw_id}, socket) do
    with {sticker_id, ""} <- Integer.parse(raw_id),
         %Sticker{} = sticker <- Catalog.get_sticker(sticker_id) do
      uploaded_files =
        consume_uploaded_entries(socket, :new_extra_images, fn %{path: path}, entry ->
          ext = Path.extname(entry.client_name) |> String.downcase()
          timestamp = System.system_time(:millisecond)
          random_suffix = Base.url_encode64(:crypto.strong_rand_bytes(6), padding: false)
          clean_ext = if ext in ~w(.svg .png .jpg .jpeg .webp), do: ext, else: ".png"
          filename = "merch_#{timestamp}_#{random_suffix}#{clean_ext}"

          ImageOptimizer.save_uploaded_merch_image(path, filename)
        end)

      if uploaded_files == [] do
        {:noreply, put_flash(socket, :error, "Sélectionne au moins une photo.")}
      else
        case Catalog.add_extra_images(sticker, uploaded_files) do
          {:ok, _updated} ->
            {:noreply,
             socket
             |> put_flash(:info, "#{length(uploaded_files)} photo(s) ajoutée(s) !")
             |> refresh_stickers()}

          {:error, _} ->
            Enum.each(uploaded_files, &remove_uploaded_file/1)
            {:noreply, put_flash(socket, :error, "Impossible d'ajouter ces photos.")}
        end
      end
    else
      _ -> {:noreply, put_flash(socket, :error, "Article introuvable.")}
    end
  end

  def handle_event(
        "remove_merch_extra_image",
        %{"sticker_id" => raw_id, "path" => path},
        socket
      ) do
    with {sticker_id, ""} <- Integer.parse(raw_id),
         %Sticker{} = sticker <- Catalog.get_sticker(sticker_id),
         {:ok, _updated} <- Catalog.remove_extra_image(sticker, path) do
      if path != sticker.image_path do
        remove_uploaded_file(path)
      end

      {:noreply,
       socket
       |> put_flash(:info, "Photo supplémentaire supprimée.")
       |> refresh_stickers()}
    else
      _ -> {:noreply, put_flash(socket, :error, "Impossible de supprimer cette photo.")}
    end
  end

  def handle_event("move_variant", %{"variant_id" => raw_id, "dir" => dir}, socket)
      when dir in ["up", "down"] do
    direction = if dir == "up", do: :up, else: :down

    with {vid, ""} <- Integer.parse(raw_id),
         variant when not is_nil(variant) <- Catalog.get_variant(vid),
         {:ok, _} <- Catalog.move_variant(variant, direction) do
      {:noreply, refresh_stickers(socket)}
    else
      _ -> {:noreply, put_flash(socket, :error, "Impossible de déplacer ce tirage.")}
    end
  end

  def handle_event("rename_variant", %{"variant_id" => raw_id, "label" => label} = params, socket) do
    attrs =
      if Map.has_key?(params, "notes") do
        %{label: label, notes: params["notes"]}
      else
        %{label: label}
      end

    with {vid, ""} <- Integer.parse(raw_id),
         variant when not is_nil(variant) <- Catalog.get_variant(vid),
         {:ok, updated} <- Catalog.update_variant(variant, attrs) do
      {:noreply,
       socket
       |> put_flash(:info, "Tirage « #{updated.label} » mis à jour.")
       |> refresh_stickers()}
    else
      _ -> {:noreply, put_flash(socket, :error, "Impossible de renommer ce tirage.")}
    end
  end

  def handle_event("toggle_variant_sold", %{"variant_id" => raw_id}, socket) do
    with {vid, ""} <- Integer.parse(raw_id),
         variant when not is_nil(variant) <- Catalog.get_variant(vid),
         {:ok, updated} <- Catalog.toggle_variant_sold(variant) do
      status = if updated.stock_quantity > 0, do: "disponible", else: "vendu"

      {:noreply,
       socket
       |> put_flash(:info, "« #{updated.label} » marqué #{status}.")
       |> refresh_stickers()}
    else
      _ -> {:noreply, put_flash(socket, :error, "Impossible de modifier ce tirage.")}
    end
  end

  def handle_event("delete_variant", %{"variant_id" => raw_id}, socket) do
    with {vid, ""} <- Integer.parse(raw_id),
         variant when not is_nil(variant) <- Catalog.get_variant(vid),
         {:ok, deleted} <- Catalog.delete_variant(variant) do
      parent = Catalog.get_sticker(deleted.sticker_id)

      if is_nil(parent) or parent.image_path != deleted.image_path do
        remove_uploaded_file(deleted.image_path)
      end

      {:noreply,
       socket
       |> put_flash(:info, "Tirage « #{deleted.label} » supprimé.")
       |> refresh_stickers()}
    else
      _ -> {:noreply, put_flash(socket, :error, "Impossible de supprimer ce tirage.")}
    end
  end

  def handle_event("save_merch", %{"new_merch" => params}, socket) do
    product_type =
      if params["product_type"] in ["art", "merch"], do: params["product_type"], else: "art"

    unique_variants = params["unique_variants"] == "true"
    pay_what_you_want = params["pay_what_you_want"] == "true"
    has_cover_entry? = socket.assigns.uploads.merch_cover_image.entries != []
    has_merch_entries? = socket.assigns.uploads.merch_images.entries != []

    with name when is_binary(name) and byte_size(name) > 0 <- String.trim(params["name"] || ""),
         {:ok, price_cents} <- parse_price_cents(params["price_euros"]),
         {:ok, unit_cost_cents} <- parse_optional_price_cents(params["unit_cost_euros"]),
         {:ok, min_price_cents} <- parse_optional_non_neg_price_cents(params["min_price_euros"]),
         {:ok, stock_qty} <- parse_optional_stock(params["stock_quantity"]),
         {:has_images, true} <-
           {:has_images,
            if(unique_variants,
              do: has_merch_entries?,
              else: has_cover_entry? or has_merch_entries?
            )} do
      cover_files =
        consume_uploaded_entries(socket, :merch_cover_image, fn %{path: path}, entry ->
          ext = Path.extname(entry.client_name) |> String.downcase()
          timestamp = System.system_time(:millisecond)
          random_suffix = Base.url_encode64(:crypto.strong_rand_bytes(6), padding: false)
          clean_ext = if ext in ~w(.svg .png .jpg .jpeg .webp), do: ext, else: ".png"
          filename = "merch_cover_#{timestamp}_#{random_suffix}#{clean_ext}"

          ImageOptimizer.save_uploaded_merch_image(path, filename)
        end)

      uploaded_files =
        consume_uploaded_entries(socket, :merch_images, fn %{path: path}, entry ->
          ext = Path.extname(entry.client_name) |> String.downcase()
          timestamp = System.system_time(:millisecond)
          random_suffix = Base.url_encode64(:crypto.strong_rand_bytes(6), padding: false)
          clean_ext = if ext in ~w(.svg .png .jpg .jpeg .webp), do: ext, else: ".png"
          filename = "merch_#{timestamp}_#{random_suffix}#{clean_ext}"

          ImageOptimizer.save_uploaded_merch_image(path, filename)
        end)

      cover_image = List.first(cover_files)
      main_image = cover_image || List.first(uploaded_files)

      extra_images =
        if cover_image do
          uploaded_files
        else
          Enum.drop(uploaded_files, 1)
        end

      all_saved_files = cover_files ++ uploaded_files

      attrs = %{
        name: name,
        product_type: product_type,
        unit_price_cents: price_cents,
        unit_cost_cents: unit_cost_cents,
        stock_quantity: if(unique_variants, do: nil, else: stock_qty),
        preorder: params["preorder"] == "true",
        preorder_note: String.trim(params["preorder_note"] || ""),
        dimensions_label: String.trim(params["dimensions_label"] || ""),
        technique: String.trim(params["technique"] || ""),
        edition_label: String.trim(params["edition_label"] || ""),
        description: String.trim(params["description"] || ""),
        tags: Sticker.parse_tags(params["tags"] || ""),
        image_path: main_image,
        extra_images: if(unique_variants, do: [], else: extra_images),
        unique_variants: unique_variants,
        pay_what_you_want: pay_what_you_want,
        min_price_cents: if(pay_what_you_want, do: min_price_cents, else: nil),
        width_mm: 200,
        height_mm: 200,
        single_size_only: true,
        category: "general",
        active: true
      }

      case Catalog.create_sticker(attrs) do
        {:ok, created} ->
          if unique_variants do
            Catalog.create_variants_for_sticker(created, uploaded_files)
          end

          {:noreply,
           socket
           |> put_flash(:info, "Pièce « #{created.name} » ajoutée à la galerie !")
           |> refresh_stickers()
           |> assign_new_merch_form(%{})}

        {:error, _changeset} ->
          Enum.each(all_saved_files, &remove_uploaded_file/1)

          {:noreply,
           socket
           |> put_flash(:error, "Impossible de créer la pièce. Vérifie les champs.")
           |> assign_new_merch_form(params)}
      end
    else
      {:has_images, false} ->
        msg =
          if unique_variants,
            do: "Ajoute au moins une photo dans « Photos des tirages uniques ».",
            else: "Ajoute au moins une photo pour la pièce."

        {:noreply,
         socket
         |> put_flash(:error, msg)
         |> assign_new_merch_form(params)}

      {:error, reason} ->
        {:noreply,
         socket
         |> put_flash(:error, reason)
         |> assign_new_merch_form(params)}

      _ ->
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
      {:noreply,
       socket
       |> cancel_modal_uploads()
       |> assign_admin_modal_sticker(sticker)}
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
      "pay_what_you_want" => to_string(sticker.pay_what_you_want || false),
      "min_price_euros" =>
        if(is_integer(sticker.min_price_cents),
          do: format_price_input(sticker.min_price_cents),
          else: ""
        ),
      "dimensions_label" => sticker.dimensions_label || "",
      "technique" => sticker.technique || "",
      "edition_label" => sticker.edition_label || "",
      "description" => sticker.description || "",
      "width_mm" => Integer.to_string(sticker.width_mm),
      "height_mm" => Integer.to_string(sticker.height_mm),
      "single_size_only" => to_string(sticker.single_size_only),
      "tags" => Sticker.format_tags(sticker.tags || [])
    }

    merch_orders =
      if Sticker.merch_item?(sticker) do
        Orders.list_orders_for_sticker(sticker.id)
      else
        []
      end

    blocking_count = Catalog.active_blocking_orders_count(sticker)

    socket
    |> assign(:active_admin_sticker, sticker)
    |> assign(:active_blocking_orders_count, blocking_count)
    |> assign(:active_merch_orders, merch_orders)
    |> assign(:edit_sticker_form, to_form(edit_params, as: :edit_sticker))
  end

  defp cancel_modal_uploads(socket) do
    uploads = Map.get(socket.assigns, :uploads, %{})

    Enum.reduce(
      [:edit_merch_cover_image, :new_variant_images, :new_extra_images],
      socket,
      fn name, acc ->
        case Map.get(uploads, name) do
          %{entries: entries} when is_list(entries) ->
            Enum.reduce(entries, acc, fn entry, inner ->
              cancel_upload(inner, name, entry.ref)
            end)

          _ ->
            acc
        end
      end
    )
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

    filtered_merch =
      filter_admin_merch_items(
        merch_items,
        socket.assigns[:admin_merch_filter] || "all",
        socket.assigns[:admin_merch_search] || ""
      )

    active_sticker =
      case socket.assigns.active_admin_sticker do
        nil -> nil
        cur -> Enum.find(stickers ++ merch_items, &(&1.id == cur.id))
      end

    active_merch_orders =
      if active_sticker && Sticker.merch_item?(active_sticker) do
        Orders.list_orders_for_sticker(active_sticker.id)
      else
        []
      end

    active_blocking_orders_count =
      if active_sticker do
        Catalog.active_blocking_orders_count(active_sticker)
      else
        0
      end

    socket
    |> assign(:stickers, stickers)
    |> assign(:merch_items, merch_items)
    |> assign(:filtered_merch_items, filtered_merch)
    |> assign(:all_tags, all_tags)
    |> assign(:pending_custom_submissions, pending_custom_submissions)
    |> assign(:filtered_admin_stickers, filtered)
    |> assign(:active_admin_sticker, active_sticker)
    |> assign(:active_blocking_orders_count, active_blocking_orders_count)
    |> assign(:active_merch_orders, active_merch_orders)
  end

  defp filter_admin_merch_items(items, filter, search_query) do
    query =
      search_query
      |> to_string()
      |> String.trim()
      |> String.downcase()

    Enum.filter(items, fn item ->
      filter_ok =
        case filter do
          "art" -> item.product_type == "art"
          "merch" -> item.product_type == "merch"
          "preorder" -> item.preorder == true
          "sold_out" -> Sticker.out_of_stock?(item)
          _ -> true
        end

      search_ok =
        query == "" or
          String.contains?(String.downcase(item.name || ""), query) or
          String.contains?(String.downcase(item.technique || ""), query) or
          Enum.any?(item.tags || [], &String.contains?(String.downcase(&1), query))

      filter_ok and search_ok
    end)
  end

  def assign_new_sticker_form(socket, params) do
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

  def assign_new_merch_form(socket, params) do
    default_params = %{
      "name" => "",
      "product_type" => "art",
      "price_euros" => "15.00",
      "unit_cost_euros" => "",
      "stock_quantity" => "",
      "preorder" => "false",
      "preorder_note" => "",
      "unique_variants" => "false",
      "pay_what_you_want" => "false",
      "min_price_euros" => "",
      "dimensions_label" => "",
      "technique" => "",
      "edition_label" => "",
      "description" => "",
      "tags" => ""
    }

    form_params = Map.merge(default_params, params)
    assign(socket, :new_merch_form, to_form(form_params, as: :new_merch))
  end

  def assign_new_category_form(socket, params) do
    default_params = %{
      "name" => "",
      "password" => ""
    }

    form_params = Map.merge(default_params, params)
    assign(socket, :new_category_form, to_form(form_params, as: :new_category))
  end

  def assign_new_bonus_form(socket, params) do
    default_params = %{
      "name" => "",
      "width_mm" => "80",
      "height_mm" => "18"
    }

    form_params = Map.merge(default_params, params)
    assign(socket, :new_bonus_form, to_form(form_params, as: :new_bonus))
  end
end
