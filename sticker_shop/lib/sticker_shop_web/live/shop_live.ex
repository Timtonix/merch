defmodule StickerShopWeb.ShopLive do
  use StickerShopWeb, :live_view

  import StickerShopWeb.Shop.Helpers

  alias StickerShop.Catalog
  alias StickerShop.Catalog.{Category, Formats, Sticker}
  alias StickerShop.CustomStickers
  alias StickerShop.Orders.OrderNotifier
  alias StickerShop.Promotions
  alias StickerShop.RateLimiter
  alias StickerShopWeb.CustomStickerEditor

  alias StickerShopWeb.Shop.{
    CartComponents,
    CartManager,
    GalleryComponents,
    LandingComponents,
    ProductModalComponents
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
      |> assign(:client_ip, extract_client_ip(socket))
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
      |> assign(:active_variant_id, nil)
      |> assign(:pending_shared_sticker, nil)
      |> assign(:last_created_custom, nil)
      |> assign(:preview_scale_mode, "hd")
      |> assign(:my_custom_stickers, [])
      |> assign(:initialized_params?, false)
      |> assign(:quantities, %{})
      |> assign(:custom_prices, %{})
      |> assign(:promo_code_input, "")
      |> assign(:applied_promo_code, nil)
      |> assign(:promo_feedback, nil)
      |> CartManager.assign_cart([])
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
        CartManager.apply_filter(
          socket,
          socket.assigns.selected_category,
          socket.assigns.search_query
        )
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
    {:noreply, CartManager.apply_filter(socket, "all", socket.assigns.search_query)}
  end

  def handle_event("filter_category", %{"category" => slug}, socket) do
    cat = Map.get(socket.assigns.categories_by_slug, slug)

    if cat && Category.protected?(cat) && slug not in socket.assigns.unlocked_categories do
      {:noreply,
       socket
       |> assign(:pending_unlock_category, cat)
       |> assign(:show_password_modal, true)}
    else
      {:noreply, CartManager.apply_filter(socket, slug, socket.assigns.search_query)}
    end
  end

  def handle_event("search", %{"query" => query}, socket) do
    {:noreply, CartManager.apply_filter(socket, socket.assigns.selected_category, query)}
  end

  def handle_event("clear_search", _params, socket) do
    {:noreply, CartManager.apply_filter(socket, socket.assigns.selected_category, "")}
  end

  def handle_event("reset_filters", _params, socket) do
    {:noreply, CartManager.apply_filter(socket, "all", "")}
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

  def handle_event("select_variant", %{"variant_id" => "cover"}, socket) do
    {:noreply, assign(socket, :active_variant_id, :cover)}
  end

  def handle_event("select_variant", %{"variant_id" => raw_vid}, socket) do
    case Integer.parse(to_string(raw_vid)) do
      {vid, ""} when vid > 0 ->
        {:noreply, assign(socket, :active_variant_id, vid)}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("select_free_price", %{"sticker_id" => raw_id, "cents" => raw_cents}, socket) do
    with {id, ""} <- Integer.parse(to_string(raw_id)),
         {cents, ""} <- Integer.parse(to_string(raw_cents)),
         %Sticker{} = sticker <- Map.get(socket.assigns.stickers_by_id, id) do
      {:noreply, apply_free_price_choice(socket, sticker, cents)}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("set_free_price", %{"sticker_id" => raw_id, "price_euros" => raw_str}, socket) do
    with {id, ""} <- Integer.parse(to_string(raw_id)),
         %Sticker{} = sticker <- Map.get(socket.assigns.stickers_by_id, id),
         {:ok, cents} <- parse_free_price_cents(raw_str) do
      {:noreply, apply_free_price_choice(socket, sticker, cents)}
    else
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
    case RateLimiter.allow?(:unlock_category, socket.assigns.client_ip, 10, 300_000) do
      {:error, :rate_limited} ->
        {:noreply,
         put_flash(
           socket,
           :error,
           "Trop de tentatives de mot de passe. Patiente quelques minutes."
         )}

      :ok ->
        do_unlock_category(pwd, socket)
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
       |> CartManager.maybe_stream_insert_catalog_sticker(sticker)}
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
       |> CartManager.maybe_stream_insert_catalog_sticker(sticker)}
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
       |> CartManager.maybe_stream_insert_catalog_sticker(sticker)}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("inc", %{"id" => id} = params, socket) do
    format =
      Map.get(params, "format") || selected_format(socket.assigns.selected_formats, parse_id(id))

    {:noreply, CartManager.bump_quantity(socket, id, format, 1)}
  end

  def handle_event("dec", %{"id" => id} = params, socket) do
    format =
      Map.get(params, "format") || selected_format(socket.assigns.selected_formats, parse_id(id))

    {:noreply, CartManager.bump_quantity(socket, id, format, -1)}
  end

  def handle_event("remove_line", %{"id" => raw_id, "format" => format_id}, socket) do
    {:noreply, CartManager.remove_line(socket, raw_id, format_id)}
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

  def handle_event("restore_cart", %{"items" => raw_items} = params, socket)
      when is_list(raw_items) do
    {:noreply, CartManager.restore_cart(socket, raw_items, params)}
  end

  def handle_event("restore_cart", _params, socket), do: {:noreply, socket}

  def handle_event("create_custom_sticker", params, socket) do
    case RateLimiter.allow?(:custom_sticker, socket.assigns.client_ip, 10, 600_000) do
      {:error, :rate_limited} ->
        msg = "Trop de créations en peu de temps. Patiente quelques minutes."
        {:reply, %{ok: false, error: msg}, put_flash(socket, :error, msg)}

      :ok ->
        do_create_custom_sticker(params, socket)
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
    {:noreply, CartManager.apply_promo_code(socket, raw_code)}
  end

  def handle_event("remove_promo_code", _params, socket) do
    {:noreply, CartManager.remove_promo_code(socket)}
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
    case RateLimiter.allow?(:place_order, socket.assigns.client_ip, 5, 600_000) do
      {:error, :rate_limited} ->
        {:noreply,
         put_flash(
           socket,
           :error,
           "Trop de commandes envoyées en peu de temps. Réessaie dans quelques minutes."
         )}

      :ok ->
        {:noreply, CartManager.place_order(socket, params)}
    end
  end

  def handle_event("shop_again", _params, socket) do
    {:noreply,
     socket
     |> assign(:placed_order, nil)
     |> assign(:mobile_cart_open, false)}
  end

  defp do_unlock_category(pwd, socket) do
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
        |> CartManager.apply_filter(target_cat.slug, socket.assigns.search_query)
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

  defp do_create_custom_sticker(params, socket) do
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
          |> CartManager.bump_quantity(Integer.to_string(sticker.id), format_id, qty)
          |> push_event("custom_sticker_saved", %{token: custom.public_token})
          |> put_flash(:info, "Sticker personnalisé généré en HD et ajouté au panier !")

        {:reply, %{ok: true, sticker_id: sticker.id}, socket}

      {:error, reason} when is_binary(reason) ->
        {:reply, %{ok: false, error: reason}, put_flash(socket, :error, reason)}
    end
  end

  defp close_active_sticker(socket) do
    prev_sticker = socket.assigns.active_sticker

    socket =
      assign(socket,
        active_sticker: nil,
        active_custom_sticker: nil,
        active_variant_id: nil,
        active_photo_index: 0
      )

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
      first_variant = active_variant_for_sticker(sticker, nil)

      {:noreply,
       socket
       |> assign(:stickers_by_id, Map.put(socket.assigns.stickers_by_id, sticker.id, sticker))
       |> assign(:active_sticker, sticker)
       |> assign(:active_custom_sticker, nil)
       |> assign(:active_variant_id, first_variant && first_variant.id)
       |> assign(:pending_shared_sticker, nil)
       |> assign(:active_photo_index, 0)
       |> assign(:preview_scale_mode, "hd")
       |> assign(:page_title, "#{sticker.name} · Sticker")}
    end
  end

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

        first_variant = if sticker, do: active_variant_for_sticker(sticker, nil), else: nil

        {:noreply,
         socket
         |> assign(:active_sticker, sticker)
         |> assign(:active_custom_sticker, custom)
         |> assign(:active_variant_id, first_variant && first_variant.id)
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

  defp apply_free_price_choice(socket, %Sticker{} = sticker, cents) do
    min_c = Sticker.effective_min_price_cents(sticker)
    clamped = cents |> max(min_c) |> min(100_000)

    fmt_id =
      if Sticker.has_variants?(sticker) do
        case active_variant_for_sticker(sticker, socket.assigns.active_variant_id) do
          nil -> selected_format(socket.assigns.selected_formats, sticker.id)
          v -> StickerShop.Catalog.ProductVariant.format_key(v)
        end
      else
        selected_format(socket.assigns.selected_formats, sticker.id)
      end

    custom_prices =
      socket.assigns.custom_prices
      |> Map.put(sticker.id, clamped)
      |> Map.put({sticker.id, fmt_id}, clamped)

    raw_lines =
      cart_lines(socket.assigns.stickers_by_id, socket.assigns.quantities, custom_prices)

    socket
    |> assign(:custom_prices, custom_prices)
    |> CartManager.assign_cart(raw_lines)
    |> CartManager.push_cart_sync()
  end

  defp extract_client_ip(socket) do
    if connected?(socket) do
      x_headers = get_connect_info(socket, :x_headers) || []

      case List.keyfind(x_headers, "x-forwarded-for", 0) do
        {_, forwarded} ->
          forwarded
          |> String.split(",")
          |> List.first()
          |> String.trim()

        _ ->
          case get_connect_info(socket, :peer_data) do
            %{address: addr} -> addr |> :inet.ntoa() |> to_string()
            _ -> "unknown"
          end
      end
    else
      "unknown"
    end
  end
end
