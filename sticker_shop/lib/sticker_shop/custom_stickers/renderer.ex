defmodule StickerShop.CustomStickers.Renderer do
  @moduledoc """
  Renders custom sticker SVG documents to high-resolution 300 DPI PNG files (`2000×2000 px`)
  using `rsvg-convert` when available in the runtime environment, with automatic fallback
  to `libvips` (`Vix.Vips.Operation.svgload_buffer/2`).
  """

  require Logger

  alias StickerShop.Catalog.ImageOptimizer

  @default_size_px 2000

  @doc """
  Renders `svg_binary` into a PNG at `output_png_path` with target square dimension `size_px`.
  """
  def render_png(svg_binary, output_png_path, size_px \\ @default_size_px)
      when is_binary(svg_binary) and is_binary(output_png_path) and is_integer(size_px) do
    File.mkdir_p!(Path.dirname(output_png_path))

    result =
      case System.find_executable("rsvg-convert") do
        nil ->
          render_with_vips(svg_binary, output_png_path, size_px)

        rsvg_bin ->
          render_with_rsvg(rsvg_bin, svg_binary, output_png_path, size_px)
      end

    case result do
      {:ok, ^output_png_path} ->
        if ImageOptimizer.valid_file?(output_png_path) do
          {:ok, output_png_path}
        else
          {:error, :empty_rendered_png}
        end

      other ->
        other
    end
  end

  @doc """
  Ensures Fontconfig knows about the bundled fonts in `priv/static/fonts` so both
  in-process `libvips` (`Vix`) and external `rsvg-convert` can resolve `Jost* Black`.
  Returns the `FONTCONFIG_FILE` path when bundled fonts exist, or `nil`.
  """
  def ensure_fontconfig! do
    fonts_dir = Application.app_dir(:sticker_shop, "priv/static/fonts")

    if File.dir?(fonts_dir) do
      conf_path = Path.join(System.tmp_dir!(), "sticker_shop_fonts.conf")

      conf = """
      <?xml version="1.0"?>
      <!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
      <fontconfig>
        <include ignore_missing="yes">/etc/fonts/fonts.conf</include>
        <dir>#{xml_escape(fonts_dir)}</dir>
      </fontconfig>
      """

      File.write!(conf_path, conf)

      if System.get_env("FONTCONFIG_FILE") in [nil, ""] do
        System.put_env("FONTCONFIG_FILE", conf_path)
      end

      conf_path
    else
      nil
    end
  end

  defp render_with_rsvg(rsvg_bin, svg_binary, output_png_path, size_px) do
    tmp_svg =
      Path.join(
        System.tmp_dir!(),
        "custom_sticker_#{System.unique_integer([:positive])}.svg"
      )

    env_vars =
      case ensure_fontconfig!() do
        nil -> []
        conf_path -> [{"FONTCONFIG_FILE", conf_path}]
      end

    try do
      File.write!(tmp_svg, svg_binary)

      case System.cmd(
             rsvg_bin,
             [
               "-w",
               Integer.to_string(size_px),
               "-h",
               Integer.to_string(size_px),
               "-f",
               "png",
               "-o",
               output_png_path,
               tmp_svg
             ],
             env: env_vars,
             stderr_to_stdout: true
           ) do
        {_out, 0} ->
          {:ok, output_png_path}

        {err_out, code} ->
          Logger.warning(
            "[CustomStickers.Renderer] rsvg-convert exited #{code}: #{err_out}, trying libvips fallback"
          )

          render_with_vips(svg_binary, output_png_path, size_px)
      end
    after
      _ = File.rm(tmp_svg)
    end
  end

  defp xml_escape(str) do
    str
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
  end

  defp render_with_vips(svg_binary, output_png_path, size_px) do
    with {:ok, img} <- load_svg_buffer(svg_binary),
         {:ok, scaled} <- ensure_target_size(img, size_px),
         {:ok, _} <- Image.write(scaled, output_png_path, compression: 6, strip_metadata: true) do
      {:ok, output_png_path}
    else
      {:error, reason} ->
        Logger.warning("[CustomStickers.Renderer] libvips SVG render failed: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp load_svg_buffer(svg_binary) do
    case Vix.Vips.Operation.svgload_buffer(svg_binary, dpi: 72) do
      {:ok, {img, _flags}} -> {:ok, img}
      {:ok, img} -> {:ok, img}
      error -> error
    end
  end

  defp ensure_target_size(img, size_px) do
    {w, h, _bands} = Image.shape(img)

    if w == size_px and h == size_px do
      {:ok, img}
    else
      Image.thumbnail(img, size_px)
    end
  end
end
