defmodule StickerShop.CustomStickers.CustomSticker do
  @moduledoc """
  Parameters and generated assets for a user-designed round sticker.
  Linked 1:1 to a private `Sticker` (`custom: true`) so orders, emails,
  2D bin-packing, and 300 DPI PDF generation work seamlessly.
  """
  use Ecto.Schema
  import Ecto.Changeset

  @text_styles ["white", "rainbow", "outline", "outline_rainbow"]
  @publish_statuses ["none", "pending", "approved", "rejected"]

  schema "custom_stickers" do
    belongs_to :sticker, StickerShop.Catalog.Sticker

    field :public_token, :string
    field :top_text, :string, default: ""
    field :bottom_text, :string, default: ""
    field :text_style, :string, default: "white"
    field :text_outline_color, :string, default: "#ef4444"
    field :text_outline_width, :integer, default: 8
    field :inner_bg_color, :string, default: "#ffffff"
    field :font_size, :integer, default: 76
    field :letter_spacing, :integer, default: 330
    field :text_boldness, :integer, default: 1
    field :zoom, :float, default: 1.0
    field :offset_x, :float, default: 0.0
    field :offset_y, :float, default: 0.0
    field :fit_mode, :string, default: "cover"
    field :bg_removed, :boolean, default: false
    field :bw_filter, :boolean, default: false
    field :drop_shadow_enabled, :boolean, default: false
    field :drop_shadow_color, :string, default: "#ff0000"
    field :drop_shadow_x, :integer, default: 18
    field :drop_shadow_y, :integer, default: -12
    field :publish_status, :string, default: "none"
    field :requested_category, :string
    field :publish_requested_at, :utc_datetime
    field :source_image_path, :string
    field :rendered_image_path, :string

    timestamps(type: :utc_datetime)
  end

  def text_styles, do: @text_styles
  def publish_statuses, do: @publish_statuses

  @doc false
  def changeset(custom_sticker, attrs) do
    custom_sticker
    |> cast(attrs, [
      :sticker_id,
      :public_token,
      :top_text,
      :bottom_text,
      :text_style,
      :text_outline_color,
      :text_outline_width,
      :inner_bg_color,
      :font_size,
      :letter_spacing,
      :text_boldness,
      :zoom,
      :offset_x,
      :offset_y,
      :fit_mode,
      :bg_removed,
      :bw_filter,
      :drop_shadow_enabled,
      :drop_shadow_color,
      :drop_shadow_x,
      :drop_shadow_y,
      :publish_status,
      :requested_category,
      :publish_requested_at,
      :source_image_path,
      :rendered_image_path
    ])
    |> normalize_fields()
    |> validate_required([:public_token, :source_image_path, :rendered_image_path])
    |> validate_length(:top_text, max: 36)
    |> validate_length(:bottom_text, max: 36)
    |> validate_inclusion(:text_style, @text_styles)
    |> validate_inclusion(:fit_mode, ["cover", "contain"])
    |> validate_inclusion(:publish_status, @publish_statuses)
    |> validate_format(:text_outline_color, ~r/^#[0-9a-fA-F]{6}$/)
    |> validate_number(:text_outline_width,
      greater_than_or_equal_to: 2,
      less_than_or_equal_to: 20
    )
    |> validate_format(:inner_bg_color, ~r/^#[0-9a-fA-F]{6}$/)
    |> validate_format(:drop_shadow_color, ~r/^#[0-9a-fA-F]{6}$/)
    |> validate_number(:font_size, greater_than_or_equal_to: 40, less_than_or_equal_to: 92)
    |> validate_number(:letter_spacing, greater_than_or_equal_to: 0, less_than_or_equal_to: 500)
    |> validate_number(:text_boldness, greater_than_or_equal_to: 0, less_than_or_equal_to: 8)
    |> validate_number(:zoom, greater_than_or_equal_to: 0.4, less_than_or_equal_to: 4.0)
    |> validate_number(:offset_x,
      greater_than_or_equal_to: -1200.0,
      less_than_or_equal_to: 1200.0
    )
    |> validate_number(:offset_y,
      greater_than_or_equal_to: -1200.0,
      less_than_or_equal_to: 1200.0
    )
    |> validate_number(:drop_shadow_x, greater_than_or_equal_to: -60, less_than_or_equal_to: 60)
    |> validate_number(:drop_shadow_y, greater_than_or_equal_to: -60, less_than_or_equal_to: 60)
    |> unique_constraint(:public_token)
    |> unique_constraint(:sticker_id)
  end

  @doc """
  Changeset used for publication requests and admin moderation transitions.
  """
  def publish_changeset(custom_sticker, attrs) do
    custom_sticker
    |> cast(attrs, [:publish_status, :requested_category, :publish_requested_at])
    |> validate_inclusion(:publish_status, @publish_statuses)
  end

  @doc """
  Normalizes a hex color string to `#rrggbb`, falling back to `fallback` (default `"#ffffff"`).
  """
  def safe_hex_color(color, fallback \\ "#ffffff")

  def safe_hex_color(color, fallback) when is_binary(color) do
    trimmed = String.trim(color)

    if Regex.match?(~r/^#[0-9a-fA-F]{6}$/, trimmed) do
      String.downcase(trimmed)
    else
      fallback
    end
  end

  def safe_hex_color(_, fallback), do: fallback

  defp normalize_fields(changeset) do
    top = normalize_text(get_field(changeset, :top_text))
    bottom = normalize_text(get_field(changeset, :bottom_text))
    bg_removed = get_field(changeset, :bg_removed) == true
    bw_filter = get_field(changeset, :bw_filter) == true
    drop_shadow_enabled = get_field(changeset, :drop_shadow_enabled) == true and bg_removed

    inner_bg_color = safe_hex_color(get_field(changeset, :inner_bg_color), "#ffffff")

    drop_shadow_color = safe_hex_color(get_field(changeset, :drop_shadow_color), "#ff0000")
    text_outline_color = safe_hex_color(get_field(changeset, :text_outline_color), "#ef4444")

    publish_status =
      case get_field(changeset, :publish_status) do
        status when status in @publish_statuses -> status
        _ -> "none"
      end

    fit_mode =
      case get_field(changeset, :fit_mode) do
        mode when mode in ["cover", "contain"] -> mode
        _ -> if(bg_removed, do: "contain", else: "cover")
      end

    changeset
    |> put_change(:top_text, top)
    |> put_change(:bottom_text, bottom)
    |> put_change(:bg_removed, bg_removed)
    |> put_change(:fit_mode, fit_mode)
    |> put_change(:bw_filter, bw_filter)
    |> put_change(:drop_shadow_enabled, drop_shadow_enabled)
    |> put_change(:inner_bg_color, inner_bg_color)
    |> put_change(:drop_shadow_color, drop_shadow_color)
    |> put_change(:text_outline_color, text_outline_color)
    |> put_change(:publish_status, publish_status)
  end

  defp normalize_text(text) when is_binary(text), do: String.trim(text)
  defp normalize_text(_), do: ""
end
