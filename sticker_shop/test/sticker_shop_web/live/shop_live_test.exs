defmodule StickerShopWeb.ShopLiveTest do
  use StickerShopWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias StickerShop.Catalog
  alias StickerShop.Orders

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

  test "renders compact grid with general stickers, admin button and hides bicus stickers by default",
       %{
         conn: conn,
         phoenix: phoenix,
         hex: hex,
         bicus_sam: bicus_sam
       } do
    {:ok, view, _html} = live(conn, ~p"/")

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
    {:ok, view, _html} = live(conn, ~p"/")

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
    {:ok, view, _html} = live(conn, ~p"/")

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
    {:ok, view, _html} = live(conn, ~p"/")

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

    # Ajout de 2 standards 6x6
    view |> element("#sticker-inc-#{phoenix.id}") |> render_click()
    view |> element("#sticker-inc-#{phoenix.id}") |> render_click()
    assert has_element?(view, "#cart-line-#{phoenix.id}-standard_6x6")

    # Vérifie le badge quantité sur la vignette en arrière-plan
    assert has_element?(view, "#tile-qty-#{phoenix.id}", "×3")

    # Total panier = 2,50 + 2 * 0,20 = 2,90 €
    assert has_element?(view, "#cart-count", "3")
    assert has_element?(view, "#cart-total", "2,90 €")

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
    {:ok, view, _html} = live(conn, ~p"/")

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
    {:ok, view, _html} = live(conn, ~p"/")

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
    {:ok, view, _html} = live(conn, ~p"/")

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
    {:ok, view, _html} = live(conn, ~p"/")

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
    {:ok, view, _html} = live(conn, ~p"/")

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
    {:ok, view, _html} = live(conn, ~p"/")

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

    {:ok, view, _html} = live(conn, ~p"/")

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

    {:ok, view, html} = live(conn, ~p"/")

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
end
