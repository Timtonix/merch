defmodule StickerShop.Repo.Migrations.AddVariantsAndPayWhatYouWant do
  use Ecto.Migration

  def change do
    create table(:product_variants) do
      add :sticker_id, references(:stickers, on_delete: :delete_all), null: false
      add :label, :string, null: false
      add :image_path, :string, null: false
      add :stock_quantity, :integer, null: false, default: 1
      add :position, :integer, null: false, default: 0

      timestamps(type: :utc_datetime)
    end

    create index(:product_variants, [:sticker_id, :position])

    alter table(:stickers) do
      add :unique_variants, :boolean, null: false, default: false
      add :pay_what_you_want, :boolean, null: false, default: false
      add :min_price_cents, :integer
    end

    alter table(:order_items) do
      add :variant_id, references(:product_variants, on_delete: :nilify_all)
      add :variant_label, :string
      add :variant_image_path, :string
    end

    create index(:order_items, [:variant_id])
  end
end
