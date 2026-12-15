defmodule StickerShop.Catalog.ProductVariant do
  @moduledoc """
  Represents a unique print / edition variant belonging to a merch `Sticker`
  (e.g., an individual linocut print with its own photo and stock of 1).
  """
  use Ecto.Schema
  import Ecto.Changeset

  schema "product_variants" do
    field :label, :string
    field :image_path, :string
    field :stock_quantity, :integer, default: 1
    field :position, :integer, default: 0
    field :notes, :string

    belongs_to :sticker, StickerShop.Catalog.Sticker

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(variant, attrs) do
    variant
    |> cast(attrs, [:sticker_id, :label, :image_path, :stock_quantity, :position, :notes])
    |> trim_label()
    |> normalize_notes()
    |> validate_required([:label, :image_path])
    |> validate_length(:label, min: 1, max: 120)
    |> validate_length(:image_path, min: 1, max: 500)
    |> validate_length(:notes, max: 240)
    |> validate_number(:stock_quantity, greater_than_or_equal_to: 0)
    |> validate_number(:position, greater_than_or_equal_to: 0)
  end

  def sold_out?(%__MODULE__{stock_quantity: qty}) when is_integer(qty) and qty <= 0, do: true
  def sold_out?(%{stock_quantity: qty}) when is_integer(qty) and qty <= 0, do: true
  def sold_out?(_), do: false

  def format_key(%__MODULE__{id: id}), do: "variant_#{id}"
  def format_key(%{id: id}), do: "variant_#{id}"

  def parse_format_key("variant_" <> raw) do
    case Integer.parse(raw) do
      {id, ""} when id > 0 -> {:ok, id}
      _ -> :error
    end
  end

  def parse_format_key(_), do: :error

  defp trim_label(changeset) do
    case get_field(changeset, :label) do
      label when is_binary(label) -> put_change(changeset, :label, String.trim(label))
      _ -> changeset
    end
  end

  defp normalize_notes(changeset) do
    case get_field(changeset, :notes) do
      notes when is_binary(notes) ->
        trimmed = String.trim(notes)
        put_change(changeset, :notes, if(trimmed == "", do: nil, else: trimmed))

      _ ->
        changeset
    end
  end
end
