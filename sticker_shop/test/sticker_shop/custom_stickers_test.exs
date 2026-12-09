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
    test "builds round SVG with clipPath, curved top/bottom arcs, dual red/white outline and XML escaping" do
      svg =
        SvgBuilder.build(
          %{
            top_text: "A&B <Lutte>",
            bottom_text: "En bas",
            text_style: "white_red_outline",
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
      assert svg =~ "StickerFuturaBlack"
      assert svg =~ ~s(letter-spacing="25.08")
      assert svg =~ "0 1,1"
      assert svg =~ "0 1,0"
      # Not bg_removed -> inner circle stays #ffffff and image fills edge-to-edge (slice)
      assert svg =~ ~s(<circle cx="500" cy="500" r="390" fill="#ffffff" />)
      assert svg =~ ~s(preserveAspectRatio="xMidYMid slice")
      # XML escaped user text + dual red stroke / white fill layers
      assert svg =~ "A&amp;B &lt;Lutte&gt;"
      assert svg =~ ~s(stroke="#dc2626")
      assert svg =~ ~s(fill="#ffffff")
      refute svg =~ "<Lutte>"
    end

    test "renders 8-color rainbow letter-by-letter tspans and custom background when bg_removed is true" do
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
      assert svg =~ ~s(<tspan fill="#fc3030">A</tspan>)
      assert svg =~ ~s(<tspan fill="#fc741c">B</tspan>)
      assert svg =~ ~s(<tspan fill="#fcdc58">C</tspan>)
      # Space doesn't advance rainbow index, so D gets 4th color (#00bc60)
      assert svg =~ "<tspan> </tspan>"
      assert svg =~ ~s(<tspan fill="#00bc60">D</tspan>)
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
          "text_style" => "white_red_outline",
          "inner_bg_color" => "#dc2626",
          "bg_removed" => true,
          "font_size" => 74,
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

    test "Renderer.render_png renders PNG directly at requested size" do
      out_path =
        Path.join(
          System.tmp_dir!(),
          "custom_render_test_#{System.unique_integer([:positive])}.png"
        )

      on_exit(fn -> File.rm(out_path) end)

      svg = SvgBuilder.build(%{top_text: "TEST", text_style: "rainbow"}, valid_png_data_url())
      assert {:ok, ^out_path} = Renderer.render_png(svg, out_path, 600)
      assert <<137, 80, 78, 71, 13, 10, 26, 10, _::binary>> = File.read!(out_path)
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
  end
end
