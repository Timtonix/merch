defmodule StickerShop.CustomStickers.SvgBuilder do
  @moduledoc """
  Pure builder generating the high-resolution SVG for a custom round sticker
  (`viewBox="0 0 1000 1000"`). Matches the client-side JS preview geometry 1:1.
  """

  alias StickerShop.CustomStickers.CustomSticker

  @rainbow_palette [
    "#ef4444",
    "#f97316",
    "#facc15",
    "#22c55e",
    "#06b6d4",
    "#3b82f6",
    "#a855f7"
  ]

  @doc """
  Builds the complete SVG XML document string for the given parameters and image data URI.
  """
  def build(params, image_data_uri, opts \\ [])
      when is_map(params) and is_binary(image_data_uri) do
    size_px = Keyword.get(opts, :size_px, 1800)

    top_text = fetch_string(params, :top_text) |> String.trim() |> String.slice(0, 36)
    bottom_text = fetch_string(params, :bottom_text) |> String.trim() |> String.slice(0, 36)

    text_style =
      case fetch_string(params, :text_style) do
        style when style in ["white_red_outline", "rainbow", "white"] -> style
        _ -> "white_red_outline"
      end

    bg_removed = fetch_boolean(params, :bg_removed)

    inner_bg =
      if bg_removed do
        CustomSticker.safe_hex_color(fetch_string(params, :inner_bg_color))
      else
        "#ffffff"
      end

    font_size = fetch_int(params, :font_size, 74) |> max(44) |> min(96)
    zoom = fetch_float(params, :zoom, 1.0) |> max(0.4) |> min(4.0)
    offset_x = fetch_float(params, :offset_x, 0.0) |> max(-400.0) |> min(400.0)
    offset_y = fetch_float(params, :offset_y, 0.0) |> max(-400.0) |> min(400.0)

    cap_half = round(font_size * 0.35)
    r_top = 424 - cap_half
    r_bottom = 424 + cap_half

    preserve_aspect = if bg_removed, do: "xMidYMid meet", else: "xMidYMid slice"
    escaped_uri = xml_escape(image_data_uri)

    top_arc_d = "M #{500 - r_top},500 A #{r_top},#{r_top} 0 1,1 #{500 + r_top},500"
    bottom_arc_d = "M #{500 - r_bottom},500 A #{r_bottom},#{r_bottom} 0 1,0 #{500 + r_bottom},500"

    """
    <?xml version="1.0" encoding="UTF-8"?>
    <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="#{size_px}" height="#{size_px}" viewBox="0 0 1000 1000">
      <defs>
        <clipPath id="inner-circle-clip">
          <circle cx="500" cy="500" r="356" />
        </clipPath>
        <path id="top-text-arc" d="#{top_arc_d}" />
        <path id="bottom-text-arc" d="#{bottom_arc_d}" />
      </defs>

      <!-- Contour circulaire noir épais -->
      <circle cx="500" cy="500" r="492" fill="#000000" />

      <!-- Fond du disque central -->
      <circle cx="500" cy="500" r="356" fill="#{inner_bg}" />

      <!-- Photo centrée avec masque circulaire et pan/zoom -->
      <g clip-path="url(#inner-circle-clip)">
        <image
          x="144"
          y="144"
          width="712"
          height="712"
          preserveAspectRatio="#{preserve_aspect}"
          transform="translate(#{fmt_float(offset_x)} #{fmt_float(offset_y)}) translate(500 500) scale(#{fmt_float(zoom)}) translate(-500 -500)"
          href="#{escaped_uri}"
          xlink:href="#{escaped_uri}"
        />
      </g>

      <!-- Liseré intérieur net -->
      <circle cx="500" cy="500" r="356" fill="none" stroke="#000000" stroke-width="6" />

      <!-- Textes courbés -->
      #{render_arc_text("top-text-arc", top_text, text_style, font_size)}
      #{render_arc_text("bottom-text-arc", bottom_text, text_style, font_size)}
    </svg>
    """
  end

  defp render_arc_text(_arc_id, "", _style, _font_size), do: ""

  defp render_arc_text(arc_id, text, "white_red_outline", font_size) do
    escaped = xml_escape(text)
    stroke_w = max(8, round(font_size * 0.19))

    """
    <text font-family="DejaVu Sans, Arial, Helvetica, sans-serif" font-weight="800" font-size="#{font_size}" letter-spacing="3" text-anchor="middle" fill="none" stroke="#dc2626" stroke-width="#{stroke_w}" stroke-linejoin="round" stroke-linecap="round">
      <textPath href="##{arc_id}" xlink:href="##{arc_id}" startOffset="50%">#{escaped}</textPath>
    </text>
    <text font-family="DejaVu Sans, Arial, Helvetica, sans-serif" font-weight="800" font-size="#{font_size}" letter-spacing="3" text-anchor="middle" fill="#ffffff">
      <textPath href="##{arc_id}" xlink:href="##{arc_id}" startOffset="50%">#{escaped}</textPath>
    </text>
    """
  end

  defp render_arc_text(arc_id, text, "rainbow", font_size) do
    {tspans_rev, _idx} =
      text
      |> String.graphemes()
      |> Enum.reduce({[], 0}, fn ch, {acc, idx} ->
        escaped = xml_escape(ch)

        if String.trim(ch) == "" do
          {["<tspan>#{escaped}</tspan>" | acc], idx}
        else
          color = Enum.at(@rainbow_palette, rem(idx, length(@rainbow_palette)))
          {["<tspan fill=\"#{color}\">#{escaped}</tspan>" | acc], idx + 1}
        end
      end)

    tspans = tspans_rev |> Enum.reverse() |> Enum.join()

    """
    <text font-family="DejaVu Sans, Arial, Helvetica, sans-serif" font-weight="800" font-size="#{font_size}" letter-spacing="3" text-anchor="middle">
      <textPath href="##{arc_id}" xlink:href="##{arc_id}" startOffset="50%">#{tspans}</textPath>
    </text>
    """
  end

  defp render_arc_text(arc_id, text, _white, font_size) do
    escaped = xml_escape(text)

    """
    <text font-family="DejaVu Sans, Arial, Helvetica, sans-serif" font-weight="800" font-size="#{font_size}" letter-spacing="3" text-anchor="middle" fill="#ffffff">
      <textPath href="##{arc_id}" xlink:href="##{arc_id}" startOffset="50%">#{escaped}</textPath>
    </text>
    """
  end

  defp fetch_string(params, key) do
    val = Map.get(params, key) || Map.get(params, Atom.to_string(key))
    if is_binary(val), do: val, else: ""
  end

  defp fetch_boolean(params, key) do
    val = Map.get(params, key)
    val = if is_nil(val), do: Map.get(params, Atom.to_string(key)), else: val
    val in [true, "true", 1, "1"]
  end

  defp fetch_int(params, key, default) do
    val = Map.get(params, key)
    val = if is_nil(val), do: Map.get(params, Atom.to_string(key)), else: val

    cond do
      is_integer(val) -> val
      is_float(val) -> round(val)
      is_binary(val) -> parse_int_or(val, default)
      true -> default
    end
  end

  defp parse_int_or(str, default) do
    case Integer.parse(String.trim(str)) do
      {n, _} -> n
      :error -> default
    end
  end

  defp fetch_float(params, key, default) do
    val = Map.get(params, key)
    val = if is_nil(val), do: Map.get(params, Atom.to_string(key)), else: val

    cond do
      is_float(val) -> val
      is_integer(val) -> val * 1.0
      is_binary(val) -> parse_float_or(val, default)
      true -> default
    end
  end

  defp parse_float_or(str, default) do
    case Float.parse(String.trim(str)) do
      {f, _} -> f
      :error -> default
    end
  end

  defp fmt_float(val) do
    :erlang.float_to_binary(val * 1.0, decimals: 2)
  end

  defp xml_escape(str) when is_binary(str) do
    str
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
    |> String.replace("'", "&apos;")
  end
end
