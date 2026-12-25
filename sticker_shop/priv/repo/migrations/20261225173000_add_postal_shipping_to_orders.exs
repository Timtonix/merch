defmodule StickerShop.Repo.Migrations.AddPostalShippingToOrders do
  use Ecto.Migration

  def change do
    alter table(:orders) do
      add :delivery_method, :string, null: false, default: "pickup"
      add :shipping_cents, :integer, null: false, default: 0
      add :shipping_address, :string
      add :shipping_address_complement, :string
      add :shipping_postal_code, :string
      add :shipping_city, :string
      add :shipping_country, :string
      add :tracking_number, :string
    end

    create index(:orders, [:delivery_method])
  end
end
