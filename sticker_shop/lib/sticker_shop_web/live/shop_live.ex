defmodule StickerShopWeb.ShopLive do
  use StickerShopWeb, :live_view

  alias StickerShop.Catalog
  alias StickerShop.Catalog.{Category, Formats, Sticker}
  alias StickerShop.CustomStickers
  alias StickerShop.Orders
  alias StickerShop.Orders.OrderNotifier
  alias StickerShop.Promotions
  alias StickerShop.Promotions.Promotion
  alias StickerShopWeb.CustomStickerEditor

  @max_quantity 99
  @checkout_types %{
    first_name: :string,
    last_name: :string,
    email: :string,
    payment_method: :string,
    notes: :string
  }

  @impl true
  def mount(_params, _session, socket) do
    categories = Catalog.list_categories()
    categories_by_slug = Map.new(categories, &{&1.slug, &1})

    unlocked_categories =
      categories
      |> Enum.reject(&Category.protected?/1)
      |> Enum.map(& &1.slug)

    all_stickers = Catalog.list_active_stickers()
    all_merch = Catalog.list_active_merch_items()
    active_promotions = Promotions.list_active_promotions()

    initial_filtered =
      filter_stickers(all_stickers, "all", unlocked_categories, categories_by_slug, "")

    category_counts =
      compute_category_counts(all_stickers, categories, unlocked_categories, categories_by_slug)

    socket =
      socket
      |> assign(:page_title, "Boutique · Stickers")
      |> assign(:current_scope, nil)
      |> assign(:categories, categories)
      |> assign(:categories_by_slug, categories_by_slug)
      |> assign(:all_stickers, all_stickers)
      |> assign(:all_merch, all_merch)
      |> assign(:gallery_filter, "all")
      |> assign(:filtered_merch, all_merch)
      |> assign(:active_photo_index, 0)
      |> assign(:stickers_by_id, Map.new(all_stickers ++ all_merch, &{&1.id, &1}))
      |> assign(:active_promotions, active_promotions)
      |> assign(:formats, Formats.all())
      |> assign(:selected_formats, %{})
      |> assign(:custom_sizes, %{})
      |> assign(:selected_category, "all")
      |> assign(:search_query, "")
      |> assign(:unlocked_categories, unlocked_categories)
      |> assign(:category_counts, category_counts)
      |> assign(:filtered_sticker_ids, Enum.map(initial_filtered, & &1.id))
      |> assign(:landing_preview_stickers, Enum.take(initial_filtered, 4))
      |> assign(:grid_density, "3")
      |> assign(:mobile_cart_open, false)
      |> assign(:pending_unlock_category, nil)
      |> assign(:show_password_modal, false)
      |> assign(:active_sticker, nil)
      |> assign(:active_custom_sticker, nil)
      |> assign(:pending_shared_sticker, nil)
      |> assign(:last_created_custom, nil)
      |> assign(:preview_scale_mode, "hd")
      |> assign(:my_custom_stickers, [])
      |> assign(:initialized_params?, false)
      |> assign(:quantities, %{})
      |> assign(:promo_code_input, "")
      |> assign(:applied_promo_code, nil)
      |> assign(:promo_feedback, nil)
      |> assign_cart([])
      |> assign(:placed_order, nil)
      |> assign(:payment_info, OrderNotifier.config_info())
      |> assign(:form, to_form(checkout_changeset(%{}), as: :checkout))
      |> stream(:stickers, initial_filtered)

    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    socket =
      if socket.assigns.initialized_params? and
           socket.assigns.live_action in [:index, :shared_sticker] do
        apply_filter(socket, socket.assigns.selected_category, socket.assigns.search_query)
      else
        assign(socket, :initialized_params?, true)
      end

    case socket.assigns.live_action do
      :landing ->
        {:noreply, assign(socket, :page_title, "Stickers, Linos & Merch · Timtomerch")}

      :gallery ->
        {:noreply, assign(socket, :page_title, "Galerie & Merch · Timtomerch")}

      :customizer ->
        {:noreply, assign(socket, :page_title, "Créer mon sticker rond")}

      :shared_sticker ->
        token = Map.get(params, "token")

        case CustomStickers.get_token_status(token) do
          {:ok, %{sticker: %{id: _} = sticker} = custom} ->
            {:noreply,
             socket
             |> assign(
               :stickers_by_id,
               Map.put(socket.assigns.stickers_by_id, sticker.id, sticker)
             )
             |> assign(:active_sticker, sticker)
             |> assign(:active_custom_sticker, custom)
             |> assign(:preview_scale_mode, "hd")
             |> assign(:page_title, "#{sticker.name} · Sticker partagé")}

          :expired ->
            {:noreply,
             socket
             |> assign(:page_title, "Boutique · Stickers")
             |> put_flash(
               :error,
               "Ce sticker personnalisé a expiré (conservation 7 jours)."
             )
             |> push_patch(to: ~p"/boutique")}

          _ ->
            case Catalog.get_active_sticker_by_share_token(token) do
              %{} = sticker ->
                open_shared_catalog_sticker(socket, sticker)

              nil ->
                {:noreply,
                 socket
                 |> assign(:page_title, "Boutique · Stickers")
                 |> put_flash(:error, "Ce sticker partagé est introuvable.")
                 |> push_patch(to: ~p"/boutique")}
            end
        end

      _ ->
        {:noreply, assign(socket, :page_title, "Boutique · Stickers")}
    end
  end

  @impl true
  def handle_event("filter_category", %{"category" => "all"}, socket) do
    {:noreply, apply_filter(socket, "all", socket.assigns.search_query)}
  end

  def handle_event("filter_category", %{"category" => slug}, socket) do
    cat = Map.get(socket.assigns.categories_by_slug, slug)

    if cat && Category.protected?(cat) && slug not in socket.assigns.unlocked_categories do
      {:noreply,
       socket
       |> assign(:pending_unlock_category, cat)
       |> assign(:show_password_modal, true)}
    else
      {:noreply, apply_filter(socket, slug, socket.assigns.search_query)}
    end
  end

  def handle_event("search", %{"query" => query}, socket) do
    {:noreply, apply_filter(socket, socket.assigns.selected_category, query)}
  end

  def handle_event("clear_search", _params, socket) do
    {:noreply, apply_filter(socket, socket.assigns.selected_category, "")}
  end

  def handle_event("reset_filters", _params, socket) do
    {:noreply, apply_filter(socket, "all", "")}
  end

  def handle_event("set_grid_density", %{"density" => density}, socket)
      when density in ["2", "3", "4"] do
    {:noreply, assign(socket, :grid_density, density)}
  end

  def handle_event("filter_gallery", %{"filter" => filter}, socket)
      when filter in ["all", "art", "merch", "preorder"] do
    filtered_merch = filter_merch_items(socket.assigns.all_merch, filter)

    {:noreply,
     socket
     |> assign(:gallery_filter, filter)
     |> assign(:filtered_merch, filtered_merch)}
  end

  def handle_event("select_modal_photo", %{"index" => raw_idx}, socket) do
    case Integer.parse(to_string(raw_idx)) do
      {idx, ""} when idx >= 0 -> {:noreply, assign(socket, :active_photo_index, idx)}
      _ -> {:noreply, socket}
    end
  end

  def handle_event("open_sticker_modal", %{"id" => raw_id}, socket) do
    open_sticker_modal(raw_id, socket)
  end

  def handle_event("open_preview", %{"id" => raw_id}, socket) do
    open_sticker_modal(raw_id, socket)
  end

  def handle_event("close_sticker_modal", _params, socket) do
    {:noreply, close_active_sticker(socket)}
  end

  def handle_event("close_preview", _params, socket) do
    {:noreply, close_active_sticker(socket)}
  end

  def handle_event("navigate_sticker", %{"dir" => dir}, socket) when dir in ["prev", "next"] do
    {:noreply, step_active_sticker(socket, dir)}
  end

  def handle_event("set_preview_scale_mode", %{"mode" => mode}, socket)
      when mode in ["hd", "iphone", "a4"] do
    {:noreply, assign(socket, :preview_scale_mode, mode)}
  end

  def handle_event("modal_keydown", %{"key" => "Escape"}, socket) do
    {:noreply, close_active_sticker(socket)}
  end

  def handle_event("modal_keydown", %{"key" => "ArrowLeft"}, socket) do
    {:noreply, step_active_sticker(socket, "prev")}
  end

  def handle_event("modal_keydown", %{"key" => "ArrowRight"}, socket) do
    {:noreply, step_active_sticker(socket, "next")}
  end

  def handle_event("modal_keydown", _params, socket) do
    {:noreply, socket}
  end

  def handle_event("open_cart_drawer", _params, socket) do
    {:noreply,
     socket
     |> assign(:mobile_cart_open, true)
     |> close_active_sticker()}
  end

  def handle_event("close_cart_drawer", _params, socket) do
    {:noreply, assign(socket, :mobile_cart_open, false)}
  end

  def handle_event("unlock_category", %{"password" => pwd}, socket) do
    target_cat =
      socket.assigns.pending_unlock_category ||
        Map.get(socket.assigns.categories_by_slug, "bicus")

    if target_cat && Category.valid_password?(target_cat, pwd) do
      unlocked = [target_cat.slug | socket.assigns.unlocked_categories] |> Enum.uniq()

      counts =
        compute_category_counts(
          socket.assigns.all_stickers,
          socket.assigns.categories,
          unlocked,
          socket.assigns.categories_by_slug
        )

      pending = socket.assigns.pending_shared_sticker

      socket =
        socket
        |> assign(:unlocked_categories, unlocked)
        |> assign(:category_counts, counts)
        |> assign(:pending_unlock_category, nil)
        |> assign(:show_password_modal, false)
        |> apply_filter(target_cat.slug, socket.assigns.search_query)
        |> put_flash(:info, "Catégorie #{target_cat.name} déverrouillée !")

      socket =
        if pending && pending.category == target_cat.slug do
          socket
          |> assign(:stickers_by_id, Map.put(socket.assigns.stickers_by_id, pending.id, pending))
          |> assign(:active_sticker, pending)
          |> assign(:active_custom_sticker, nil)
          |> assign(:pending_shared_sticker, nil)
          |> assign(:preview_scale_mode, "hd")
          |> assign(:page_title, "#{pending.name} · Sticker")
        else
          socket
        end

      {:noreply, socket}
    else
      {:noreply, put_flash(socket, :error, "Mot de passe incorrect.")}
    end
  end

  def handle_event("close_password_modal", _params, socket) do
    socket =
      socket
      |> assign(:show_password_modal, false)
      |> assign(:pending_unlock_category, nil)

    if socket.assigns.pending_shared_sticker do
      {:noreply,
       socket
       |> assign(:pending_shared_sticker, nil)
       |> push_patch(to: ~p"/boutique")}
    else
      {:noreply, socket}
    end
  end

  def handle_event("select_format", %{"id" => raw_id, "format" => format_id}, socket) do
    with {id, ""} <- Integer.parse(raw_id),
         %{} = sticker <- Map.get(socket.assigns.stickers_by_id, id) do
      selected_formats = Map.put(socket.assigns.selected_formats, id, format_id)

      {:noreply,
       socket
       |> assign(:selected_formats, selected_formats)
       |> maybe_stream_insert_catalog_sticker(sticker)}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("select_custom_size_mode", %{"id" => raw_id}, socket) do
    with {id, ""} <- Integer.parse(raw_id),
         %{} = sticker <- Map.get(socket.assigns.stickers_by_id, id) do
      bounds = Formats.custom_bounds_for_sticker(sticker)
      cur_mm = Map.get(socket.assigns.custom_sizes, id, bounds.default_mm)
      fmt = Formats.custom_format_for_sticker(sticker, cur_mm)
      custom_sizes = Map.put(socket.assigns.custom_sizes, id, max(fmt.width_mm, fmt.height_mm))
      selected_formats = Map.put(socket.assigns.selected_formats, id, fmt.id)

      {:noreply,
       socket
       |> assign(:custom_sizes, custom_sizes)
       |> assign(:selected_formats, selected_formats)
       |> maybe_stream_insert_catalog_sticker(sticker)}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("set_custom_size", %{"sticker_id" => raw_id, "size_mm" => raw_mm}, socket) do
    with {id, ""} <- Integer.parse(raw_id),
         {parsed_mm, ""} <- Integer.parse(to_string(raw_mm)),
         %{} = sticker <- Map.get(socket.assigns.stickers_by_id, id) do
      fmt = Formats.custom_format_for_sticker(sticker, parsed_mm)
      actual_max_mm = max(fmt.width_mm, fmt.height_mm)
      custom_sizes = Map.put(socket.assigns.custom_sizes, id, actual_max_mm)
      selected_formats = Map.put(socket.assigns.selected_formats, id, fmt.id)

      {:noreply,
       socket
       |> assign(:custom_sizes, custom_sizes)
       |> assign(:selected_formats, selected_formats)
       |> maybe_stream_insert_catalog_sticker(sticker)}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("inc", %{"id" => id} = params, socket) do
    format =
      Map.get(params, "format") || selected_format(socket.assigns.selected_formats, parse_id(id))

    {:noreply, bump_quantity(socket, id, format, 1)}
  end

  def handle_event("dec", %{"id" => id} = params, socket) do
    format =
      Map.get(params, "format") || selected_format(socket.assigns.selected_formats, parse_id(id))

    {:noreply, bump_quantity(socket, id, format, -1)}
  end

  def handle_event("remove_line", %{"id" => raw_id, "format" => format_id}, socket) do
    with {id, ""} <- Integer.parse(raw_id),
         %{} = sticker <- Map.get(socket.assigns.stickers_by_id, id) do
      quantities = Map.delete(socket.assigns.quantities, {id, format_id})

      {:noreply,
       socket
       |> assign(:quantities, quantities)
       |> assign_cart(cart_lines(socket.assigns.stickers_by_id, quantities))
       |> maybe_stream_insert_catalog_sticker(sticker)}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("restore_custom_stickers", %{"tokens" => tokens}, socket)
      when is_list(tokens) do
    custom_stickers = CustomStickers.list_by_tokens(tokens)

    custom_map =
      custom_stickers
      |> Enum.filter(& &1.sticker)
      |> Map.new(&{&1.sticker.id, &1.sticker})

    stickers_by_id = Map.merge(socket.assigns.stickers_by_id, custom_map)

    {:noreply,
     socket
     |> assign(:my_custom_stickers, custom_stickers)
     |> assign(:stickers_by_id, stickers_by_id)}
  end

  def handle_event("restore_custom_stickers", _params, socket), do: {:noreply, socket}

  def handle_event("create_custom_sticker", params, socket) do
    format_id = Map.get(params, "format") || Formats.default_id()
    qty = parse_custom_quantity(Map.get(params, "quantity"))

    case CustomStickers.create_custom_sticker(params) do
      {:ok, %{custom_sticker: custom, sticker: sticker}} ->
        stickers_by_id = Map.put(socket.assigns.stickers_by_id, sticker.id, sticker)
        selected_formats = Map.put(socket.assigns.selected_formats, sticker.id, format_id)

        my_custom_stickers =
          [custom | Enum.reject(socket.assigns.my_custom_stickers, &(&1.id == custom.id))]
          |> Enum.take(20)

        socket =
          socket
          |> assign(:stickers_by_id, stickers_by_id)
          |> assign(:selected_formats, selected_formats)
          |> assign(:my_custom_stickers, my_custom_stickers)
          |> assign(:last_created_custom, custom)
          |> bump_quantity(Integer.to_string(sticker.id), format_id, qty)
          |> push_event("custom_sticker_saved", %{token: custom.public_token})
          |> put_flash(:info, "Sticker personnalisé généré en HD et ajouté au panier !")

        {:reply, %{ok: true, sticker_id: sticker.id}, socket}

      {:error, reason} when is_binary(reason) ->
        {:reply, %{ok: false, error: reason}, put_flash(socket, :error, reason)}
    end
  end

  def handle_event(
        "request_custom_publish",
        %{"token" => token, "category" => category_slug},
        socket
      ) do
    case CustomStickers.request_publication(token, category_slug) do
      {:ok, updated} ->
        my_custom_stickers =
          Enum.map(socket.assigns.my_custom_stickers, fn cs ->
            if cs.id == updated.id, do: updated, else: cs
          end)

        active_custom_sticker =
          if socket.assigns.active_custom_sticker &&
               socket.assigns.active_custom_sticker.id == updated.id do
            updated
          else
            socket.assigns.active_custom_sticker
          end

        cat_label = category_name(socket.assigns.categories_by_slug, updated.requested_category)

        {:noreply,
         socket
         |> assign(:my_custom_stickers, my_custom_stickers)
         |> assign(:active_custom_sticker, active_custom_sticker)
         |> put_flash(
           :info,
           "Demande envoyée à l'admin pour ajouter ce sticker dans « #{cat_label} » !"
         )}

      {:error, _reason} ->
        {:noreply,
         put_flash(socket, :error, "Impossible d'envoyer cette proposition pour le moment.")}
    end
  end

  def handle_event("apply_promo_code", %{"code" => raw_code}, socket) do
    active_promotions = Promotions.list_active_promotions()
    raw_lines = cart_lines(socket.assigns.stickers_by_id, socket.assigns.quantities)

    case Promotion.normalize_code(raw_code) do
      nil ->
        {:noreply,
         socket
         |> assign(:active_promotions, active_promotions)
         |> assign(:promo_code_input, "")
         |> assign(:applied_promo_code, nil)
         |> assign(:promo_feedback, nil)
         |> assign_cart(raw_lines)}

      normalized ->
        eval = Promotions.evaluate_cart(raw_lines, active_promotions, normalized)

        if eval.code_status == :valid do
          feedback_msg = promo_applied_feedback(eval.code_promo, eval)

          {:noreply,
           socket
           |> assign(:active_promotions, active_promotions)
           |> assign(:promo_code_input, eval.code_promo.code)
           |> assign(:applied_promo_code, eval.code_promo.code)
           |> assign(:promo_feedback, {:ok, feedback_msg})
           |> assign_cart(raw_lines)}
        else
          {:noreply,
           socket
           |> assign(:active_promotions, active_promotions)
           |> assign(:promo_code_input, String.trim(raw_code))
           |> assign(:applied_promo_code, nil)
           |> assign(:promo_feedback, {:error, "Code promo invalide ou expiré."})
           |> assign_cart(raw_lines)}
        end
    end
  end

  def handle_event("remove_promo_code", _params, socket) do
    raw_lines = cart_lines(socket.assigns.stickers_by_id, socket.assigns.quantities)

    {:noreply,
     socket
     |> assign(:promo_code_input, "")
     |> assign(:applied_promo_code, nil)
     |> assign(:promo_feedback, nil)
     |> assign_cart(raw_lines)}
  end

  def handle_event("validate", %{"checkout" => params}, socket) do
    form =
      params
      |> checkout_changeset()
      |> Map.put(:action, :validate)
      |> to_form(as: :checkout)

    {:noreply, assign(socket, :form, form)}
  end

  def handle_event("place_order", %{"checkout" => params}, socket) do
    changeset = checkout_changeset(params)

    cond do
      socket.assigns.cart_count == 0 ->
        {:noreply, put_flash(socket, :error, "Ajoute au moins un sticker avant de commander.")}

      not changeset.valid? ->
        {:noreply,
         assign(socket, :form, to_form(Map.put(changeset, :action, :validate), as: :checkout))}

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

            {:noreply,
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
             |> assign(:placed_order, order)
             |> assign(:active_sticker, nil)
             |> assign(:active_custom_sticker, nil)
             |> assign(:form, to_form(checkout_changeset(%{}), as: :checkout))
             |> apply_filter(socket.assigns.selected_category, socket.assigns.search_query)
             |> put_flash(
               :info,
               "Commande ##{order.id} enregistrée ! Un email récapitulatif t'a été envoyé."
             )}

          {:error, %Ecto.Changeset{} = order_changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(Map.put(changeset, :action, :validate), as: :checkout))
             |> put_flash(:error, checkout_error_message(order_changeset))}

          {:error, :empty_cart} ->
            {:noreply,
             put_flash(socket, :error, "Ajoute au moins un sticker avant de commander.")}

          {:error, {:out_of_stock, item_name}} ->
            all_merch = Catalog.list_active_merch_items()

            stickers_by_id =
              Map.merge(socket.assigns.stickers_by_id, Map.new(all_merch, &{&1.id, &1}))

            {:noreply,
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
             )}

          {:error, :sticker_unavailable} ->
            {:noreply, put_flash(socket, :error, "Un sticker du panier n'est plus disponible.")}

          {:error, _reason} ->
            {:noreply, put_flash(socket, :error, "Impossible d'enregistrer la commande.")}
        end
    end
  end

  def handle_event("shop_again", _params, socket) do
    {:noreply,
     socket
     |> assign(:placed_order, nil)
     |> assign(:mobile_cart_open, false)}
  end

  defp close_active_sticker(socket) do
    prev_sticker = socket.assigns.active_sticker

    socket =
      assign(socket, active_sticker: nil, active_custom_sticker: nil, active_photo_index: 0)

    if socket.assigns.live_action == :shared_sticker do
      target =
        if prev_sticker && Sticker.merch_item?(prev_sticker),
          do: ~p"/galerie",
          else: ~p"/boutique"

      push_patch(socket, to: target)
    else
      socket
    end
  end

  defp open_shared_catalog_sticker(socket, sticker) do
    cat = Map.get(socket.assigns.categories_by_slug, sticker.category)

    if cat && Category.protected?(cat) && cat.slug not in socket.assigns.unlocked_categories do
      {:noreply,
       socket
       |> assign(:active_sticker, nil)
       |> assign(:active_custom_sticker, nil)
       |> assign(:pending_unlock_category, cat)
       |> assign(:pending_shared_sticker, sticker)
       |> assign(:show_password_modal, true)
       |> assign(:page_title, "Catégorie #{cat.name} protégée · Stickers")}
    else
      {:noreply,
       socket
       |> assign(:stickers_by_id, Map.put(socket.assigns.stickers_by_id, sticker.id, sticker))
       |> assign(:active_sticker, sticker)
       |> assign(:active_custom_sticker, nil)
       |> assign(:pending_shared_sticker, nil)
       |> assign(:active_photo_index, 0)
       |> assign(:preview_scale_mode, "hd")
       |> assign(:page_title, "#{sticker.name} · Sticker")}
    end
  end

  @doc """
  Returns the unique direct-link path of a sticker (`/s/:token`), if any.
  """
  def share_path_for_sticker(_sticker, %{public_token: token}) when is_binary(token),
    do: ~p"/s/#{token}"

  def share_path_for_sticker(%{share_token: token}, _custom)
      when is_binary(token) and token != "",
      do: ~p"/s/#{token}"

  def share_path_for_sticker(_sticker, _custom), do: nil

  defp open_sticker_modal(raw_id, socket) do
    case Integer.parse(raw_id) do
      {id, ""} ->
        sticker = Map.get(socket.assigns.stickers_by_id, id)

        custom =
          cond do
            is_nil(sticker) ->
              nil

            Map.get(sticker, :custom, false) ->
              Enum.find(socket.assigns.my_custom_stickers, &(&1.sticker_id == id)) ||
                CustomStickers.get_by_sticker_id(id)

            true ->
              nil
          end

        {:noreply,
         socket
         |> assign(:active_sticker, sticker)
         |> assign(:active_custom_sticker, custom)
         |> assign(:active_photo_index, 0)
         |> assign(:preview_scale_mode, "hd")}

      _ ->
        {:noreply, socket}
    end
  end

  defp step_active_sticker(socket, dir) do
    ids = socket.assigns.filtered_sticker_ids
    active = socket.assigns.active_sticker

    if is_nil(active) or length(ids) <= 1 do
      socket
    else
      total = length(ids)
      idx = Enum.find_index(ids, &(&1 == active.id)) || 0
      step = if dir == "prev", do: -1, else: 1
      next_idx = Integer.mod(idx + step, total)
      next_id = Enum.at(ids, next_idx)
      assign(socket, :active_sticker, Map.get(socket.assigns.stickers_by_id, next_id))
    end
  end

  defp apply_filter(socket, category, search_query) do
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

  defp filter_stickers(stickers, category, unlocked_categories, categories_by_slug, search_query) do
    normalized_query =
      search_query
      |> to_string()
      |> String.trim()
      |> String.downcase()

    Enum.filter(stickers, fn sticker ->
      is_unlocked = sticker_unlocked?(sticker, unlocked_categories, categories_by_slug)

      category_match =
        case category do
          "all" ->
            is_unlocked

          other ->
            sticker.category == other and is_unlocked
        end

      search_match =
        normalized_query == "" or
          String.contains?(String.downcase(sticker.name), normalized_query) or
          Enum.any?(sticker.tags || [], fn tag ->
            String.contains?(String.downcase(tag), normalized_query)
          end)

      category_match and search_match
    end)
  end

  defp sticker_unlocked?(sticker, unlocked_categories, categories_by_slug) do
    sticker_cat = Map.get(categories_by_slug, sticker.category)
    is_protected = Category.protected?(sticker_cat)
    sticker.category in unlocked_categories or not is_protected
  end

  defp compute_category_counts(all_stickers, categories, unlocked_categories, categories_by_slug) do
    by_slug = Enum.frequencies_by(all_stickers, & &1.category)

    all_visible_count =
      Enum.count(all_stickers, &sticker_unlocked?(&1, unlocked_categories, categories_by_slug))

    categories
    |> Map.new(fn cat -> {cat.slug, Map.get(by_slug, cat.slug, 0)} end)
    |> Map.put("all", all_visible_count)
  end

  def grid_classes("2"),
    do: "grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-3 xl:grid-cols-4 gap-3 sm:gap-4"

  def grid_classes("4"),
    do: "grid-cols-4 sm:grid-cols-5 md:grid-cols-6 lg:grid-cols-5 xl:grid-cols-6 gap-2 sm:gap-3"

  def grid_classes(_),
    do:
      "grid-cols-3 sm:grid-cols-4 md:grid-cols-5 lg:grid-cols-4 xl:grid-cols-5 gap-2.5 sm:gap-3.5"

  def category_count(category_counts, slug) do
    Map.get(category_counts, slug, 0)
  end

  def visible_count(filtered_sticker_ids), do: length(filtered_sticker_ids)

  def category_name(categories_by_slug, slug) do
    case Map.get(categories_by_slug, slug) do
      %Category{name: name} -> name
      _ -> String.capitalize(to_string(slug))
    end
  end

  def category_protected?(categories_by_slug, slug) do
    case Map.get(categories_by_slug, slug) do
      %Category{} = cat -> Category.protected?(cat)
      _ -> false
    end
  end

  defp filter_merch_items(items, "art"), do: Enum.filter(items, &(&1.product_type == "art"))
  defp filter_merch_items(items, "merch"), do: Enum.filter(items, &(&1.product_type == "merch"))
  defp filter_merch_items(items, "preorder"), do: Enum.filter(items, & &1.preorder)
  defp filter_merch_items(items, _), do: items

  defp bump_quantity(socket, raw_id, format_id, delta) do
    with {id, ""} <- Integer.parse(raw_id),
         %{} = sticker <- Map.get(socket.assigns.stickers_by_id, id) do
      key = {id, format_id}
      stock_cap = Map.get(sticker, :stock_quantity)

      if delta > 0 and is_integer(stock_cap) and stock_cap <= 0 do
        put_flash(socket, :error, "« #{sticker.name} » est épuisé.")
      else
        max_allowed =
          if is_integer(stock_cap), do: min(@max_quantity, max(stock_cap, 0)), else: @max_quantity

        quantities =
          Map.update(socket.assigns.quantities, key, min(max(delta, 0), max_allowed), fn qty ->
            (qty + delta) |> max(0) |> min(max_allowed)
          end)

        socket
        |> assign(:quantities, quantities)
        |> assign_cart(cart_lines(socket.assigns.stickers_by_id, quantities))
        |> assign(:placed_order, nil)
        |> maybe_stream_insert_catalog_sticker(sticker)
      end
    else
      _ -> socket
    end
  end

  defp maybe_stream_insert_catalog_sticker(socket, %{custom: true}), do: socket

  defp maybe_stream_insert_catalog_sticker(socket, %{product_type: t}) when t != "sticker",
    do: socket

  defp maybe_stream_insert_catalog_sticker(socket, sticker) do
    if socket.assigns.live_action != :customizer and
         sticker.id in socket.assigns.filtered_sticker_ids do
      stream_insert(socket, :stickers, sticker)
    else
      socket
    end
  end

  defp parse_custom_quantity(qty) when is_integer(qty) and qty >= 1, do: min(qty, @max_quantity)

  defp parse_custom_quantity(qty) when is_binary(qty) do
    case Integer.parse(String.trim(qty)) do
      {n, ""} when n >= 1 -> min(n, @max_quantity)
      _ -> 1
    end
  end

  defp parse_custom_quantity(_), do: 1

  defp assign_cart(socket, raw_lines) do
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

  def auto_promos_for_sticker(active_promotions, sticker) do
    Promotions.auto_promotions_for_sticker(active_promotions, sticker)
  end

  def max_auto_discount_for_sticker(active_promotions, sticker) do
    active_promotions
    |> Promotions.auto_promotions_for_sticker(sticker)
    |> Enum.map(&Promotion.max_discount_percent/1)
    |> Enum.max(fn -> 0 end)
  end

  def promo_scope_hint(%Promotion{scope_type: "tag", target_tag: tag}) when is_binary(tag) do
    "##{tag}"
  end

  def promo_scope_hint(%Promotion{scope_type: "stickers"}), do: "éligibles"
  def promo_scope_hint(_), do: "de la boutique"

  @doc """
  Computes scaled pixel dimensions for comparing a sticker format against a
  familiar physical reference (`"iphone"` 71×147 mm or `"a4"` 210×297 mm).
  """
  def preview_scale_geometry("iphone", width_mm, height_mm) do
    scale_against_reference(71, 147, width_mm, height_mm, 12, "iPhone · 7,1×14,7 cm")
  end

  def preview_scale_geometry("a4", width_mm, height_mm) do
    scale_against_reference(210, 297, width_mm, height_mm, 10, "Feuille A4 · 21×29,7 cm")
  end

  defp scale_against_reference(ref_w_mm, ref_h_mm, width_mm, height_mm, min_px, ref_label) do
    max_w = 200.0
    max_h = 168.0
    px_per_mm = min(max_w / max(ref_w_mm, width_mm), max_h / max(ref_h_mm, height_mm))

    %{
      ref_w_px: round(ref_w_mm * px_per_mm),
      ref_h_px: round(ref_h_mm * px_per_mm),
      sticker_w_px: max(min_px, round(width_mm * px_per_mm)),
      sticker_h_px: max(min_px, round(height_mm * px_per_mm)),
      ref_label: ref_label
    }
  end

  defp promo_applied_feedback(code_promo, eval) do
    eligible_qty = Map.get(eval.eligible_qty_by_promo_id, code_promo.id, 0)
    first_tier = List.first(code_promo.tiers || [])

    cond do
      Enum.any?(eval.applied_promos, &(&1.id == code_promo.id)) ->
        "Code #{code_promo.code} appliqué !"

      first_tier && eligible_qty < first_tier["min_qty"] ->
        missing = first_tier["min_qty"] - eligible_qty

        "Code #{code_promo.code} activé : ajoute encore #{missing} sticker(s) #{promo_scope_hint(code_promo)} pour débloquer -#{first_tier["discount_percent"]}%."

      true ->
        "Code #{code_promo.code} activé !"
    end
  end

  defp cart_lines(stickers_by_id, quantities) do
    quantities
    |> Enum.filter(fn {_key, qty} -> qty > 0 end)
    |> Enum.map(fn {{id, format_id}, qty} ->
      sticker = Map.fetch!(stickers_by_id, id)
      format = Formats.get_for_sticker(sticker, format_id)
      unit_price = Formats.price_for_sticker(sticker, format.id)

      %{
        sticker: sticker,
        format: format,
        quantity: qty,
        unit_price_cents: unit_price,
        line_total_cents: qty * unit_price
      }
    end)
    |> Enum.sort_by(&{&1.sticker.name, &1.format.id})
  end

  defp checkout_changeset(attrs) do
    {%{}, @checkout_types}
    |> Ecto.Changeset.cast(attrs, [:first_name, :last_name, :email, :payment_method, :notes])
    |> Ecto.Changeset.validate_required([:first_name, :last_name, :email], message: "obligatoire")
    |> Ecto.Changeset.validate_length(:first_name, min: 1, max: 60)
    |> Ecto.Changeset.validate_length(:last_name, min: 1, max: 60)
    |> Ecto.Changeset.validate_length(:notes, max: 500)
    |> Ecto.Changeset.validate_format(:email, ~r/^[^\s]+@[^\s]+$/,
      message: "adresse email invalide"
    )
  end

  defp build_order_notes(checkout) do
    payment_label =
      case Map.get(checkout, :payment_method) do
        "cash" -> "Paiement prévu : Cash (espèces)"
        "wero" -> "Paiement prévu : Wero"
        "rib" -> "Paiement prévu : Virement (RIB demandé)"
        _ -> nil
      end

    custom_notes =
      case Map.get(checkout, :notes) do
        notes when is_binary(notes) ->
          trimmed = String.trim(notes)
          if trimmed == "", do: nil, else: trimmed

        _ ->
          nil
      end

    [payment_label, custom_notes]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" · ")
    |> case do
      "" -> nil
      combined -> combined
    end
  end

  defp checkout_error_message(changeset) do
    changeset
    |> Ecto.Changeset.traverse_errors(fn {message, _opts} -> message end)
    |> Map.values()
    |> List.flatten()
    |> Enum.join(" ")
    |> case do
      "" -> "Impossible d'enregistrer la commande."
      message -> message
    end
  end

  def selected_format(selected_formats, sticker_id) do
    Map.get(selected_formats, sticker_id, Formats.default_id())
  end

  def quantity(quantities, sticker_id, format_id) do
    Map.get(quantities, {sticker_id, format_id}, 0)
  end

  def quantity(quantities, sticker_id) do
    quantity(quantities, sticker_id, Formats.default_id())
  end

  def total_sticker_quantity(quantities, sticker_id) do
    Enum.reduce(quantities, 0, fn
      {{^sticker_id, _format_id}, qty}, acc when qty > 0 -> acc + qty
      _, acc -> acc
    end)
  end

  defp parse_id(id) when is_integer(id), do: id

  defp parse_id(id) when is_binary(id) do
    case Integer.parse(id) do
      {int, ""} -> int
      _ -> 0
    end
  end
end
