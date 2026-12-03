defmodule StickerShop.Repo.Migrations.AddPaymentAndPromoFieldsToOrders do
  use Ecto.Migration

  def change do
    alter table(:orders) do
      add :paid, :boolean, default: false, null: false
      add :paid_at, :utc_datetime
      add :payment_method, :string
      add :subtotal_cents, :integer, default: 0, null: false
      add :discount_cents, :integer, default: 0, null: false
      add :promo_code, :string
    end
  end
end
