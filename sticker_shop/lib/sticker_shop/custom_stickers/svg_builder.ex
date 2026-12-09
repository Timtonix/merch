defmodule StickerShop.CustomStickers.SvgBuilder do
  @moduledoc """
  Pure builder generating the high-resolution SVG for a custom round sticker
  (`viewBox="0 0 1000 1000"`). Matches the client-side JS preview geometry 1:1.
  """

  alias StickerShop.CustomStickers.CustomSticker

  @rainbow_palette [
    "#fc3030",
    "#fc741c",
    "#fcdc58",
    "#00bc60",
    "#38b4fc",
    "#0048ac",
    "#fc64c4",
    "#8c50fc"
  ]

  @font_family "StickerFuturaBlack, Jost* Black, Jost*, Jost, Futura, DejaVu Sans, sans-serif"

  @doc """
  Builds the complete SVG XML document string for the given parameters and image data URI.
  """
  def build(params, image_data_uri, opts \\ [])
      when is_map(params) and is_binary(image_data_uri) do
    size_px = Keyword.get(opts, :size_px, 2000)

    top_text = fetch_string(params, :top_text) |> String.trim() |> String.slice(0, 36)
    bottom_text = fetch_string(params, :bottom_text) |> String.trim() |> String.slice(0, 36)

    text_style =
      case fetch_string(params, :text_style) do
        style when style in ["white_red_outline", "rainbow", "white"] -> style
        _ -> "white_red_outline"
      end

    bg_removed = fetch_boolean(params, :bg_removed)
    bw_filter = fetch_boolean(params, :bw_filter)
    apply_drop_shadow = fetch_boolean(params, :drop_shadow_enabled) and bg_removed

    inner_bg =
      if bg_removed do
        CustomSticker.safe_hex_color(fetch_string(params, :inner_bg_color), "#ffffff")
      else
        "#ffffff"
      end

    drop_shadow_color =
      CustomSticker.safe_hex_color(fetch_string(params, :drop_shadow_color), "#ff0000")

    drop_shadow_x = fetch_int(params, :drop_shadow_x, 18) |> max(-60) |> min(60)
    drop_shadow_y = fetch_int(params, :drop_shadow_y, -12) |> max(-60) |> min(60)

    font_size = fetch_int(params, :font_size, 76) |> max(40) |> min(92)
    letter_spacing = fetch_int(params, :letter_spacing, 330) |> max(0) |> min(500)
    ls_units = fmt_float(font_size * (letter_spacing / 1000.0))

    zoom = fetch_float(params, :zoom, 1.0) |> max(0.4) |> min(4.0)
    offset_x = fetch_float(params, :offset_x, 0.0) |> max(-400.0) |> min(400.0)
    offset_y = fetch_float(params, :offset_y, 0.0) |> max(-400.0) |> min(400.0)

    cap_half = round(font_size * 0.35)
    r_top = 445 - cap_half
    r_bottom = 445 + cap_half

    preserve_aspect = if bg_removed, do: "xMidYMid meet", else: "xMidYMid slice"
    escaped_uri = xml_escape(image_data_uri)

    top_arc_d = "M #{500 - r_top},500 A #{r_top},#{r_top} 0 1,1 #{500 + r_top},500"
    bottom_arc_d = "M #{500 - r_bottom},500 A #{r_bottom},#{r_bottom} 0 1,0 #{500 + r_bottom},500"

    filter_def =
      build_subject_filter(
        bw_filter,
        apply_drop_shadow,
        drop_shadow_color,
        drop_shadow_x,
        drop_shadow_y
      )

    filter_open = if filter_def != "", do: "<g filter=\"url(#subject-fx)\">", else: "<g>"

    """
    <?xml version="1.0" encoding="UTF-8"?>
    <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="#{size_px}" height="#{size_px}" viewBox="0 0 1000 1000">
      <defs>
        <clipPath id="inner-circle-clip">
          <circle cx="500" cy="500" r="390" />
        </clipPath>
        #{filter_def}
        <path id="top-text-arc" d="#{top_arc_d}" />
        <path id="bottom-text-arc" d="#{bottom_arc_d}" />
      </defs>

      <!-- Contour circulaire noir calibré sur les stickers de référence -->
      <circle cx="500" cy="500" r="499" fill="#000000" />

      <!-- Fond du disque central -->
      <circle cx="500" cy="500" r="390" fill="#{inner_bg}" />

      <!-- Photo centrée avec masque circulaire, effets et pan/zoom -->
      <g clip-path="url(#inner-circle-clip)">
        #{filter_open}
          <image
            x="110"
            y="110"
            width="780"
            height="780"
            preserveAspectRatio="#{preserve_aspect}"
            transform="translate(#{fmt_float(offset_x)} #{fmt_float(offset_y)}) translate(500 500) scale(#{fmt_float(zoom)}) translate(-500 -500)"
            href="#{escaped_uri}"
            xlink:href="#{escaped_uri}"
          />
        </g>
      </g>

      <!-- Liseré intérieur net -->
      <circle cx="500" cy="500" r="390" fill="none" stroke="#000000" stroke-width="5" />

      <!-- Textes courbés -->
      #{render_arc_text("top-text-arc", top_text, text_style, font_size, ls_units)}
      #{render_arc_text("bottom-text-arc", bottom_text, text_style, font_size, ls_units)}
    </svg>
    """
  end

  defp build_subject_filter(false, false, _color, _dx, _dy), do: ""

  defp build_subject_filter(true, false, _color, _dx, _dy) do
    """
    <filter id="subject-fx" filterUnits="userSpaceOnUse" x="80" y="80" width="840" height="840" color-interpolation-filters="sRGB">
      <feColorMatrix in="SourceGraphic" type="saturate" values="0" />
    </filter>
    """
  end

  defp build_subject_filter(false, true, color, dx, dy) do
    """
    <filter id="subject-fx" filterUnits="userSpaceOnUse" x="80" y="80" width="840" height="840" color-interpolation-filters="sRGB">
      <feFlood flood-color="#{color}" flood-opacity="1" result="shadowColor" />
      <feComposite in="shadowColor" in2="SourceAlpha" operator="in" result="silhouette" />
      <feOffset in="silhouette" dx="#{dx}" dy="#{dy}" result="offsetShadow" />
      <feMerge>
        <feMergeNode in="offsetShadow" />
        <feMergeNode in="SourceGraphic" />
      </feMerge>
    </filter>
    """
  end

  defp build_subject_filter(true, true, color, dx, dy) do
    """
    <filter id="subject-fx" filterUnits="userSpaceOnUse" x="80" y="80" width="840" height="840" color-interpolation-filters="sRGB">
      <feColorMatrix in="SourceGraphic" type="saturate" values="0" result="bwImg" />
      <feFlood flood-color="#{color}" flood-opacity="1" result="shadowColor" />
      <feComposite in="shadowColor" in2="SourceAlpha" operator="in" result="silhouette" />
      <feOffset in="silhouette" dx="#{dx}" dy="#{dy}" result="offsetShadow" />
      <feMerge>
        <feMergeNode in="offsetShadow" />
        <feMergeNode in="bwImg" />
      </feMerge>
    </filter>
    """
  end

  defp render_arc_text(_arc_id, "", _style, _font_size, _ls_units), do: ""

  defp render_arc_text(arc_id, text, "white_red_outline", font_size, ls_units) do
    escaped = xml_escape(text)
    stroke_w = max(8, round(font_size * 0.19))

    """
    <text font-family="#{@font_family}" font-weight="900" font-size="#{font_size}" letter-spacing="#{ls_units}" text-anchor="middle" fill="none" stroke="#dc2626" stroke-width="#{stroke_w}" stroke-linejoin="round" stroke-linecap="round">
      <textPath href="##{arc_id}" xlink:href="##{arc_id}" startOffset="50%">#{escaped}</textPath>
    </text>
    <text font-family="#{@font_family}" font-weight="900" font-size="#{font_size}" letter-spacing="#{ls_units}" text-anchor="middle" fill="#ffffff">
      <textPath href="##{arc_id}" xlink:href="##{arc_id}" startOffset="50%">#{escaped}</textPath>
    </text>
    """
  end

  defp render_arc_text(arc_id, text, "rainbow", font_size, ls_units) do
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
    <text font-family="#{@font_family}" font-weight="900" font-size="#{font_size}" letter-spacing="#{ls_units}" text-anchor="middle">
      <textPath href="##{arc_id}" xlink:href="##{arc_id}" startOffset="50%">#{tspans}</textPath>
    </text>
    """
  end

  defp render_arc_text(arc_id, text, _white, font_size, ls_units) do
    escaped = xml_escape(text)

    """
    <text font-family="#{@font_family}" font-weight="900" font-size="#{font_size}" letter-spacing="#{ls_units}" text-anchor="middle" fill="#ffffff">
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
