defmodule StickerShop.Catalog do
  @moduledoc """
  Catalog of merch stickers and categories shown in the public shop.
  """

  import Ecto.Query, warn: false
  alias StickerShop.Repo
  alias StickerShop.Catalog.{BonusSticker, Category, Sticker}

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
        order_by: [desc: s.inserted_at, desc: s.id]
    )
  end

  def list_active_merch_items(opts \\ []) do
    base =
      from s in Sticker,
        where: s.active == true and s.custom == false and s.product_type in ["art", "merch"],
        order_by: [desc: s.inserted_at, desc: s.id]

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
        order_by: [desc: s.inserted_at, desc: s.id]
    )
  end

  def get_sticker!(id), do: Repo.get!(Sticker, id)

  def get_sticker(id), do: Repo.get(Sticker, id)

  @doc """
  Fetches an active, non-custom catalog sticker by its unique direct-link token.
  """
  def get_active_sticker_by_share_token(token)
      when is_binary(token) and byte_size(token) >= 8 and byte_size(token) <= 128 do
    Repo.one(
      from s in Sticker,
        where: s.share_token == ^token and s.active == true and s.custom == false
    )
  end

  def get_active_sticker_by_share_token(_), do: nil

  def create_sticker(attrs) do
    %Sticker{}
    |> Sticker.changeset(attrs)
    |> Repo.insert()
  end

  def update_sticker(%Sticker{} = sticker, attrs) do
    sticker
    |> Sticker.changeset(attrs)
    |> Repo.update()
  end

  def change_sticker(%Sticker{} = sticker, attrs \\ %{}) do
    Sticker.changeset(sticker, attrs)
  end

  def toggle_sticker_active(%Sticker{} = sticker) do
    update_sticker(sticker, %{active: !sticker.active})
  end

  def delete_sticker(%Sticker{} = sticker) do
    sticker
    |> Ecto.Changeset.change()
    |> Ecto.Changeset.no_assoc_constraint(:order_items,
      message: "des commandes sont associées à ce sticker"
    )
    |> Repo.delete()
  end

  def list_all_tags do
    list_stickers()
    |> Enum.flat_map(&(&1.tags || []))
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
          password: System.get_env("BICUS_PASSWORD") || "bicus123",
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
    %Category{}
    |> Category.changeset(attrs)
    |> Repo.insert()
  end

  def update_category(%Category{} = category, attrs) do
    category
    |> Category.changeset(attrs)
    |> Repo.update()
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
