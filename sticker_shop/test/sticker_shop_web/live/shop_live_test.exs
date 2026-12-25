defmodule StickerShopWeb.ShopLiveTest do
  use StickerShopWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias StickerShop.Catalog
  alias StickerShop.Orders
  alias StickerShop.Promotions

  setup do
    {:ok, phoenix} =
      Catalog.create_sticker(%{
        name: "Phoenix",
        category: "general",
        unit_price_cents: 20,
        image_path: "/images/stickers/phoenix.svg",
        width_mm: 60,
        height_mm: 60
      })

    {:ok, hex} =
      Catalog.create_sticker(%{
        name: "Hex",
        category: "general",
        unit_price_cents: 30,
        image_path: "/images/stickers/hex.svg",
        width_mm: 60,
        height_mm: 60
      })

    {:ok, bicus_sam} =
      Catalog.create_sticker(%{
        name: "Bicus Sam",
        category: "bicus",
        unit_price_cents: 20,
        image_path: "/images/stickers/elixir.svg",
        width_mm: 60,
        height_mm: 60
      })

    %{phoenix: phoenix, hex: hex, bicus_sam: bicus_sam}
  end

  test "renders landing page on / with two main CTAs and navigates to /boutique and /creer", %{
    conn: conn
  } do
    assert conn |> get(~p"/") |> html_response(200) =~ ~s(data-theme="light")

    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#landing-hero")
    assert has_element?(view, "#landing-shop-cta")
    assert has_element?(view, "#landing-create-cta")
    assert has_element?(view, ~s(#nav-shop-link[href="/boutique"]))
    assert has_element?(view, ~s(#nav-create-link[href="/creer"]))
    assert has_element?(view, ~s(#nav-admin-link[href="/admin"]))
    refute has_element?(view, "#sticker-gallery")

    view |> element("#landing-shop-cta") |> render_click()
    assert_patch(view, ~p"/boutique")
    assert has_element?(view, "#sticker-gallery")

    view |> element("#hero-create-custom-btn") |> render_click()
    assert_patch(view, ~p"/creer")
    assert has_element?(view, "#custom-sticker-editor")
    assert has_element?(view, "#custom-retention-notice")
    assert has_element?(view, ~s(#custom-top-text[placeholder*="VOTRE STICKER"]))
    assert has_element?(view, ~s(#custom-bottom-text[placeholder*="ANTIFASCISTE"]))
  end

  test "renders compact grid with general stickers, admin button and hides bicus stickers by default",
       %{
         conn: conn,
         phoenix: phoenix,
         hex: hex,
         bicus_sam: bicus_sam
       } do
    assert conn |> get(~p"/boutique") |> html_response(200) =~ ~s(data-theme="light")

    {:ok, view, _html} = live(conn, ~p"/boutique")

    assert has_element?(view, ~s(#nav-admin-link[href="/admin"]))
    assert has_element?(view, "#sticker-gallery.grid-cols-3")
    assert has_element?(view, "#sticker-tile-#{phoenix.id}")
    assert has_element?(view, "#sticker-tile-#{hex.id}")
    refute has_element?(view, "#sticker-tile-#{bicus_sam.id}")
    assert has_element?(view, "#filter-category-all", "2")
    assert has_element?(view, "#filter-category-general", "2")
    assert has_element?(view, "#cart-total", "0,00 €")
  end

  test "switches grid density between 2, 3 and 4 columns", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/boutique")

    assert has_element?(view, "#sticker-gallery.grid-cols-3")

    view |> element("#grid-density-2") |> render_click()
    assert has_element?(view, "#sticker-gallery.grid-cols-2")

    view |> element("#grid-density-4") |> render_click()
    assert has_element?(view, "#sticker-gallery.grid-cols-4")

    view |> element("#grid-density-3") |> render_click()
    assert has_element?(view, "#sticker-gallery.grid-cols-3")
  end

  test "bicus category requires password and unlocks stickers upon correct password", %{
    conn: conn,
    bicus_sam: bicus_sam
  } do
    {:ok, view, _html} = live(conn, ~p"/boutique")

    # 1. Clic sur le filtre Bicus sans être déverrouillé -> ouvre la modale
    view |> element("#filter-category-bicus") |> render_click()
    assert has_element?(view, "#bicus-password-modal")

    # 2. Mauvais mot de passe -> erreur
    view
    |> form("#bicus-password-modal form", %{"password" => "mauvaiscode"})
    |> render_submit()

    assert render(view) =~ "Mot de passe incorrect"
    assert has_element?(view, "#bicus-password-modal")

    # 3. Bon mot de passe (défaut: bicus123) -> déverrouille et affiche les stickers Bicus
    view
    |> form("#bicus-password-modal form", %{"password" => "bicus123"})
    |> render_submit()

    refute has_element?(view, "#bicus-password-modal")
    assert render(view) =~ "Catégorie Bicus déverrouillée"
    assert has_element?(view, "#sticker-tile-#{bicus_sam.id}")
    assert has_element?(view, "#filter-category-all", "3")
    assert has_element?(view, "#filter-category-bicus", "1")
  end

  test "clicking sticker tile opens quick-order modal, updates pricing and navigates prev/next",
       %{
         conn: conn,
         phoenix: phoenix,
         hex: hex
       } do
    {:ok, view, _html} = live(conn, ~p"/boutique")

    # Clic sur la vignette Hex (tri plus récents en premier : Hex puis Phoenix) -> ouvre la modale
    view |> element("#sticker-tile-#{hex.id}") |> render_click()
    assert has_element?(view, "#sticker-order-modal")

    # Navigation vers le suivant (Phoenix) et retour au précédent (Hex)
    view |> element("#modal-next-sticker") |> render_click()
    assert has_element?(view, "#sticker-price-#{phoenix.id}", "0,20 €")

    view |> element("#modal-prev-sticker") |> render_click()
    assert has_element?(view, "#sticker-price-#{hex.id}", "0,30 €")

    view |> element("#modal-next-sticker") |> render_click()

    # Sélection format Pleine Page A4 -> prix passe à 2,50 €
    view |> element("#sticker-#{phoenix.id}-format-poster_a4") |> render_click()
    assert has_element?(view, "#sticker-price-#{phoenix.id}", "2,50 €")

    # Ajout de 1 poster A4
    view |> element("#sticker-inc-#{phoenix.id}") |> render_click()
    assert has_element?(view, "#cart-line-#{phoenix.id}-poster_a4")
    assert has_element?(view, "#cart-total", "2,50 €")

    # Re-sélection format Standard 6x6 -> prix revient à 0,20 €
    view |> element("#sticker-#{phoenix.id}-format-standard_6x6") |> render_click()
    assert has_element?(view, "#sticker-price-#{phoenix.id}", "0,20 €")

    # Sélection format Petit 4x4 -> prix baisse à 0,15 €
    view |> element("#sticker-#{phoenix.id}-format-small_4x4") |> render_click()
    assert has_element?(view, "#sticker-price-#{phoenix.id}", "0,15 €")
    view |> element("#sticker-inc-#{phoenix.id}") |> render_click()
    assert has_element?(view, "#cart-line-#{phoenix.id}-small_4x4", "0,15 €")
    assert has_element?(view, "#sticker-tile-#{phoenix.id}", "dès 0,15 €")

    # Re-sélection format Standard 6x6 puis ajout de 2 standards 6x6
    view |> element("#sticker-#{phoenix.id}-format-standard_6x6") |> render_click()
    view |> element("#sticker-inc-#{phoenix.id}") |> render_click()
    view |> element("#sticker-inc-#{phoenix.id}") |> render_click()
    assert has_element?(view, "#cart-line-#{phoenix.id}-standard_6x6")

    # Vérifie le badge quantité sur la vignette en arrière-plan (1 A4 + 1 Petit + 2 Standard = ×4)
    assert has_element?(view, "#tile-qty-#{phoenix.id}", "×4")

    # Total panier = 2,50 + 0,15 + 2 * 0,20 = 3,05 €
    assert has_element?(view, "#cart-count", "4")
    assert has_element?(view, "#cart-total", "3,05 €")

    # Fermeture modale puis vérification barre flottante mobile
    view |> element("#close-sticker-modal-btn") |> render_click()
    refute has_element?(view, "#sticker-order-modal")
    assert has_element?(view, "#mobile-floating-cart")
  end

  test "places an order with customer details and format snapshot", %{
    conn: conn,
    phoenix: phoenix,
    hex: hex
  } do
    {:ok, view, _html} = live(conn, ~p"/boutique")

    # 1 Phoenix format Moyen 10x10 (0,50 €)
    view |> element("#sticker-tile-#{phoenix.id}") |> render_click()
    view |> element("#sticker-#{phoenix.id}-format-medium_10x10") |> render_click()
    view |> element("#sticker-inc-#{phoenix.id}") |> render_click()
    view |> element("#close-sticker-modal-btn") |> render_click()

    # 2 Hex format Standard 6x6 (2 * 0,30 € = 0,60 €)
    view |> element("#sticker-tile-#{hex.id}") |> render_click()
    view |> element("#sticker-inc-#{hex.id}") |> render_click()
    view |> element("#sticker-inc-#{hex.id}") |> render_click()
    view |> element("#close-sticker-modal-btn") |> render_click()

    # Total = 0,50 + 0,60 = 1,10 € (110 cents)
    assert has_element?(view, "#cart-total", "1,10 €")

    view
    |> form("#checkout-form",
      checkout: %{first_name: "Tim", last_name: "Tonix", email: "tim@example.com"}
    )
    |> render_submit()

    assert has_element?(view, "#order-confirmation")
    assert [order] = Orders.list_orders()
    assert order.customer_name == "Tim Tonix"
    assert order.customer_email == "tim@example.com"
    assert order.total_cents == 110
    assert length(order.order_items) == 2

    phoenix_item = Enum.find(order.order_items, &(&1.sticker_id == phoenix.id))
    assert phoenix_item.quantity == 1
    assert phoenix_item.format == "medium_10x10"
    assert phoenix_item.width_mm == 100
    assert phoenix_item.height_mm == 100
    assert phoenix_item.unit_price_cents == 50

    hex_item = Enum.find(order.order_items, &(&1.sticker_id == hex.id))
    assert hex_item.quantity == 2
    assert hex_item.format == "standard_6x6"
    assert hex_item.width_mm == 60
    assert hex_item.height_mm == 60
    assert hex_item.unit_price_cents == 30
  end

  test "closing password modal via backdrop or cancel button", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/boutique")

    # Ouvre la modale
    view |> element("#filter-category-bicus") |> render_click()
    assert has_element?(view, "#bicus-password-modal")

    # Clic sur le bouton Annuler
    view |> element("#bicus-password-modal button", "Annuler") |> render_click()
    refute has_element?(view, "#bicus-password-modal")

    # Ré-ouvre puis clic sur le backdrop
    view |> element("#filter-category-bicus") |> render_click()
    assert has_element?(view, "#bicus-password-modal")
    view |> element("#bicus-password-backdrop") |> render_click()
    refute has_element?(view, "#bicus-password-modal")
  end

  test "rejects checkout when the cart is empty", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/boutique")

    view
    |> form("#checkout-form",
      checkout: %{first_name: "Tim", last_name: "Tonix", email: "tim@example.com"}
    )
    |> render_submit()

    assert has_element?(view, "#cart-empty")
    assert Orders.list_orders() == []
  end

  test "filters stickers via search input, clears search and resets filters", %{
    conn: conn,
    phoenix: phoenix,
    hex: hex
  } do
    {:ok, view, _html} = live(conn, ~p"/boutique")

    view
    |> form("#sticker-search-form", %{"query" => "Phoe"})
    |> render_change()

    assert has_element?(view, "#sticker-tile-#{phoenix.id}")
    refute has_element?(view, "#sticker-tile-#{hex.id}")
    assert has_element?(view, "#reset-filters-btn")

    view |> element("#clear-search-btn") |> render_click()

    assert has_element?(view, "#sticker-tile-#{phoenix.id}")
    assert has_element?(view, "#sticker-tile-#{hex.id}")

    # Recherche sans résultat puis réinitialisation depuis l'état vide
    view
    |> form("#sticker-search-form", %{"query" => "zzzzzz"})
    |> render_change()

    refute has_element?(view, "#sticker-tile-#{phoenix.id}")
    view |> element("#reset-filters-btn") |> render_click()
    assert has_element?(view, "#sticker-tile-#{phoenix.id}")
    assert has_element?(view, "#sticker-tile-#{hex.id}")
  end

  test "opens mobile floating cart drawer and removes a cart line", %{
    conn: conn,
    phoenix: phoenix
  } do
    {:ok, view, _html} = live(conn, ~p"/boutique")

    # Add 2 Phoenix stickers via quick-order modal
    view |> element("#sticker-tile-#{phoenix.id}") |> render_click()
    view |> element("#modal-quick-add-btn") |> render_click()
    view |> element("#sticker-inc-#{phoenix.id}") |> render_click()
    assert has_element?(view, "#cart-count", "2")

    # Ouvre le tiroir panier depuis la modale
    view |> element("#modal-open-cart-btn") |> render_click()
    refute has_element?(view, "#sticker-order-modal")
    assert has_element?(view, "#mobile-cart-backdrop")

    # Ferme le tiroir et le rouvre via la barre flottante mobile
    view |> element("#close-cart-drawer-btn") |> render_click()
    refute has_element?(view, "#mobile-cart-backdrop")
    view |> element("#mobile-floating-cart") |> render_click()
    assert has_element?(view, "#mobile-cart-backdrop")

    # Supprime la ligne du panier
    view |> element("#cart-remove-#{phoenix.id}-standard_6x6") |> render_click()
    assert has_element?(view, "#cart-empty")
    assert has_element?(view, "#cart-count", "0")
    refute has_element?(view, "#tile-qty-#{phoenix.id}")
  end

  test "saves payment method preference and custom notes on order", %{
    conn: conn,
    phoenix: phoenix
  } do
    {:ok, view, _html} = live(conn, ~p"/boutique")

    view |> element("#sticker-tile-#{phoenix.id}") |> render_click()
    view |> element("#modal-quick-add-btn") |> render_click()
    view |> element("#close-sticker-modal-btn") |> render_click()

    view
    |> form("#checkout-form",
      checkout: %{
        first_name: "Marie",
        last_name: "Curie",
        email: "marie@example.com",
        payment_method: "rib",
        notes: "Dispo vendredi midi"
      }
    )
    |> render_submit()

    assert has_element?(view, "#order-confirmation")
    assert has_element?(view, "#payment-methods-box")

    assert [order] = Orders.list_orders()
    assert order.notes == "Paiement prévu : Virement (RIB demandé) · Dispo vendredi midi"
  end

  test "supports custom public and password-protected categories in shop filter", %{conn: conn} do
    {:ok, _public_cat} = Catalog.create_category(%{name: "Asso", password: ""})
    {:ok, _private_cat} = Catalog.create_category(%{name: "VIP", password: "vip99"})

    {:ok, asso_sticker} =
      Catalog.create_sticker(%{
        name: "Asso Sticker",
        category: "asso",
        unit_price_cents: 20,
        image_path: "/images/stickers/phoenix.svg",
        width_mm: 60,
        height_mm: 60
      })

    {:ok, vip_sticker} =
      Catalog.create_sticker(%{
        name: "VIP Sticker",
        category: "vip",
        unit_price_cents: 20,
        image_path: "/images/stickers/elixir.svg",
        width_mm: 60,
        height_mm: 60
      })

    {:ok, view, _html} = live(conn, ~p"/boutique")

    # Le sticker de la catégorie publique "asso" est visible dès le départ, celui de "vip" est masqué
    assert has_element?(view, "#sticker-tile-#{asso_sticker.id}")
    refute has_element?(view, "#sticker-tile-#{vip_sticker.id}")

    # Filtre sur la catégorie publique "asso" sans mot de passe
    view |> element("#filter-category-asso") |> render_click()
    assert has_element?(view, "#sticker-tile-#{asso_sticker.id}")

    # Clic sur la catégorie protégée "vip" -> ouvre la modale de mot de passe
    view |> element("#filter-category-vip") |> render_click()
    assert has_element?(view, "#bicus-password-modal")
    assert render(view) =~ "Catégorie VIP protégée"

    # Déverrouillage avec "vip99"
    view
    |> form("#bicus-password-modal form", %{"password" => "vip99"})
    |> render_submit()

    refute has_element?(view, "#bicus-password-modal")
    assert render(view) =~ "Catégorie VIP déverrouillée"
    assert has_element?(view, "#sticker-tile-#{vip_sticker.id}")
  end

  test "orders stickers newest-first, adapts format options for custom rectangular shapes and single_size_only",
       %{conn: conn, phoenix: phoenix} do
    {:ok, banner} =
      Catalog.create_sticker(%{
        name: "Bandeau Custom",
        category: "general",
        unit_price_cents: 40,
        image_path: "/images/insantifa.png",
        width_mm: 120,
        height_mm: 30,
        single_size_only: false
      })

    {:ok, single} =
      Catalog.create_sticker(%{
        name: "Badge Unique",
        category: "general",
        unit_price_cents: 60,
        image_path: "/images/insantifa.png",
        width_mm: 80,
        height_mm: 20,
        single_size_only: true
      })

    {:ok, view, html} = live(conn, ~p"/boutique")

    # Le dernier uploadé ("Badge Unique") apparaît avant "Phoenix"
    {pos_single, _} = :binary.match(html, "Badge Unique")
    {pos_phoenix, _} = :binary.match(html, phoenix.name)
    assert pos_single < pos_phoenix

    # 1. Sticker rectangulaire multi-formats -> affiche dimensions proportionnelles (12×3 cm, 20×5 cm, 27×6,8 cm)
    view |> element("#sticker-tile-#{banner.id}") |> render_click()
    assert has_element?(view, "#sticker-#{banner.id}-format-standard_6x6", "12×3 cm")
    assert has_element?(view, "#sticker-#{banner.id}-format-medium_10x10", "20×5 cm")
    assert has_element?(view, "#sticker-#{banner.id}-format-large_14x14", "27×6,8 cm")
    view |> element("#close-sticker-modal-btn") |> render_click()

    # 2. Sticker taille unique -> n'affiche pas la grille 4 formats, mais le badge Taille unique
    view |> element("#sticker-tile-#{single.id}") |> render_click()
    assert has_element?(view, "#sticker-single-size-#{single.id}", "Taille unique · 8×2 cm")
    refute has_element?(view, "#sticker-#{single.id}-format-medium_10x10")
  end

  test "supports tag search, automatic tiered discounts, promo codes and checkout persistence", %{
    conn: conn
  } do
    {:ok, mil1} =
      Catalog.create_sticker(%{
        name: "Militant A",
        category: "general",
        unit_price_cents: 100,
        image_path: "/images/stickers/phoenix.svg",
        width_mm: 60,
        height_mm: 60,
        tags: ["militant"]
      })

    {:ok, mil2} =
      Catalog.create_sticker(%{
        name: "Militant B",
        category: "general",
        unit_price_cents: 100,
        image_path: "/images/stickers/hex.svg",
        width_mm: 60,
        height_mm: 60,
        tags: ["militant"]
      })

    {:ok, _auto_mil} =
      Promotions.create_promotion(%{
        name: "Tarif Militant",
        auto_apply: true,
        scope_type: "tag",
        target_tag: "militant",
        tiers: [
          %{"min_qty" => 5, "discount_percent" => 20},
          %{"min_qty" => 10, "discount_percent" => 40}
        ]
      })

    {:ok, _code_vip} =
      Promotions.create_promotion(%{
        name: "Code Super",
        code: "SUPER50",
        auto_apply: false,
        scope_type: "stickers",
        target_sticker_ids: [mil2.id],
        tiers: [%{"min_qty" => 1, "discount_percent" => 50}]
      })

    {:ok, view, _html} = live(conn, ~p"/boutique")

    # 1. Recherche par tag #militant
    view
    |> form("#sticker-search-form", %{"query" => "militant"})
    |> render_change()

    assert has_element?(view, "#sticker-tile-#{mil1.id}")
    assert has_element?(view, "#sticker-tile-#{mil2.id}")

    # 2. Ouverture popup -> affiche les paliers dégressifs + tags
    view |> element("#sticker-tile-#{mil1.id}") |> render_click()
    assert has_element?(view, "#sticker-promo-tiers", "5+ : -20%")
    assert has_element?(view, "#sticker-promo-tiers", "10+ : -40%")

    # Ajout de 3x mil1 + 2x mil2 -> 5 au total = palier 5+ (-20%) débloqué !
    for _ <- 1..3, do: view |> element("#sticker-inc-#{mil1.id}") |> render_click()
    view |> element("#close-sticker-modal-btn") |> render_click()

    view |> element("#sticker-tile-#{mil2.id}") |> render_click()
    for _ <- 1..2, do: view |> element("#sticker-inc-#{mil2.id}") |> render_click()
    view |> element("#close-sticker-modal-btn") |> render_click()

    # Sous-total 5,00 €, remise auto -20% (-1,00 €), total 4,00 €, upsell vers 10+ (-40%)
    assert has_element?(view, "#checkout-subtotal", "5,00 €")
    assert has_element?(view, "#checkout-discount", "-1,00 €")
    assert has_element?(view, "#checkout-total", "4,00 €")
    assert has_element?(view, "#promo-upsell-banner", "Ajoute encore 5")

    # 3. Saisie code invalide puis valide SUPER50 (passe mil2 à -50% soit 1,00 € au lieu de 1,60 €)
    view |> form("#promo-code-form", %{"code" => "INVALIDE"}) |> render_submit()
    assert has_element?(view, "#promo-feedback", "Code promo invalide ou expiré")

    view |> form("#promo-code-form", %{"code" => "super50"}) |> render_submit()
    assert has_element?(view, "#applied-promo-badge", "SUPER50")
    assert has_element?(view, "#checkout-total", "3,40 €")

    # Retrait du code promo -> revient à 4,00 €
    view |> element("#remove-promo-btn") |> render_click()
    refute has_element?(view, "#applied-promo-badge")
    assert has_element?(view, "#checkout-total", "4,00 €")

    # Ré-applique SUPER50 et passe commande
    view |> form("#promo-code-form", %{"code" => "SUPER50"}) |> render_submit()

    view
    |> form("#checkout-form",
      checkout: %{
        first_name: "Lola",
        last_name: "Lutte",
        email: "lola@example.com",
        payment_method: "wero"
      }
    )
    |> render_submit()

    assert [order] = Orders.list_orders()
    assert order.payment_method == "wero"
    assert order.subtotal_cents == 500
    assert order.discount_cents == 160
    assert order.total_cents == 340
    assert order.promo_code =~ "SUPER50"
  end

  test "switches modal preview between HD, vs iPhone and vs A4 scale references and renders tactile hook",
       %{conn: conn, phoenix: phoenix} do
    {:ok, view, _html} = live(conn, ~p"/boutique")

    view |> element("#sticker-tile-#{phoenix.id}") |> render_click()

    # Par défaut en mode Aperçu HD + hook tactile présent sur les boutons +/-
    assert has_element?(view, "#preview-hd-image")
    refute has_element?(view, "#scale-preview-iphone")
    assert has_element?(view, ~s(#modal-qty-controls[phx-hook*="TactileStepper"]))
    assert has_element?(view, ~s(#modal-qty-fx[phx-update="ignore"]))

    # Passage en mode vs iPhone (60×60 mm)
    view |> element("#preview-mode-iphone") |> render_click()
    assert has_element?(view, "#scale-preview-iphone")

    assert has_element?(
             view,
             ~s(#scale-preview-sticker[style*="width: 69px; height: 69px;"])
           )

    # Petit 4×4 cm -> réduit proportionnellement sur l'iPhone
    view |> element("#sticker-#{phoenix.id}-format-small_4x4") |> render_click()

    assert has_element?(
             view,
             ~s(#scale-preview-sticker[style*="width: 46px; height: 46px;"])
           )

    # Passage en mode vs A4 -> affiche la silhouette feuille A4
    view |> element("#preview-mode-a4") |> render_click()
    assert has_element?(view, "#scale-preview-a4")

    # Retour en Aperçu HD
    view |> element("#preview-mode-hd") |> render_click()
    assert has_element?(view, "#preview-hd-image")
    refute has_element?(view, "#scale-preview-a4")
  end

  test "creates a custom round sticker via /creer, adds to cart, restores session creations and completes checkout",
       %{conn: conn} do
    png_bytes =
      <<137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0, 0, 0, 1, 8,
        6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 10, 73, 68, 84, 84, 120, 156, 99, 0, 1, 0, 0, 5, 0,
        1, 13, 10, 45, 180, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130>>

    data_url = "data:image/png;base64," <> Base.encode64(png_bytes)

    {:ok, view, html} = live(conn, ~p"/creer")

    assert has_element?(view, "#nav-create-link")
    assert has_element?(view, "#custom-sticker-editor")
    assert has_element?(view, "#custom-svg-stage")
    assert has_element?(view, "#custom-remove-bg-btn")
    assert has_element?(view, "#custom-fit-cover-btn")
    assert has_element?(view, "#custom-fit-contain-btn")
    assert has_element?(view, "#custom-drop-shadow-section #custom-drop-shadow-toggle")
    refute has_element?(view, "#custom-cutout-controls #custom-drop-shadow-toggle")
    assert has_element?(view, "#custom-download-png-btn")

    # Vérifie la suppression de blanc+contour rouge, l'empilement Taille/Espacement et le nettoyage des textes inutiles
    refute has_element?(view, "[data-text-style='white_red_outline']")
    assert has_element?(view, "[data-text-style='white']")
    assert has_element?(view, "[data-text-style='rainbow']")
    assert has_element?(view, "#custom-text-sliders")
    refute has_element?(view, "#custom-text-sliders.sm\\:grid-cols-2")
    refute html =~ "Espacement Canva 330"
    refute html =~ "Glisse la photo dans le cercle"
    refute html =~ "Effet détouré décalé"

    assert has_element?(view, ~s([data-custom-format="custom"]))

    render_hook(view, "create_custom_sticker", %{
      "top_text" => "PERSO HAUT",
      "bottom_text" => "PERSO BAS",
      "text_style" => "rainbow",
      "inner_bg_color" => "#2563eb",
      "bg_removed" => true,
      "font_size" => 72,
      "zoom" => 1.3,
      "offset_x" => 0,
      "offset_y" => 0,
      "image_data_url" => data_url,
      "format" => "standard_6x6",
      "quantity" => 2
    })

    # Panier mis à jour (2 × 0,20 € = 0,40 €) + section Mes créations + événement token
    assert_push_event(view, "custom_sticker_saved", %{token: token})
    assert has_element?(view, "#cart-count", "2")
    assert has_element?(view, "#cart-total", "0,40 €")
    assert has_element?(view, "#my-custom-stickers", "Perso · PERSO HAUT · PERSO BAS")

    [custom] = StickerShop.CustomStickers.list_by_tokens([token])

    assert has_element?(
             view,
             ~s(#custom-created-banner #download-created-custom-btn[download][href="#{custom.rendered_image_path}"])
           )

    on_exit(fn ->
      StickerShop.Catalog.ImageOptimizer.remove_uploaded_sticker(custom.source_image_path)
      StickerShop.Catalog.ImageOptimizer.remove_uploaded_sticker(custom.rendered_image_path)
    end)

    # Retour sur la boutique -> le panier et Mes créations restent accessibles
    view |> element("#back-to-shop-btn") |> render_click()
    assert has_element?(view, "#hero-create-custom-btn")
    assert has_element?(view, "#cart-total", "0,40 €")
    assert has_element?(view, "#custom-creation-tile-#{custom.sticker_id}")

    # Validation de commande avec le sticker personnalisé
    view
    |> form("#checkout-form",
      checkout: %{first_name: "Alex", last_name: "Custom", email: "alex@example.com"}
    )
    |> render_submit()

    assert has_element?(view, "#order-confirmation")
    assert [order] = Orders.list_orders()
    assert order.total_cents == 40
    assert [item] = order.order_items
    assert item.sticker_id == custom.sticker_id
    assert item.sticker.custom == true

    # Restauration dans une nouvelle visite via restore_custom_stickers
    {:ok, fresh_view, _html} = live(conn, ~p"/boutique")
    render_hook(fresh_view, "restore_custom_stickers", %{"tokens" => [token]})
    assert has_element?(fresh_view, "#custom-creation-tile-#{custom.sticker_id}")

    # Demande de publication à l'admin depuis la modale du sticker perso
    fresh_view |> element("#custom-creation-tile-#{custom.sticker_id}") |> render_click()
    assert has_element?(fresh_view, "#custom-share-publish-box")
    assert has_element?(fresh_view, "#copy-custom-share-link")

    assert has_element?(
             fresh_view,
             ~s(#custom-share-publish-box #download-custom-png-link[download][href="#{custom.rendered_image_path}"])
           )

    fresh_view
    |> form("#request-publish-form", %{"category" => "general"})
    |> render_submit()

    assert has_element?(fresh_view, "#custom-publish-pending-badge")
    assert StickerShop.CustomStickers.get_by_token(token).publish_status == "pending"

    # Lien de partage direct /s/:token ouvre directement la modale pour commander le sticker partagé
    {:ok, shared_view, _html} = live(conn, ~p"/s/#{token}")
    assert has_element?(shared_view, "#sticker-order-modal")
    assert has_element?(shared_view, "#custom-share-publish-box")

    assert has_element?(
             shared_view,
             ~s(#custom-share-publish-box #download-custom-png-link[download][href="#{custom.rendered_image_path}"])
           )

    shared_view |> element("#modal-quick-add-btn") |> render_click()
    assert has_element?(shared_view, "#cart-count", "1")
  end

  test "unknown shared custom token redirects safely to /boutique", %{conn: conn} do
    assert {:error, {:live_redirect, %{to: "/boutique", flash: %{"error" => _}}}} =
             live(conn, ~p"/s/unknown-token-123456")
  end

  test "expired custom sticker link redirects with 7-day expiration notice", %{conn: conn} do
    alias StickerShop.Repo
    alias StickerShop.CustomStickers.CustomSticker

    png_bytes =
      <<137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0, 0, 0, 1, 8,
        6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 10, 73, 68, 84, 84, 120, 156, 99, 0, 1, 0, 0, 5, 0,
        1, 13, 10, 45, 180, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130>>

    {:ok, %{custom_sticker: custom}} =
      StickerShop.CustomStickers.create_custom_sticker(%{
        "top_text" => "EXPIRE",
        "image_data_url" => "data:image/png;base64," <> Base.encode64(png_bytes)
      })

    on_exit(fn ->
      StickerShop.Catalog.ImageOptimizer.remove_uploaded_sticker(custom.source_image_path)
      StickerShop.Catalog.ImageOptimizer.remove_uploaded_sticker(custom.rendered_image_path)
    end)

    eight_days_ago = DateTime.utc_now() |> DateTime.add(-8, :day) |> DateTime.truncate(:second)
    import Ecto.Query

    Repo.update_all(from(c in CustomSticker, where: c.id == ^custom.id),
      set: [inserted_at: eight_days_ago]
    )

    assert {:error, {:live_redirect, %{to: "/boutique", flash: %{"error" => msg}}}} =
             live(conn, ~p"/s/#{custom.public_token}")

    assert msg =~ "expiré"
  end

  test "every public sticker has a unique /s/:share_token link opening its modal", %{
    conn: conn,
    phoenix: phoenix
  } do
    {:ok, view, _html} = live(conn, ~p"/s/#{phoenix.share_token}")

    assert has_element?(view, "#sticker-order-modal")
    assert has_element?(view, "#sticker-dimensions-#{phoenix.id}")
    assert has_element?(view, ~s(#share-sticker-btn[data-share-path="/s/#{phoenix.share_token}"]))

    view |> element("#modal-quick-add-btn") |> render_click()
    assert has_element?(view, "#cart-count", "1")

    view |> element("#close-sticker-modal-btn") |> render_click()
    assert_patch(view, ~p"/boutique")
    refute has_element?(view, "#sticker-order-modal")
  end

  test "shared link of a protected sticker requires the category password first", %{
    conn: conn,
    bicus_sam: bicus_sam
  } do
    {:ok, view, html} = live(conn, ~p"/s/#{bicus_sam.share_token}")

    assert has_element?(view, "#bicus-password-modal")
    refute has_element?(view, "#sticker-order-modal")
    refute html =~ bicus_sam.name

    # Mauvais mot de passe -> toujours rien d'affiché
    view |> form("#bicus-password-modal form", %{"password" => "nope"}) |> render_submit()
    refute has_element?(view, "#sticker-order-modal")

    # Bon mot de passe -> ouverture immédiate du sticker
    view |> form("#bicus-password-modal form", %{"password" => "bicus123"}) |> render_submit()
    assert has_element?(view, "#sticker-order-modal")
    assert has_element?(view, "#sticker-dimensions-#{bicus_sam.id}")
  end

  test "cancelling the password modal on a protected shared link goes back home", %{
    conn: conn,
    bicus_sam: bicus_sam
  } do
    {:ok, view, _html} = live(conn, ~p"/s/#{bicus_sam.share_token}")
    assert has_element?(view, "#bicus-password-modal")

    view |> element("#bicus-password-modal button", "Annuler") |> render_click()
    assert_patch(view, ~p"/boutique")
    refute has_element?(view, "#bicus-password-modal")
    refute has_element?(view, "#sticker-order-modal")
  end

  test "text boldness slider exists and boldness is persisted with a created-banner", %{
    conn: conn
  } do
    png_bytes =
      <<137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0, 0, 0, 1, 8,
        6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 10, 73, 68, 84, 84, 120, 156, 99, 0, 1, 0, 0, 5, 0,
        1, 13, 10, 45, 180, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130>>

    {:ok, view, _html} = live(conn, ~p"/creer")
    assert has_element?(view, "#custom-text-sliders #custom-text-boldness")

    render_hook(view, "create_custom_sticker", %{
      "top_text" => "GRAS",
      "bottom_text" => "TEST",
      "text_boldness" => 3,
      "image_data_url" => "data:image/png;base64," <> Base.encode64(png_bytes),
      "format" => "standard_6x6",
      "quantity" => 1
    })

    assert_push_event(view, "custom_sticker_saved", %{token: token})
    assert has_element?(view, "#custom-created-banner")
    [custom] = StickerShop.CustomStickers.list_by_tokens([token])
    assert custom.text_boldness == 3

    on_exit(fn ->
      StickerShop.Catalog.ImageOptimizer.remove_uploaded_sticker(custom.source_image_path)
      StickerShop.Catalog.ImageOptimizer.remove_uploaded_sticker(custom.rendered_image_path)
    end)
  end

  test "orders a sticker with a custom proportional size and live price calculation", %{
    conn: conn,
    phoenix: phoenix
  } do
    {:ok, view, _html} = live(conn, ~p"/boutique")

    view |> element("#sticker-tile-#{phoenix.id}") |> render_click()
    assert has_element?(view, "#sticker-#{phoenix.id}-format-custom")

    view |> element("#sticker-#{phoenix.id}-format-custom") |> render_click()
    assert has_element?(view, "#custom-size-panel-#{phoenix.id}")
    assert has_element?(view, "#sticker-price-#{phoenix.id}", "0,30 €")
    assert has_element?(view, "#sticker-dimensions-#{phoenix.id}", "8×8 cm")

    # Passe à 12 cm (120 mm) -> 144 cm² -> 0,70 €
    view
    |> form("#custom-size-form-#{phoenix.id}", %{"size_mm" => "120"})
    |> render_change()

    assert has_element?(view, "#sticker-price-#{phoenix.id}", "0,70 €")
    assert has_element?(view, "#sticker-dimensions-#{phoenix.id}", "12×12 cm")

    view |> element("#modal-quick-add-btn") |> render_click()
    assert has_element?(view, "#cart-count", "1")
    assert has_element?(view, "#cart-total", "0,70 €")

    # Valide la commande
    view
    |> form("#checkout-form",
      checkout: %{first_name: "Léo", last_name: "Mesure", email: "leo@example.com"}
    )
    |> render_submit()

    assert [order] = Orders.list_orders()
    assert order.total_cents == 70
    assert [item] = order.order_items
    assert item.format == "custom_120mm"
    assert item.width_mm == 120
    assert item.height_mm == 120
    assert item.unit_price_cents == 70
  end

  test "renders text outline controls, connection banner, draft reset and 20c price for 5cm custom size",
       %{conn: conn, phoenix: phoenix} do
    {:ok, view, _html} = live(conn, ~p"/creer")

    assert has_element?(view, "#custom-text-outline-options")
    assert has_element?(view, "#custom-text-outline-rainbow")
    assert has_element?(view, "#custom-text-outline-color")
    assert has_element?(view, "#custom-text-outline-width")
    assert has_element?(view, "#custom-connection-banner")
    assert has_element?(view, "#custom-reset-draft-btn")

    # Vérifie en boutique que 4 cm = 0,15 € mais 5 cm = 0,20 €
    {:ok, shop_view, _html} = live(conn, ~p"/boutique")
    shop_view |> element("#sticker-tile-#{phoenix.id}") |> render_click()
    shop_view |> element("#sticker-#{phoenix.id}-format-custom") |> render_click()

    shop_view
    |> form("#custom-size-form-#{phoenix.id}", %{"size_mm" => "40"})
    |> render_change()

    assert has_element?(shop_view, "#sticker-price-#{phoenix.id}", "0,15 €")

    shop_view
    |> form("#custom-size-form-#{phoenix.id}", %{"size_mm" => "50"})
    |> render_change()

    assert has_element?(shop_view, "#sticker-price-#{phoenix.id}", "0,20 €")
  end

  test "navigates to /galerie, filters art/preorder items, switches photos and enforces stock limit in unified cart",
       %{conn: conn, phoenix: phoenix} do
    {:ok, lino} =
      Catalog.create_sticker(%{
        name: "Linogravure Chat",
        product_type: "art",
        unit_price_cents: 1200,
        stock_quantity: 2,
        preorder: true,
        preorder_note: "Remise mi-janvier",
        technique: "Lino sur papier 250g",
        dimensions_label: "A4",
        edition_label: "Série /10",
        description: "Gravure faite main.",
        image_path: "/images/insantifa.png",
        extra_images: ["/images/hero_logo.png"]
      })

    {:ok, landing_view, _html} = live(conn, ~p"/")
    assert has_element?(landing_view, "#landing-gallery-cta")
    assert has_element?(landing_view, "#nav-gallery-link")
    assert has_element?(landing_view, "#mobile-nav-gallery-link")

    # Vérifie d'abord la navigation /boutique -> ajout sticker -> puis /galerie via patch (panier unifié)
    landing_view |> element("#landing-shop-cta") |> render_click()
    assert_patch(landing_view, ~p"/boutique")
    landing_view |> element("#sticker-tile-#{phoenix.id}") |> render_click()
    landing_view |> element("#modal-quick-add-btn") |> render_click()
    landing_view |> element("#close-sticker-modal-btn") |> render_click()
    assert has_element?(landing_view, "#cart-count", "1")

    # Passe sur /galerie via patch depuis la navbar sans perdre le panier
    landing_view |> element("#nav-gallery-link") |> render_click()
    assert_patch(landing_view, ~p"/galerie")
    assert has_element?(landing_view, "#cart-count", "1")

    assert has_element?(landing_view, "#merch-tile-#{lino.id}")
    landing_view |> element("#gallery-filter-preorder") |> render_click()
    assert has_element?(landing_view, "#merch-tile-#{lino.id}")

    # Ouvre la fiche produit riche avec multi-photos
    landing_view |> element("#merch-tile-#{lino.id}") |> render_click()
    assert has_element?(landing_view, "#merch-modal-details")
    assert has_element?(landing_view, "#modal-photo-thumb-1")
    landing_view |> element("#modal-photo-thumb-1") |> render_click()

    # Ajoute 2 exemplaires (plafonné au stock = 2) -> total panier unifié = 3
    landing_view |> element("#modal-quick-add-btn") |> render_click()
    landing_view |> element("#sticker-inc-#{lino.id}") |> render_click()
    assert has_element?(landing_view, "#sticker-qty-#{lino.id}", "2")
    assert has_element?(landing_view, "#cart-count", "3")
  end

  test "restores persisted cart via restore_cart event, clamps to stock, ignores inactive items and pushes cart_updated",
       %{conn: conn, phoenix: phoenix} do
    {:ok, lino} =
      Catalog.create_sticker(%{
        name: "Lino Stock 2",
        product_type: "art",
        unit_price_cents: 1000,
        stock_quantity: 2,
        image_path: "/images/insantifa.png"
      })

    {:ok, inactive} =
      Catalog.create_sticker(%{
        name: "Inactif",
        unit_price_cents: 20,
        image_path: "/images/stickers/hex.svg",
        width_mm: 60,
        height_mm: 60,
        active: false
      })

    {:ok, view1, _html} = live(conn, ~p"/boutique")
    view1 |> element("#sticker-tile-#{phoenix.id}") |> render_click()
    view1 |> element("#modal-quick-add-btn") |> render_click()

    assert_push_event(view1, "cart_updated", %{
      items: [%{sticker_id: phoenix_id, format: "standard_6x6", quantity: 1}]
    })

    assert phoenix_id == phoenix.id

    # Nouvelle session : restaure depuis le payload localStorage
    {:ok, view2, _html} = live(conn, ~p"/boutique")

    render_hook(view2, "restore_cart", %{
      "items" => [
        %{"sticker_id" => phoenix.id, "format" => "standard_6x6", "quantity" => 2},
        %{"sticker_id" => lino.id, "format" => "standard_6x6", "quantity" => 9},
        %{"sticker_id" => inactive.id, "format" => "standard_6x6", "quantity" => 1}
      ],
      "promo_code" => nil
    })

    # 2 phoenix + 2 linos (plafonné au stock 2), inactive ignoré -> 4 articles
    assert has_element?(view2, "#cart-count", "4")

    view2
    |> form("#checkout-form",
      checkout: %{first_name: "Nora", last_name: "Cart", email: "nora@example.com"}
    )
    |> render_submit()

    assert_push_event(view2, "cart_updated", %{items: [], promo_code: nil})
  end

  test "root layout loads app.js as an ES module for code splitting", %{conn: conn} do
    conn = get(conn, ~p"/")
    body = html_response(conn, 200)
    assert body =~ ~s(type="module")
    assert body =~ ~s(/assets/js/app.js)
  end

  test "selects a unique lino print variant and custom free price in /galerie and completes order",
       %{conn: conn} do
    {:ok, lino} =
      Catalog.create_sticker(%{
        name: "Lino Série Unique",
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

    {:ok, [v1, v2]} =
      Catalog.create_variants_for_sticker(lino, [
        "/images/stickers/phoenix.svg",
        "/images/stickers/elixir.svg"
      ])

    # Marquer v1 vendu pour vérifier l'affichage grisé "Vendu"
    {:ok, _} = Catalog.toggle_variant_sold(v1)

    {:ok, view, _html} = live(conn, ~p"/galerie")
    assert has_element?(view, "#merch-tile-#{lino.id}", "1/2 dispos")
    assert has_element?(view, "#merch-tile-#{lino.id}", "Prix libre")

    view |> element("#merch-tile-#{lino.id}") |> render_click()
    assert has_element?(view, "#modal-variants-grid")
    assert has_element?(view, "#modal-variant-btn-#{v1.id}", "Vendu")
    assert has_element?(view, "#free-price-picker")

    # Sélectionne v1 (vendu) -> bouton désactivé
    view |> element("#modal-variant-btn-#{v1.id}") |> render_click()
    assert has_element?(view, "#modal-sold-out-btn", "Exemplaire déjà vendu")

    # Sélectionne v2 (disponible) et choisit un montant libre de 18.00 €
    view |> element("#modal-variant-btn-#{v2.id}") |> render_click()

    view
    |> form("#free-price-form-#{lino.id}", price_euros: "18.00")
    |> render_change()

    assert has_element?(view, "#sticker-price-#{lino.id}", "18,00 €")
    view |> element("#modal-quick-add-btn") |> render_click()

    assert has_element?(view, "#cart-count", "1")
    assert has_element?(view, "#cart-total", "18,00 €")

    view
    |> form("#checkout-form",
      checkout: %{first_name: "Mila", last_name: "Lino", email: "mila@example.com"}
    )
    |> render_submit()

    assert [order] = Orders.list_orders()
    assert order.total_cents == 1800
    assert [item] = order.order_items
    assert item.variant_id == v2.id
    assert item.variant_label == "Tirage #2"
    assert Catalog.get_variant!(v2.id).stock_quantity == 0
  end

  test "displays non-purchasable Presentation cover tile when cover differs from variants", %{
    conn: conn
  } do
    {:ok, lino} =
      Catalog.create_sticker(%{
        name: "Lino Couverture",
        product_type: "art",
        unit_price_cents: 1500,
        unique_variants: true,
        image_path: "/images/hero_logo.png",
        width_mm: 200,
        height_mm: 200,
        single_size_only: true
      })

    {:ok, [v1]} = Catalog.create_variants_for_sticker(lino, ["/images/stickers/phoenix.svg"])

    {:ok, view, _html} = live(conn, ~p"/galerie")
    assert has_element?(view, ~s(#merch-tile-#{lino.id} img[src="/images/hero_logo.png"]))
    view |> element("#merch-tile-#{lino.id}") |> render_click()

    assert has_element?(view, "#modal-variant-cover-btn", "Présentation")
    assert has_element?(view, "#modal-quick-add-btn")

    view |> element("#modal-variant-cover-btn") |> render_click()
    assert has_element?(view, "#modal-pick-variant-hint")
    refute has_element?(view, "#modal-quick-add-btn")

    view |> element("#modal-variant-btn-#{v1.id}") |> render_click()
    assert has_element?(view, "#modal-quick-add-btn")
  end

  test "gallery search, sort, available-only filter, fullscreen lightbox, keyboard navigation, distinct cart variant DOM IDs, /galerie/:token OG tags, and live PubSub stock updates",
       %{conn: conn, phoenix: phoenix} do
    {:ok, lino} =
      Catalog.create_sticker(%{
        name: "Lino Alpha",
        product_type: "art",
        unit_price_cents: 1500,
        unique_variants: true,
        technique: "Linogravure",
        image_path: "/images/insantifa.png"
      })

    {:ok, [v1, v2]} =
      Catalog.create_variants_for_sticker(lino, [
        "/images/insantifa.png",
        "/images/hero_logo.png"
      ])

    {:ok, sold_out_poster} =
      Catalog.create_sticker(%{
        name: "Affiche Épuisée",
        product_type: "art",
        unit_price_cents: 2500,
        stock_quantity: 0,
        image_path: "/images/hero_logo.png"
      })

    # 1. /galerie pleine largeur quand panier vide + filtres recherche/dispo/tri
    {:ok, view, _html} = live(conn, ~p"/galerie")
    assert has_element?(view, "#merch-tile-#{lino.id}")
    assert has_element?(view, "#merch-tile-#{sold_out_poster.id}")
    refute has_element?(view, "#checkout-panel")

    view |> element("#gallery-available-toggle") |> render_click()
    assert has_element?(view, "#merch-tile-#{lino.id}")
    refute has_element?(view, "#merch-tile-#{sold_out_poster.id}")

    view
    |> form("#gallery-search-form", query: "Alpha")
    |> render_change()

    assert has_element?(view, "#merch-tile-#{lino.id}")

    view
    |> form("#gallery-sort-form", sort: "price_asc")
    |> render_change()

    assert has_element?(view, "#merch-tile-#{lino.id}")

    # 2. Ouverture fiche + Lightbox plein écran + ArrowRight navigue dans les tirages (pas dans les stickers)
    view |> element("#merch-tile-#{lino.id}") |> render_click()
    assert has_element?(view, "#sticker-order-modal", "Tirage #1")

    view |> element("#open-lightbox-btn") |> render_click()
    assert has_element?(view, "#merch-lightbox-modal")

    view
    |> element("#sticker-order-modal")
    |> render_keydown(%{"key" => "ArrowRight"})

    assert has_element?(view, "#sticker-order-modal", "Tirage #2")
    refute has_element?(view, "#sticker-price-#{phoenix.id}")

    view
    |> element("#sticker-order-modal")
    |> render_keydown(%{"key" => "Escape"})

    # Escape ferme d'abord la lightbox tout en gardant la fiche ouverte
    refute has_element?(view, "#merch-lightbox-modal")
    assert has_element?(view, "#sticker-order-modal")

    # 3. Ajout de 2 tirages uniques différents -> 2 IDs DOM distincts dans le panier
    view |> element("#modal-quick-add-btn") |> render_click()
    view |> element("#modal-variant-btn-#{v1.id}") |> render_click()
    view |> element("#modal-quick-add-btn") |> render_click()

    assert has_element?(view, "#cart-line-#{lino.id}-variant_#{v1.id}")
    assert has_element?(view, "#cart-line-#{lino.id}-variant_#{v2.id}")
    assert has_element?(view, "#cart-count", "2")

    # 4. Mise à jour temps réel via PubSub quand v1 est vendu ailleurs
    {:ok, _} = Catalog.toggle_variant_sold(v1)
    assert has_element?(view, "#modal-variant-btn-#{v1.id}", "Vendu")

    # 5. Lien direct /galerie/:token avec balises OpenGraph
    html = conn |> get(~p"/galerie/#{lino.share_token}") |> html_response(200)
    assert html =~ ~s(property="og:title" content="Lino Alpha")
    assert html =~ ~s(property="og:image")
  end

  test "handles :catalog_updated without crashing when a cart item is deactivated and closes modal on patch",
       %{conn: conn, phoenix: phoenix} do
    {:ok, view, _html} = live(conn, ~p"/boutique")

    view |> element("#sticker-tile-#{phoenix.id}") |> render_click()
    view |> element("#modal-quick-add-btn") |> render_click()
    assert has_element?(view, "#cart-count", "1")

    # Admin adds a new sticker and deactivates Phoenix while it is in the shopper's cart
    {:ok, fresh} =
      Catalog.create_sticker(%{
        name: "Nouveau Live",
        category: "general",
        unit_price_cents: 20,
        image_path: "/images/stickers/phoenix.svg",
        width_mm: 60,
        height_mm: 60
      })

    {:ok, _} = Catalog.toggle_sticker_active(phoenix)

    assert has_element?(view, "#sticker-tile-#{fresh.id}")
    refute has_element?(view, "#sticker-tile-#{phoenix.id}")
    assert has_element?(view, "#cart-count", "0")
    refute has_element?(view, "#sticker-order-modal")

    # Open shared sticker modal then patch to /galerie -> modal closes cleanly
    {:ok, shared_view, _html} = live(conn, ~p"/s/#{fresh.share_token}")
    assert has_element?(shared_view, "#sticker-order-modal")
    shared_view |> element("#nav-gallery-link") |> render_click()
    assert_patch(shared_view, ~p"/galerie")
    refute has_element?(shared_view, "#sticker-order-modal")
  end

  test "places a postal order with shipping estimate, hides cash, validates address and shows confirmation",
       %{conn: conn, phoenix: phoenix} do
    {:ok, view, _html} = live(conn, ~p"/boutique")

    view |> element("#sticker-tile-#{phoenix.id}") |> render_click()
    view |> element("#sticker-inc-#{phoenix.id}") |> render_click()
    view |> element("#close-sticker-modal-btn") |> render_click()

    assert has_element?(view, "#checkout-total", "0,20 €")
    refute has_element?(view, "#postal-shipping-fields")

    view |> element("#delivery-method-postal") |> render_click()
    assert has_element?(view, "#postal-shipping-fields")
    assert has_element?(view, "#checkout-shipping", "1,52 €")
    assert has_element?(view, "#checkout-total", "1,72 €")

    refute has_element?(
             view,
             ~s(#checkout-form select[name="checkout[payment_method]"] option[value="cash"])
           )

    # Missing address blocks submission
    view
    |> form("#checkout-form",
      checkout: %{
        first_name: "Lina",
        last_name: "Poste",
        email: "lina@example.com",
        payment_method: "wero",
        shipping_address: "",
        shipping_postal_code: "",
        shipping_city: ""
      }
    )
    |> render_submit()

    refute has_element?(view, "#order-confirmation")
    assert Orders.list_orders() == []

    # Valid postal checkout
    view
    |> form("#checkout-form",
      checkout: %{
        first_name: "Lina",
        last_name: "Poste",
        email: "lina@example.com",
        payment_method: "wero",
        shipping_address: "10 rue Victor Hugo",
        shipping_address_complement: "Bât B",
        shipping_postal_code: "31000",
        shipping_city: "Toulouse",
        shipping_country: "France"
      }
    )
    |> render_submit()

    assert has_element?(view, "#order-confirmation")
    assert has_element?(view, "#confirmation-shipping-address", "10 rue Victor Hugo")
    assert has_element?(view, "#confirmation-shipping-address", "1,52 €")
    refute has_element?(view, "#payment-methods-box", "Cash (Espèces)")

    assert [order] = Orders.list_orders()
    assert order.delivery_method == "postal"
    assert order.shipping_cents == 152
    assert order.total_cents == 172
    assert order.shipping_city == "Toulouse"
    assert order.shipping_country == "France"
  end
end
