defmodule StickerShopWeb.Shop.CartComponents do
  @moduledoc false
  use StickerShopWeb, :html

  import StickerShopWeb.Shop.Helpers

  alias StickerShop.Catalog
  alias StickerShop.Orders
  alias StickerShop.Orders.Order

  attr :applied_promo_code, :any, required: true
  attr :cart_count, :any, required: true
  attr :cart_discount_cents, :any, required: true
  attr :cart_lines, :any, required: true
  attr :cart_promo_label, :any, required: true
  attr :cart_shipping_cents, :any, default: 0
  attr :cart_subtotal_cents, :any, required: true
  attr :cart_total_cents, :any, required: true
  attr :cart_upsell_hints, :any, required: true
  attr :delivery_method, :any, default: "pickup"
  attr :form, :any, required: true
  attr :live_action, :any, default: :index
  attr :mobile_cart_open, :any, required: true
  attr :payment_info, :any, required: true
  attr :placed_order, :any, required: true
  attr :promo_code_input, :any, required: true
  attr :promo_feedback, :any, required: true
  attr :shipping_rates, :any, default: %{stickers_cents: 152, merch_cents: 310}

  def cart_drawer_and_sidebar(assigns) do
    ~H"""
    <div
      :if={@mobile_cart_open}
      id="mobile-cart-backdrop"
      class="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs lg:hidden"
      phx-click="close_cart_drawer"
      aria-hidden="true"
    />

    <!-- Panier & Validation unique : tiroir plein confort sur mobile, colonne fixe sur desktop -->
    <aside
      id="checkout-panel"
      class={[
        "border border-zinc-200/80 bg-white p-5 dark:border-zinc-800 dark:bg-zinc-900",
        if(@mobile_cart_open,
          do:
            "fixed inset-x-0 bottom-0 z-50 max-h-[90dvh] overflow-y-auto rounded-t-3xl shadow-2xl lg:static lg:inset-auto lg:z-auto lg:sticky lg:top-24 lg:max-h-none lg:rounded-3xl lg:shadow-sm",
          else: "hidden lg:block lg:sticky lg:top-24 rounded-3xl shadow-sm"
        )
      ]}
    >
      <div class="mx-auto mb-3 h-1 w-10 rounded-full bg-zinc-300 dark:bg-zinc-700 lg:hidden" />

      <%= if @placed_order do %>
        <% order_type = Orders.order_content_type(@placed_order) %>
        <div id="order-confirmation" class="space-y-4">
          <div class="flex items-start justify-between gap-3">
            <div class="flex items-center gap-3">
              <div class="flex size-11 shrink-0 items-center justify-center rounded-2xl bg-emerald-50 text-emerald-700 dark:bg-emerald-950 dark:text-emerald-300">
                <.icon name="hero-check-circle" class="size-6" />
              </div>
              <div>
                <h2 class="text-lg font-bold tracking-tight text-zinc-900 dark:text-zinc-50">
                  Commande #{@placed_order.id} confirmée !
                </h2>
                <p class="text-xs text-emerald-700 dark:text-emerald-400">
                  Un email récapitulatif a été envoyé à {@placed_order.customer_email}
                </p>
              </div>
            </div>

            <button
              type="button"
              phx-click="close_cart_drawer"
              aria-label="Fermer le tiroir"
              class="rounded-xl p-1.5 text-zinc-400 hover:bg-zinc-100 hover:text-zinc-700 dark:hover:bg-zinc-800 lg:hidden"
            >
              <.icon name="hero-x-mark" class="size-5" />
            </button>
          </div>

          <p class="text-sm leading-6 text-zinc-600 dark:text-zinc-400">
            Merci <strong class="text-zinc-900 dark:text-zinc-100">{@placed_order.customer_name}</strong>.
            Ta commande d'un montant total de
            <span class="font-bold text-zinc-900 dark:text-zinc-100">
              {Catalog.format_price_cents(@placed_order.total_cents)}
            </span>
            <%= cond do %>
              <% Order.postal?(@placed_order) -> %>
                est transmise à l'atelier pour un envoi postal. Tu recevras un mail dès qu'elle sera prête, puis lors de son expédition !
              <% order_type in [:merch_only, :mixed] -> %>
                est transmise à l'atelier. Tu recevras un nouveau mail dès que ta commande sera prête !
              <% true -> %>
                est transmise à l'atelier. Tu recevras un nouveau mail dès que les stickers seront imprimés !
            <% end %>
          </p>

          <div
            :if={Order.postal?(@placed_order)}
            id="confirmation-shipping-address"
            class="rounded-2xl border border-indigo-200 bg-indigo-50/70 p-3.5 text-xs dark:border-indigo-900/60 dark:bg-indigo-950/35"
          >
            <div class="flex items-center justify-between gap-2">
              <span class="font-bold uppercase tracking-wider text-indigo-900 dark:text-indigo-200">
                Envoi postal
              </span>
              <span class="font-semibold tabular-nums text-indigo-800 dark:text-indigo-300">
                Port estimé : {Catalog.format_price_cents(@placed_order.shipping_cents || 0)}
              </span>
            </div>
            <p class="mt-2 whitespace-pre-line font-medium leading-5 text-indigo-950 dark:text-indigo-100">
              {Order.formatted_shipping_address(@placed_order)}
            </p>
            <p class="mt-1.5 text-[11px] text-indigo-800/80 dark:text-indigo-300/80">
              Tarif indicatif lettre simple ({Catalog.format_price_cents(
                @shipping_rates.stickers_cents
              )} ≤ 20 g · {Catalog.format_price_cents(@shipping_rates.merch_cents)} ≤ 100 g), ajusté selon le poids réel.
            </p>
          </div>

          <!-- Encart Moyens de paiement possibles -->
          <div
            id="payment-methods-box"
            class="rounded-2xl border border-zinc-200 bg-zinc-50/80 p-4 text-xs dark:border-zinc-800 dark:bg-zinc-800/50"
          >
            <h3 class="font-bold uppercase tracking-wider text-zinc-700 dark:text-zinc-200">
              Moyens de paiement possibles
            </h3>
            <ul class="mt-2.5 space-y-2 text-zinc-600 dark:text-zinc-300">
              <li :if={not Order.postal?(@placed_order)} class="flex items-start gap-2">
                <.icon
                  name="hero-banknotes"
                  class="mt-0.5 size-4 shrink-0 text-emerald-600 dark:text-emerald-400"
                />
                <span>
                  <strong class="text-zinc-900 dark:text-white">Cash (Espèces) :</strong>
                  {if order_type == :stickers_only,
                    do: "lors de la remise en main propre des stickers.",
                    else: "lors de la remise en main propre."}
                </span>
              </li>
              <li class="flex items-start gap-2">
                <.icon
                  name="hero-device-phone-mobile"
                  class="mt-0.5 size-4 shrink-0 text-sky-600 dark:text-sky-400"
                />
                <span>
                  <strong class="text-zinc-900 dark:text-white">Wero :</strong>
                  paiement mobile instantané
                  <%= if is_binary(@payment_info.wero_phone) and String.trim(@payment_info.wero_phone) != "" do %>
                    au
                    <strong class="text-zinc-900 dark:text-white">{@payment_info.wero_phone}</strong>
                  <% end %>
                  (indique <em>Commande #{@placed_order.id}</em>).
                </span>
              </li>
              <li class="flex items-start gap-2">
                <.icon
                  name="hero-building-library"
                  class="mt-0.5 size-4 shrink-0 text-amber-600 dark:text-amber-400"
                />
                <span>
                  <strong class="text-zinc-900 dark:text-white">Virement (RIB) :</strong>
                  je t'envoie mon RIB moi-même sur simple demande.
                </span>
              </li>
            </ul>
          </div>

          <button
            id="shop-again"
            type="button"
            phx-click="shop_again"
            class="inline-flex w-full items-center justify-center rounded-xl bg-zinc-900 px-4 py-2.5 text-sm font-semibold text-white transition hover:bg-zinc-700 dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-200"
          >
            <%= case order_type do %>
              <% :merch_only -> %>
                Retourner à la galerie
              <% :mixed -> %>
                Continuer mes achats
              <% _ -> %>
                Commander d'autres stickers
            <% end %>
          </button>
        </div>
      <% else %>
        <div class="flex items-center justify-between gap-2">
          <div class="flex items-center gap-2">
            <h2 class="text-lg font-bold tracking-tight text-zinc-900 dark:text-zinc-50">
              Panier
            </h2>
            <span class="rounded-full bg-zinc-100 px-2.5 py-0.5 text-xs font-semibold tabular-nums text-zinc-700 dark:bg-zinc-800 dark:text-zinc-300">
              {@cart_count} article(s)
            </span>
          </div>

          <button
            id="close-cart-drawer-btn"
            type="button"
            phx-click="close_cart_drawer"
            aria-label="Fermer le panier"
            class="rounded-xl p-1.5 text-zinc-400 hover:bg-zinc-100 hover:text-zinc-700 dark:hover:bg-zinc-800 dark:hover:text-zinc-200 lg:hidden"
          >
            <.icon name="hero-x-mark" class="size-5" />
          </button>
        </div>
        <p class="mt-1 text-xs text-zinc-500">
          Pas de compte requis : tu recevras le récapitulatif et le suivi d'impression par mail.
        </p>

        <ul id="cart-lines" class="mt-4 max-h-60 space-y-2.5 overflow-y-auto pr-1">
          <li
            :if={@cart_lines == []}
            id="cart-empty"
            class="rounded-2xl bg-zinc-50 px-3.5 py-5 text-center text-sm text-zinc-500 dark:bg-zinc-800/60"
          >
            {if @live_action in [:gallery, :shared_merch],
              do: "Ton panier est vide. Touche une pièce pour l'ajouter !",
              else: "Ton panier est vide. Touche un sticker pour l'ajouter !"}
          </li>
          <li
            :for={line <- @cart_lines}
            id={"cart-line-#{line.sticker.id}-#{Map.get(line, :format_id) || line.format.id}"}
            class="flex items-center justify-between gap-2.5 rounded-2xl border border-zinc-100 bg-zinc-50/70 p-2.5 text-sm dark:border-zinc-800 dark:bg-zinc-800/40"
          >
            <% line_img = Map.get(line, :image_path) || line.sticker.image_path %>
            <% line_fmt_id = Map.get(line, :format_id) || line.format.id %>
            <% line_max_qty =
              cond do
                Map.get(line, :variant) != nil -> line.variant.stock_quantity || 1
                is_integer(line.sticker.stock_quantity) -> line.sticker.stock_quantity
                true -> 99
              end %>
            <img
              src={Catalog.thumbnail_path(line_img)}
              onerror={"this.onerror=null;this.src='#{line_img}'"}
              alt={line.sticker.name}
              loading="lazy"
              decoding="async"
              class="size-10 shrink-0 rounded-xl bg-white p-1 object-contain shadow-2xs dark:bg-zinc-900"
            />
            <div class="min-w-0 flex-1">
              <p class="truncate text-xs font-bold text-zinc-900 dark:text-zinc-100">
                {line.sticker.name}
              </p>
              <p class="truncate text-[11px] text-zinc-500">
                <%= if is_binary(Map.get(line, :variant_label)) and line.variant_label != "" do %>
                  <span class="font-semibold text-violet-700 dark:text-violet-300">
                    {line.variant_label}
                  </span>
                <% else %>
                  {Map.get(line.format, :short_label, line.format.label)} ({line.format.dimensions_label})
                <% end %>
                <%= if Map.get(line.sticker, :pay_what_you_want, false) do %>
                  <span class="ml-1 inline-flex items-center rounded-full bg-emerald-100 px-1.5 py-0.5 text-[9px] font-bold text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300">
                    Prix libre
                  </span>
                <% end %>
                <%= if Map.get(line.sticker, :preorder, false) do %>
                  <span class="ml-1 inline-flex items-center rounded-full bg-amber-100 px-1.5 py-0.5 text-[9px] font-bold text-amber-800 dark:bg-amber-950 dark:text-amber-300">
                    Prévente
                  </span>
                <% end %>
                <%= if line.discount_percent > 0 do %>
                  <span class="ml-1 inline-flex items-center rounded-full bg-emerald-100 px-1.5 py-0.5 text-[9px] font-bold text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300">
                    -{line.discount_percent}%
                  </span>
                <% end %>
              </p>
              <div class="mt-1 flex items-center gap-1.5">
                <button
                  id={"cart-dec-#{line.sticker.id}-#{line_fmt_id}"}
                  type="button"
                  phx-click="dec"
                  phx-value-id={line.sticker.id}
                  phx-value-format={line_fmt_id}
                  class="flex size-5 items-center justify-center rounded-md border border-zinc-200 bg-white text-zinc-600 transition-transform duration-150 hover:scale-110 hover:bg-zinc-100 active:scale-75 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-300"
                  aria-label="Moins"
                >
                  <.icon name="hero-minus" class="size-3" />
                </button>
                <span class="min-w-4 text-center text-xs font-semibold tabular-nums">
                  {line.quantity}
                </span>
                <button
                  id={"cart-inc-#{line.sticker.id}-#{line_fmt_id}"}
                  type="button"
                  phx-click="inc"
                  phx-value-id={line.sticker.id}
                  phx-value-format={line_fmt_id}
                  disabled={line.quantity >= line_max_qty}
                  class="flex size-5 items-center justify-center rounded-md border border-zinc-200 bg-white text-zinc-600 transition-transform duration-150 hover:scale-110 hover:bg-zinc-100 active:scale-75 disabled:cursor-not-allowed disabled:opacity-40 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-300"
                  aria-label="Plus"
                >
                  <.icon name="hero-plus" class="size-3" />
                </button>
              </div>
            </div>
            <div class="shrink-0 text-right">
              <button
                id={"cart-remove-#{line.sticker.id}-#{line_fmt_id}"}
                type="button"
                phx-click="remove_line"
                phx-value-id={line.sticker.id}
                phx-value-format={line_fmt_id}
                class="mb-1 inline-flex rounded-md p-0.5 text-zinc-400 hover:text-rose-500"
                title="Retirer du panier"
                aria-label="Retirer du panier"
              >
                <.icon name="hero-x-mark" class="size-3.5" />
              </button>
              <%= if line.discount_percent > 0 do %>
                <span class="block text-[10px] tabular-nums text-zinc-400 line-through">
                  {Catalog.format_price_cents(line.line_subtotal_cents)}
                </span>
                <span class="block text-xs font-bold tabular-nums text-emerald-700 dark:text-emerald-400">
                  {Catalog.format_price_cents(line.line_total_cents)}
                </span>
              <% else %>
                <span class="block text-xs font-bold tabular-nums text-zinc-900 dark:text-zinc-100">
                  {Catalog.format_price_cents(line.line_total_cents)}
                </span>
              <% end %>
            </div>
          </li>
        </ul>

        <%= if @cart_upsell_hints != [] do %>
          <div
            id="promo-upsell-banner"
            class="mt-3 space-y-1 rounded-2xl border border-emerald-200/80 bg-emerald-50/80 px-3 py-2 text-[11px] text-emerald-900 dark:border-emerald-900/50 dark:bg-emerald-950/40 dark:text-emerald-200"
          >
            <p :for={hint <- @cart_upsell_hints} class="flex items-center gap-1.5 font-medium">
              <.icon
                name="hero-sparkles"
                class="size-3.5 shrink-0 text-emerald-600 dark:text-emerald-400"
              />
              <span>
                Ajoute encore <strong>{hint.missing_qty}</strong>
                sticker(s) <strong>{promo_scope_hint(hint.promo)}</strong>
                pour passer à <strong>-{hint.next_discount_percent}%</strong> !
              </span>
            </p>
          </div>
        <% end %>

        <!-- Code promo -->
        <div class="mt-3 space-y-1.5 border-t border-zinc-100 pt-3 dark:border-zinc-800/80">
          <%= if @applied_promo_code do %>
            <div
              id="applied-promo-badge"
              class="flex items-center justify-between gap-2 rounded-xl border border-emerald-200 bg-emerald-50/90 px-3 py-1.5 text-xs dark:border-emerald-900/60 dark:bg-emerald-950/50"
            >
              <span class="inline-flex items-center gap-1.5 font-bold text-emerald-800 dark:text-emerald-300">
                <.icon name="hero-ticket" class="size-3.5" />
                <span>Code {@applied_promo_code}</span>
              </span>
              <button
                id="remove-promo-btn"
                type="button"
                phx-click="remove_promo_code"
                aria-label="Retirer le code promo"
                class="inline-flex items-center gap-1 rounded-lg px-1.5 py-0.5 text-[11px] font-semibold text-emerald-700 hover:bg-emerald-100 dark:text-emerald-300 dark:hover:bg-emerald-900/50"
              >
                <span>Retirer</span>
                <.icon name="hero-x-mark" class="size-3" />
              </button>
            </div>
          <% end %>

          <form
            id="promo-code-form"
            phx-submit="apply_promo_code"
            class="flex items-center gap-1.5"
          >
            <input
              id="promo-code-input"
              type="text"
              name="code"
              value={@promo_code_input}
              placeholder="Code promo (ex: MILITANT)..."
              class="min-w-0 flex-1 rounded-xl border border-zinc-200 bg-zinc-50/70 px-3 py-1.5 text-xs uppercase text-zinc-900 placeholder:normal-case placeholder-zinc-400 focus:border-zinc-900 focus:bg-white focus:outline-hidden dark:border-zinc-700 dark:bg-zinc-800/60 dark:text-zinc-100"
            />
            <button
              id="apply-promo-btn"
              type="submit"
              class="shrink-0 rounded-xl border border-zinc-200 bg-white px-3 py-1.5 text-xs font-semibold text-zinc-700 shadow-2xs transition hover:bg-zinc-100 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-200 dark:hover:bg-zinc-700"
            >
              Appliquer
            </button>
          </form>

          <%= if @promo_feedback do %>
            <% {status, msg} = @promo_feedback %>
            <p
              id="promo-feedback"
              class={[
                "text-[11px] font-medium",
                if(status == :ok,
                  do: "text-emerald-700 dark:text-emerald-400",
                  else: "text-rose-600 dark:text-rose-400"
                )
              ]}
            >
              {msg}
            </p>
          <% end %>
        </div>

        <div class="mt-4 space-y-1.5 border-t border-zinc-200 pt-4 dark:border-zinc-800">
          <%= if @cart_discount_cents > 0 do %>
            <div class="flex items-baseline justify-between text-xs text-zinc-500">
              <span>Sous-total</span>
              <span id="checkout-subtotal" class="tabular-nums">
                {Catalog.format_price_cents(@cart_subtotal_cents)}
              </span>
            </div>
            <div class="flex items-baseline justify-between text-xs font-semibold text-emerald-700 dark:text-emerald-400">
              <span class="truncate pr-2">
                Réduction{if @cart_promo_label, do: " (#{@cart_promo_label})", else: ""}
              </span>
              <span id="checkout-discount" class="shrink-0 tabular-nums">
                -{Catalog.format_price_cents(@cart_discount_cents)}
              </span>
            </div>
          <% end %>

          <div
            :if={@delivery_method == "postal" and @cart_count > 0}
            id="checkout-shipping"
            class="flex items-baseline justify-between text-xs text-zinc-600 dark:text-zinc-300"
          >
            <span>Envoi postal (estimé)</span>
            <span class="font-semibold tabular-nums">
              {Catalog.format_price_cents(@cart_shipping_cents)}
            </span>
          </div>

          <div class="flex items-baseline justify-between">
            <span class="text-sm font-medium text-zinc-600 dark:text-zinc-400">Total</span>
            <span
              id="checkout-total"
              class="text-xl font-bold tabular-nums text-zinc-900 dark:text-zinc-50"
            >
              {Catalog.format_price_cents(@cart_total_cents)}
            </span>
          </div>
        </div>

        <.form
          for={@form}
          id="checkout-form"
          phx-change="validate"
          phx-submit="place_order"
          class="mt-4 space-y-2"
        >
          <div class="space-y-1.5">
            <span class="block text-xs font-semibold text-zinc-700 dark:text-zinc-300">
              Mode de réception
            </span>
            <input type="hidden" name="checkout[delivery_method]" value={@delivery_method} />
            <div class="grid grid-cols-2 gap-2">
              <button
                id="delivery-method-pickup"
                type="button"
                phx-click="set_delivery_method"
                phx-value-method="pickup"
                aria-pressed={to_string(@delivery_method != "postal")}
                class={[
                  "flex flex-col items-start rounded-xl border px-3 py-2 text-left transition active:scale-[0.98]",
                  if(@delivery_method != "postal",
                    do:
                      "border-zinc-900 bg-zinc-900 text-white dark:border-white dark:bg-white dark:text-zinc-900",
                    else:
                      "border-zinc-200 bg-zinc-50/70 text-zinc-700 hover:bg-zinc-100 dark:border-zinc-700 dark:bg-zinc-800/60 dark:text-zinc-200"
                  )
                ]}
              >
                <span class="text-xs font-bold">Main propre</span>
                <span class="text-[10px] opacity-80">Gratuit</span>
              </button>
              <button
                id="delivery-method-postal"
                type="button"
                phx-click="set_delivery_method"
                phx-value-method="postal"
                aria-pressed={to_string(@delivery_method == "postal")}
                class={[
                  "flex flex-col items-start rounded-xl border px-3 py-2 text-left transition active:scale-[0.98]",
                  if(@delivery_method == "postal",
                    do:
                      "border-indigo-600 bg-indigo-600 text-white dark:border-indigo-500 dark:bg-indigo-500",
                    else:
                      "border-zinc-200 bg-zinc-50/70 text-zinc-700 hover:bg-zinc-100 dark:border-zinc-700 dark:bg-zinc-800/60 dark:text-zinc-200"
                  )
                ]}
              >
                <span class="text-xs font-bold">Envoi postal</span>
                <span class="text-[10px] opacity-80">
                  dès {Catalog.format_price_cents(@shipping_rates.stickers_cents)}
                </span>
              </button>
            </div>
          </div>

          <div
            :if={@delivery_method == "postal"}
            id="postal-shipping-fields"
            class="space-y-2 rounded-2xl border border-indigo-200/80 bg-indigo-50/50 p-3 dark:border-indigo-900/50 dark:bg-indigo-950/25"
          >
            <p class="text-[11px] leading-snug text-indigo-900 dark:text-indigo-200">
              Lettre simple :
              <strong>{Catalog.format_price_cents(@shipping_rates.stickers_cents)}</strong>
              (≤ 20 g, stickers) ·
              <strong>{Catalog.format_price_cents(@shipping_rates.merch_cents)}</strong>
              (≤ 100 g, avec merch/galerie).
              <span class="opacity-85">Tarif indicatif ajusté selon le poids réel.</span>
            </p>
            <.input
              field={@form[:shipping_address]}
              type="text"
              label="Adresse (numéro et rue)"
              autocomplete="street-address"
            />
            <.input
              field={@form[:shipping_address_complement]}
              type="text"
              label="Complément d'adresse (optionnel)"
              placeholder="Bâtiment, appartement, chez..."
              autocomplete="address-line2"
            />
            <div class="grid grid-cols-[6.5rem_minmax(0,1fr)] gap-2 [&>*]:min-w-0">
              <.input
                field={@form[:shipping_postal_code]}
                type="text"
                label="Code postal"
                autocomplete="postal-code"
              />
              <.input
                field={@form[:shipping_city]}
                type="text"
                label="Ville"
                autocomplete="address-level2"
              />
            </div>
            <.input
              field={@form[:shipping_country]}
              type="text"
              label="Pays"
              autocomplete="country-name"
            />
          </div>

          <div class="grid grid-cols-2 gap-2 [&>*]:min-w-0">
            <.input
              field={@form[:first_name]}
              type="text"
              label="Prénom"
              autocomplete="given-name"
            />
            <.input
              field={@form[:last_name]}
              type="text"
              label="Nom"
              autocomplete="family-name"
            />
          </div>
          <.input
            field={@form[:email]}
            type="email"
            label="Email (pour le récapitulatif)"
            autocomplete="email"
          />

          <.input
            field={@form[:payment_method]}
            type="select"
            label="Moyen de paiement souhaité"
            options={
              if(@delivery_method == "postal",
                do: [
                  {"Wero (paiement mobile)", "wero"},
                  {"Virement bancaire (m'envoyer le RIB)", "rib"}
                ],
                else: [
                  {"Cash (espèces à la remise)", "cash"},
                  {"Wero (paiement mobile)", "wero"},
                  {"Virement bancaire (m'envoyer le RIB)", "rib"}
                ]
              )
            }
          />

          <.input
            field={@form[:notes]}
            type="text"
            label="Note ou commentaire (optionnel)"
            placeholder="Ex: dispo jeudi, précision..."
          />

          <button
            id="checkout-submit"
            type="submit"
            disabled={@cart_count == 0}
            phx-disable-with="Validation..."
            class="mt-3 inline-flex w-full items-center justify-center rounded-xl bg-zinc-900 px-4 py-2.5 text-sm font-semibold text-white shadow transition hover:bg-zinc-700 disabled:cursor-not-allowed disabled:opacity-40 dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-200"
          >
            Valider la commande ({Catalog.format_price_cents(@cart_total_cents)})
          </button>
        </.form>
      <% end %>
    </aside>
    """
  end

  attr :active_sticker, :any, required: true
  attr :cart_count, :any, required: true
  attr :cart_total_cents, :any, required: true
  attr :mobile_cart_open, :any, required: true

  def mobile_cart_bar(assigns) do
    ~H"""
    <div
      :if={@cart_count > 0 and not @mobile_cart_open and is_nil(@active_sticker)}
      class="fixed inset-x-4 bottom-4 z-40 lg:hidden"
    >
      <button
        id="mobile-floating-cart"
        type="button"
        phx-click="open_cart_drawer"
        class="flex w-full items-center justify-between rounded-2xl bg-zinc-900 px-4 py-3.5 text-sm font-semibold text-white shadow-xl ring-1 ring-white/10 transition active:scale-[0.98] dark:bg-white dark:text-zinc-900"
      >
        <span class="inline-flex items-center gap-2">
          <.icon name="hero-shopping-bag" class="size-4 text-emerald-400 dark:text-emerald-600" />
          <span>{@cart_count} article(s)</span>
          <span class="opacity-50">·</span>
          <span class="font-bold tabular-nums">
            {Catalog.format_price_cents(@cart_total_cents)}
          </span>
        </span>
        <span class="inline-flex items-center gap-1 text-xs font-bold">
          <span>Commander</span>
          <.icon name="hero-arrow-right" class="size-3.5" />
        </span>
      </button>
    </div>
    """
  end
end
