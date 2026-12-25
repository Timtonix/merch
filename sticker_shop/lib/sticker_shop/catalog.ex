defmodule StickerShop.Catalog do
  @moduledoc """
  Catalog of merch stickers and categories shown in the public shop.
  """

  import Ecto.Query, warn: false
  alias StickerShop.Repo
  alias StickerShop.Catalog.{BonusSticker, Category, ProductVariant, Sticker}
  alias StickerShop.Orders.OrderItem

  def broadcast_catalog_updated do
    if Process.whereis(StickerShop.PubSub) do
      Phoenix.PubSub.broadcast(StickerShop.PubSub, "catalog:updates", :catalog_updated)
    else
      :ok
    end
  end

  # --- Stickers ---

  def list_stickers do
    Repo.all(
      from s in Sticker,
        where: s.custom == false and s.product_type == "sticker",
        order_by: [desc: s.inserted_at, desc: s.id]
    )
  end

  def list_active_stickers(opts \\ []) do
    base =
      from s in Sticker,
        where: s.active == true and s.custom == false and s.product_type == "sticker",
        order_by: [desc: s.inserted_at, desc: s.id]

    Enum.reduce(opts, base, fn
      {:category, category}, query when is_binary(category) and category != "all" ->
        from s in query, where: s.category == ^category

      _, query ->
        query
    end)
    |> Repo.all()
  end

  def list_merch_items do
    Repo.all(
      from s in Sticker,
        where: s.custom == false and s.product_type in ["art", "merch"],
        order_by: [desc: s.inserted_at, desc: s.id],
        preload: [variants: ^variants_query()]
    )
  end

  def list_active_merch_items(opts \\ []) do
    base =
      from s in Sticker,
        where: s.active == true and s.custom == false and s.product_type in ["art", "merch"],
        order_by: [desc: s.inserted_at, desc: s.id],
        preload: [variants: ^variants_query()]

    Enum.reduce(opts, base, fn
      {:product_type, type}, query when type in ["art", "merch"] ->
        from s in query, where: s.product_type == ^type

      _, query ->
        query
    end)
    |> Repo.all()
  end

  def list_all_active_products do
    Repo.all(
      from s in Sticker,
        where: s.active == true and s.custom == false,
        order_by: [desc: s.inserted_at, desc: s.id],
        preload: [variants: ^variants_query()]
    )
  end

  def get_sticker!(id) do
    Sticker
    |> Repo.get!(id)
    |> Repo.preload(variants: variants_query())
  end

  def get_sticker(id) do
    case Repo.get(Sticker, id) do
      nil -> nil
      sticker -> Repo.preload(sticker, variants: variants_query())
    end
  end

  @doc """
  Fetches an active, non-custom catalog sticker by its unique direct-link token.
  """
  def get_active_sticker_by_share_token(token)
      when is_binary(token) and byte_size(token) >= 8 and byte_size(token) <= 128 do
    Repo.one(
      from s in Sticker,
        where: s.share_token == ^token and s.active == true and s.custom == false,
        preload: [variants: ^variants_query()]
    )
  end

  def get_active_sticker_by_share_token(_), do: nil

  def create_sticker(attrs) do
    case %Sticker{}
         |> Sticker.changeset(attrs)
         |> Repo.insert() do
      {:ok, sticker} ->
        broadcast_catalog_updated()
        {:ok, sticker}

      error ->
        error
    end
  end

  def update_sticker(%Sticker{} = sticker, attrs) do
    case sticker
         |> Sticker.changeset(attrs)
         |> Repo.update() do
      {:ok, updated} ->
        broadcast_catalog_updated()
        {:ok, updated}

      error ->
        error
    end
  end

  def add_extra_images(%Sticker{} = sticker, new_paths) when is_list(new_paths) do
    existing = sticker.extra_images || []
    cleaned = Enum.filter(new_paths, &(is_binary(&1) and String.trim(&1) != ""))
    updated = Enum.uniq(existing ++ cleaned)
    update_sticker(sticker, %{extra_images: updated})
  end

  def remove_extra_image(%Sticker{} = sticker, path) when is_binary(path) do
    updated = Enum.reject(sticker.extra_images || [], &(&1 == path))
    update_sticker(sticker, %{extra_images: updated})
  end

  # --- Product Variants (unique merch/lino prints) ---

  defp variants_query do
    from v in ProductVariant, order_by: [asc: v.position, asc: v.id]
  end

  def get_variant(id), do: Repo.get(ProductVariant, id)

  def get_variant!(id), do: Repo.get!(ProductVariant, id)

  def create_variant(%Sticker{} = sticker, attrs) do
    next_pos =
      Repo.one(
        from v in ProductVariant,
          where: v.sticker_id == ^sticker.id,
          select: coalesce(max(v.position), -1) + 1
      ) || 0

    %ProductVariant{sticker_id: sticker.id}
    |> ProductVariant.changeset(Map.put_new(attrs, :position, next_pos))
    |> Repo.insert()
  end

  def create_variants_for_sticker(%Sticker{} = sticker, image_paths) when is_list(image_paths) do
    result =
      Repo.transaction(fn ->
        existing =
          Repo.all(
            from v in ProductVariant,
              where: v.sticker_id == ^sticker.id,
              order_by: [asc: v.position, asc: v.id]
          )

        next_pos =
          (existing |> Enum.map(&(&1.position || 0)) |> Enum.max(fn -> -1 end)) + 1

        max_num =
          existing
          |> Enum.map(fn v ->
            case Regex.run(~r/#(\d+)\b/, v.label || "") do
              [_, raw_n] -> String.to_integer(raw_n)
              _ -> 0
            end
          end)
          |> Enum.max(fn -> 0 end)
          |> max(length(existing))

        image_paths
        |> Enum.with_index(1)
        |> Enum.reduce([], fn {img_path, idx}, acc ->
          attrs = %{
            label: "Tirage ##{max_num + idx}",
            image_path: img_path,
            stock_quantity: 1,
            position: next_pos + idx - 1
          }

          case create_variant(sticker, attrs) do
            {:ok, variant} -> [variant | acc]
            {:error, changeset} -> Repo.rollback(changeset)
          end
        end)
        |> Enum.reverse()
      end)

    case result do
      {:ok, created} ->
        broadcast_catalog_updated()
        {:ok, created}

      error ->
        error
    end
  end

  def update_variant(%ProductVariant{} = variant, attrs) do
    case variant
         |> ProductVariant.changeset(attrs)
         |> Repo.update() do
      {:ok, updated} ->
        broadcast_catalog_updated()
        {:ok, updated}

      error ->
        error
    end
  end

  def move_variant(%ProductVariant{} = variant, direction) when direction in [:up, :down] do
    result =
      Repo.transaction(fn ->
        variants =
          Repo.all(
            from v in ProductVariant,
              where: v.sticker_id == ^variant.sticker_id,
              order_by: [asc: v.position, asc: v.id]
          )

        idx = Enum.find_index(variants, &(&1.id == variant.id))

        if is_nil(idx) do
          :noop
        else
          target_idx = if direction == :up, do: idx - 1, else: idx + 1

          if target_idx < 0 or target_idx >= length(variants) do
            :noop
          else
            reordered = swap_at(variants, idx, target_idx)

            reordered
            |> Enum.with_index()
            |> Enum.each(fn {v, new_pos} ->
              if v.position != new_pos do
                from(pv in ProductVariant, where: pv.id == ^v.id)
                |> Repo.update_all(set: [position: new_pos])
              end
            end)

            :moved
          end
        end
      end)

    case result do
      {:ok, :moved} ->
        broadcast_catalog_updated()
        {:ok, :moved}

      other ->
        other
    end
  end

  defp swap_at(list, i, j) do
    a = Enum.at(list, i)
    b = Enum.at(list, j)

    list
    |> List.replace_at(i, b)
    |> List.replace_at(j, a)
  end

  def toggle_variant_sold(%ProductVariant{} = variant) do
    new_qty = if (variant.stock_quantity || 0) > 0, do: 0, else: 1
    update_variant(variant, %{stock_quantity: new_qty})
  end

  def delete_variant(%ProductVariant{} = variant) do
    result =
      Repo.transaction(fn ->
        case Repo.delete(variant) do
          {:ok, deleted} ->
            sticker = get_sticker(deleted.sticker_id)

            if sticker do
              remaining = sticker.variants || []

              cond do
                sticker.unique_variants and remaining == [] ->
                  case sticker
                       |> Sticker.changeset(%{unique_variants: false, stock_quantity: 0})
                       |> Repo.update() do
                    {:ok, _} -> :ok
                    {:error, err} -> Repo.rollback(err)
                  end

                sticker.image_path == deleted.image_path ->
                  case List.first(remaining) do
                    %ProductVariant{image_path: next_img} ->
                      case sticker
                           |> Sticker.changeset(%{image_path: next_img})
                           |> Repo.update() do
                        {:ok, _} -> :ok
                        {:error, err} -> Repo.rollback(err)
                      end

                    nil ->
                      :ok
                  end

                true ->
                  :ok
              end
            end

            deleted

          {:error, changeset} ->
            Repo.rollback(changeset)
        end
      end)

    case result do
      {:ok, deleted} ->
        broadcast_catalog_updated()
        {:ok, deleted}

      error ->
        error
    end
  end

  def change_sticker(%Sticker{} = sticker, attrs \\ %{}) do
    Sticker.changeset(sticker, attrs)
  end

  def toggle_sticker_active(%Sticker{} = sticker) do
    update_sticker(sticker, %{active: !sticker.active})
  end

  def blocking_order_statuses(%Sticker{} = sticker) do
    if Sticker.merch_item?(sticker) do
      [:pending, :confirmed, :printed]
    else
      [:pending, :confirmed]
    end
  end

  def active_blocking_orders_count(%Sticker{} = sticker) do
    statuses = blocking_order_statuses(sticker)

    Repo.one(
      from oi in OrderItem,
        join: o in assoc(oi, :order),
        where: oi.sticker_id == ^sticker.id and o.status in ^statuses,
        select: count(o.id, :distinct)
    ) || 0
  end

  def delete_sticker(%Sticker{} = sticker) do
    result =
      Repo.transaction(fn ->
        active_count = active_blocking_orders_count(sticker)

        if active_count > 0 do
          Repo.rollback({:active_orders, active_count})
        end

        now = DateTime.utc_now() |> DateTime.truncate(:second)

        from(oi in OrderItem, where: oi.sticker_id == ^sticker.id)
        |> Repo.update_all(
          set: [
            sticker_name: sticker.name,
            product_type: sticker.product_type || "sticker",
            variant_image_path: nil,
            updated_at: now
          ]
        )

        if Sticker.merch_item?(sticker) and is_integer(sticker.unit_cost_cents) do
          from(oi in OrderItem,
            where: oi.sticker_id == ^sticker.id and is_nil(oi.unit_cost_cents)
          )
          |> Repo.update_all(set: [unit_cost_cents: sticker.unit_cost_cents, updated_at: now])
        end

        case Repo.delete(sticker) do
          {:ok, deleted} -> deleted
          {:error, changeset} -> Repo.rollback(changeset)
        end
      end)

    case result do
      {:ok, deleted} ->
        broadcast_catalog_updated()
        {:ok, deleted}

      error ->
        error
    end
  end

  def list_all_tags do
    Repo.all(
      from s in Sticker,
        where: s.custom == false,
        select: s.tags
    )
    |> Enum.flat_map(&(&1 || []))
    |> Enum.uniq()
    |> Enum.sort()
  end

  # --- Categories ---

  @doc """
  Lists all categories ordered with `"general"` first, `"bicus"` second,
  and all other categories alphabetically by name.
  Ensures default categories exist if the table is empty.
  """
  def list_categories do
    categories = Repo.all(from c in Category, order_by: [asc: c.name])

    categories =
      if Enum.any?(categories, &(&1.slug == "general")) do
        categories
      else
        ensure_default_categories()
        Repo.all(from c in Category, order_by: [asc: c.name])
      end

    Enum.sort_by(categories, fn cat ->
      case cat.slug do
        "general" -> {0, cat.name}
        "bicus" -> {1, cat.name}
        _ -> {2, String.downcase(cat.name)}
      end
    end)
  end

  @doc """
  Ensures `"general"` and `"bicus"` default categories exist in the database.
  """
  def ensure_default_categories do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    Repo.insert_all(
      Category,
      [
        %{
          slug: "general",
          name: "Général",
          password: nil,
          inserted_at: now,
          updated_at: now
        },
        %{
          slug: "bicus",
          name: "Bicus",
          password:
            StickerShop.Security.PasswordHasher.hash(
              System.get_env("BICUS_PASSWORD") || "bicus123"
            ),
          inserted_at: now,
          updated_at: now
        }
      ],
      on_conflict: :nothing,
      conflict_target: :slug
    )

    :ok
  end

  def get_category!(id), do: Repo.get!(Category, id)

  def get_category(id), do: Repo.get(Category, id)

  def get_category_by_slug(slug) when is_binary(slug) do
    Repo.get_by(Category, slug: slug)
  end

  def create_category(attrs) do
    case %Category{}
         |> Category.changeset(attrs)
         |> Repo.insert() do
      {:ok, category} ->
        broadcast_catalog_updated()
        {:ok, category}

      error ->
        error
    end
  end

  def update_category(%Category{} = category, attrs) do
    case category
         |> Category.changeset(attrs)
         |> Repo.update() do
      {:ok, updated} ->
        broadcast_catalog_updated()
        {:ok, updated}

      error ->
        error
    end
  end

  def change_category(%Category{} = category, attrs \\ %{}) do
    Category.changeset(category, attrs)
  end

  @doc """
  Deletes a category and reassigns any stickers belonging to it back to `"general"`.
  The default `"general"` category cannot be deleted.
  """
  def delete_category(%Category{slug: "general"}) do
    {:error, :cannot_delete_default}
  end

  def delete_category(%Category{} = category) do
    result =
      Repo.transaction(fn ->
        from(s in Sticker, where: s.category == ^category.slug)
        |> Repo.update_all(
          set: [category: "general", updated_at: DateTime.utc_now() |> DateTime.truncate(:second)]
        )

        case Repo.delete(category) do
          {:ok, deleted} -> deleted
          {:error, changeset} -> Repo.rollback(changeset)
        end
      end)

    case result do
      {:ok, deleted} ->
        broadcast_catalog_updated()
        {:ok, deleted}

      error ->
        error
    end
  end

  # --- Bonus Stickers (remplissage marges A4) ---

  def list_bonus_stickers do
    Repo.all(from b in BonusSticker, order_by: [asc: b.inserted_at, asc: b.id])
  end

  def list_active_bonus_stickers do
    Repo.all(
      from b in BonusSticker,
        where: b.active == true,
        order_by: [asc: b.inserted_at, asc: b.id]
    )
  end

  def get_bonus_sticker!(id), do: Repo.get!(BonusSticker, id)

  def get_bonus_sticker(id), do: Repo.get(BonusSticker, id)

  def create_bonus_sticker(attrs) do
    %BonusSticker{}
    |> BonusSticker.changeset(attrs)
    |> Repo.insert()
  end

  def update_bonus_sticker(%BonusSticker{} = bonus_sticker, attrs) do
    bonus_sticker
    |> BonusSticker.changeset(attrs)
    |> Repo.update()
  end

  def toggle_bonus_sticker_active(%BonusSticker{} = bonus_sticker) do
    update_bonus_sticker(bonus_sticker, %{active: !bonus_sticker.active})
  end

  def delete_bonus_sticker(%BonusSticker{} = bonus_sticker) do
    Repo.delete(bonus_sticker)
  end

  # --- Thumbnails & Formatting ---

  @doc """
  Returns the lightweight WebP thumbnail URL path for a given `%Sticker{}` or `image_path`
  ONLY if the thumbnail file actually exists on disk and is non-empty.
  Otherwise, falls back to the original `image_path` so broken/404 links never happen.
  """
  def thumbnail_path(%Sticker{image_path: image_path}), do: thumbnail_path(image_path)

  def thumbnail_path(image_path) when is_binary(image_path) do
    ext = Path.extname(image_path) |> String.downcase()

    if String.starts_with?(image_path, "/uploads/stickers/") and ext in ~w(.png .jpg .jpeg .webp) do
      thumb_name = StickerShop.Catalog.ImageOptimizer.thumbnail_filename(image_path)

      if StickerShop.Catalog.ImageOptimizer.thumbnail_exists?(thumb_name) do
        "/uploads/stickers/#{thumb_name}"
      else
        image_path
      end
    else
      image_path
    end
  end

  def thumbnail_path(_), do: ""

  @doc """
  Formats an integer amount in euro cents, e.g. `350` becomes `"3,50 €"`.
  """
  def format_price_cents(cents) when is_integer(cents) do
    sign = if cents < 0, do: "-", else: ""
    cents = abs(cents)
    euros = div(cents, 100)
    remainder = cents |> rem(100) |> Integer.to_string() |> String.pad_leading(2, "0")
    "#{sign}#{euros},#{remainder} €"
  end
end
