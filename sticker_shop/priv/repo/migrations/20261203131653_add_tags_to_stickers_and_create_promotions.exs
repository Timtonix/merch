defmodule StickerShop.Repo.Migrations.AddTagsToStickersAndCreatePromotions do
  use Ecto.Migration

  def change do
    alter table(:stickers) do
      add :tags, {:array, :string}, default: [], null: false
    end

    create table(:promotions) do
      add :name, :string, null: false
      add :code, :string
      add :auto_apply, :boolean, default: false, null: false
      add :scope_type, :string, default: "tag", null: false
      add :target_tag, :string
      add :target_sticker_ids, {:array, :integer}, default: [], null: false
      add :tiers, {:array, :map}, default: [], null: false
      add :active, :boolean, default: true, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:promotions, [:code], where: "code IS NOT NULL")
  end
end
