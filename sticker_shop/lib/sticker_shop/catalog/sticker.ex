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
    field :active, :boolean, default: true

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
      :active
    ])
    |> validate_required([:name, :unit_price_cents, :image_path, :width_mm, :height_mm])
    |> validate_length(:name, min: 1, max: 120)
    |> validate_length(:category, min: 1, max: 60)
    |> validate_number(:unit_price_cents, greater_than: 0)
    |> validate_number(:width_mm, greater_than: 0, less_than_or_equal_to: @max_a4_long_mm)
    |> validate_number(:height_mm, greater_than: 0, less_than_or_equal_to: @max_a4_long_mm)
    |> validate_fits_a4()
    |> validate_length(:image_path, min: 1, max: 500)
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
