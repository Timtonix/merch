defmodule StickerShop.CustomStickers.CustomSticker do
  @moduledoc """
  Parameters and generated assets for a user-designed round sticker.
  Linked 1:1 to a private `Sticker` (`custom: true`) so orders, emails,
  2D bin-packing, and 300 DPI PDF generation work seamlessly.
  """
  use Ecto.Schema
  import Ecto.Changeset

  @text_styles ["white_red_outline", "rainbow", "white"]

  schema "custom_stickers" do
    belongs_to :sticker, StickerShop.Catalog.Sticker

    field :public_token, :string
    field :top_text, :string, default: ""
    field :bottom_text, :string, default: ""
    field :text_style, :string, default: "white_red_outline"
    field :inner_bg_color, :string, default: "#ffffff"
    field :font_size, :integer, default: 74
    field :zoom, :float, default: 1.0
    field :offset_x, :float, default: 0.0
    field :offset_y, :float, default: 0.0
    field :bg_removed, :boolean, default: false
    field :source_image_path, :string
    field :rendered_image_path, :string

    timestamps(type: :utc_datetime)
  end

  def text_styles, do: @text_styles

  @doc false
  def changeset(custom_sticker, attrs) do
    custom_sticker
    |> cast(attrs, [
      :sticker_id,
      :public_token,
      :top_text,
      :bottom_text,
      :text_style,
      :inner_bg_color,
      :font_size,
      :zoom,
      :offset_x,
      :offset_y,
      :bg_removed,
      :source_image_path,
      :rendered_image_path
    ])
    |> normalize_fields()
    |> validate_required([:public_token, :source_image_path, :rendered_image_path])
    |> validate_length(:top_text, max: 36)
    |> validate_length(:bottom_text, max: 36)
    |> validate_inclusion(:text_style, @text_styles)
    |> validate_format(:inner_bg_color, ~r/^#[0-9a-fA-F]{6}$/)
    |> validate_number(:font_size, greater_than_or_equal_to: 44, less_than_or_equal_to: 96)
    |> validate_number(:zoom, greater_than_or_equal_to: 0.4, less_than_or_equal_to: 4.0)
    |> validate_number(:offset_x, greater_than_or_equal_to: -400.0, less_than_or_equal_to: 400.0)
    |> validate_number(:offset_y, greater_than_or_equal_to: -400.0, less_than_or_equal_to: 400.0)
    |> unique_constraint(:public_token)
    |> unique_constraint(:sticker_id)
  end

  @doc """
  Normalizes a hex color string to `#rrggbb`, falling back to `"#ffffff"`.
  """
  def safe_hex_color(color) when is_binary(color) do
    trimmed = String.trim(color)

    if Regex.match?(~r/^#[0-9a-fA-F]{6}$/, trimmed) do
      String.downcase(trimmed)
    else
      "#ffffff"
    end
  end

  def safe_hex_color(_), do: "#ffffff"

  defp normalize_fields(changeset) do
    top = normalize_text(get_field(changeset, :top_text))
    bottom = normalize_text(get_field(changeset, :bottom_text))
    bg_removed = get_field(changeset, :bg_removed) == true

    inner_bg_color =
      if bg_removed do
        safe_hex_color(get_field(changeset, :inner_bg_color))
      else
        "#ffffff"
      end

    changeset
    |> put_change(:top_text, top)
    |> put_change(:bottom_text, bottom)
    |> put_change(:bg_removed, bg_removed)
    |> put_change(:inner_bg_color, inner_bg_color)
  end

  defp normalize_text(text) when is_binary(text), do: String.trim(text)
  defp normalize_text(_), do: ""
end
