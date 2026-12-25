defmodule StickerShopWeb.Shop.Helpers do
  @moduledoc """
  Pure display, filtering, geometry, pricing, and checkout validation helpers
  shared across `ShopLive`, `CartManager`, and Shop function components.
  """

  use StickerShopWeb, :verified_routes

  alias StickerShop.Catalog.{Category, Formats, ProductVariant, Sticker}
  alias StickerShop.Promotions
  alias StickerShop.Promotions.Promotion

  @max_quantity 99
  @checkout_types %{
    first_name: :string,
    last_name: :string,
    email: :string,
    payment_method: :string,
    delivery_method: :string,
    shipping_address: :string,
    shipping_address_complement: :string,
    shipping_postal_code: :string,
    shipping_city: :string,
    shipping_country: :string,
    notes: :string
  }

  def max_quantity, do: @max_quantity

  @doc """
  Returns the unique direct-link path of a sticker (`/s/:token`), if any.
  """
  def share_path_for_sticker(_sticker, %{public_token: token}) when is_binary(token),
    do: ~p"/s/#{token}"

  def share_path_for_sticker(%{share_token: token} = sticker, _custom)
      when is_binary(token) and token != "" do
    if Sticker.merch_item?(sticker), do: ~p"/galerie/#{token}", else: ~p"/s/#{token}"
  end

  def share_path_for_sticker(_sticker, _custom), do: nil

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

  def filter_stickers(stickers, category, unlocked_categories, categories_by_slug, search_query) do
    normalized_query =
      search_query
      |> to_string()
      |> String.trim()
      |> String.downcase()

    Enum.filter(stickers, fn sticker ->
      is_unlocked = sticker_unlocked?(sticker, unlocked_categories, categories_by_slug)

      category_match =
        case category do
          "all" -> is_unlocked
          other -> sticker.category == other and is_unlocked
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

  def sticker_unlocked?(sticker, unlocked_categories, categories_by_slug) do
    sticker_cat = Map.get(categories_by_slug, sticker.category)
    is_protected = Category.protected?(sticker_cat)
    sticker.category in unlocked_categories or not is_protected
  end

  def compute_category_counts(all_stickers, categories, unlocked_categories, categories_by_slug) do
    by_slug = Enum.frequencies_by(all_stickers, & &1.category)

    all_visible_count =
      Enum.count(all_stickers, &sticker_unlocked?(&1, unlocked_categories, categories_by_slug))

    categories
    |> Map.new(fn cat -> {cat.slug, Map.get(by_slug, cat.slug, 0)} end)
    |> Map.put("all", all_visible_count)
  end

  def filter_merch_items(
        items,
        filter,
        search_query \\ "",
        available_only \\ false,
        sort \\ "recent"
      ) do
    query =
      search_query
      |> to_string()
      |> String.trim()
      |> String.downcase()

    filtered =
      Enum.filter(items, fn item ->
        type_ok =
          case filter do
            "art" -> item.product_type == "art"
            "merch" -> item.product_type == "merch"
            "preorder" -> item.preorder == true
            "pwyw" -> Map.get(item, :pay_what_you_want, false) == true
            _ -> true
          end

        avail_ok = if available_only, do: not Sticker.out_of_stock?(item), else: true

        search_ok =
          query == "" or
            String.contains?(String.downcase(item.name || ""), query) or
            String.contains?(String.downcase(item.technique || ""), query) or
            String.contains?(String.downcase(item.dimensions_label || ""), query) or
            String.contains?(String.downcase(item.description || ""), query) or
            Enum.any?(item.tags || [], &String.contains?(String.downcase(&1), query))

        type_ok and avail_ok and search_ok
      end)

    case sort do
      "price_asc" -> Enum.sort_by(filtered, & &1.unit_price_cents)
      "price_desc" -> Enum.sort_by(filtered, & &1.unit_price_cents, :desc)
      _ -> filtered
    end
  end

  def compute_gallery_counts(items) when is_list(items) do
    %{
      "all" => length(items),
      "art" => Enum.count(items, &(&1.product_type == "art")),
      "merch" => Enum.count(items, &(&1.product_type == "merch")),
      "preorder" => Enum.count(items, & &1.preorder),
      "pwyw" => Enum.count(items, &Map.get(&1, :pay_what_you_want, false))
    }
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

  def promo_applied_feedback(code_promo, eval) do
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

  def cart_lines(stickers_by_id, quantities, custom_prices \\ %{}) do
    quantities
    |> Enum.filter(fn {_key, qty} -> qty > 0 end)
    |> Enum.flat_map(fn {{id, format_id}, qty} ->
      case Map.fetch(stickers_by_id, id) do
        :error ->
          []

        {:ok, sticker} ->
          format = Formats.get_for_sticker(sticker, format_id)

          variant =
            case ProductVariant.parse_format_key(to_string(format_id)) do
              {:ok, vid} -> Enum.find(Sticker.loaded_variants(sticker), &(&1.id == vid))
              _ -> nil
            end

          unit_price =
            if Map.get(sticker, :pay_what_you_want, false) do
              min_c = Sticker.effective_min_price_cents(sticker)

              chosen =
                Map.get(custom_prices, {id, format_id}) ||
                  Map.get(custom_prices, id) ||
                  sticker.unit_price_cents

              max(chosen, min_c)
            else
              Formats.price_for_sticker(sticker, format.id)
            end

          [
            %{
              sticker: sticker,
              variant: variant,
              variant_id: variant && variant.id,
              variant_label: variant && variant.label,
              image_path: (variant && variant.image_path) || sticker.image_path,
              format: format,
              format_id: format_id,
              quantity: qty,
              unit_price_cents: unit_price,
              line_total_cents: qty * unit_price
            }
          ]
      end
    end)
    |> Enum.sort_by(fn line -> {line.sticker.id, line.format_id} end)
  end

  def active_variant_for_sticker(_sticker, :cover), do: nil

  def active_variant_for_sticker(sticker, active_variant_id) do
    variants = Sticker.loaded_variants(sticker)

    cond do
      variants == [] ->
        nil

      is_integer(active_variant_id) ->
        Enum.find(variants, &(&1.id == active_variant_id)) ||
          Enum.find(variants, &((&1.stock_quantity || 0) > 0)) ||
          List.first(variants)

      true ->
        Enum.find(variants, &((&1.stock_quantity || 0) > 0)) || List.first(variants)
    end
  end

  def selected_free_price_cents(custom_prices, sticker, format_id) do
    min_c = Sticker.effective_min_price_cents(sticker)

    chosen =
      Map.get(custom_prices, {sticker.id, format_id}) ||
        Map.get(custom_prices, sticker.id) ||
        sticker.unit_price_cents

    max(chosen, min_c)
  end

  def free_price_presets(sticker) do
    min_c = Sticker.effective_min_price_cents(sticker)
    suggested = sticker.unit_price_cents || 1500

    [min_c, suggested, suggested + 500, suggested + 1000]
    |> Enum.filter(&(&1 >= min_c))
    |> Enum.uniq()
    |> Enum.sort()
  end

  def parse_free_price_cents(raw) when is_binary(raw) do
    cleaned =
      raw
      |> String.trim()
      |> String.replace("€", "")
      |> String.replace(",", ".")
      |> String.trim()

    case Float.parse(cleaned) do
      {euros, ""} when euros >= 0 ->
        {:ok, round(euros * 100)}

      _ ->
        case Integer.parse(cleaned) do
          {euros, ""} when euros >= 0 -> {:ok, euros * 100}
          _ -> :error
        end
    end
  end

  def parse_free_price_cents(_), do: :error

  def format_euro_input(cents) when is_integer(cents) do
    :erlang.float_to_binary(cents / 100.0, decimals: 2)
  end

  def checkout_changeset(attrs) do
    defaults = %{
      delivery_method: "pickup",
      shipping_country: "France",
      payment_method: "cash"
    }

    changeset =
      {defaults, @checkout_types}
      |> Ecto.Changeset.cast(attrs, Map.keys(@checkout_types))
      |> normalize_checkout_delivery_method()
      |> Ecto.Changeset.validate_required([:first_name, :last_name, :email],
        message: "Ce champ est requis."
      )
      |> Ecto.Changeset.validate_length(:first_name, min: 1, max: 60)
      |> Ecto.Changeset.validate_length(:last_name, min: 1, max: 60)
      |> Ecto.Changeset.validate_format(:email, ~r/^[^\s]+@[^\s]+$/, message: "Email invalide.")
      |> Ecto.Changeset.validate_inclusion(:delivery_method, ["pickup", "postal"],
        message: "Choisis un mode de livraison."
      )
      |> Ecto.Changeset.validate_length(:notes, max: 900)

    if Ecto.Changeset.get_field(changeset, :delivery_method) == "postal" do
      changeset
      |> Ecto.Changeset.validate_inclusion(:payment_method, ["wero", "rib"],
        message: "Choisis Wero ou Virement (RIB) pour un envoi postal."
      )
      |> Ecto.Changeset.validate_required(
        [:shipping_address, :shipping_postal_code, :shipping_city, :shipping_country],
        message: "Ce champ est requis."
      )
      |> Ecto.Changeset.validate_length(:shipping_address, min: 2, max: 200)
      |> Ecto.Changeset.validate_length(:shipping_address_complement, max: 200)
      |> Ecto.Changeset.validate_length(:shipping_postal_code, min: 2, max: 20)
      |> Ecto.Changeset.validate_length(:shipping_city, min: 1, max: 120)
      |> Ecto.Changeset.validate_length(:shipping_country, min: 2, max: 80)
    else
      Ecto.Changeset.validate_inclusion(changeset, :payment_method, ["cash", "wero", "rib"],
        message: "Choisis un moyen de paiement."
      )
    end
  end

  defp normalize_checkout_delivery_method(changeset) do
    case Ecto.Changeset.get_field(changeset, :delivery_method) do
      method when is_binary(method) ->
        normalized =
          if String.trim(String.downcase(method)) == "postal", do: "postal", else: "pickup"

        Ecto.Changeset.put_change(changeset, :delivery_method, normalized)

      _ ->
        Ecto.Changeset.put_change(changeset, :delivery_method, "pickup")
    end
  end

  def build_order_notes(checkout) do
    method_label =
      case Map.get(checkout, :payment_method) do
        "cash" -> "Paiement prévu : Cash (espèces)"
        "wero" -> "Paiement prévu : Wero"
        "rib" -> "Paiement prévu : Virement (RIB demandé)"
        _ -> nil
      end

    user_note =
      case Map.get(checkout, :notes) do
        n when is_binary(n) -> String.trim(n)
        _ -> ""
      end

    [method_label, if(user_note != "", do: user_note, else: nil)]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" · ")
    |> case do
      "" -> nil
      combined -> combined
    end
  end

  def checkout_error_message(changeset) do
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

  def parse_custom_quantity(qty) when is_integer(qty) and qty >= 1, do: min(qty, @max_quantity)

  def parse_custom_quantity(qty) when is_binary(qty) do
    case Integer.parse(String.trim(qty)) do
      {n, ""} when n >= 1 -> min(n, @max_quantity)
      _ -> 1
    end
  end

  def parse_custom_quantity(_), do: 1

  def parse_id(id) when is_integer(id), do: id

  def parse_id(id) when is_binary(id) do
    case Integer.parse(id) do
      {int, ""} -> int
      _ -> 0
    end
  end
end
