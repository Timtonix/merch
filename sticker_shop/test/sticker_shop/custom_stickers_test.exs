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
      assert svg =~ ~s(<clipPath id="inner-circle-clip">)
      assert svg =~ "0 1,1"
      assert svg =~ "0 1,0"
      # Not bg_removed -> inner circle stays #ffffff and image fills edge-to-edge (slice)
      assert svg =~ ~s(<circle cx="500" cy="500" r="356" fill="#ffffff" />)
      assert svg =~ ~s(preserveAspectRatio="xMidYMid slice")
      # XML escaped user text + dual red stroke / white fill layers
      assert svg =~ "A&amp;B &lt;Lutte&gt;"
      assert svg =~ ~s(stroke="#dc2626")
      assert svg =~ ~s(fill="#ffffff")
      refute svg =~ "<Lutte>"
    end

    test "renders rainbow letter-by-letter tspans and custom background when bg_removed is true" do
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

      assert svg =~ ~s(<circle cx="500" cy="500" r="356" fill="#2563eb" />)
      assert svg =~ ~s(preserveAspectRatio="xMidYMid meet")
      assert svg =~ ~s(<tspan fill="#ef4444">A</tspan>)
      assert svg =~ ~s(<tspan fill="#f97316">B</tspan>)
      assert svg =~ ~s(<tspan fill="#facc15">C</tspan>)
      # Space doesn't advance rainbow index, so D gets 4th color (#22c55e)
      assert svg =~ "<tspan> </tspan>"
      assert svg =~ ~s(<tspan fill="#22c55e">D</tspan>)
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
      assert w >= 1200 and h >= 1200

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
  end
end
