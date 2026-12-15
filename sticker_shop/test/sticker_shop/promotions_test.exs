defmodule StickerShop.PromotionsTest do
  use StickerShop.DataCase, async: true

  alias StickerShop.Catalog
  alias StickerShop.Catalog.Sticker
  alias StickerShop.Promotions
  alias StickerShop.Promotions.Promotion

  describe "sticker tags and promotion rules" do
    test "normalizes and deduplicates tags on stickers" do
      assert Sticker.parse_tags(" Militant, #antifa ; MILITANT , ") == ["militant", "antifa"]

      {:ok, sticker} =
        Catalog.create_sticker(%{
          name: "Affiche Lutte",
          unit_price_cents: 100,
          image_path: "/images/stickers/phoenix.svg",
          width_mm: 60,
          height_mm: 60,
          tags: [" #Militant ", "Antifa", "militant"]
        })

      assert sticker.tags == ["militant", "antifa"]
      assert "antifa" in Catalog.list_all_tags()
      assert "militant" in Catalog.list_all_tags()
    end

    test "validates promotion code vs auto_apply, scope and sorted tiers" do
      assert {:error, cs_no_code} =
               Promotions.create_promotion(%{
                 name: "Code sans texte",
                 auto_apply: false,
                 scope_type: "all",
                 tiers: [%{"min_qty" => 1, "discount_percent" => 10}]
               })

      assert errors_on(cs_no_code).code != []

      {:ok, promo} =
        Promotions.create_promotion(%{
          name: "Dégressif Militant",
          auto_apply: true,
          scope_type: "tag",
          target_tag: "#Militant",
          tiers: [
            %{"min_qty" => "20", "discount_percent" => "50"},
            %{"min_qty" => "5", "discount_percent" => "20"},
            %{"min_qty" => "10", "discount_percent" => "35"}
          ]
        })

      assert promo.code == nil
      assert promo.target_tag == "militant"

      assert promo.tiers == [
               %{"min_qty" => 5, "discount_percent" => 20},
               %{"min_qty" => 10, "discount_percent" => 35},
               %{"min_qty" => 20, "discount_percent" => 50}
             ]
    end

    test "evaluate_cart/3 accumulates quantities by tag, computes best discount and upsell hints" do
      {:ok, mil1} =
        Catalog.create_sticker(%{
          name: "Poing Levé",
          unit_price_cents: 100,
          image_path: "/images/stickers/phoenix.svg",
          width_mm: 60,
          height_mm: 60,
          tags: ["militant"]
        })

      {:ok, mil2} =
        Catalog.create_sticker(%{
          name: "Pas un pas",
          unit_price_cents: 100,
          image_path: "/images/stickers/hex.svg",
          width_mm: 60,
          height_mm: 60,
          tags: ["militant"]
        })

      {:ok, deco} =
        Catalog.create_sticker(%{
          name: "Chat Chill",
          unit_price_cents: 200,
          image_path: "/images/stickers/elixir.svg",
          width_mm: 60,
          height_mm: 60,
          tags: ["deco"]
        })

      {:ok, auto_mil} =
        Promotions.create_promotion(%{
          name: "Tarif Militant",
          auto_apply: true,
          scope_type: "tag",
          target_tag: "militant",
          tiers: [
            %{"min_qty" => 5, "discount_percent" => 20},
            %{"min_qty" => 10, "discount_percent" => 35},
            %{"min_qty" => 20, "discount_percent" => 50}
          ]
        })

      {:ok, _code_promo} =
        Promotions.create_promotion(%{
          name: "Code Duo",
          code: "duo10",
          auto_apply: false,
          scope_type: "stickers",
          target_sticker_ids: [mil1.id, deco.id],
          tiers: [%{"min_qty" => 1, "discount_percent" => 10}]
        })

      lines = [
        %{sticker: mil1, quantity: 4, unit_price_cents: 100},
        %{sticker: mil2, quantity: 6, unit_price_cents: 100},
        %{sticker: deco, quantity: 1, unit_price_cents: 200}
      ]

      active = Promotions.list_active_promotions()

      # 4 + 6 = 10 militant stickers -> -35% on mil1 & mil2, plus 10% on deco via code DUO10.
      # Best discount wins on mil1 (35% beats 10%, no double stacking).
      eval = Promotions.evaluate_cart(lines, active, " duo10 ")

      assert eval.code_status == :valid
      assert eval.subtotal_cents == 1200
      # mil1: 400 * 35% = 140; mil2: 600 * 35% = 210; deco: 200 * 10% = 20 -> total discount 370
      assert eval.discount_cents == 370
      assert eval.total_cents == 830
      assert eval.promo_label =~ "DUO10"
      assert eval.promo_label =~ "Tarif Militant"

      # Next tier on Tarif Militant: 20+ (currently 10 -> missing 10 for -50%)
      assert [%{promo: %Promotion{id: id}, missing_qty: 10, next_discount_percent: 50}] =
               eval.upsell_hints

      assert id == auto_mil.id

      # Invalid code returns :invalid while keeping auto discount intact
      eval_bad = Promotions.evaluate_cart(lines, active, "INCONNU")
      assert eval_bad.code_status == :invalid
      assert eval_bad.discount_cents == 350
      assert eval_bad.total_cents == 850
    end

    test "scope_type 'all' promotions exclude art and merch items" do
      {:ok, lino} =
        Catalog.create_sticker(%{
          name: "Affiche Art",
          product_type: "art",
          unit_price_cents: 2000,
          image_path: "/images/insantifa.png"
        })

      {:ok, promo} =
        Promotions.create_promotion(%{
          name: "Promo Stickers Boutique",
          auto_apply: true,
          scope_type: "all",
          tiers: [%{"min_qty" => 1, "discount_percent" => 50}]
        })

      refute Promotion.applies_to_sticker?(promo, lino)

      eval =
        Promotions.evaluate_cart(
          [%{sticker: lino, quantity: 1, unit_price_cents: 2000}],
          [promo]
        )

      assert eval.discount_cents == 0
      assert eval.total_cents == 2000
    end
  end
end
