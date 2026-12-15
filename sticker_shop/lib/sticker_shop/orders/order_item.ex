defmodule StickerShop.Orders.OrderItem do
  @moduledoc """
  A line on an order: one sticker and its quantity, with the unit price
  frozen at checkout time.
  """
  use Ecto.Schema
  import Ecto.Changeset

  schema "order_items" do
    field :quantity, :integer
    field :unit_price_cents, :integer
    field :unit_cost_cents, :integer
    field :sticker_name, :string
    field :product_type, :string, default: "sticker"
    field :format, :string, default: "standard_6x6"
    field :width_mm, :integer, default: 60
    field :height_mm, :integer, default: 60
    field :variant_label, :string
    field :variant_image_path, :string

    belongs_to :order, StickerShop.Orders.Order
    belongs_to :sticker, StickerShop.Catalog.Sticker
    belongs_to :variant, StickerShop.Catalog.ProductVariant

    timestamps(type: :utc_datetime)
  end

  def display_name(%{sticker: %{name: name}}) when is_binary(name) and name != "", do: name
  def display_name(%{sticker_name: name}) when is_binary(name) and name != "", do: name
  def display_name(_), do: "Article supprimé"

  def effective_product_type(%{sticker: %{product_type: pt}}) when is_binary(pt), do: pt
  def effective_product_type(%{product_type: pt}) when is_binary(pt), do: pt
  def effective_product_type(_), do: "sticker"

  def merch_item?(item), do: effective_product_type(item) in ["art", "merch"]

  def deleted_product?(%{sticker_id: nil}), do: true
  def deleted_product?(%{sticker: nil}), do: true
  def deleted_product?(_), do: false

  def image_path(item) do
    if deleted_product?(item) do
      nil
    else
      Map.get(item, :variant_image_path) || item.sticker.image_path
    end
  end

  @doc false
  def changeset(order_item, attrs) do
    order_item
    |> cast(attrs, [
      :quantity,
      :unit_price_cents,
      :unit_cost_cents,
      :sticker_id,
      :sticker_name,
      :product_type,
      :variant_id,
      :variant_label,
      :variant_image_path,
      :format,
      :width_mm,
      :height_mm
    ])
    |> validate_required([
      :quantity,
      :unit_price_cents,
      :format,
      :width_mm,
      :height_mm
    ])
    |> validate_number(:quantity, greater_than: 0)
    |> validate_number(:unit_price_cents, greater_than_or_equal_to: 0)
    |> validate_number(:unit_cost_cents, greater_than_or_equal_to: 0)
    |> assoc_constraint(:sticker)
    |> unique_constraint([:order_id, :sticker_id, :format])
  end
end
