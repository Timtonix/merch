defmodule StickerShop.Catalog.Sticker do
  @moduledoc """
  A merch sticker available in the shop, with print dimensions used later
  for compact PDF imposition.
  """
  use Ecto.Schema
  import Ecto.Changeset

  @max_a4_short_mm 202
  @max_a4_long_mm 286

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

    has_many :order_items, StickerShop.Orders.OrderItem

    timestamps(type: :utc_datetime)
  end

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
      :custom
    ])
    |> normalize_tags_change()
    |> ensure_share_token()
    |> unique_constraint(:share_token)
    |> validate_required([:name, :unit_price_cents, :image_path, :width_mm, :height_mm])
    |> validate_length(:name, min: 1, max: 120)
    |> validate_length(:category, min: 1, max: 60)
    |> validate_number(:unit_price_cents, greater_than: 0)
    |> validate_number(:width_mm, greater_than: 0, less_than_or_equal_to: @max_a4_long_mm)
    |> validate_number(:height_mm, greater_than: 0, less_than_or_equal_to: @max_a4_long_mm)
    |> validate_fits_a4()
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
