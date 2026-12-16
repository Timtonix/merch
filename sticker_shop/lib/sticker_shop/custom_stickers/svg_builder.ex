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

  @font_family "'StickerFuturaBlack', 'Jost* Black', 'Jost* Bold', 'Jost*', Futura, 'DejaVu Sans', sans-serif"

  @doc """
  Builds the complete SVG XML document string for the given parameters and image data URI.
  Uses polar per-glyph `<text transform="rotate(...)">` elements instead of `<textPath>`
  so `librsvg` / `libvips` and all browsers render curved text identically.
  """
  def build(params, image_data_uri, opts \\ [])
      when is_map(params) and is_binary(image_data_uri) do
    size_px = Keyword.get(opts, :size_px, 2000)

    top_text = fetch_string(params, :top_text) |> String.trim() |> String.slice(0, 36)
    bottom_text = fetch_string(params, :bottom_text) |> String.trim() |> String.slice(0, 36)

    text_style =
      case fetch_string(params, :text_style) do
        "rainbow" -> "rainbow"
        "outline" -> "outline"
        "outline_rainbow" -> "outline_rainbow"
        _ -> "white"
      end

    text_outline_color =
      CustomSticker.safe_hex_color(fetch_string(params, :text_outline_color), "#ef4444")

    text_outline_width = fetch_int(params, :text_outline_width, 8) |> max(2) |> min(20)

    bg_removed = fetch_boolean(params, :bg_removed)
    bw_filter = fetch_boolean(params, :bw_filter)
    apply_drop_shadow = fetch_boolean(params, :drop_shadow_enabled) and bg_removed

    inner_bg = CustomSticker.safe_hex_color(fetch_string(params, :inner_bg_color), "#ffffff")

    fit_mode =
      case fetch_string(params, :fit_mode) do
        "cover" -> "cover"
        "contain" -> "contain"
        _ -> if(bg_removed, do: "contain", else: "cover")
      end

    drop_shadow_color =
      CustomSticker.safe_hex_color(fetch_string(params, :drop_shadow_color), "#ff0000")

    drop_shadow_x = fetch_int(params, :drop_shadow_x, 18) |> max(-60) |> min(60)
    drop_shadow_y = fetch_int(params, :drop_shadow_y, -12) |> max(-60) |> min(60)

    font_size = fetch_int(params, :font_size, 76) |> max(40) |> min(92)
    letter_spacing = fetch_int(params, :letter_spacing, 330) |> max(0) |> min(500)
    text_boldness = fetch_int(params, :text_boldness, 1) |> max(0) |> min(8)

    zoom = fetch_float(params, :zoom, 1.0) |> max(0.4) |> min(4.0)
    offset_x = fetch_float(params, :offset_x, 0.0) |> max(-1200.0) |> min(1200.0)
    offset_y = fetch_float(params, :offset_y, 0.0) |> max(-1200.0) |> min(1200.0)

    {img_w, img_h} =
      case Keyword.get(opts, :image_dimensions) do
        {w, h} when is_number(w) and is_number(h) and w > 0 and h > 0 -> {w, h}
        _ -> extract_dimensions_from_data_uri(image_data_uri)
      end

    {img_x, img_y, img_w_svg, img_h_svg} =
      compute_image_box(img_w, img_h, fit_mode, bg_removed)

    escaped_uri = xml_escape(image_data_uri)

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
      </defs>

      <!-- Contour circulaire noir calibré sur les stickers de référence -->
      <circle cx="500" cy="500" r="499" fill="#000000" />

      <!-- Fond du disque central -->
      <circle cx="500" cy="500" r="390" fill="#{inner_bg}" />

      <!-- Photo centrée avec masque circulaire, effets et pan/zoom -->
      <g clip-path="url(#inner-circle-clip)">
        #{filter_open}
          <image
            x="#{fmt_float(img_x)}"
            y="#{fmt_float(img_y)}"
            width="#{fmt_float(img_w_svg)}"
            height="#{fmt_float(img_h_svg)}"
            preserveAspectRatio="xMidYMid meet"
            transform="translate(#{fmt_float(offset_x)} #{fmt_float(offset_y)}) translate(500 500) scale(#{fmt_float(zoom)}) translate(-500 -500)"
            href="#{escaped_uri}"
            xlink:href="#{escaped_uri}"
          />
        </g>
      </g>

      <!-- Liseré intérieur net -->
      <circle cx="500" cy="500" r="390" fill="none" stroke="#000000" stroke-width="5" />

      <!-- Textes courbés en coordonnées polaires (compatible navigateur + librsvg) -->
      #{render_curved_text(top_text, :top, text_style, font_size, letter_spacing, text_boldness, text_outline_color, text_outline_width)}
      #{render_curved_text(bottom_text, :bottom, text_style, font_size, letter_spacing, text_boldness, text_outline_color, text_outline_width)}
    </svg>
    """
  end

  @circle_diameter 780.0
  @contain_inner_diameter 770.0

  @doc """
  Computes the `{x, y, width, height}` SVG `<image>` box centered at `(500, 500)`
  without pre-clipping rectangular images before pan/zoom transforms.
  """
  def compute_image_box(img_w, img_h, fit_mode, bg_removed) do
    w = if is_number(img_w) and img_w > 0, do: img_w * 1.0, else: 1.0
    h = if is_number(img_h) and img_h > 0, do: img_h * 1.0, else: 1.0

    scale =
      cond do
        fit_mode == "contain" and bg_removed ->
          @circle_diameter / max(w, h)

        fit_mode == "contain" ->
          @contain_inner_diameter / :math.sqrt(w * w + h * h)

        true ->
          @circle_diameter / min(w, h)
      end

    box_w = w * scale
    box_h = h * scale
    {500.0 - box_w / 2.0, 500.0 - box_h / 2.0, box_w, box_h}
  end

  @doc """
  Extracts `{width, height}` from an image binary (PNG IHDR fast-path or `:image` fallback).
  """
  def extract_dimensions(
        <<137, 80, 78, 71, 13, 10, 26, 10, _len::32, "IHDR", w::32, h::32, _::binary>>
      )
      when w > 0 and h > 0 do
    {w, h}
  end

  def extract_dimensions(binary) when is_binary(binary) do
    case Image.from_binary(binary) do
      {:ok, img} ->
        {w, h, _bands} = Image.shape(img)
        if w > 0 and h > 0, do: {w, h}, else: {1, 1}

      _ ->
        {1, 1}
    end
  rescue
    _ -> {1, 1}
  end

  def extract_dimensions(_), do: {1, 1}

  @doc """
  Extracts `{width, height}` from a base64 `data:image/...;base64,...` URI.
  """
  def extract_dimensions_from_data_uri(data_uri) when is_binary(data_uri) do
    case String.split(data_uri, ",", parts: 2) do
      [_header, b64] ->
        case Base.decode64(String.replace(b64, ~r/\s+/, "")) do
          {:ok, binary} -> extract_dimensions(binary)
          _ -> {1, 1}
        end

      _ ->
        {1, 1}
    end
  end

  def extract_dimensions_from_data_uri(_), do: {1, 1}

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

  defp render_curved_text(
         "",
         _position,
         _style,
         _font_size,
         _letter_spacing,
         _boldness,
         _outline_color,
         _outline_width
       ),
       do: ""

  defp render_curved_text(
         text,
         position,
         style,
         font_size,
         letter_spacing,
         boldness,
         text_outline_color,
         text_outline_width
       ) do
    graphemes = String.graphemes(text)
    glyph_widths = Enum.map(graphemes, &(char_advance_em(&1) * font_size))
    gap = font_size * (letter_spacing / 1000.0)
    count = length(glyph_widths)
    total_len = Enum.sum(glyph_widths) + gap * max(0, count - 1)
    radius = 445.0
    total_angle = total_len / radius
    font_weight = if boldness == 0, do: "700", else: "900"
    bold_stroke_num = font_size * max(0, boldness - 1) * 0.01
    bold_stroke = fmt_float(bold_stroke_num)

    start_angle =
      if position == :top do
        -:math.pi() / 2.0 - total_angle / 2.0
      else
        :math.pi() / 2.0 + total_angle / 2.0
      end

    {nodes_rev, _dist, _color_idx} =
      graphemes
      |> Enum.zip(glyph_widths)
      |> Enum.reduce({[], 0.0, 0}, fn {ch, width}, {acc, dist, color_idx} ->
        center_dist = dist + width / 2.0
        next_dist = dist + width + gap

        if String.trim(ch) == "" do
          {acc, next_dist, color_idx}
        else
          {theta, rot_deg} =
            if position == :top do
              t = start_angle + center_dist / radius
              {t, t * 180.0 / :math.pi() + 90.0}
            else
              t = start_angle - center_dist / radius
              {t, t * 180.0 / :math.pi() - 90.0}
            end

          x = 500.0 + radius * :math.cos(theta)
          y = 500.0 + radius * :math.sin(theta)
          x_str = fmt_float(x)
          y_str = fmt_float(y)
          rot_str = fmt_float(rot_deg)

          fill_color =
            if style == "rainbow" do
              Enum.at(@rainbow_palette, rem(color_idx, length(@rainbow_palette)))
            else
              "#ffffff"
            end

          stroke_attrs =
            if boldness >= 2 do
              ~s{stroke="#{fill_color}" stroke-width="#{bold_stroke}" stroke-linejoin="round" stroke-linecap="round"}
            else
              ~s{stroke="none"}
            end

          front_node =
            ~s{<text x="#{x_str}" y="#{y_str}" dy="0.35em" transform="rotate(#{rot_str} #{x_str} #{y_str})" font-family="#{@font_family}" font-weight="#{font_weight}" font-size="#{font_size}" text-anchor="middle" fill="#{fill_color}" #{stroke_attrs}>#{xml_escape(ch)}</text>}

          new_acc =
            if style in ["outline", "outline_rainbow"] do
              outline_color =
                if style == "outline_rainbow" do
                  Enum.at(@rainbow_palette, rem(color_idx, length(@rainbow_palette)))
                else
                  text_outline_color
                end

              outer_stroke = fmt_float(bold_stroke_num + 2.0 * text_outline_width)

              outline_node =
                ~s{<text x="#{x_str}" y="#{y_str}" dy="0.35em" transform="rotate(#{rot_str} #{x_str} #{y_str})" font-family="#{@font_family}" font-weight="#{font_weight}" font-size="#{font_size}" text-anchor="middle" fill="none" stroke="#{outline_color}" stroke-width="#{outer_stroke}" stroke-linejoin="round" stroke-linecap="round">#{xml_escape(ch)}</text>}

              [front_node, outline_node | acc]
            else
              [front_node | acc]
            end

          {new_acc, next_dist, color_idx + 1}
        end
      end)

    nodes_rev |> Enum.reverse() |> Enum.join("\n  ")
  end

  defp char_advance_em(" "), do: 0.45

  defp char_advance_em(ch)
       when ch in ["I", "Î", "Ï", "Í", "i", "l", "1", ".", ",", "'", "’", "!", ":", ";", "|"],
       do: 0.38

  defp char_advance_em(ch) when ch in ["J", "L", "F", "T", "E", "P", "S", "-", "/"], do: 0.64
  defp char_advance_em(ch) when ch in ["M", "W", "Œ", "Æ", "@", "%"], do: 0.94

  defp char_advance_em(ch) do
    if ch == String.downcase(ch) and ch != String.upcase(ch), do: 0.62, else: 0.76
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
