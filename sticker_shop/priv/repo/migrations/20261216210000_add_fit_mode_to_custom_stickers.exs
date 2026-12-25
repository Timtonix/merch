defmodule StickerShop.Repo.Migrations.AddFitModeToCustomStickers do
  use Ecto.Migration

  def change do
    alter table(:custom_stickers) do
      add :fit_mode, :string, default: "cover", null: false
    end
  end
end
