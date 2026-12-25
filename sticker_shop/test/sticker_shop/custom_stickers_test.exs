defmodule StickerShop.CustomStickersTest do
  use StickerShop.DataCase, async: true

  alias StickerShop.Catalog
  alias StickerShop.Catalog.ImageOptimizer
  alias StickerShop.CustomStickers
  alias StickerShop.CustomStickers.{CustomSticker, Renderer, SvgBuilder}
  alias StickerShop.Orders
  alias StickerShop.Printing.{PdfGenerator, SheetPacker}

  @valid_png_binary <<137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0,
                      0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 10, 73, 68, 84, 84, 120,
                      156, 99, 0, 1, 0, 0, 5, 0, 1, 13, 10, 45, 180, 0, 0, 0, 0, 73, 69, 78, 68,
                      174, 66, 96, 130>>

  defp valid_png_data_url do
    "data:image/png;base64," <> Base.encode64(@valid_png_binary)
  end

  describe "SvgBuilder" do
    test "builds round SVG with polar glyph placement (no textPath), quoted Futura font, bold stroke and XML escaping" do
      svg =
        SvgBuilder.build(
          %{
            top_text: "A&B <Lutte>",
            bottom_text: "En bas",
            inner_bg_color: "#ec4899",
            bg_removed: false,
            zoom: 1.5,
            offset_x: 12.5,
            offset_y: -8.0
          },
          valid_png_data_url()
        )

      assert svg =~ ~s(viewBox="0 0 1000 1000")
      assert svg =~ ~s(width="2000" height="2000")
      assert svg =~ ~s(<circle cx="500" cy="500" r="499" fill="#000000" />)
      assert svg =~ ~s(<clipPath id="inner-circle-clip">)

      # librsvg does not support <textPath>; curved glyphs must be placed via transform="rotate(...)"
      refute svg =~ "<textPath"
      assert svg =~ ~s(transform="rotate()
      assert svg =~ ~s('Jost* Black', 'Jost* Bold', 'Jost*')
      assert svg =~ ~s(font-weight="900")

      # Default text_style is white (no red outline option anymore); default boldness has no stroke bloat
      assert svg =~ ~s(fill="#ffffff" stroke="none")
      refute svg =~ ~s(stroke="#dc2626")

      # Custom inner_bg_color is always applied (even without bg_removed) and image uses meet without pre-slicing
      assert svg =~ ~s(<circle cx="500" cy="500" r="390" fill="#ec4899" />)
      assert svg =~ ~s(x="110.00")
      assert svg =~ ~s(y="110.00")
      assert svg =~ ~s(width="780.00")
      assert svg =~ ~s(height="780.00")
      assert svg =~ ~s(preserveAspectRatio="xMidYMid meet")
      refute svg =~ ~s(preserveAspectRatio="xMidYMid slice")
      # XML escaped user characters
      assert svg =~ ">&amp;<"
      assert svg =~ ">&lt;<"
      assert svg =~ ">&gt;<"
      refute svg =~ "<Lutte>"
    end

    test "renders 8-color rainbow per-glyph text and custom background when bg_removed is true" do
      svg =
        SvgBuilder.build(
          %{
            top_text: "ABC D",
            bottom_text: "",
            text_style: "rainbow",
            inner_bg_color: "#2563EB",
            bg_removed: true
          },
          valid_png_data_url()
        )

      assert svg =~ ~s(<circle cx="500" cy="500" r="390" fill="#2563eb" />)
      assert svg =~ ~s(preserveAspectRatio="xMidYMid meet")
      assert svg =~ ~s(fill="#fc3030" stroke="none")
      assert svg =~ ~s(fill="#fc741c" stroke="none")
      assert svg =~ ~s(fill="#fcdc58" stroke="none")
      # Space does not advance rainbow index, so D gets 4th color (#00bc60)
      assert svg =~ ~s(fill="#00bc60" stroke="none")
    end

    test "text_boldness controls font weight and same-color stroke" do
      base = %{top_text: "BICUS", bottom_text: ""}

      default_svg = SvgBuilder.build(base, valid_png_data_url())
      assert default_svg =~ ~s(font-weight="900")
      assert default_svg =~ ~s(fill="#ffffff" stroke="none")

      light_svg = SvgBuilder.build(Map.put(base, :text_boldness, 0), valid_png_data_url())
      assert light_svg =~ ~s(font-weight="700")
      assert light_svg =~ ~s(stroke="none")

      heavy_svg = SvgBuilder.build(Map.put(base, :text_boldness, 5), valid_png_data_url())
      assert heavy_svg =~ ~s(font-weight="900")
      assert heavy_svg =~ ~s(stroke="#ffffff" stroke-width="3.04")
    end

    test "CustomSticker validates text_boldness between 0 and 8" do
      attrs = %{
        public_token: "tok_12345678",
        source_image_path: "/a.png",
        rendered_image_path: "/b.png"
      }

      assert CustomSticker.changeset(%CustomSticker{}, Map.put(attrs, :text_boldness, 0)).valid?
      assert CustomSticker.changeset(%CustomSticker{}, Map.put(attrs, :text_boldness, 8)).valid?
      refute CustomSticker.changeset(%CustomSticker{}, Map.put(attrs, :text_boldness, -1)).valid?
      refute CustomSticker.changeset(%CustomSticker{}, Map.put(attrs, :text_boldness, 9)).valid?
    end

    test "CustomSticker schema allows white, rainbow, outline and outline_rainbow and validates outline width" do
      assert CustomSticker.text_styles() == ["white", "rainbow", "outline", "outline_rainbow"]

      cs_invalid =
        CustomSticker.changeset(%CustomSticker{}, %{
          public_token: "tok_12345678",
          source_image_path: "/a.png",
          rendered_image_path: "/b.png",
          text_style: "white_red_outline"
        })

      refute cs_invalid.valid?
      assert errors_on(cs_invalid).text_style != []

      cs_outline =
        CustomSticker.changeset(%CustomSticker{}, %{
          public_token: "tok_12345678",
          source_image_path: "/a.png",
          rendered_image_path: "/b.png",
          text_style: "outline",
          text_outline_color: "#3b82f6",
          text_outline_width: 10
        })

      assert cs_outline.valid?

      cs_bad_width =
        CustomSticker.changeset(%CustomSticker{}, %{
          public_token: "tok_12345678",
          source_image_path: "/a.png",
          rendered_image_path: "/b.png",
          text_style: "outline_rainbow",
          text_outline_width: 30
        })

      refute cs_bad_width.valid?
      assert errors_on(cs_bad_width).text_outline_width != []
    end

    test "SvgBuilder and Renderer render two-layer white text with solid or rainbow outline" do
      svg_solid =
        SvgBuilder.build(
          %{
            top_text: "BORDURE",
            bottom_text: "ROUGE",
            text_style: "outline",
            text_outline_color: "#ff0000",
            text_outline_width: 8
          },
          valid_png_data_url()
        )

      assert svg_solid =~ ~s(fill="none" stroke="#ff0000" stroke-width="16.00")
      assert svg_solid =~ ~s(fill="#ffffff" stroke="none")

      svg_rainbow =
        SvgBuilder.build(
          %{
            top_text: "MULTICOLORE",
            bottom_text: "",
            text_style: "outline_rainbow",
            text_outline_width: 8
          },
          valid_png_data_url()
        )

      assert svg_rainbow =~ ~s(fill="none" stroke="#fc3030" stroke-width="16.00")
      assert svg_rainbow =~ ~s(fill="none" stroke="#fc741c" stroke-width="16.00")

      out_outline =
        Path.join(
          System.tmp_dir!(),
          "custom_render_outline_#{System.unique_integer([:positive])}.png"
        )

      on_exit(fn -> File.rm(out_outline) end)

      assert {:ok, ^out_outline} = Renderer.render_png(svg_solid, out_outline, 1000)
      {:ok, img} = Image.open(out_outline)
      {:ok, top_crop} = Image.crop(img, 350, 15, 300, 90)
      {:ok, top_rgba} = Vix.Vips.Image.write_to_binary(top_crop)

      pixels = top_rgba |> :binary.bin_to_list() |> Enum.chunk_every(4)

      white_px =
        Enum.count(pixels, fn [r, g, b, a] -> a > 200 and r > 220 and g > 220 and b > 220 end)

      red_px =
        Enum.count(pixels, fn [r, g, b, a] -> a > 200 and r > 180 and g < 60 and b < 60 end)

      assert white_px > 300
      assert red_px > 200
    end

    test "builds SVG filter for B&W and hard drop shadow without blur" do
      svg =
        SvgBuilder.build(
          %{
            top_text: "BICUS",
            bg_removed: true,
            bw_filter: true,
            drop_shadow_enabled: true,
            drop_shadow_color: "#ff0000",
            drop_shadow_x: 19,
            drop_shadow_y: -12
          },
          valid_png_data_url()
        )

      assert svg =~ ~s(<filter id="subject-fx")
      assert svg =~ ~s(<feColorMatrix in="SourceGraphic" type="saturate" values="0")
      assert svg =~ ~s(<feFlood flood-color="#ff0000")
      assert svg =~ ~s(<feOffset in="silhouette" dx="19" dy="-12")
      assert svg =~ ~s{<g filter="url(#subject-fx)">}
    end

    test "preserves natural aspect ratio for portrait and landscape photos in cover mode without pre-slicing" do
      {:ok, portrait} = Image.new(100, 200, color: :red)
      {:ok, top_blue} = Image.new(100, 50, color: :blue)
      {:ok, two_tone} = Image.compose(portrait, top_blue, x: 0, y: 0)
      {:ok, two_tone_png} = Image.write(two_tone, :memory, suffix: ".png")
      two_tone_uri = "data:image/png;base64," <> Base.encode64(two_tone_png)

      svg_portrait =
        SvgBuilder.build(
          %{fit_mode: "cover", bg_removed: false, offset_y: 390.0},
          two_tone_uri
        )

      assert svg_portrait =~ ~s(x="110.00")
      assert svg_portrait =~ ~s(y="-280.00")
      assert svg_portrait =~ ~s(width="780.00")
      assert svg_portrait =~ ~s(height="1560.00")
      assert svg_portrait =~ ~s(preserveAspectRatio="xMidYMid meet")
      refute svg_portrait =~ ~s(preserveAspectRatio="xMidYMid slice")

      out_png =
        Path.join(
          System.tmp_dir!(),
          "custom_portrait_pan_#{System.unique_integer([:positive])}.png"
        )

      on_exit(fn -> File.rm(out_png) end)

      assert {:ok, ^out_png} = Renderer.render_png(svg_portrait, out_png, 1000)
      {:ok, rendered} = Image.open(out_png)

      # Top interior of circle (around y=150..250, x=450..550) should show the panned top blue band!
      {:ok, top_crop} = Image.crop(rendered, 450, 150, 100, 100)
      {:ok, top_rgba} = Vix.Vips.Image.write_to_binary(top_crop)
      pixels = top_rgba |> :binary.bin_to_list() |> Enum.chunk_every(4)
      blue_px = Enum.count(pixels, fn [r, _g, b, a] -> a > 200 and b > 180 and r < 60 end)
      assert blue_px > 5000

      svg_landscape =
        SvgBuilder.build(
          %{fit_mode: "cover", bg_removed: false},
          valid_png_data_url(),
          image_dimensions: {200, 100}
        )

      assert svg_landscape =~ ~s(x="-280.00")
      assert svg_landscape =~ ~s(y="110.00")
      assert svg_landscape =~ ~s(width="1560.00")
      assert svg_landscape =~ ~s(height="780.00")
    end

    test "inscribes rectangular photo inside circle in contain mode without bg_removed and applies inner_bg_color" do
      svg =
        SvgBuilder.build(
          %{fit_mode: "contain", bg_removed: false, inner_bg_color: "#2563eb"},
          valid_png_data_url(),
          image_dimensions: {400, 300}
        )

      # 400x300 -> hypot=500 -> scale=770/500=1.54 -> box=616.00 x 462.00
      assert svg =~ ~s(<circle cx="500" cy="500" r="390" fill="#2563eb" />)
      assert svg =~ ~s(x="192.00")
      assert svg =~ ~s(y="269.00")
      assert svg =~ ~s(width="616.00")
      assert svg =~ ~s(height="462.00")
      assert svg =~ ~s(preserveAspectRatio="xMidYMid meet")
    end

    test "CustomSticker changeset keeps inner_bg_color when bg_removed is false and allows offsets up to +-1200" do
      cs =
        CustomSticker.changeset(%CustomSticker{}, %{
          public_token: "tok_contain_1234",
          source_image_path: "/a.png",
          rendered_image_path: "/b.png",
          bg_removed: false,
          inner_bg_color: "#2563eb",
          offset_x: -1150.0,
          offset_y: 1150.0
        })

      assert cs.valid?
      assert Ecto.Changeset.get_field(cs, :inner_bg_color) == "#2563eb"
    end

    test "CustomSticker and SvgBuilder keep drop shadow enabled when bg_removed is false" do
      cs =
        CustomSticker.changeset(%CustomSticker{}, %{
          public_token: "tok_drop_no_bg",
          source_image_path: "/a.png",
          rendered_image_path: "/b.png",
          bg_removed: false,
          drop_shadow_enabled: true,
          drop_shadow_color: "#ff0000"
        })

      assert cs.valid?
      assert Ecto.Changeset.get_field(cs, :bg_removed) == false
      assert Ecto.Changeset.get_field(cs, :drop_shadow_enabled) == true

      svg =
        SvgBuilder.build(
          %{
            top_text: "TRANSPARENT",
            bg_removed: false,
            drop_shadow_enabled: true,
            drop_shadow_color: "#ff0000",
            drop_shadow_x: 16,
            drop_shadow_y: -10
          },
          valid_png_data_url()
        )

      assert svg =~ ~s(<filter id="subject-fx")
      assert svg =~ ~s(<feFlood flood-color="#ff0000")
      assert svg =~ ~s(in="shadowColor" in2="SourceAlpha" operator="in")
      assert svg =~ ~s(<feOffset in="silhouette" dx="16" dy="-10")
      assert svg =~ ~s{<g filter="url(#subject-fx)">}
    end
  end

  describe "download_filename/1" do
    test "slugifies accented sticker names and falls back safely" do
      assert CustomStickers.download_filename("Perso · ÉÉÉ Spécial ! 2026") ==
               "perso-eee-special-2026.png"

      assert CustomStickers.download_filename("") == "sticker-perso.png"
      assert CustomStickers.download_filename("!!!") == "sticker-perso.png"
      assert CustomStickers.download_filename(nil) == "sticker-perso.png"
    end
  end

  describe "decode_image_data_url/1" do
    test "accepts PNG, JPEG and WebP binaries" do
      assert {:ok, "image/png", ".png", _bin} =
               CustomStickers.decode_image_data_url(valid_png_data_url())

      jpeg_bytes = <<255, 216, 255, 224, 0, 16, "JFIF", 0, 1, 1, 0, 0, 1, 0, 1, 0, 0, 255, 217>>

      assert {:ok, "image/jpeg", ".jpg", ^jpeg_bytes} =
               CustomStickers.decode_image_data_url(
                 "data:image/jpeg;base64," <> Base.encode64(jpeg_bytes)
               )

      webp_bytes = <<"RIFF", 12::little-32, "WEBP", "VP8 ", 0::little-32>>

      assert {:ok, "image/webp", ".webp", ^webp_bytes} =
               CustomStickers.decode_image_data_url(
                 "data:image/webp;base64," <> Base.encode64(webp_bytes)
               )
    end
  end

  describe "Renderer & CustomStickers lifecycle" do
    test "renders valid high-resolution PNG and generates printable PDF order while hiding custom sticker from public/admin catalogs" do
      {:ok, %{custom_sticker: custom, sticker: sticker}} =
        CustomStickers.create_custom_sticker(%{
          "top_text" => "ANTI FASCISTE",
          "bottom_text" => "FAIT MAIN",
          "text_style" => "white",
          "inner_bg_color" => "#dc2626",
          "bg_removed" => true,
          "font_size" => 76,
          "zoom" => 1.25,
          "offset_x" => 10.0,
          "offset_y" => -5.0,
          "image_data_url" => valid_png_data_url()
        })

      on_exit(fn ->
        ImageOptimizer.remove_uploaded_sticker(custom.source_image_path)
        ImageOptimizer.remove_uploaded_sticker(custom.rendered_image_path)
      end)

      assert sticker.custom == true
      assert sticker.active == false
      assert sticker.unit_price_cents == 20
      assert sticker.name == "Perso · ANTI FASCISTE · FAIT MAIN"

      assert %CustomSticker{} = custom
      assert String.length(custom.public_token) >= 16
      assert {:ok, disk_png} = ImageOptimizer.resolve_disk_path(sticker.image_path)
      assert <<137, 80, 78, 71, 13, 10, 26, 10, _::binary>> = File.read!(disk_png)

      {:ok, img} = Image.open(disk_png)
      {w, h, _bands} = Image.shape(img)
      assert w == 2000 and h == 2000

      # Custom stickers never leak into public shop or admin catalog
      refute Enum.any?(Catalog.list_stickers(), &(&1.id == sticker.id))
      refute Enum.any?(Catalog.list_active_stickers(), &(&1.id == sticker.id))

      # Visitor can restore their creations using session tokens
      assert [restored] = CustomStickers.list_by_tokens([custom.public_token])
      assert restored.id == custom.id
      assert restored.sticker.id == sticker.id

      # Orders, SheetPacker, and PdfGenerator work end-to-end with the custom sticker
      {:ok, order} =
        Orders.create_order(
          %{customer_name: "Camille", customer_email: "camille@example.com"},
          [
            %{sticker_id: sticker.id, quantity: 2, format: "standard_6x6"},
            %{sticker_id: sticker.id, quantity: 1, format: "small_4x4"}
          ]
        )

      # 2 * 20c + 1 * 15c = 55c
      assert order.total_cents == 55

      packed = SheetPacker.pack_orders([order])
      assert packed.total_items == 3
      assert {:ok, pdf_binary} = PdfGenerator.generate(packed, [order])
      assert String.starts_with?(pdf_binary, "%PDF-1.4")
    end

    test "rejects invalid data URLs and returns helpful error" do
      assert {:error, _msg} =
               CustomStickers.create_custom_sticker(%{
                 "top_text" => "Test",
                 "image_data_url" => "not-a-valid-uri"
               })
    end

    test "Renderer.render_png actually draws curved top and bottom text pixels inside the black ring" do
      out_white =
        Path.join(
          System.tmp_dir!(),
          "custom_render_white_#{System.unique_integer([:positive])}.png"
        )

      out_rainbow =
        Path.join(
          System.tmp_dir!(),
          "custom_render_rainbow_#{System.unique_integer([:positive])}.png"
        )

      on_exit(fn ->
        File.rm(out_white)
        File.rm(out_rainbow)
      end)

      svg_white =
        SvgBuilder.build(
          %{top_text: "ANTIFASCISTE", bottom_text: "BICUS 2032", text_style: "white"},
          valid_png_data_url()
        )

      assert {:ok, ^out_white} = Renderer.render_png(svg_white, out_white, 1000)
      {:ok, img_w} = Image.open(out_white)

      # Top ring arc (center of 1000x1000 ring around y=55)
      {:ok, top_crop} = Image.crop(img_w, 350, 15, 300, 90)
      {:ok, top_rgba} = Vix.Vips.Image.write_to_binary(top_crop)

      top_white_pixels =
        top_rgba
        |> :binary.bin_to_list()
        |> Enum.chunk_every(4)
        |> Enum.count(fn [r, g, b, a] -> a > 200 and r > 220 and g > 220 and b > 220 end)

      # Bottom ring arc (center around y=945)
      {:ok, bottom_crop} = Image.crop(img_w, 350, 895, 300, 90)
      {:ok, bottom_rgba} = Vix.Vips.Image.write_to_binary(bottom_crop)

      bottom_white_pixels =
        bottom_rgba
        |> :binary.bin_to_list()
        |> Enum.chunk_every(4)
        |> Enum.count(fn [r, g, b, a] -> a > 200 and r > 220 and g > 220 and b > 220 end)

      assert top_white_pixels > 400
      assert bottom_white_pixels > 400

      # Also verify rainbow rendered text pixels in top ring
      svg_rainbow =
        SvgBuilder.build(
          %{top_text: "ANTIFASCISTE", bottom_text: "LIBERTE", text_style: "rainbow"},
          valid_png_data_url()
        )

      assert {:ok, ^out_rainbow} = Renderer.render_png(svg_rainbow, out_rainbow, 1000)
      {:ok, img_r} = Image.open(out_rainbow)
      {:ok, rainbow_top_crop} = Image.crop(img_r, 350, 15, 300, 90)
      {:ok, rainbow_top_rgba} = Vix.Vips.Image.write_to_binary(rainbow_top_crop)

      colored_pixels =
        rainbow_top_rgba
        |> :binary.bin_to_list()
        |> Enum.chunk_every(4)
        |> Enum.count(fn [r, g, b, a] ->
          a > 200 and Enum.max([r, g, b]) - Enum.min([r, g, b]) > 80
        end)

      assert colored_pixels > 400
    end

    test "renders B&W filter + red hard drop shadow on cutout PNG with visible red silhouette pixels" do
      # Create a 200x200 transparent PNG with a central green square subject
      {:ok, bg} = Image.new(200, 200, bands: 4, color: [0, 0, 0, 0])
      {:ok, rect} = Image.new(80, 80, bands: 4, color: [20, 180, 90, 255])
      {:ok, subject} = Image.compose(bg, rect, x: 60, y: 60)
      {:ok, png_bin} = Image.write(subject, :memory, suffix: ".png")
      cutout_uri = "data:image/png;base64," <> Base.encode64(png_bin)

      {:ok, %{custom_sticker: custom, sticker: sticker}} =
        CustomStickers.create_custom_sticker(%{
          "top_text" => "DROP TEST",
          "bg_removed" => true,
          "inner_bg_color" => "#ffffff",
          "bw_filter" => true,
          "drop_shadow_enabled" => true,
          "drop_shadow_color" => "#ff0000",
          "drop_shadow_x" => 24,
          "drop_shadow_y" => -18,
          "image_data_url" => cutout_uri
        })

      on_exit(fn ->
        ImageOptimizer.remove_uploaded_sticker(custom.source_image_path)
        ImageOptimizer.remove_uploaded_sticker(custom.rendered_image_path)
      end)

      assert custom.bw_filter == true
      assert custom.drop_shadow_enabled == true
      assert custom.drop_shadow_color == "#ff0000"

      assert {:ok, disk_png} = ImageOptimizer.resolve_disk_path(sticker.image_path)
      {:ok, rendered} = Image.open(disk_png)
      {rw, rh, _} = Image.shape(rendered)
      assert rw == 2000 and rh == 2000

      # Check rendered center area directly via Vix raw RGBA bytes for red shadow + grayscale subject
      {:ok, crop} = Image.crop(rendered, 600, 600, 800, 800)
      {:ok, rgba_bin} = Vix.Vips.Image.write_to_binary(crop)

      {has_red_shadow, has_bw_subject} =
        rgba_bin
        |> :binary.bin_to_list()
        |> Enum.chunk_every(4)
        |> Enum.take_every(17)
        |> Enum.reduce({false, false}, fn [r, g, b, a], {red?, bw?} ->
          is_red = a > 200 and r > 200 and g < 40 and b < 40
          # Subject was originally green [20, 180, 90]; B&W filter makes r == g == b in midtones
          is_bw = a > 200 and r > 40 and r < 220 and abs(r - g) <= 8 and abs(g - b) <= 8
          {red? or is_red, bw? or is_bw}
        end)

      assert has_red_shadow
      assert has_bw_subject
    end

    test "renders drop shadow on pre-cutout transparent PNG without bg_removed" do
      {:ok, bg} = Image.new(200, 200, bands: 4, color: [0, 0, 0, 0])
      {:ok, rect} = Image.new(80, 80, bands: 4, color: [20, 100, 220, 255])
      {:ok, subject} = Image.compose(bg, rect, x: 60, y: 60)
      {:ok, png_bin} = Image.write(subject, :memory, suffix: ".png")
      cutout_uri = "data:image/png;base64," <> Base.encode64(png_bin)

      {:ok, %{custom_sticker: custom, sticker: sticker}} =
        CustomStickers.create_custom_sticker(%{
          "top_text" => "PRE CUTOUT",
          "bg_removed" => false,
          "drop_shadow_enabled" => true,
          "drop_shadow_color" => "#ff0000",
          "drop_shadow_x" => 24,
          "drop_shadow_y" => -18,
          "image_data_url" => cutout_uri
        })

      on_exit(fn ->
        ImageOptimizer.remove_uploaded_sticker(custom.source_image_path)
        ImageOptimizer.remove_uploaded_sticker(custom.rendered_image_path)
      end)

      assert custom.bg_removed == false
      assert custom.drop_shadow_enabled == true

      assert {:ok, disk_png} = ImageOptimizer.resolve_disk_path(sticker.image_path)
      {:ok, rendered} = Image.open(disk_png)
      {:ok, crop} = Image.crop(rendered, 600, 600, 800, 800)
      {:ok, rgba_bin} = Vix.Vips.Image.write_to_binary(crop)

      has_red_shadow =
        rgba_bin
        |> :binary.bin_to_list()
        |> Enum.chunk_every(4)
        |> Enum.take_every(17)
        |> Enum.any?(fn [r, g, b, a] -> a > 200 and r > 200 and g < 40 and b < 40 end)

      assert has_red_shadow
    end

    test "sharing & admin publication lifecycle promotes custom sticker into catalog category" do
      {:ok, _bicus} =
        Catalog.create_category(%{name: "Collectif", password: "secret"})

      {:ok, %{custom_sticker: custom, sticker: sticker}} =
        CustomStickers.create_custom_sticker(%{
          "top_text" => "COLLECTIF",
          "bottom_text" => "2026",
          "image_data_url" => valid_png_data_url()
        })

      on_exit(fn ->
        ImageOptimizer.remove_uploaded_sticker(custom.source_image_path)
        ImageOptimizer.remove_uploaded_sticker(custom.rendered_image_path)
      end)

      assert loaded = CustomStickers.get_by_token(custom.public_token)
      assert loaded.sticker.id == sticker.id

      assert {:ok, pending} = CustomStickers.request_publication(custom.public_token, "collectif")
      assert pending.publish_status == "pending"
      assert pending.requested_category == "collectif"

      assert Enum.any?(CustomStickers.list_pending_publications(), &(&1.id == custom.id))

      assert {:ok, approved} =
               CustomStickers.approve_publication(custom.id, %{
                 "name" => "Collectif Officiel",
                 "category" => "collectif"
               })

      assert approved.publish_status == "approved"
      assert approved.sticker.custom == false
      assert approved.sticker.active == true
      assert approved.sticker.name == "Collectif Officiel"
      assert approved.sticker.category == "collectif"
      assert Enum.any?(Catalog.list_stickers(), &(&1.id == sticker.id))
      refute Enum.any?(CustomStickers.list_pending_publications(), &(&1.id == custom.id))

      # Also test reject_publication on a second custom sticker
      {:ok, %{custom_sticker: custom2}} =
        CustomStickers.create_custom_sticker(%{
          "top_text" => "PRIVÉ",
          "image_data_url" => valid_png_data_url()
        })

      on_exit(fn ->
        ImageOptimizer.remove_uploaded_sticker(custom2.source_image_path)
        ImageOptimizer.remove_uploaded_sticker(custom2.rendered_image_path)
      end)

      assert {:ok, _} = CustomStickers.request_publication(custom2.public_token, "general")
      assert {:ok, rejected} = CustomStickers.reject_publication(custom2.id)
      assert rejected.publish_status == "rejected"
    end

    test "7-day retention expires and purges old unordered or already-printed custom stickers while protecting unprinted orders, pending and approved ones" do
      alias StickerShop.Repo

      assert CustomStickers.retention_days() == 7

      # 1. Fresh custom sticker (0 days old) -> 7 days remaining, kept on purge
      {:ok, %{custom_sticker: fresh, sticker: fresh_sticker}} =
        CustomStickers.create_custom_sticker(%{
          "top_text" => "FRESH",
          "image_data_url" => valid_png_data_url()
        })

      assert CustomStickers.days_remaining(fresh) == 7

      # 2. Old unordered private custom sticker (8 days old) -> purged completely
      {:ok, %{custom_sticker: old_unordered, sticker: old_unordered_sticker}} =
        CustomStickers.create_custom_sticker(%{
          "top_text" => "OLD UNORDERED",
          "image_data_url" => valid_png_data_url()
        })

      # 3. Old custom sticker in an UNPRINTED (:pending) order -> preserved!
      {:ok, %{custom_sticker: old_unprinted, sticker: old_unprinted_sticker}} =
        CustomStickers.create_custom_sticker(%{
          "top_text" => "OLD UNPRINTED",
          "image_data_url" => valid_png_data_url()
        })

      {:ok, _pending_order} =
        Orders.create_order(
          %{customer_name: "En attente", customer_email: "pending@example.com"},
          [%{sticker_id: old_unprinted_sticker.id, quantity: 1}]
        )

      # 4. Old custom sticker in a PRINTED (:printed) order -> files + custom_sticker purged, sticker & order_item kept!
      {:ok, %{custom_sticker: old_printed, sticker: old_printed_sticker}} =
        CustomStickers.create_custom_sticker(%{
          "top_text" => "OLD PRINTED",
          "image_data_url" => valid_png_data_url()
        })

      {:ok, printed_order} =
        Orders.create_order(
          %{customer_name: "Déjà imprimé", customer_email: "printed@example.com"},
          [%{sticker_id: old_printed_sticker.id, quantity: 1}]
        )

      Orders.mark_orders_as_printed([printed_order.id])

      # 5. Old custom sticker pending admin approval -> preserved!
      {:ok, %{custom_sticker: old_pending}} =
        CustomStickers.create_custom_sticker(%{
          "top_text" => "OLD PENDING",
          "image_data_url" => valid_png_data_url()
        })

      {:ok, _} = CustomStickers.request_publication(old_pending.public_token, "general")

      on_exit(fn ->
        for cs <- [fresh, old_unordered, old_unprinted, old_printed, old_pending] do
          ImageOptimizer.remove_uploaded_sticker(cs.source_image_path)
          ImageOptimizer.remove_uploaded_sticker(cs.rendered_image_path)
        end
      end)

      eight_days_ago = DateTime.utc_now() |> DateTime.add(-8, :day) |> DateTime.truncate(:second)

      for id <- [old_unordered.id, old_unprinted.id, old_printed.id, old_pending.id] do
        Repo.update_all(
          from(c in CustomSticker, where: c.id == ^id),
          set: [inserted_at: eight_days_ago]
        )
      end

      old_unordered = Repo.get!(CustomSticker, old_unordered.id)
      assert CustomStickers.days_remaining(old_unordered) == 0
      assert CustomStickers.get_token_status(old_unordered.public_token) == :expired
      assert is_nil(CustomStickers.get_by_token(old_unordered.public_token))

      refute Enum.any?(
               CustomStickers.list_by_tokens([old_unordered.public_token, fresh.public_token]),
               &(&1.id == old_unordered.id)
             )

      {:ok, old_unordered_disk} =
        ImageOptimizer.resolve_disk_path(old_unordered.rendered_image_path)

      {:ok, old_printed_disk} = ImageOptimizer.resolve_disk_path(old_printed.rendered_image_path)

      {:ok, old_unprinted_disk} =
        ImageOptimizer.resolve_disk_path(old_unprinted.rendered_image_path)

      assert File.exists?(old_unordered_disk)
      assert File.exists?(old_printed_disk)
      assert File.exists?(old_unprinted_disk)

      assert {:ok, %{deleted_stickers: 1, expired_ordered: 1}} = CustomStickers.purge_expired()

      # Unordered old -> completely removed
      refute File.exists?(old_unordered_disk)
      assert is_nil(Repo.get(CustomSticker, old_unordered.id))
      assert is_nil(Catalog.get_sticker(old_unordered_sticker.id))

      # Printed old -> files + custom_sticker + sticker removed, order_item keeps snapshot with sticker_id: nil
      refute File.exists?(old_printed_disk)
      assert is_nil(Repo.get(CustomSticker, old_printed.id))
      assert is_nil(Catalog.get_sticker(old_printed_sticker.id))
      reloaded_printed = Orders.get_order!(printed_order.id)
      assert [printed_oi] = reloaded_printed.order_items
      assert printed_oi.sticker_id == nil
      assert printed_oi.sticker_name == old_printed_sticker.name
      assert Orders.OrderItem.deleted_product?(printed_oi)

      # Fresh, unprinted order, and pending admin approval -> all preserved!
      assert File.exists?(old_unprinted_disk)
      assert Repo.get(CustomSticker, fresh.id) != nil
      assert Catalog.get_sticker(fresh_sticker.id) != nil
      assert Repo.get(CustomSticker, old_unprinted.id) != nil
      assert Repo.get(CustomSticker, old_pending.id) != nil
    end

    test "converts WebP data URL to PNG before SVG rendering so subject pixels are always rendered and persists fit_mode" do
      {:ok, rect} = Image.new(200, 200, bands: 4, color: [30, 140, 240, 255])
      {:ok, webp_bin} = Image.write(rect, :memory, suffix: ".webp", quality: 90)
      webp_uri = "data:image/webp;base64," <> Base.encode64(webp_bin)

      {:ok, %{custom_sticker: custom, sticker: sticker}} =
        CustomStickers.create_custom_sticker(%{
          "top_text" => "WEBP OK",
          "bg_removed" => true,
          "fit_mode" => "contain",
          "image_data_url" => webp_uri
        })

      on_exit(fn ->
        ImageOptimizer.remove_uploaded_sticker(custom.source_image_path)
        ImageOptimizer.remove_uploaded_sticker(custom.rendered_image_path)
      end)

      assert custom.fit_mode == "contain"
      assert {:ok, disk_png} = ImageOptimizer.resolve_disk_path(sticker.image_path)
      {:ok, rendered} = Image.open(disk_png)
      {:ok, center_crop} = Image.crop(rendered, 950, 950, 100, 100)
      {:ok, rgba} = Vix.Vips.Image.write_to_binary(center_crop)

      blue_px =
        rgba
        |> :binary.bin_to_list()
        |> Enum.chunk_every(4)
        |> Enum.count(fn [r, _g, b, a] -> a > 200 and b > 180 and r < 90 end)

      assert blue_px > 5000
    end
  end
end
