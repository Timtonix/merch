defmodule StickerShop.OrdersTest do
  use StickerShop.DataCase, async: true

  import Swoosh.TestAssertions

  alias StickerShop.Catalog
  alias StickerShop.Orders
  alias StickerShop.Orders.Order
  alias StickerShop.Promotions

  describe "orders" do
    setup do
      {:ok, sticker} =
        Catalog.create_sticker(%{
          name: "Phoenix",
          unit_price_cents: 200,
          image_path: "priv/stickers/phoenix.png",
          width_mm: 60,
          height_mm: 60
        })

      {:ok, inactive} =
        Catalog.create_sticker(%{
          name: "Retired",
          unit_price_cents: 100,
          image_path: "priv/stickers/retired.png",
          width_mm: 60,
          height_mm: 60,
          active: false
        })

      %{sticker: sticker, inactive: inactive}
    end

    test "create_order/2 snapshots prices and computes the total", %{sticker: sticker} do
      attrs = %{customer_name: "Tim", customer_email: "tim@example.com"}
      items = [%{sticker_id: sticker.id, quantity: 3}]

      assert {:ok, %Order{} = order} = Orders.create_order(attrs, items)
      assert order.status == :pending
      assert order.total_cents == 600
      assert [item] = order.order_items
      assert item.quantity == 3
      assert item.unit_price_cents == 200
      assert item.format == "standard_6x6"
      assert item.width_mm == 60
      assert item.height_mm == 60
      assert item.sticker.id == sticker.id
    end

    test "create_order/2 computes prices and dimensions for custom formats", %{sticker: sticker} do
      attrs = %{customer_name: "Tim", customer_email: "tim@example.com"}

      items = [
        %{sticker_id: sticker.id, quantity: 3, format: "small_4x4"},
        %{sticker_id: sticker.id, quantity: 1, format: "poster_a4"},
        %{sticker_id: sticker.id, quantity: 2, format: "medium_10x10"}
      ]

      assert {:ok, %Order{} = order} = Orders.create_order(attrs, items)

      # small_4x4 = 150c * 3 = 450c, poster_a4 = 250c, medium_10x10 for 200c base = 500c * 2 = 1000c. Total = 1700c
      assert order.total_cents == 1700
      assert length(order.order_items) == 3

      small = Enum.find(order.order_items, &(&1.format == "small_4x4"))
      assert small.quantity == 3
      assert small.unit_price_cents == 150
      assert small.width_mm == 40
      assert small.height_mm == 40

      poster = Enum.find(order.order_items, &(&1.format == "poster_a4"))
      assert poster.quantity == 1
      assert poster.unit_price_cents == 250
      assert poster.width_mm == 190
      assert poster.height_mm == 270

      medium = Enum.find(order.order_items, &(&1.format == "medium_10x10"))
      assert medium.quantity == 2
      assert medium.unit_price_cents == 500
      assert medium.width_mm == 100
      assert medium.height_mm == 100
    end

    test "create_order/2 supports proportional custom size formats (custom_<mm>mm)" do
      {:ok, sticker_20c} =
        Catalog.create_sticker(%{
          name: "Rond Base 20c",
          unit_price_cents: 20,
          image_path: "priv/stickers/base20.png",
          width_mm: 60,
          height_mm: 60
        })

      {:ok, %Order{} = order} =
        Orders.create_order(
          %{customer_name: "Sam", customer_email: "sam@example.com"},
          [
            %{sticker_id: sticker_20c.id, quantity: 2, format: "custom_80mm"},
            %{sticker_id: sticker_20c.id, quantity: 1, format: "custom_30mm"}
          ]
        )

      # custom_80mm = 30c * 2 = 60c; custom_30mm = 15c minimum * 1 = 15c -> Total = 75c
      assert order.total_cents == 75

      item_80 = Enum.find(order.order_items, &(&1.format == "custom_80mm"))
      assert item_80.width_mm == 80
      assert item_80.height_mm == 80
      assert item_80.unit_price_cents == 30

      item_30 = Enum.find(order.order_items, &(&1.format == "custom_30mm"))
      assert item_30.width_mm == 30
      assert item_30.height_mm == 30
      assert item_30.unit_price_cents == 15
    end

    test "create_order/2 ignores client-supplied prices", %{sticker: sticker} do
      attrs = %{customer_name: "Tim", customer_email: "tim@example.com"}
      items = [%{sticker_id: sticker.id, quantity: 2, unit_price_cents: 1}]

      assert {:ok, order} = Orders.create_order(attrs, items)
      assert order.total_cents == 400
      assert hd(order.order_items).unit_price_cents == 200
    end

    test "create_order/2 rejects an empty cart" do
      attrs = %{customer_name: "Tim", customer_email: "tim@example.com"}
      assert {:error, :empty_cart} = Orders.create_order(attrs, [])
    end

    test "create_order/2 rejects inactive stickers", %{inactive: inactive} do
      attrs = %{customer_name: "Tim", customer_email: "tim@example.com"}
      items = [%{sticker_id: inactive.id, quantity: 1}]

      assert {:error, :sticker_unavailable} = Orders.create_order(attrs, items)
    end

    test "create_order/2 rejects invalid customer data", %{sticker: sticker} do
      attrs = %{customer_name: "Tim", customer_email: "not-an-email"}
      items = [%{sticker_id: sticker.id, quantity: 1}]

      assert {:error, changeset} = Orders.create_order(attrs, items)
      assert "must be a valid email" in errors_on(changeset).customer_email
    end

    test "update_order_status/2 moves an order through the print workflow and sends printed email",
         %{sticker: sticker} do
      {:ok, order} =
        Orders.create_order(
          %{customer_name: "Tim", customer_email: "tim@example.com"},
          [%{sticker_id: sticker.id, quantity: 1}]
        )

      assert_email_sent(fn email ->
        assert email.subject =~ "Récapitulatif de ta commande ##{order.id}"
        assert email.html_body =~ "Espèces (Cash)"
        assert email.html_body =~ "Wero"
        assert email.html_body =~ "Virement bancaire (RIB)"
      end)

      assert {:ok, updated} = Orders.update_order_status(order, :printed)
      assert updated.status == :printed

      assert_email_sent(fn email ->
        assert email.subject =~ "Tes stickers sont imprimés ! (Commande ##{order.id})"
        assert email.html_body =~ "Phoenix"
      end)
    end

    test "batch operations: list_pending_orders, count_stickers_in_orders, mark_orders_as_printed",
         %{sticker: sticker} do
      {:ok, order1} =
        Orders.create_order(
          %{customer_name: "Alice", customer_email: "alice@example.com"},
          [%{sticker_id: sticker.id, quantity: 3}]
        )

      {:ok, order2} =
        Orders.create_order(
          %{customer_name: "Bob", customer_email: "bob@example.com"},
          [%{sticker_id: sticker.id, quantity: 4}]
        )

      pending = Orders.list_pending_orders()
      assert length(pending) == 2
      assert Orders.total_stickers_count(order1) == 3
      assert Orders.count_stickers_in_orders([order1, order2]) == 7

      {2, _} = Orders.mark_orders_as_printed([order1.id, order2.id])
      assert Orders.list_pending_orders() == []
      assert Orders.get_order!(order1.id).status == :printed
      assert Orders.get_order!(order2.id).status == :printed

      assert_email_sent(subject: "Récapitulatif de ta commande ##{order1.id} · Stickers")
      assert_email_sent(subject: "Récapitulatif de ta commande ##{order2.id} · Stickers")
      assert_email_sent(subject: "Tes stickers sont imprimés ! (Commande ##{order1.id})")
      assert_email_sent(subject: "Tes stickers sont imprimés ! (Commande ##{order2.id})")
    end

    test "snapshots proportional dimensions for non-square stickers and enforces single_size_only" do
      {:ok, banner} =
        Catalog.create_sticker(%{
          name: "Bandeau Antifa",
          unit_price_cents: 20,
          image_path: "/images/insantifa.png",
          width_mm: 120,
          height_mm: 30,
          single_size_only: false
        })

      {:ok, fixed} =
        Catalog.create_sticker(%{
          name: "Badge Fixe",
          unit_price_cents: 50,
          image_path: "/images/insantifa.png",
          width_mm: 80,
          height_mm: 20,
          single_size_only: true
        })

      attrs = %{customer_name: "Sam", customer_email: "sam@example.com"}

      items = [
        %{sticker_id: banner.id, quantity: 1, format: "standard_6x6"},
        %{sticker_id: banner.id, quantity: 1, format: "medium_10x10"},
        # Même si le client forge "large_14x14", single_size_only force la taille unique
        %{sticker_id: fixed.id, quantity: 1, format: "large_14x14"}
      ]

      assert {:ok, order} = Orders.create_order(attrs, items)

      banner_std =
        Enum.find(
          order.order_items,
          &(&1.sticker_id == banner.id and &1.format == "standard_6x6")
        )

      assert banner_std.width_mm == 120
      assert banner_std.height_mm == 30
      assert banner_std.unit_price_cents == 20

      banner_med =
        Enum.find(
          order.order_items,
          &(&1.sticker_id == banner.id and &1.format == "medium_10x10")
        )

      assert banner_med.width_mm == 200
      assert banner_med.height_mm == 50
      assert banner_med.unit_price_cents == 50

      fixed_item = Enum.find(order.order_items, &(&1.sticker_id == fixed.id))
      assert fixed_item.format == "standard_6x6"
      assert fixed_item.width_mm == 80
      assert fixed_item.height_mm == 20
      assert fixed_item.unit_price_cents == 50
    end

    test "tracks payment status, payment method, and computes payment_summary/1 excluding cancelled orders",
         %{sticker: sticker} do
      {:ok, o1} =
        Orders.create_order(
          %{customer_name: "Alice", customer_email: "alice@example.com", payment_method: "wero"},
          [%{sticker_id: sticker.id, quantity: 2}]
        )

      {:ok, o2} =
        Orders.create_order(
          %{customer_name: "Bob", customer_email: "bob@example.com", payment_method: "cash"},
          [%{sticker_id: sticker.id, quantity: 3}]
        )

      {:ok, o3} =
        Orders.create_order(
          %{customer_name: "Charlie", customer_email: "charlie@example.com"},
          [%{sticker_id: sticker.id, quantity: 5}]
        )

      {:ok, o3_cancelled} = Orders.update_order_status(o3, :cancelled)
      assert o3_cancelled.status == :cancelled

      assert o1.paid == false
      assert {:ok, o1_paid} = Orders.toggle_order_paid(o1)
      assert o1_paid.paid == true
      assert o1_paid.paid_at != nil

      assert [unpaid] = Orders.list_orders(payment: :unpaid)
      assert unpaid.id == o2.id

      assert [paid] = Orders.list_orders(payment: :paid)
      assert paid.id == o1.id

      summary = Orders.payment_summary(Orders.list_orders())
      assert summary.paid_cents == 400
      assert summary.unpaid_cents == 600
      assert summary.total_cents == 1000
      assert summary.paid_count == 1
      assert summary.unpaid_count == 1
      assert summary.paid_percent == 40
      assert summary.by_method["wero"] == 400
    end

    test "create_order/2 applies active progressive auto promo and promo_code and notes discount in confirmation email" do
      {:ok, s1} =
        Catalog.create_sticker(%{
          name: "Militant Alpha",
          unit_price_cents: 100,
          image_path: "/images/stickers/phoenix.svg",
          width_mm: 60,
          height_mm: 60,
          tags: ["militant"]
        })

      {:ok, _promo} =
        Promotions.create_promotion(%{
          name: "Tarif Militant",
          auto_apply: false,
          code: "LUTTE",
          scope_type: "tag",
          target_tag: "militant",
          tiers: [
            %{"min_qty" => 5, "discount_percent" => 20},
            %{"min_qty" => 10, "discount_percent" => 40}
          ]
        })

      {:ok, order} =
        Orders.create_order(
          %{
            customer_name: "Sam",
            customer_email: "sam@example.com",
            promo_code: "lutte",
            payment_method: "cash"
          },
          [%{sticker_id: s1.id, quantity: 10}]
        )

      assert order.subtotal_cents == 1000
      assert order.discount_cents == 400
      assert order.total_cents == 600
      assert order.promo_code == "LUTTE"
      assert order.payment_method == "cash"

      assert_email_sent(fn email ->
        assert email.html_body =~ "Sous-total"
        assert email.html_body =~ "Réduction (LUTTE)"
        assert email.html_body =~ "6,00 €"
      end)
    end

    test "cost_summary/2 calculates A4 sheet costs at 1.40€ per page and net profit", %{
      sticker: sticker
    } do
      {:ok, o_pending} =
        Orders.create_order(
          %{customer_name: "Alice", customer_email: "alice@example.com"},
          [%{sticker_id: sticker.id, quantity: 3}]
        )

      {:ok, o_printed} =
        Orders.create_order(
          %{customer_name: "Bob", customer_email: "bob@example.com"},
          [%{sticker_id: sticker.id, quantity: 2}]
        )

      {:ok, o_printed} = Orders.update_order_status(o_printed, :printed)
      {:ok, o_printed} = Orders.toggle_order_paid(o_printed)

      {:ok, o_cancelled} =
        Orders.create_order(
          %{customer_name: "Carol", customer_email: "carol@example.com"},
          [%{sticker_id: sticker.id, quantity: 5}]
        )

      {:ok, o_cancelled} = Orders.update_order_status(o_cancelled, :cancelled)

      summary = Orders.cost_summary([o_pending, o_printed, o_cancelled])
      assert summary.sheet_cost_cents == 140
      assert summary.pending_pages == 1
      assert summary.printed_pages == 1
      assert summary.total_pages == 2
      assert summary.pending_cost_cents == 140
      assert summary.printed_cost_cents == 140
      assert summary.total_cost_cents == 280
      assert summary.revenue_cents == o_pending.total_cents + o_printed.total_cents
      assert summary.paid_cents == o_printed.total_cents
      assert summary.net_profit_cents == summary.revenue_cents - 280
      assert summary.cash_balance_cents == summary.paid_cents - 280

      assert Orders.estimated_order_cost_cents(o_cancelled) == 0
      assert Orders.estimated_order_cost_cents(o_pending) > 0
    end

    test "handles limited stock, out-of-stock rejection, restock on cancel, SheetPacker exclusion and merch costs",
         %{sticker: sticker} do
      alias StickerShop.Printing.SheetPacker

      {:ok, lino} =
        Catalog.create_sticker(%{
          name: "Affiche Lino Limitée",
          product_type: "art",
          unit_price_cents: 1500,
          unit_cost_cents: 300,
          stock_quantity: 2,
          preorder: true,
          dimensions_label: "A4 · 21×29,7 cm",
          image_path: "/images/insantifa.png"
        })

      # Commande mixte : 2 stickers + 2 linos (épuise le stock)
      {:ok, order} =
        Orders.create_order(
          %{customer_name: "Nora", customer_email: "nora@example.com"},
          [
            %{sticker_id: sticker.id, quantity: 2},
            %{sticker_id: lino.id, quantity: 2}
          ]
        )

      assert order.total_cents == 2 * 200 + 2 * 1500
      assert Catalog.get_sticker!(lino.id).stock_quantity == 0

      # SheetPacker ne met QUE les 2 stickers sur les planches A4
      packed = SheetPacker.pack_orders([order])
      assert packed.total_items == 2

      # Une nouvelle commande de lino doit échouer proprement
      assert {:error, {:out_of_stock, "Affiche Lino Limitée"}} =
               Orders.create_order(
                 %{customer_name: "Paul", customer_email: "paul@example.com"},
                 [%{sticker_id: lino.id, quantity: 1}]
               )

      # Coûts incluent 1 feuille A4 (140c) + 2 × 300c de coût matière lino = 740c
      summary = Orders.cost_summary([order])
      assert summary.merch_cost_cents == 600
      assert summary.total_cost_cents == 740

      # Annulation recrédite le stock automatiquement
      {:ok, _cancelled} = Orders.update_order_status(order, :cancelled)
      assert Catalog.get_sticker!(lino.id).stock_quantity == 2
    end
  end

  describe "print_batches, dashboard_stats and SQL search/pagination" do
    @tag :phase4
    test "records exact PrintBatch sheet costs per print run and supports SQL stats and pagination" do
      {:ok, sticker} =
        Catalog.create_sticker(%{
          name: "Phoenix Batch",
          unit_price_cents: 200,
          image_path: "/images/stickers/phoenix.svg",
          width_mm: 60,
          height_mm: 60
        })

      {:ok, o1} =
        Orders.create_order(
          %{customer_name: "Alice Batch", customer_email: "alice.b@example.com"},
          [%{sticker_id: sticker.id, quantity: 2}]
        )

      {:ok, o2} =
        Orders.create_order(
          %{customer_name: "Bob Batch", customer_email: "bob.b@example.com"},
          [%{sticker_id: sticker.id, quantity: 2}]
        )

      {:ok, o3} =
        Orders.create_order(
          %{customer_name: "Charlie Pending", customer_email: "charlie@example.com"},
          [%{sticker_id: sticker.id, quantity: 1}]
        )

      # Deux tirages séparés de 2 stickers chacun -> 2 PrintBatch distincts = 2 feuilles (280c)
      {1, _} = Orders.mark_orders_as_printed([o1.id])
      {1, _} = Orders.mark_orders_as_printed([o2.id])

      o1_reloaded = Orders.get_order!(o1.id)
      o2_reloaded = Orders.get_order!(o2.id)
      assert not is_nil(o1_reloaded.print_batch_id)
      assert not is_nil(o2_reloaded.print_batch_id)
      assert o1_reloaded.print_batch_id != o2_reloaded.print_batch_id

      # Total = 2 feuilles imprimées (280c) + 1 feuille en attente pour o3 (140c) = 420c
      summary = Orders.cost_summary(Orders.list_orders())
      assert summary.printed_pages == 2
      assert summary.printed_cost_cents == 280
      assert summary.pending_pages == 1
      assert summary.total_cost_cents == 420

      # Agrégations SQL dashboard_stats/0
      stats = Orders.dashboard_stats()
      assert stats.all_orders_count == 3
      assert stats.pending_orders_count == 1
      assert stats.printed_orders_count == 2
      assert stats.pending_stickers_count == 1
      assert stats.cost_summary.total_cost_cents == 420

      # Recherche SQL + pagination limit/offset
      assert [found_alice] = Orders.list_orders(search: "alice.b")
      assert found_alice.id == o1.id

      page1 = Orders.list_orders(limit: 2, offset: 0)
      page2 = Orders.list_orders(limit: 2, offset: 2)
      assert length(page1) == 2
      assert length(page2) == 1
      assert hd(page2).id != o3.id or length(page1 ++ page2) == 3
    end
  end

  describe "unique product variants and pay-what-you-want (prix libre)" do
    test "reserves individual unique variants, prevents double buy, restores on cancel, and enforces PWYW min price" do
      {:ok, lino} =
        Catalog.create_sticker(%{
          name: "Lino Chat Unique",
          product_type: "art",
          unit_price_cents: 1500,
          pay_what_you_want: true,
          min_price_cents: 500,
          unique_variants: true,
          image_path: "/images/stickers/phoenix.svg",
          width_mm: 200,
          height_mm: 200,
          single_size_only: true
        })

      {:ok, [v1, v2, v3]} =
        Catalog.create_variants_for_sticker(lino, [
          "/images/stickers/phoenix.svg",
          "/images/stickers/elixir.svg",
          "/images/stickers/liveview.svg"
        ])

      assert v1.label == "Tirage #1"
      assert v2.label == "Tirage #2"
      assert v3.label == "Tirage #3"

      # Rejette un prix en dessous du minimum (500c)
      assert {:error, {:price_below_minimum, "Lino Chat Unique", 500}} =
               Orders.create_order(
                 %{customer_name: "Paul", customer_email: "paul@example.com"},
                 [%{sticker_id: lino.id, variant_id: v1.id, quantity: 1, custom_price_cents: 300}]
               )

      # Commande deux tirages différents (#1 à 20 € et #3 au prix conseillé 15 €)
      assert {:ok, order} =
               Orders.create_order(
                 %{customer_name: "Claire", customer_email: "claire@example.com"},
                 [
                   %{
                     sticker_id: lino.id,
                     variant_id: v1.id,
                     quantity: 1,
                     custom_price_cents: 2000
                   },
                   %{sticker_id: lino.id, variant_id: v3.id, quantity: 1}
                 ]
               )

      assert order.total_cents == 3500
      assert Catalog.get_variant!(v1.id).stock_quantity == 0
      assert Catalog.get_variant!(v2.id).stock_quantity == 1
      assert Catalog.get_variant!(v3.id).stock_quantity == 0

      # Impossible de commander #1 une seconde fois
      assert {:error, {:out_of_stock, "Lino Chat Unique (Tirage #1)"}} =
               Orders.create_order(
                 %{customer_name: "Marc", customer_email: "marc@example.com"},
                 [
                   %{
                     sticker_id: lino.id,
                     variant_id: v1.id,
                     quantity: 1,
                     custom_price_cents: 1500
                   }
                 ]
               )

      # Annulation recrédite #1 et #3
      {:ok, _} = Orders.update_order_status(order, :cancelled)
      assert Catalog.get_variant!(v1.id).stock_quantity == 1
      assert Catalog.get_variant!(v3.id).stock_quantity == 1

      # Un article NON prix-libre ignore le custom_price_cents envoyé par le client
      {:ok, fixed} =
        Catalog.create_sticker(%{
          name: "Affiche Fixe",
          product_type: "art",
          unit_price_cents: 1200,
          pay_what_you_want: false,
          image_path: "/images/stickers/phoenix.svg",
          width_mm: 200,
          height_mm: 200,
          single_size_only: true
        })

      {:ok, fixed_order} =
        Orders.create_order(
          %{customer_name: "Eve", customer_email: "eve@example.com"},
          [%{sticker_id: fixed.id, quantity: 1, custom_price_cents: 100}]
        )

      assert fixed_order.total_cents == 1200
    end

    test "adapts merch-only and mixed emails, snapshots merch unit_cost_cents, re-reserves stock on reactivation, and filters merch/preorder orders" do
      {:ok, sticker} =
        Catalog.create_sticker(%{
          name: "Sticker Mixte",
          unit_price_cents: 200,
          image_path: "/images/stickers/phoenix.svg",
          width_mm: 60,
          height_mm: 60
        })

      {:ok, lino} =
        Catalog.create_sticker(%{
          name: "Lino Édition",
          product_type: "art",
          unit_price_cents: 2000,
          unit_cost_cents: 400,
          stock_quantity: 1,
          preorder: true,
          image_path: "/images/insantifa.png"
        })

      # 1. Commande 100% merch -> email adapté (pas "Tes stickers sont imprimés !")
      {:ok, merch_order} =
        Orders.create_order(
          %{customer_name: "Léo Merch", customer_email: "leo@example.com"},
          [%{sticker_id: lino.id, quantity: 1}]
        )

      assert_email_sent(fn email ->
        assert email.subject =~ "Galerie & Merch"
        assert email.html_body =~ "Atelier Timtomerch"
        assert not (email.html_body =~ "des stickers")
      end)

      assert [oi] = merch_order.order_items
      assert oi.unit_cost_cents == 400

      # Changer le coût matière sur la fiche catalogue ne doit pas réécrire le coût passé
      {:ok, _} = Catalog.update_sticker(lino, %{unit_cost_cents: 900})
      assert Orders.cost_summary([Orders.get_order!(merch_order.id)]).merch_cost_cents == 400

      # Marquer prête -> sujet adapté
      {:ok, _ready} = Orders.update_order_status(merch_order, :printed)

      assert_email_sent(fn email ->
        assert email.subject =~ "Ta commande est prête ! (Commande ##{merch_order.id})"
      end)

      # Annulation recrédite le stock, réactivation le re-réserve
      {:ok, cancelled} = Orders.update_order_status(merch_order, :cancelled)
      assert Catalog.get_sticker!(lino.id).stock_quantity == 1

      {:ok, reactivated} = Orders.update_order_status(cancelled, :pending)
      assert reactivated.status == :pending
      assert Catalog.get_sticker!(lino.id).stock_quantity == 0

      # Commande mixte (sticker + merch)
      {:ok, lino2} =
        Catalog.create_sticker(%{
          name: "Tote Bag",
          product_type: "merch",
          unit_price_cents: 1200,
          image_path: "/images/hero_logo.png"
        })

      {:ok, mixed_order} =
        Orders.create_order(
          %{customer_name: "Maya Mix", customer_email: "maya@example.com"},
          [%{sticker_id: sticker.id, quantity: 1}, %{sticker_id: lino2.id, quantity: 1}]
        )

      assert Orders.order_content_type(mixed_order) == :mixed
      assert Orders.order_content_type(merch_order) == :merch_only
      assert length(Orders.list_orders(type: :merch)) == 2
      assert [found_preorder] = Orders.list_orders(type: :preorder)
      assert found_preorder.id == merch_order.id
      assert [linked_oi] = Orders.list_orders_for_sticker(lino.id)
      assert linked_oi.order.id == merch_order.id
    end

    test "preserves stats, emails, SheetPacker, and blocks reactivation after deleting an ordered product" do
      {:ok, sticker} =
        Catalog.create_sticker(%{
          name: "Sticker Éphémère",
          unit_price_cents: 100,
          image_path: "/images/stickers/phoenix.svg",
          width_mm: 60,
          height_mm: 60
        })

      {:ok, lino} =
        Catalog.create_sticker(%{
          name: "Lino Éphémère",
          product_type: "art",
          unit_price_cents: 2000,
          unit_cost_cents: 500,
          stock_quantity: 1,
          image_path: "/images/insantifa.png"
        })

      {:ok, order} =
        Orders.create_order(
          %{customer_name: "Paul", customer_email: "paul@example.com"},
          [%{sticker_id: sticker.id, quantity: 2}, %{sticker_id: lino.id, quantity: 1}]
        )

      {:ok, fulfilled} = Orders.update_order_status(order, :fulfilled)
      {:ok, _} = Catalog.delete_sticker(lino)
      {:ok, _} = Catalog.delete_sticker(sticker)

      reloaded = Orders.get_order!(fulfilled.id)
      assert Orders.has_merch?(reloaded)
      assert Orders.has_stickers?(reloaded)
      assert length(Orders.list_orders(type: :merch)) == 1

      stats = Orders.dashboard_stats()
      assert stats.cost_summary.merch_cost_cents == 500

      assert {:ok, _} = StickerShop.Orders.OrderNotifier.deliver_order_confirmation(reloaded)
      packed = StickerShop.Printing.SheetPacker.pack_orders([reloaded])
      assert packed.total_items == 0

      # Commande annulée dont l'article est supprimé : la réactivation doit échouer proprement
      {:ok, lino2} =
        Catalog.create_sticker(%{
          name: "Lino Annulé",
          product_type: "art",
          unit_price_cents: 1000,
          stock_quantity: 1,
          image_path: "/images/insantifa.png"
        })

      {:ok, order2} =
        Orders.create_order(
          %{customer_name: "Nadia", customer_email: "nadia@example.com"},
          [%{sticker_id: lino2.id, quantity: 1}]
        )

      {:ok, cancelled} = Orders.update_order_status(order2, :cancelled)
      {:ok, _} = Catalog.delete_sticker(lino2)
      assert {:error, :sticker_deleted} = Orders.update_order_status(cancelled, :pending)
    end

    test "merges duplicate lines, prevents double restock, excludes merch from print stats, and shows real dimensions in emails" do
      {:ok, single} =
        Catalog.create_sticker(%{
          name: "Bandeau Fixe",
          unit_price_cents: 25,
          image_path: "/images/insantifa.png",
          width_mm: 120,
          height_mm: 30,
          single_size_only: true
        })

      {:ok, merch} =
        Catalog.create_sticker(%{
          name: "Tote Limited",
          product_type: "merch",
          unit_price_cents: 1500,
          stock_quantity: 2,
          image_path: "/images/hero_logo.png"
        })

      # 1. Duplicate lines normalizing to same {sticker_id, format} merge cleanly
      {:ok, order} =
        Orders.create_order(
          %{customer_name: "Ana", customer_email: "ana@example.com"},
          [
            %{sticker_id: single.id, quantity: 2, format: "standard_6x6"},
            %{sticker_id: single.id, quantity: 3, format: "large_14x14"},
            %{sticker_id: merch.id, quantity: 1}
          ]
        )

      assert order.total_cents == 5 * 25 + 1500
      single_item = Enum.find(order.order_items, &(&1.sticker_id == single.id))
      assert single_item.quantity == 5
      assert single_item.width_mm == 120
      assert single_item.height_mm == 30

      # Confirmation email shows actual 12×3 cm dimensions, not 6×6 cm
      assert_email_sent(fn email ->
        assert email.html_body =~ "12×3 cm"
        assert not (email.html_body =~ "6×6 cm")
      end)

      # 2. dashboard_stats excludes merch from pending_stickers_count
      stats = Orders.dashboard_stats()
      assert stats.pending_stickers_count == 5

      # 3. Stale double cancel does NOT double-restock
      stale_order = Orders.get_order!(order.id)
      {:ok, _} = Orders.update_order_status(order, :cancelled)
      assert Catalog.get_sticker!(merch.id).stock_quantity == 2
      {:ok, _} = Orders.update_order_status(stale_order, :cancelled)
      assert Catalog.get_sticker!(merch.id).stock_quantity == 2

      # 4. mark_orders_as_printed ignores cancelled and fulfilled orders
      {:ok, fulfilled_order} =
        Orders.create_order(
          %{customer_name: "Leo", customer_email: "leo@example.com"},
          [%{sticker_id: single.id, quantity: 1}]
        )

      {:ok, _} = Orders.update_order_status(fulfilled_order, :fulfilled)
      assert {0, nil} = Orders.mark_orders_as_printed([order.id, fulfilled_order.id])
      assert Orders.get_order!(order.id).status == :cancelled
      assert Orders.get_order!(fulfilled_order.id).status == :fulfilled
    end
  end

  describe "postal shipping" do
    test "calculates shipping rates, validates address, rejects cash, updates shipping and sends emails" do
      {:ok, sticker} =
        Catalog.create_sticker(%{
          name: "Sticker Postal",
          unit_price_cents: 100,
          image_path: "/images/stickers/phoenix.svg",
          width_mm: 60,
          height_mm: 60
        })

      {:ok, merch} =
        Catalog.create_sticker(%{
          name: "Tote Postal",
          product_type: "merch",
          unit_price_cents: 1500,
          stock_quantity: 5,
          image_path: "/images/hero_logo.png"
        })

      # Missing address fields rejected
      assert {:error, %Ecto.Changeset{} = cs_missing} =
               Orders.create_order(
                 %{
                   customer_name: "Camille",
                   customer_email: "camille@example.com",
                   delivery_method: "postal",
                   payment_method: "wero"
                 },
                 [%{sticker_id: sticker.id, quantity: 1}]
               )

      assert %{
               shipping_address: _,
               shipping_postal_code: _,
               shipping_city: _,
               shipping_country: _
             } =
               errors_on(cs_missing)

      # Cash rejected for postal delivery
      assert {:error, %Ecto.Changeset{} = cs_cash} =
               Orders.create_order(
                 %{
                   customer_name: "Camille",
                   customer_email: "camille@example.com",
                   delivery_method: "postal",
                   payment_method: "cash",
                   shipping_address: "12 rue de la Paix",
                   shipping_postal_code: "75002",
                   shipping_city: "Paris",
                   shipping_country: "France"
                 },
                 [%{sticker_id: sticker.id, quantity: 1}]
               )

      assert errors_on(cs_cash).payment_method != []

      # Stickers only -> 1,52 € (152 cents)
      {:ok, sticker_order} =
        Orders.create_order(
          %{
            customer_name: "Camille Poste",
            customer_email: "camille@example.com",
            delivery_method: "postal",
            payment_method: "wero",
            shipping_address: "12 rue de la Paix",
            shipping_address_complement: "Appt 4",
            shipping_postal_code: "75002",
            shipping_city: "Paris",
            shipping_country: "France"
          },
          [%{sticker_id: sticker.id, quantity: 2}]
        )

      assert sticker_order.delivery_method == "postal"
      assert sticker_order.shipping_cents == 152
      assert sticker_order.subtotal_cents == 200
      assert sticker_order.total_cents == 352

      assert_email_sent(fn email ->
        assert email.html_body =~ "12 rue de la Paix"
        assert email.html_body =~ "Appt 4"
        assert email.html_body =~ "1,52 €"
        assert email.html_body =~ "3,10 €"
        assert not (email.html_body =~ "Espèces (Cash)")
      end)

      # With merch -> 3,10 € (310 cents)
      {:ok, merch_order} =
        Orders.create_order(
          %{
            customer_name: "Alex Merch",
            customer_email: "alex@example.com",
            delivery_method: "postal",
            payment_method: "rib",
            shipping_address: "5 avenue Jean Jaurès",
            shipping_postal_code: "69007",
            shipping_city: "Lyon",
            shipping_country: "France"
          },
          [%{sticker_id: merch.id, quantity: 1}]
        )

      assert merch_order.shipping_cents == 310
      assert merch_order.total_cents == 1810

      # Consume merch confirmation email from mailbox
      assert_email_sent(fn email ->
        assert email.html_body =~ "5 avenue Jean Jaurès"
        assert email.html_body =~ "3,10 €"
      end)

      # Admin adjusts shipping & adds tracking number
      {:ok, updated} =
        Orders.update_order_shipping(sticker_order, %{
          shipping_cents: 310,
          tracking_number: "1K00012345678"
        })

      assert updated.shipping_cents == 310
      assert updated.total_cents == 510
      assert updated.tracking_number == "1K00012345678"

      # Filter & search
      assert length(Orders.list_orders(type: :postal)) == 2
      assert [found_city] = Orders.list_orders(search: "Lyon")
      assert found_city.id == merch_order.id
      assert [found_track] = Orders.list_orders(search: "1K00012345678")
      assert found_track.id == sticker_order.id
      assert Orders.dashboard_stats().postal_orders_count == 2

      # Printed email adapts for postal
      {:ok, printed} = Orders.update_order_status(updated, :printed)
      assert printed.status == :printed

      assert_email_sent(fn email ->
        assert email.subject =~ "bientôt postés"
        assert email.html_body =~ "12 rue de la Paix"
        assert not (email.html_body =~ "Espèces (Cash)")
      end)

      # Fulfilled email sends shipped notification with tracking number
      {:ok, fulfilled} = Orders.update_order_status(printed, :fulfilled)
      assert fulfilled.status == :fulfilled

      assert_email_sent(fn email ->
        assert email.subject =~ "expédiée"
        assert email.html_body =~ "1K00012345678"
        assert email.html_body =~ "12 rue de la Paix"
      end)
    end
  end
end
