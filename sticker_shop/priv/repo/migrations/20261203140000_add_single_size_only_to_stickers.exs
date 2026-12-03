defmodule StickerShop.Repo.Migrations.AddSingleSizeOnlyToStickers do
  use Ecto.Migration

  def change do
    alter table(:stickers) do
      add :single_size_only, :boolean, default: false, null: false
    end
  end
end
