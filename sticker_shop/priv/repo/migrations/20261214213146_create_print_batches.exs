defmodule StickerShop.Repo.Migrations.CreatePrintBatches do
  use Ecto.Migration

  def change do
    create table(:print_batches) do
      add :pages_count, :integer, null: false, default: 0
      add :sheet_cost_cents, :integer, null: false, default: 140
      add :total_cost_cents, :integer, null: false, default: 0
      add :stickers_count, :integer, null: false, default: 0
      add :printed_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    alter table(:orders) do
      add :print_batch_id, references(:print_batches, on_delete: :nilify_all)
    end

    create index(:orders, [:print_batch_id])
    create index(:orders, [:status, :inserted_at])
    create index(:orders, [:paid, :status])
  end
end
