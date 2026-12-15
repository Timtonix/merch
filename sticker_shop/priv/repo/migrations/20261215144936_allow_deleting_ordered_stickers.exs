defmodule StickerShop.Repo.Migrations.AllowDeletingOrderedStickers do
  use Ecto.Migration

  def up do
    alter table(:order_items) do
      add :sticker_name, :string
      add :product_type, :string, default: "sticker", null: false
    end

    execute("""
    UPDATE order_items oi
    SET sticker_name = s.name,
        product_type = s.product_type
    FROM stickers s
    WHERE oi.sticker_id = s.id
    """)

    drop constraint(:order_items, "order_items_sticker_id_fkey")

    alter table(:order_items) do
      modify :sticker_id, references(:stickers, on_delete: :nilify_all), null: true
    end
  end

  def down do
    drop constraint(:order_items, "order_items_sticker_id_fkey")

    alter table(:order_items) do
      modify :sticker_id, references(:stickers, on_delete: :restrict), null: false
      remove :sticker_name
      remove :product_type
    end
  end
end
