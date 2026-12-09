defmodule StickerShop.Repo.Migrations.AddEffectsAndSharingToCustomStickers do
  use Ecto.Migration

  def change do
    alter table(:custom_stickers) do
      add :letter_spacing, :integer, default: 330, null: false
      add :bw_filter, :boolean, default: false, null: false
      add :drop_shadow_enabled, :boolean, default: false, null: false
      add :drop_shadow_color, :string, default: "#ff0000", null: false
      add :drop_shadow_x, :integer, default: 18, null: false
      add :drop_shadow_y, :integer, default: -12, null: false
      add :publish_status, :string, default: "none", null: false
      add :requested_category, :string
      add :publish_requested_at, :utc_datetime
    end

    create index(:custom_stickers, [:publish_status])
  end
end
