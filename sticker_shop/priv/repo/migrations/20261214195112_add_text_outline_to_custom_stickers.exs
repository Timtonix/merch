defmodule StickerShop.Repo.Migrations.AddTextOutlineToCustomStickers do
  use Ecto.Migration

  def change do
    alter table(:custom_stickers) do
      add :text_outline_color, :string, default: "#ef4444", null: false
      add :text_outline_width, :integer, default: 8, null: false
    end
  end
end
