defmodule StickerShop.Catalog.BonusSticker do
  @moduledoc """
  Un sticker bonus utilisé pour combler automatiquement les espaces perdus
  en bas des feuilles A4 pleines lors de l'impression et de l'export PDF.
  """
  use Ecto.Schema
  import Ecto.Changeset

  schema "bonus_stickers" do
    field :name, :string
    field :image_path, :string
    field :width_mm, :integer, default: 80
    field :height_mm, :integer, default: 18
    field :active, :boolean, default: true

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(bonus_sticker, attrs) do
    bonus_sticker
    |> cast(attrs, [:name, :image_path, :width_mm, :height_mm, :active])
    |> validate_required([:name, :image_path, :width_mm, :height_mm])
    |> validate_length(:name, min: 1, max: 120)
    |> validate_length(:image_path, min: 1, max: 500)
    |> validate_number(:width_mm, greater_than_or_equal_to: 10, less_than_or_equal_to: 200)
    |> validate_number(:height_mm, greater_than_or_equal_to: 10, less_than_or_equal_to: 200)
  end
end
