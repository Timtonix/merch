defmodule StickerShop.Orders.PrintBatch do
  @moduledoc """
  Persists an A4 print run (batch of orders marked as printed together) with
  its exact page count and sheet cost snapshot.
  """
  use Ecto.Schema
  import Ecto.Changeset

  schema "print_batches" do
    field :pages_count, :integer, default: 0
    field :sheet_cost_cents, :integer, default: 140
    field :total_cost_cents, :integer, default: 0
    field :stickers_count, :integer, default: 0
    field :printed_at, :utc_datetime

    has_many :orders, StickerShop.Orders.Order

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(print_batch, attrs) do
    print_batch
    |> cast(attrs, [
      :pages_count,
      :sheet_cost_cents,
      :total_cost_cents,
      :stickers_count,
      :printed_at
    ])
    |> validate_required([
      :pages_count,
      :sheet_cost_cents,
      :total_cost_cents,
      :stickers_count,
      :printed_at
    ])
    |> validate_number(:pages_count, greater_than_or_equal_to: 0)
    |> validate_number(:sheet_cost_cents, greater_than_or_equal_to: 0)
    |> validate_number(:total_cost_cents, greater_than_or_equal_to: 0)
    |> validate_number(:stickers_count, greater_than_or_equal_to: 0)
  end
end
