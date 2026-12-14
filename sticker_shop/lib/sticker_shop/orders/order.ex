defmodule StickerShop.Orders.Order do
  @moduledoc """
  A customer merch order. The cart is persisted as `order_items` with
  snapshotted unit prices so later catalog changes do not rewrite history.
  """
  use Ecto.Schema
  import Ecto.Changeset

  @statuses [:pending, :confirmed, :printed, :fulfilled, :cancelled]
  @payment_methods ["cash", "wero", "rib"]

  schema "orders" do
    field :customer_name, :string
    field :customer_email, :string
    field :status, Ecto.Enum, values: @statuses, default: :pending
    field :total_cents, :integer, default: 0
    field :subtotal_cents, :integer, default: 0
    field :discount_cents, :integer, default: 0
    field :promo_code, :string
    field :paid, :boolean, default: false
    field :paid_at, :utc_datetime
    field :payment_method, :string
    field :notes, :string

    belongs_to :print_batch, StickerShop.Orders.PrintBatch
    has_many :order_items, StickerShop.Orders.OrderItem

    timestamps(type: :utc_datetime)
  end

  def statuses, do: @statuses
  def payment_methods, do: @payment_methods

  @doc false
  def changeset(order, attrs) do
    order
    |> cast(attrs, [:customer_name, :customer_email, :status, :notes, :payment_method])
    |> normalize_payment_method()
    |> validate_required([:customer_name, :customer_email])
    |> validate_length(:customer_name, min: 1, max: 120)
    |> validate_format(:customer_email, ~r/^[^\s]+@[^\s]+$/, message: "must be a valid email")
    |> validate_inclusion(:status, @statuses)
    |> validate_payment_method()
    |> validate_length(:notes, max: 1000)
  end

  @doc """
  Changeset dedicated to admin payment tracking (paid toggle, timestamp, method).
  """
  def payment_changeset(order, attrs) do
    order
    |> cast(attrs, [:paid, :paid_at, :payment_method])
    |> normalize_payment_method()
    |> validate_payment_method()
  end

  defp normalize_payment_method(changeset) do
    case get_field(changeset, :payment_method) do
      method when is_binary(method) ->
        trimmed = String.trim(method) |> String.downcase()
        normalized = if trimmed == "", do: nil, else: trimmed
        put_change(changeset, :payment_method, normalized)

      _ ->
        changeset
    end
  end

  defp validate_payment_method(changeset) do
    if get_field(changeset, :payment_method) do
      validate_inclusion(changeset, :payment_method, @payment_methods)
    else
      changeset
    end
  end
end
