defmodule StickerShop.Repo.Migrations.AddMerchAndArtFieldsToStickers do
  use Ecto.Migration

  def change do
    alter table(:stickers) do
      add :product_type, :string, default: "sticker", null: false
      add :description, :text
      add :technique, :string
      add :dimensions_label, :string
      add :edition_label, :string
      add :stock_quantity, :integer
      add :preorder, :boolean, default: false, null: false
      add :preorder_note, :string
      add :unit_cost_cents, :integer
      add :extra_images, {:array, :string}, default: [], null: false
    end

    create index(:stickers, [:product_type, :active])
  end
end
