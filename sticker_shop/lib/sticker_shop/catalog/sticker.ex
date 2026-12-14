defmodule StickerShop.Catalog.Sticker do
  @moduledoc """
  A merch sticker available in the shop, with print dimensions used later
  for compact PDF imposition.
  """
  use Ecto.Schema
  import Ecto.Changeset

  @max_a4_short_mm 202
  @max_a4_long_mm 286
  @product_types ["sticker", "art", "merch"]

  schema "stickers" do
    field :name, :string
    field :unit_price_cents, :integer
    field :image_path, :string
    field :width_mm, :integer
    field :height_mm, :integer
    field :single_size_only, :boolean, default: false
    field :category, :string, default: "general"
    field :tags, {:array, :string}, default: []
    field :active, :boolean, default: true
    field :custom, :boolean, default: false
    field :share_token, :string
    field :product_type, :string, default: "sticker"
    field :description, :string
    field :technique, :string
    field :dimensions_label, :string
    field :edition_label, :string
    field :stock_quantity, :integer
    field :preorder, :boolean, default: false
    field :preorder_note, :string
    field :unit_cost_cents, :integer
    field :extra_images, {:array, :string}, default: []
    field :unique_variants, :boolean, default: false
    field :pay_what_you_want, :boolean, default: false
    field :min_price_cents, :integer

    has_many :variants, StickerShop.Catalog.ProductVariant,
      preload_order: [asc: :position, asc: :id]

    has_many :order_items, StickerShop.Orders.OrderItem

    timestamps(type: :utc_datetime)
  end

  def product_types, do: @product_types

  def merch_item?(%__MODULE__{product_type: type}) when type in ["art", "merch"], do: true
  def merch_item?(%{product_type: type}) when type in ["art", "merch"], do: true
  def merch_item?(_), do: false

  def sticker_item?(%__MODULE__{product_type: "sticker"}), do: true
  def sticker_item?(%{product_type: "sticker"}), do: true
  def sticker_item?(_), do: false

  def loaded_variants(%{variants: variants}) when is_list(variants), do: variants
  def loaded_variants(_), do: []

  def has_variants?(%__MODULE__{unique_variants: true, variants: variants})
      when is_list(variants) and variants != [],
      do: true

  def has_variants?(%{unique_variants: true, variants: variants})
      when is_list(variants) and variants != [],
      do: true

  def has_variants?(_), do: false

  def has_distinct_cover?(sticker) do
    has_variants?(sticker) and is_binary(sticker.image_path) and
      not Enum.any?(loaded_variants(sticker), &(&1.image_path == sticker.image_path))
  end

  def available_variants_count(%{variants: variants}) when is_list(variants) do
    Enum.count(variants, fn v -> (v.stock_quantity || 0) > 0 end)
  end

  def available_variants_count(_), do: 0

  def total_variants_count(%{variants: variants}) when is_list(variants), do: length(variants)
  def total_variants_count(_), do: 0

  def effective_min_price_cents(%{pay_what_you_want: true, min_price_cents: min_c})
      when is_integer(min_c) and min_c >= 0,
      do: min_c

  def effective_min_price_cents(%{pay_what_you_want: true}), do: 100
  def effective_min_price_cents(%{unit_price_cents: price}), do: price

  def out_of_stock?(%{unique_variants: true, variants: variants} = item) when is_list(variants) do
    has_variants?(item) and available_variants_count(item) == 0
  end

  def out_of_stock?(%__MODULE__{stock_quantity: qty}) when is_integer(qty) and qty <= 0, do: true
  def out_of_stock?(%{stock_quantity: qty}) when is_integer(qty) and qty <= 0, do: true
  def out_of_stock?(_), do: false

  def product_type_label("art"), do: "Affiche / Art"
  def product_type_label("merch"), do: "Merch"
  def product_type_label(_), do: "Sticker"

  def all_images(%__MODULE__{image_path: main, extra_images: extras}) do
    [main | extras || []]
    |> Enum.filter(&(is_binary(&1) and String.trim(&1) != ""))
    |> Enum.uniq()
  end

  def all_images(%{image_path: main} = item) do
    [main | Map.get(item, :extra_images, []) || []]
    |> Enum.filter(&(is_binary(&1) and String.trim(&1) != ""))
    |> Enum.uniq()
  end

  def all_images(_), do: []

  @doc false
  def changeset(sticker, attrs) do
    sticker
    |> cast(attrs, [
      :name,
      :unit_price_cents,
      :image_path,
      :width_mm,
      :height_mm,
      :single_size_only,
      :category,
      :tags,
      :active,
      :custom,
      :product_type,
      :description,
      :technique,
      :dimensions_label,
      :edition_label,
      :stock_quantity,
      :preorder,
      :preorder_note,
      :unit_cost_cents,
      :extra_images,
      :unique_variants,
      :pay_what_you_want,
      :min_price_cents
    ])
    |> normalize_product_fields()
    |> normalize_tags_change()
    |> ensure_share_token()
    |> unique_constraint(:share_token)
    |> validate_required([:name, :unit_price_cents, :image_path, :width_mm, :height_mm])
    |> validate_inclusion(:product_type, @product_types)
    |> validate_length(:name, min: 1, max: 120)
    |> validate_length(:category, min: 1, max: 60)
    |> validate_length(:description, max: 2000)
    |> validate_length(:technique, max: 160)
    |> validate_length(:dimensions_label, max: 120)
    |> validate_length(:edition_label, max: 120)
    |> validate_length(:preorder_note, max: 240)
    |> validate_number(:unit_price_cents, greater_than: 0)
    |> validate_number(:min_price_cents, greater_than_or_equal_to: 0)
    |> validate_number(:stock_quantity, greater_than_or_equal_to: 0)
    |> validate_number(:unit_cost_cents, greater_than_or_equal_to: 0)
    |> validate_number(:width_mm, greater_than: 0)
    |> validate_number(:height_mm, greater_than: 0)
    |> validate_sticker_a4_bounds()
    |> validate_length(:image_path, min: 1, max: 500)
  end

  @doc """
  Generates a short URL-safe unique token used for the sticker's direct link.
  """
  def generate_share_token do
    Base.url_encode64(:crypto.strong_rand_bytes(9), padding: false)
  end

  defp ensure_share_token(changeset) do
    case get_field(changeset, :share_token) do
      token when is_binary(token) and token != "" -> changeset
      _ -> put_change(changeset, :share_token, generate_share_token())
    end
  end

  @doc """
  Normalizes a single tag string (trims whitespace, removes leading `#`, lowercases).
  Returns `nil` for empty or non-binary values.
  """
  def normalize_tag(tag) when is_binary(tag) do
    cleaned =
      tag
      |> String.trim()
      |> String.trim_leading("#")
      |> String.trim()
      |> String.downcase()

    if cleaned == "", do: nil, else: cleaned
  end

  def normalize_tag(_), do: nil

  @doc """
  Parses comma/semicolon/newline-separated string or list of tags into a deduplicated
  list of normalized lowercase tags.
  """
  def parse_tags(input) when is_binary(input) do
    input
    |> String.split(~r/[,;\n]+/)
    |> Enum.map(&normalize_tag/1)
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
  end

  def parse_tags(input) when is_list(input) do
    input
    |> Enum.map(&normalize_tag/1)
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
  end

  def parse_tags(_), do: []

  @doc """
  Formats a tag list as a comma-separated string for form inputs.
  """
  def format_tags(tags) when is_list(tags), do: Enum.join(tags, ", ")
  def format_tags(_), do: ""

  defp normalize_tags_change(changeset) do
    current = get_field(changeset, :tags)
    normalized = parse_tags(current)

    if normalized != current do
      put_change(changeset, :tags, normalized)
    else
      changeset
    end
  end

  defp normalize_product_fields(changeset) do
    product_type =
      case get_field(changeset, :product_type) do
        type when type in @product_types -> type
        _ -> "sticker"
      end

    extras =
      (get_field(changeset, :extra_images) || [])
      |> Enum.filter(&(is_binary(&1) and String.trim(&1) != ""))
      |> Enum.map(&String.trim/1)
      |> Enum.uniq()

    changeset =
      changeset
      |> put_change(:product_type, product_type)
      |> put_change(:extra_images, extras)

    if product_type in ["art", "merch"] do
      changeset
      |> maybe_default_change(:width_mm, 200)
      |> maybe_default_change(:height_mm, 200)
      |> put_change(:single_size_only, true)
    else
      changeset
    end
  end

  defp maybe_default_change(changeset, field, default) do
    case get_field(changeset, field) do
      val when is_integer(val) and val > 0 -> changeset
      _ -> put_change(changeset, field, default)
    end
  end

  defp validate_sticker_a4_bounds(changeset) do
    if get_field(changeset, :product_type) == "sticker" do
      changeset
      |> validate_number(:width_mm, less_than_or_equal_to: @max_a4_long_mm)
      |> validate_number(:height_mm, less_than_or_equal_to: @max_a4_long_mm)
      |> validate_fits_a4()
    else
      changeset
    end
  end

  defp validate_fits_a4(changeset) do
    w = get_field(changeset, :width_mm)
    h = get_field(changeset, :height_mm)

    if is_integer(w) and is_integer(h) and w > 0 and h > 0 do
      if min(w, h) <= @max_a4_short_mm and max(w, h) <= @max_a4_long_mm do
        changeset
      else
        add_error(
          changeset,
          :width_mm,
          "les dimensions doivent tenir sur une feuille A4 (max #{@max_a4_short_mm}×#{@max_a4_long_mm} mm)"
        )
      end
    else
      changeset
    end
  end
end
