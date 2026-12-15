defmodule StickerShop.Repo.Migrations.AddVariantNotesAndOrderItemCostSnapshot do
  use Ecto.Migration

  def change do
    alter table(:product_variants) do
      add :notes, :string
    end

    alter table(:order_items) do
      add :unit_cost_cents, :integer
    end
  end
end
