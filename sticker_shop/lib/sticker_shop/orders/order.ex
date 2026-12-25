defmodule StickerShop.Orders.Order do
  @moduledoc """
  A customer merch order. The cart is persisted as `order_items` with
  snapshotted unit prices so later catalog changes do not rewrite history.
  """
  use Ecto.Schema
  import Ecto.Changeset

  @statuses [:pending, :confirmed, :printed, :fulfilled, :cancelled]
  @payment_methods ["cash", "wero", "rib"]
  @delivery_methods ["pickup", "postal"]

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
    field :delivery_method, :string, default: "pickup"
    field :shipping_cents, :integer, default: 0
    field :shipping_address, :string
    field :shipping_address_complement, :string
    field :shipping_postal_code, :string
    field :shipping_city, :string
    field :shipping_country, :string
    field :tracking_number, :string
    field :notes, :string

    belongs_to :print_batch, StickerShop.Orders.PrintBatch
    has_many :order_items, StickerShop.Orders.OrderItem

    timestamps(type: :utc_datetime)
  end

  def statuses, do: @statuses
  def payment_methods, do: @payment_methods
  def delivery_methods, do: @delivery_methods

  def postal?(%__MODULE__{delivery_method: "postal"}), do: true
  def postal?(_), do: false

  def formatted_shipping_address(%__MODULE__{delivery_method: "postal"} = order) do
    city_line =
      [order.shipping_postal_code, order.shipping_city]
      |> Enum.map(&trimmed_or_nil/1)
      |> Enum.reject(&is_nil/1)
      |> Enum.join(" ")
      |> trimmed_or_nil()

    [
      trimmed_or_nil(order.customer_name),
      trimmed_or_nil(order.shipping_address),
      trimmed_or_nil(order.shipping_address_complement),
      city_line,
      trimmed_or_nil(order.shipping_country)
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("\n")
  end

  def formatted_shipping_address(_), do: nil

  @doc false
  def changeset(order, attrs) do
    order
    |> cast(attrs, [
      :customer_name,
      :customer_email,
      :status,
      :notes,
      :payment_method,
      :delivery_method,
      :shipping_address,
      :shipping_address_complement,
      :shipping_postal_code,
      :shipping_city,
      :shipping_country,
      :tracking_number
    ])
    |> normalize_payment_method()
    |> normalize_delivery_method()
    |> validate_required([:customer_name, :customer_email])
    |> validate_length(:customer_name, min: 1, max: 120)
    |> validate_format(:customer_email, ~r/^[^\s]+@[^\s]+$/, message: "must be a valid email")
    |> validate_inclusion(:status, @statuses)
    |> validate_inclusion(:delivery_method, @delivery_methods)
    |> validate_payment_method()
    |> validate_shipping_fields()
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

  @doc """
  Changeset dedicated to admin postal shipping management (cost adjustment & tracking number).
  """
  def shipping_changeset(order, attrs) do
    order
    |> cast(attrs, [:shipping_cents, :tracking_number])
    |> trim_optional_field(:tracking_number)
    |> validate_length(:tracking_number, max: 100)
    |> validate_number(:shipping_cents,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 50_000
    )
  end

  defp normalize_delivery_method(changeset) do
    case get_field(changeset, :delivery_method) do
      method when is_binary(method) ->
        trimmed = method |> String.trim() |> String.downcase()
        put_change(changeset, :delivery_method, if(trimmed == "", do: "pickup", else: trimmed))

      _ ->
        put_change(changeset, :delivery_method, "pickup")
    end
  end

  defp validate_shipping_fields(changeset) do
    if get_field(changeset, :delivery_method) == "postal" do
      changeset
      |> trim_optional_field(:shipping_address)
      |> trim_optional_field(:shipping_address_complement)
      |> trim_optional_field(:shipping_postal_code)
      |> trim_optional_field(:shipping_city)
      |> trim_optional_field(:shipping_country)
      |> trim_optional_field(:tracking_number)
      |> validate_required([
        :shipping_address,
        :shipping_postal_code,
        :shipping_city,
        :shipping_country
      ])
      |> validate_length(:shipping_address, min: 2, max: 200)
      |> validate_length(:shipping_address_complement, max: 200)
      |> validate_length(:shipping_postal_code, min: 2, max: 20)
      |> validate_length(:shipping_city, min: 1, max: 120)
      |> validate_length(:shipping_country, min: 2, max: 80)
      |> validate_length(:tracking_number, max: 100)
      |> reject_cash_for_postal()
    else
      changeset
      |> put_change(:shipping_cents, 0)
      |> put_change(:shipping_address, nil)
      |> put_change(:shipping_address_complement, nil)
      |> put_change(:shipping_postal_code, nil)
      |> put_change(:shipping_city, nil)
      |> put_change(:shipping_country, nil)
      |> put_change(:tracking_number, nil)
    end
  end

  defp reject_cash_for_postal(changeset) do
    if get_field(changeset, :payment_method) == "cash" do
      add_error(
        changeset,
        :payment_method,
        "Le paiement en espèces n'est pas disponible pour un envoi postal."
      )
    else
      changeset
    end
  end

  defp trim_optional_field(changeset, field) do
    case get_field(changeset, field) do
      val when is_binary(val) ->
        put_change(changeset, field, trimmed_or_nil(val))

      _ ->
        changeset
    end
  end

  defp trimmed_or_nil(val) when is_binary(val) do
    case String.trim(val) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp trimmed_or_nil(_), do: nil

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
