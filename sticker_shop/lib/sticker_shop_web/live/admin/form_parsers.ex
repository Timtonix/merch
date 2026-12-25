defmodule StickerShopWeb.Admin.FormParsers do
  @moduledoc """
  Pure formatting, parsing, dimension scaling, and label helpers shared across
  the Admin LiveView, handler modules, and function components.
  """

  alias StickerShop.Catalog.{Category, Formats, Sticker}
  alias StickerShop.Orders.Order
  alias StickerShop.Promotions.Promotion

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
    cond do
      is_binary(Map.get(item, :variant_label)) and item.variant_label != "" ->
        "#{item.variant_label} · #{StickerShop.Catalog.format_price_cents(item.unit_price_cents)}"

      StickerShop.Orders.OrderItem.merch_item?(item) && item.sticker &&
          item.sticker.pay_what_you_want ->
        "Prix libre · #{StickerShop.Catalog.format_price_cents(item.unit_price_cents)}"

      StickerShop.Orders.OrderItem.merch_item?(item) ->
        label =
          if StickerShop.Orders.OrderItem.effective_product_type(item) == "art",
            do: "Pièce",
            else: "Article"

        "#{label} · #{StickerShop.Catalog.format_price_cents(item.unit_price_cents)}"

      true ->
        format = Formats.get(item.format)
        dims = Formats.format_dimensions_label(item.width_mm, item.height_mm)
        "#{Map.get(format, :short_label, format.label)} (#{dims})"
    end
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

  def status_label(:fulfilled, %Order{delivery_method: "postal"}), do: "Expédiée"
  def status_label(status, _order), do: status_label(status)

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

  def filter_admin_stickers(stickers, category, search_query) do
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

  def toggle_tag_in_string(current_str, tag) do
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

  def parse_optional_price_cents(nil), do: {:ok, nil}

  def parse_optional_price_cents(str) when is_binary(str) do
    if String.trim(str) == "" do
      {:ok, nil}
    else
      parse_price_cents(str)
    end
  end

  def parse_optional_non_neg_price_cents(nil), do: {:ok, nil}

  def parse_optional_non_neg_price_cents(str) when is_binary(str) do
    cleaned =
      str
      |> String.trim()
      |> String.replace("€", "")
      |> String.replace(",", ".")
      |> String.trim()

    if cleaned == "" do
      {:ok, nil}
    else
      case Float.parse(cleaned) do
        {euros, ""} when euros >= 0 ->
          {:ok, round(euros * 100)}

        _ ->
          case Integer.parse(cleaned) do
            {euros, ""} when euros >= 0 -> {:ok, euros * 100}
            _ -> {:error, "Format de prix invalide (ex: 5.00 ou 0)"}
          end
      end
    end
  end

  def parse_optional_stock(nil), do: {:ok, nil}

  def parse_optional_stock(str) when is_binary(str) do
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

  def extract_tiers_from_params(tiers_param, _fallback) when is_map(tiers_param) do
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

  def extract_tiers_from_params(tiers_param, _fallback) when is_list(tiers_param) do
    Enum.map(tiers_param, fn v ->
      %{
        "min_qty" => to_string(Map.get(v, "min_qty") || Map.get(v, :min_qty) || ""),
        "discount_percent" =>
          to_string(Map.get(v, "discount_percent") || Map.get(v, :discount_percent) || "")
      }
    end)
  end

  def extract_tiers_from_params(_, fallback), do: fallback

  def suggest_dimensions_from_ratio(ratio) do
    if ratio >= 0.92 and ratio <= 1.08 do
      {60, 60}
    else
      w = round(:math.sqrt(3600.0 * ratio)) |> max(15) |> min(200)
      h = round(:math.sqrt(3600.0 / ratio)) |> max(15) |> min(200)
      {w, h}
    end
  end

  def scale_to_max_side(ratio, max_side_mm)
      when is_number(ratio) and ratio > 0 and is_integer(max_side_mm) do
    if ratio >= 1.0 do
      {max_side_mm, round(max_side_mm / ratio) |> max(10) |> min(202)}
    else
      {round(max_side_mm * ratio) |> max(10) |> min(202), max_side_mm}
    end
  end

  def current_form_ratio(params, fallback_ratio) do
    with {w, ""} when w > 0 <- Integer.parse(to_string(Map.get(params, "width_mm", ""))),
         {h, ""} when h > 0 <- Integer.parse(to_string(Map.get(params, "height_mm", ""))) do
      w / h
    else
      _ -> fallback_ratio
    end
  end

  def adjust_dimensions_by_ratio(params, prev_params, ratio) do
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

  def format_price_input(cents) when is_integer(cents) do
    :erlang.float_to_binary(cents / 100.0, decimals: 2)
  end

  def parse_price_cents(nil), do: {:error, "Le prix est requis"}

  def parse_price_cents(price_str) when is_binary(price_str) do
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
