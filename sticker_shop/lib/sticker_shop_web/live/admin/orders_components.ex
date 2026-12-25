defmodule StickerShopWeb.Admin.OrdersComponents do
  @moduledoc false
  use StickerShopWeb, :html

  import StickerShopWeb.Admin.FormParsers

  alias StickerShop.Catalog
  alias StickerShop.Catalog.Sticker
  alias StickerShop.Orders
  alias StickerShop.Orders.{Order, OrderItem}

  attr :admin_order_search, :any, required: true
  attr :all_orders_count, :any, required: true
  attr :cancelled_orders_count, :any, required: true
  attr :cost_summary, :any, required: true
  attr :estimated_pages, :any, required: true
  attr :filtered_orders, :any, required: true
  attr :fulfilled_orders_count, :any, required: true
  attr :has_more_orders, :any, required: true
  attr :merch_orders_count, :any, default: 0
  attr :paid_orders_count, :any, required: true
  attr :payment_summary, :any, required: true
  attr :pending_merch_orders_count, :any, default: 0
  attr :pending_orders_count, :any, required: true
  attr :pending_sticker_orders_count, :any, default: 0
  attr :pending_stickers_count, :any, required: true
  attr :postal_orders_count, :any, default: 0
  attr :preorder_orders_count, :any, default: 0
  attr :printed_orders_count, :any, required: true
  attr :status_filter, :any, required: true
  attr :unpaid_orders_count, :any, required: true

  def orders_tab(assigns) do
    ~H"""
    <!-- Synthèse compacte en 3 colonnes : Impression A4 + Trésorerie + Coûts -->
    <div class="grid grid-cols-1 gap-4 lg:grid-cols-3">
      <section
        id="print-summary-banner"
        class="flex min-w-0 flex-col justify-between gap-4 rounded-3xl border border-zinc-200/80 bg-white p-5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900"
      >
        <div class="space-y-2">
          <div class="flex items-center justify-between gap-2">
            <div class="flex items-center gap-2 text-xs font-bold uppercase tracking-wider text-zinc-700 dark:text-zinc-200">
              <span class="flex size-2 rounded-full bg-emerald-500 animate-pulse"></span>
              <span>Impression A4</span>
            </div>
            <.link
              :if={@pending_stickers_count > 0}
              id="print-all-btn"
              href={~p"/admin/print-sheet"}
              target="_blank"
              class="text-xs font-semibold text-zinc-500 underline hover:text-zinc-900 dark:text-zinc-400 dark:hover:text-zinc-100"
            >
              Aperçu A4 ->
            </.link>
          </div>

          <div class="flex flex-wrap items-center gap-2 text-xs font-semibold">
            <span class="inline-flex items-center gap-1.5 rounded-xl bg-zinc-100 px-2.5 py-1 text-zinc-800 dark:bg-zinc-800 dark:text-zinc-200">
              <strong id="summary-pending-orders">{@pending_orders_count}</strong> commande(s)
            </span>
            <span class="inline-flex items-center gap-1.5 rounded-xl bg-zinc-100 px-2.5 py-1 text-zinc-800 dark:bg-zinc-800 dark:text-zinc-200">
              <strong id="summary-pending-stickers">{@pending_stickers_count}</strong> sticker(s)
            </span>
            <span class="inline-flex items-center gap-1.5 rounded-xl bg-emerald-100 px-2.5 py-1 text-emerald-800 dark:bg-emerald-950/80 dark:text-emerald-300">
              <strong id="summary-estimated-pages">{@estimated_pages}</strong>
              page(s) A4 <span class="opacity-60">·</span>
              <span id="summary-pending-cost" class="tabular-nums">
                Coût ~{Catalog.format_price_cents(@cost_summary.pending_cost_cents)}
              </span>
            </span>
            <button
              :if={@pending_merch_orders_count > 0}
              type="button"
              phx-click="filter_status"
              phx-value-status="merch"
              class="inline-flex items-center gap-1 rounded-xl bg-indigo-100 px-2.5 py-1 text-indigo-800 transition hover:bg-indigo-200 dark:bg-indigo-950/70 dark:text-indigo-200"
            >
              <span>{@pending_merch_orders_count} merch en attente -></span>
            </button>
          </div>
        </div>

        <div class="flex flex-wrap items-center gap-2">
          <%= if @pending_stickers_count > 0 do %>
            <.link
              id="download-all-pdf-btn"
              href={~p"/admin/print-sheet/pdf"}
              class="inline-flex flex-1 items-center justify-center gap-2 rounded-2xl bg-zinc-900 px-4 py-2.5 text-xs font-semibold text-white shadow-sm transition hover:bg-zinc-700 sm:text-sm dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-200"
            >
              <.icon name="hero-arrow-down-tray" class="size-4" />
              <span>Télécharger PDF ({@pending_stickers_count})</span>
            </.link>
            <button
              id="mark-all-printed-btn"
              type="button"
              phx-click="mark_pending_printed"
              data-confirm={"Marquer les #{@pending_sticker_orders_count} commande(s) de stickers comme imprimées et envoyer les emails aux clients ?"}
              class="inline-flex items-center justify-center gap-1.5 rounded-2xl border border-zinc-300 bg-white px-3.5 py-2.5 text-xs font-semibold text-zinc-700 shadow-2xs transition hover:bg-zinc-50 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-200 dark:hover:bg-zinc-800"
            >
              <.icon name="hero-check" class="size-4 text-emerald-600" />
              <span>Tout marquer imprimé</span>
            </button>
          <% else %>
            <div class="inline-flex w-full items-center justify-center gap-2 rounded-2xl border border-dashed border-zinc-200 px-4 py-2.5 text-xs text-zinc-500 dark:border-zinc-700">
              <.icon name="hero-check-circle" class="size-4 text-emerald-500" />
              <span>Aucune commande en attente d'impression</span>
            </div>
          <% end %>
        </div>
      </section>

      <!-- Trésorerie & Paiements -->
      <section
        id="payment-summary-banner"
        class="flex min-w-0 flex-col justify-between gap-3 rounded-3xl border border-zinc-200/80 bg-white p-5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900"
      >
        <div class="grid grid-cols-2 gap-3">
          <div class="rounded-2xl border border-emerald-200/80 bg-emerald-50/70 p-3 dark:border-emerald-900/50 dark:bg-emerald-950/30">
            <span class="text-[11px] font-bold uppercase tracking-wider text-emerald-800 dark:text-emerald-300">
              Encaissé
            </span>
            <p
              id="summary-paid-amount"
              class="mt-0.5 text-xl font-bold tabular-nums text-emerald-950 dark:text-emerald-100"
            >
              {Catalog.format_price_cents(@payment_summary.paid_cents)}
            </p>
            <div class="mt-1 flex flex-wrap gap-1 text-[10px] text-emerald-800/80 dark:text-emerald-300/90">
              <span>{@payment_summary.paid_count} payée(s)</span>
              <span :if={@payment_summary.by_method["cash"] > 0}>
                · Cash {Catalog.format_price_cents(@payment_summary.by_method["cash"])}
              </span>
              <span :if={@payment_summary.by_method["wero"] > 0}>
                · Wero {Catalog.format_price_cents(@payment_summary.by_method["wero"])}
              </span>
              <span :if={@payment_summary.by_method["rib"] > 0}>
                · RIB {Catalog.format_price_cents(@payment_summary.by_method["rib"])}
              </span>
            </div>
          </div>

          <button
            id="filter-unpaid-card"
            type="button"
            phx-click="filter_status"
            phx-value-status="unpaid"
            class="group rounded-2xl border border-amber-200/80 bg-amber-50/70 p-3 text-left transition hover:border-amber-300 hover:bg-amber-100/70 dark:border-amber-900/50 dark:bg-amber-950/30 dark:hover:bg-amber-950/50"
          >
            <span class="text-[11px] font-bold uppercase tracking-wider text-amber-800 dark:text-amber-300">
              À encaisser
            </span>
            <p
              id="summary-unpaid-amount"
              class="mt-0.5 text-xl font-bold tabular-nums text-amber-950 dark:text-amber-100"
            >
              {Catalog.format_price_cents(@payment_summary.unpaid_cents)}
            </p>
            <p class="mt-1 flex items-center justify-between text-[10px] font-semibold text-amber-800/85 dark:text-amber-300/90">
              <span>{@payment_summary.unpaid_count} impayé(s)</span>
              <span class="underline transition group-hover:translate-x-0.5">Filtrer -></span>
            </p>
          </button>
        </div>

        <div class="space-y-1">
          <div class="flex items-center justify-between text-[11px] font-semibold text-zinc-500">
            <span>
              Total hors annulées :
              <strong id="summary-total-revenue" class="text-zinc-900 dark:text-zinc-100">
                {Catalog.format_price_cents(@payment_summary.total_cents)}
              </strong>
            </span>
            <span class="tabular-nums">{@payment_summary.paid_percent}% encaissé</span>
          </div>
          <div class="h-1.5 w-full overflow-hidden rounded-full bg-zinc-100 dark:bg-zinc-800">
            <div
              class="h-full rounded-full bg-emerald-500 transition-all duration-300"
              style={"width: #{@payment_summary.paid_percent}%"}
            />
          </div>
        </div>
      </section>

      <!-- Coûts & Bénéfice (1,40 € / feuille A4) -->
      <section
        id="cost-summary-banner"
        class="flex min-w-0 flex-col justify-between gap-3 rounded-3xl border border-zinc-200/80 bg-white p-5 shadow-xs dark:border-zinc-800 dark:bg-zinc-900"
      >
        <div class="flex items-center justify-between gap-2">
          <span class="text-xs font-bold uppercase tracking-wider text-zinc-700 dark:text-zinc-200">
            Coûts & Bénéfice
          </span>
          <span class="rounded-full bg-zinc-100 px-2.5 py-0.5 text-[11px] font-semibold tabular-nums text-zinc-700 dark:bg-zinc-800 dark:text-zinc-300">
            {Catalog.format_price_cents(@cost_summary.sheet_cost_cents)} / A4
          </span>
        </div>

        <div class="grid grid-cols-2 gap-3">
          <div class="min-w-0 rounded-2xl border border-zinc-200/80 bg-zinc-50/70 p-3 dark:border-zinc-800 dark:bg-zinc-800/40">
            <span class="text-[11px] font-bold uppercase tracking-wider text-zinc-600 dark:text-zinc-400">
              Coût feuilles
            </span>
            <p
              id="summary-total-cost"
              class="mt-0.5 text-xl font-bold tabular-nums text-zinc-900 dark:text-zinc-50"
            >
              {Catalog.format_price_cents(@cost_summary.total_cost_cents)}
            </p>
            <p class="mt-1 truncate text-[10px] text-zinc-500 dark:text-zinc-400">
              {@cost_summary.total_pages} feuille(s) ({@cost_summary.printed_pages} imp. + {@cost_summary.pending_pages} à imp.)
            </p>
            <p
              :if={@cost_summary.merch_cost_cents > 0}
              class="mt-0.5 truncate text-[10px] font-medium text-indigo-700 dark:text-indigo-300"
            >
              + Merch/Art : {Catalog.format_price_cents(@cost_summary.merch_cost_cents)}
            </p>
          </div>

          <div class={[
            "min-w-0 rounded-2xl border p-3",
            if(@cost_summary.net_profit_cents >= 0,
              do:
                "border-emerald-200/80 bg-emerald-50/70 dark:border-emerald-900/50 dark:bg-emerald-950/30",
              else: "border-rose-200/80 bg-rose-50/70 dark:border-rose-900/50 dark:bg-rose-950/30"
            )
          ]}>
            <span class={[
              "text-[11px] font-bold uppercase tracking-wider",
              if(@cost_summary.net_profit_cents >= 0,
                do: "text-emerald-800 dark:text-emerald-300",
                else: "text-rose-800 dark:text-rose-300"
              )
            ]}>
              Bénéfice net
            </span>
            <p
              id="summary-net-profit"
              class={[
                "mt-0.5 text-xl font-bold tabular-nums",
                if(@cost_summary.net_profit_cents >= 0,
                  do: "text-emerald-950 dark:text-emerald-100",
                  else: "text-rose-950 dark:text-rose-100"
                )
              ]}
            >
              {Catalog.format_price_cents(@cost_summary.net_profit_cents)}
            </p>
            <p class={[
              "mt-1 text-[10px] font-semibold tabular-nums",
              if(@cost_summary.net_profit_cents >= 0,
                do: "text-emerald-800/85 dark:text-emerald-300/90",
                else: "text-rose-800/85 dark:text-rose-300/90"
              )
            ]}>
              Marge {@cost_summary.margin_percent}%
            </p>
          </div>
        </div>

        <div class="flex items-center justify-between text-[11px] font-semibold text-zinc-500">
          <span>Solde encaissé net :</span>
          <strong
            id="summary-cash-balance"
            class={[
              "tabular-nums",
              if(@cost_summary.cash_balance_cents >= 0,
                do: "text-emerald-700 dark:text-emerald-400",
                else: "text-rose-600 dark:text-rose-400"
              )
            ]}
          >
            {Catalog.format_price_cents(@cost_summary.cash_balance_cents)}
          </strong>
        </div>
      </section>
    </div>

    <!-- Barre Recherche + Filtres épurée -->
    <div class="flex flex-col gap-3 rounded-2xl border border-zinc-200/80 bg-white p-3 shadow-2xs sm:flex-row sm:items-center sm:justify-between dark:border-zinc-800 dark:bg-zinc-900">
      <form
        id="admin-order-search-form"
        phx-change="admin_search_orders"
        phx-submit="admin_search_orders"
        class="relative min-w-0 sm:w-64"
      >
        <.icon
          name="hero-magnifying-glass"
          class="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-zinc-400"
        />
        <input
          id="admin-order-search-input"
          type="text"
          name="query"
          value={@admin_order_search}
          placeholder="Rechercher nom, email, ville ou #ID..."
          phx-debounce="150"
          class="w-full rounded-xl border border-zinc-200 bg-zinc-50/70 py-1.5 pl-9 pr-8 text-xs text-zinc-900 placeholder-zinc-400 focus:border-zinc-900 focus:bg-white focus:outline-hidden dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-100"
        />
        <button
          :if={@admin_order_search != ""}
          id="clear-order-search-btn"
          type="button"
          phx-click="clear_order_search"
          aria-label="Effacer la recherche"
          class="absolute right-2 top-1/2 -translate-y-1/2 rounded p-0.5 text-zinc-400 hover:text-zinc-700"
        >
          <.icon name="hero-x-mark" class="size-3.5" />
        </button>
      </form>

      <div class="flex items-center gap-1 overflow-x-auto pb-0.5 text-xs font-semibold no-scrollbar sm:flex-wrap sm:pb-0">
        <button
          type="button"
          phx-click="filter_status"
          phx-value-status="pending"
          class={[
            "shrink-0 rounded-xl px-2.5 py-1.5 transition",
            if(@status_filter == :pending,
              do: "bg-zinc-900 text-white dark:bg-white dark:text-zinc-900",
              else: "text-zinc-600 hover:bg-zinc-100 dark:text-zinc-300 dark:hover:bg-zinc-800"
            )
          ]}
        >
          En attente ({@pending_orders_count})
        </button>
        <button
          id="filter-status-unpaid"
          type="button"
          phx-click="filter_status"
          phx-value-status="unpaid"
          class={[
            "shrink-0 rounded-xl px-2.5 py-1.5 transition",
            if(@status_filter == :unpaid,
              do: "bg-amber-600 text-white",
              else:
                "bg-amber-50 text-amber-800 hover:bg-amber-100 dark:bg-amber-950/50 dark:text-amber-300"
            )
          ]}
        >
          À encaisser ({@unpaid_orders_count})
        </button>
        <button
          id="filter-status-paid"
          type="button"
          phx-click="filter_status"
          phx-value-status="paid"
          class={[
            "shrink-0 rounded-xl px-2.5 py-1.5 transition",
            if(@status_filter == :paid,
              do: "bg-emerald-600 text-white",
              else:
                "bg-emerald-50 text-emerald-800 hover:bg-emerald-100 dark:bg-emerald-950/50 dark:text-emerald-300"
            )
          ]}
        >
          Payées ({@paid_orders_count})
        </button>
        <button
          type="button"
          phx-click="filter_status"
          phx-value-status="printed"
          class={[
            "shrink-0 rounded-xl px-2.5 py-1.5 transition",
            if(@status_filter == :printed,
              do: "bg-zinc-900 text-white dark:bg-white dark:text-zinc-900",
              else: "text-zinc-600 hover:bg-zinc-100 dark:text-zinc-300 dark:hover:bg-zinc-800"
            )
          ]}
        >
          Imprimées ({@printed_orders_count})
        </button>
        <button
          type="button"
          phx-click="filter_status"
          phx-value-status="fulfilled"
          class={[
            "shrink-0 rounded-xl px-2.5 py-1.5 transition",
            if(@status_filter == :fulfilled,
              do: "bg-zinc-900 text-white dark:bg-white dark:text-zinc-900",
              else: "text-zinc-600 hover:bg-zinc-100 dark:text-zinc-300 dark:hover:bg-zinc-800"
            )
          ]}
        >
          Livrées ({@fulfilled_orders_count})
        </button>
        <button
          type="button"
          phx-click="filter_status"
          phx-value-status="cancelled"
          class={[
            "shrink-0 rounded-xl px-2.5 py-1.5 transition",
            if(@status_filter == :cancelled,
              do: "bg-zinc-900 text-white dark:bg-white dark:text-zinc-900",
              else: "text-zinc-600 hover:bg-zinc-100 dark:text-zinc-300 dark:hover:bg-zinc-800"
            )
          ]}
        >
          Annulées ({@cancelled_orders_count})
        </button>
        <button
          id="filter-status-merch"
          type="button"
          phx-click="filter_status"
          phx-value-status="merch"
          class={[
            "shrink-0 rounded-xl px-2.5 py-1.5 transition",
            if(@status_filter == :merch,
              do: "bg-indigo-600 text-white",
              else:
                "bg-indigo-50 text-indigo-800 hover:bg-indigo-100 dark:bg-indigo-950/50 dark:text-indigo-300"
            )
          ]}
        >
          Galerie & Merch ({@merch_orders_count})
        </button>
        <button
          id="filter-status-preorder"
          type="button"
          phx-click="filter_status"
          phx-value-status="preorder"
          class={[
            "shrink-0 rounded-xl px-2.5 py-1.5 transition",
            if(@status_filter == :preorder,
              do: "bg-amber-500 text-white",
              else:
                "bg-amber-50 text-amber-800 hover:bg-amber-100 dark:bg-amber-950/50 dark:text-amber-300"
            )
          ]}
        >
          Préventes ({@preorder_orders_count})
        </button>
        <button
          id="filter-status-postal"
          type="button"
          phx-click="filter_status"
          phx-value-status="postal"
          class={[
            "shrink-0 rounded-xl px-2.5 py-1.5 transition",
            if(@status_filter == :postal,
              do: "bg-sky-600 text-white",
              else: "bg-sky-50 text-sky-800 hover:bg-sky-100 dark:bg-sky-950/50 dark:text-sky-300"
            )
          ]}
        >
          Envoi postal ({@postal_orders_count})
        </button>
        <button
          type="button"
          phx-click="filter_status"
          phx-value-status="all"
          class={[
            "shrink-0 rounded-xl px-2.5 py-1.5 transition",
            if(@status_filter == :all,
              do: "bg-zinc-900 text-white dark:bg-white dark:text-zinc-900",
              else: "text-zinc-600 hover:bg-zinc-100 dark:text-zinc-300 dark:hover:bg-zinc-800"
            )
          ]}
        >
          Toutes ({@all_orders_count})
        </button>
      </div>
    </div>

    <!-- Liste des commandes -->
    <div id="orders-list" class="space-y-3.5">
      <div
        :if={@filtered_orders == []}
        id="orders-empty"
        class="rounded-3xl border border-dashed border-zinc-300 px-6 py-14 text-center text-sm text-zinc-500 dark:border-zinc-800"
      >
        Aucune commande trouvée pour ce filtre.
      </div>

      <article
        :for={order <- @filtered_orders}
        id={"order-card-#{order.id}"}
        class="flex flex-col gap-3 rounded-3xl border border-zinc-200/80 bg-white p-4 shadow-2xs transition hover:shadow-sm sm:p-5 dark:border-zinc-800 dark:bg-zinc-900"
      >
        <% has_merch? = Orders.has_merch?(order) %>
        <% has_stickers? = Orders.has_stickers?(order) %>
        <% has_preorder? = Orders.has_preorder?(order) %>
        <% is_postal? = Order.postal?(order) %>
        <!-- En-tête propre : Identité + Statut + Montant -->
        <div class="flex flex-wrap items-start justify-between gap-3">
          <div class="flex items-center gap-3 min-w-0">
            <span class="flex size-9 shrink-0 items-center justify-center rounded-xl bg-zinc-100 font-mono text-xs font-bold text-zinc-800 dark:bg-zinc-800 dark:text-zinc-200">
              #{order.id}
            </span>
            <div class="min-w-0">
              <div class="flex flex-wrap items-center gap-2">
                <h3 class="truncate text-sm font-bold text-zinc-900 dark:text-zinc-50">
                  {order.customer_name}
                </h3>
                <span class={[
                  "inline-flex items-center rounded-full px-2 py-0.5 text-[11px] font-semibold",
                  case order.status do
                    :pending ->
                      "bg-amber-100 text-amber-800 dark:bg-amber-950/80 dark:text-amber-300"

                    :printed ->
                      "bg-sky-100 text-sky-800 dark:bg-sky-950/80 dark:text-sky-300"

                    :fulfilled ->
                      "bg-emerald-100 text-emerald-800 dark:bg-emerald-950/80 dark:text-emerald-300"

                    :cancelled ->
                      "bg-rose-100 text-rose-800 dark:bg-rose-950/80 dark:text-rose-300"

                    _ ->
                      "bg-zinc-100 text-zinc-800 dark:bg-zinc-800 dark:text-zinc-200"
                  end
                ]}>
                  {status_label(order.status, order)}
                </span>
                <span
                  :if={is_postal?}
                  id={"order-postal-badge-#{order.id}"}
                  class="inline-flex items-center gap-1 rounded-full bg-sky-100 px-2 py-0.5 text-[10px] font-bold text-sky-800 dark:bg-sky-950/80 dark:text-sky-300"
                >
                  <.icon name="hero-envelope" class="size-3" />
                  <span>Envoi postal</span>
                </span>
                <span
                  :if={has_merch?}
                  class="inline-flex items-center rounded-full bg-indigo-100 px-2 py-0.5 text-[10px] font-bold text-indigo-800 dark:bg-indigo-950/80 dark:text-indigo-300"
                >
                  Galerie & Merch
                </span>
                <span
                  :if={has_preorder?}
                  class="inline-flex items-center rounded-full bg-amber-100 px-2 py-0.5 text-[10px] font-bold text-amber-800 dark:bg-amber-950/80 dark:text-amber-300"
                >
                  Prévente
                </span>
              </div>
              <p class="truncate text-xs text-zinc-500">
                {order.customer_email} · {Calendar.strftime(order.inserted_at, "%d/%m %H:%M")}
              </p>
            </div>
          </div>

          <div class="flex flex-col items-end gap-0.5">
            <div class="flex items-center gap-2">
              <span
                :if={order.discount_cents > 0}
                class="inline-flex items-center rounded-full bg-emerald-100 px-2 py-0.5 text-[10px] font-bold text-emerald-800 dark:bg-emerald-950/80 dark:text-emerald-300"
              >
                {order.promo_code || "Promo"} (-{Catalog.format_price_cents(order.discount_cents)})
              </span>
              <span class="text-base font-bold tabular-nums text-zinc-900 dark:text-zinc-50">
                {Catalog.format_price_cents(order.total_cents)}
              </span>
            </div>
            <span
              :if={is_postal?}
              class="text-[10px] font-semibold tabular-nums text-sky-700 dark:text-sky-300"
            >
              dont {Catalog.format_price_cents(order.shipping_cents || 0)} port
            </span>
            <span
              :if={order.status != :cancelled}
              class="text-[10px] font-medium tabular-nums text-zinc-400"
            >
              coût ~{Catalog.format_price_cents(Orders.estimated_order_cost_cents(order))}
            </span>
          </div>
        </div>

        <!-- Barre d'actions épurée : Paiement à gauche · Étape suivante + Menu ⋯ à droite -->
        <div class="flex flex-wrap items-center justify-between gap-2 border-y border-zinc-100 py-2.5 dark:border-zinc-800/80">
          <div :if={order.status != :cancelled} class="flex flex-wrap items-center gap-2">
            <button
              id={"toggle-paid-#{order.id}"}
              type="button"
              phx-click="toggle_paid"
              phx-value-order_id={order.id}
              class={[
                "inline-flex items-center gap-1 rounded-xl px-2.5 py-1.5 text-xs font-bold transition active:scale-95",
                if(order.paid,
                  do: "bg-emerald-600 text-white shadow-2xs hover:bg-emerald-500",
                  else:
                    "border border-amber-300 bg-amber-50 text-amber-800 hover:border-emerald-400 hover:bg-emerald-50 hover:text-emerald-800 dark:border-amber-800 dark:bg-amber-950/50 dark:text-amber-300"
                )
              ]}
            >
              <.icon
                name={if order.paid, do: "hero-check-circle", else: "hero-banknotes"}
                class="size-3.5"
              />
              <span>{if order.paid, do: "Payé ✓", else: "À encaisser"}</span>
              <span
                :if={order.paid and order.paid_at}
                class="text-[10px] font-normal opacity-85"
              >
                {Calendar.strftime(order.paid_at, "%d/%m")}
              </span>
            </button>

            <% cur_method = effective_payment_method(order) %>
            <div class="inline-flex items-center rounded-xl border border-zinc-200 bg-zinc-50 p-0.5 dark:border-zinc-700 dark:bg-zinc-800">
              <button
                :for={method <- ~w(cash wero rib)}
                id={"order-#{order.id}-method-#{method}"}
                type="button"
                phx-click="set_payment_method"
                phx-value-order_id={order.id}
                phx-value-method={method}
                class={[
                  "rounded-lg px-2 py-1 text-[10px] font-semibold transition",
                  if(cur_method == method,
                    do: "bg-zinc-900 text-white dark:bg-white dark:text-zinc-900",
                    else: "text-zinc-500 hover:text-zinc-900 dark:text-zinc-400"
                  )
                ]}
              >
                {if method == "rib", do: "RIB", else: payment_method_label(method)}
              </button>
            </div>
          </div>

          <div class="ml-auto flex items-center gap-1.5">
            <button
              :if={order.status == :pending}
              id={"mark-printed-#{order.id}"}
              type="button"
              phx-click="update_status"
              phx-value-order_id={order.id}
              phx-value-status="printed"
              class="rounded-xl bg-zinc-900 px-3 py-1.5 text-xs font-semibold text-white transition hover:bg-zinc-700 dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-200"
            >
              {cond do
                not has_stickers? -> "Marquer prête"
                has_merch? -> "Marquer imprimée & prête"
                true -> "Marquer imprimée"
              end}
            </button>
            <button
              :if={order.status == :pending and not has_stickers?}
              id={"mark-fulfilled-direct-#{order.id}"}
              type="button"
              phx-click="update_status"
              phx-value-order_id={order.id}
              phx-value-status="fulfilled"
              class="rounded-xl bg-emerald-600 px-3 py-1.5 text-xs font-semibold text-white transition hover:bg-emerald-500"
            >
              {if is_postal?, do: "Marquer expédiée", else: "Livrée ✓"}
            </button>
            <button
              :if={order.status == :printed}
              id={"mark-fulfilled-#{order.id}"}
              type="button"
              phx-click="update_status"
              phx-value-order_id={order.id}
              phx-value-status="fulfilled"
              class="rounded-xl bg-emerald-600 px-3 py-1.5 text-xs font-semibold text-white transition hover:bg-emerald-500"
            >
              {if is_postal?, do: "Marquer expédiée", else: "Marquer livrée"}
            </button>

            <details
              id={"order-actions-menu-#{order.id}"}
              class="relative"
            >
              <summary class="flex size-8 cursor-pointer list-none items-center justify-center rounded-xl border border-zinc-200 bg-white text-zinc-600 transition hover:bg-zinc-100 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-300">
                <.icon name="hero-ellipsis-horizontal" class="size-4" />
              </summary>
              <div class="absolute right-0 z-20 mt-1.5 w-48 space-y-1 rounded-2xl border border-zinc-200 bg-white p-1.5 text-xs shadow-xl dark:border-zinc-700 dark:bg-zinc-900">
                <.link
                  :if={has_stickers?}
                  id={"download-order-#{order.id}-pdf-btn"}
                  href={~p"/admin/print-sheet/pdf?order_id=#{order.id}"}
                  class="flex w-full items-center gap-2 rounded-xl px-2.5 py-2 font-medium text-zinc-700 hover:bg-zinc-100 dark:text-zinc-200 dark:hover:bg-zinc-800"
                >
                  <.icon name="hero-arrow-down-tray" class="size-3.5" />
                  <span>Télécharger PDF</span>
                </.link>
                <.link
                  :if={has_stickers?}
                  id={"print-order-#{order.id}-btn"}
                  href={~p"/admin/print-sheet?order_id=#{order.id}"}
                  target="_blank"
                  class="flex w-full items-center gap-2 rounded-xl px-2.5 py-2 font-medium text-zinc-700 hover:bg-zinc-100 dark:text-zinc-200 dark:hover:bg-zinc-800"
                >
                  <.icon name="hero-printer" class="size-3.5" />
                  <span>Aperçu planche A4</span>
                </.link>
                <button
                  id={"resend-email-#{order.id}"}
                  type="button"
                  phx-click="resend_email"
                  phx-value-order_id={order.id}
                  phx-value-type={
                    cond do
                      order.status == :fulfilled and is_postal? -> "shipped"
                      order.status in [:printed, :fulfilled] -> "printed"
                      true -> "confirmation"
                    end
                  }
                  class="flex w-full items-center gap-2 rounded-xl px-2.5 py-2 font-medium text-zinc-700 hover:bg-zinc-100 dark:text-zinc-200 dark:hover:bg-zinc-800"
                >
                  <.icon name="hero-envelope" class="size-3.5" />
                  <span>Renvoyer l'email</span>
                </button>
                <button
                  :if={order.status in [:pending, :printed]}
                  type="button"
                  phx-click="update_status"
                  phx-value-order_id={order.id}
                  phx-value-status="cancelled"
                  data-confirm={"Annuler la commande ##{order.id} ?"}
                  class="flex w-full items-center gap-2 rounded-xl px-2.5 py-2 font-medium text-rose-600 hover:bg-rose-50 dark:text-rose-400 dark:hover:bg-rose-950/40"
                >
                  <.icon name="hero-x-mark" class="size-3.5" />
                  <span>Annuler la commande</span>
                </button>
              </div>
            </details>
          </div>
        </div>

        <%= if is_postal? do %>
          <div
            id={"order-shipping-box-#{order.id}"}
            class="space-y-2.5 rounded-2xl border border-sky-200/80 bg-sky-50/60 p-3 text-xs dark:border-sky-900/50 dark:bg-sky-950/25"
          >
            <div class="flex flex-wrap items-start justify-between gap-2">
              <div class="space-y-0.5">
                <p class="flex items-center gap-1.5 text-[11px] font-bold uppercase tracking-wider text-sky-900 dark:text-sky-200">
                  <.icon name="hero-map-pin" class="size-3.5" />
                  <span>Adresse d'expédition postale</span>
                </p>
                <p
                  id={"order-shipping-address-#{order.id}"}
                  class="whitespace-pre-line font-medium leading-5 text-zinc-800 dark:text-zinc-100"
                >
                  {Order.formatted_shipping_address(order)}
                </p>
              </div>
              <button
                id={"copy-shipping-address-#{order.id}"}
                type="button"
                phx-hook=".CopyShippingAddress"
                data-address={Order.formatted_shipping_address(order)}
                class="inline-flex shrink-0 items-center gap-1 rounded-xl border border-sky-300 bg-white px-2.5 py-1.5 text-[11px] font-semibold text-sky-800 shadow-2xs transition hover:bg-sky-50 active:scale-95 dark:border-sky-700 dark:bg-zinc-900 dark:text-sky-200"
              >
                <.icon name="hero-clipboard-document" class="size-3.5" />
                <span data-copy-label>Copier l'adresse</span>
              </button>
            </div>

            <div
              :if={order.status != :cancelled}
              class="flex flex-wrap items-center justify-between gap-2 border-t border-sky-200/70 pt-2 dark:border-sky-900/50"
            >
              <div class="flex flex-wrap items-center gap-1.5">
                <span class="text-[11px] font-semibold text-sky-900 dark:text-sky-200">
                  Frais de port :
                </span>
                <button
                  id={"order-#{order.id}-shipping-stickers"}
                  type="button"
                  phx-click="update_order_shipping"
                  phx-value-order_id={order.id}
                  phx-value-shipping_cents={Orders.shipping_stickers_cents()}
                  class={[
                    "rounded-lg border px-2 py-1 text-[10px] font-bold transition",
                    if(order.shipping_cents == Orders.shipping_stickers_cents(),
                      do: "border-sky-700 bg-sky-700 text-white",
                      else:
                        "border-sky-200 bg-white text-sky-800 hover:bg-sky-100 dark:border-sky-800 dark:bg-zinc-900 dark:text-sky-200"
                    )
                  ]}
                >
                  {Catalog.format_price_cents(Orders.shipping_stickers_cents())} (20 g)
                </button>
                <button
                  id={"order-#{order.id}-shipping-merch"}
                  type="button"
                  phx-click="update_order_shipping"
                  phx-value-order_id={order.id}
                  phx-value-shipping_cents={Orders.shipping_merch_cents()}
                  class={[
                    "rounded-lg border px-2 py-1 text-[10px] font-bold transition",
                    if(order.shipping_cents == Orders.shipping_merch_cents(),
                      do: "border-sky-700 bg-sky-700 text-white",
                      else:
                        "border-sky-200 bg-white text-sky-800 hover:bg-sky-100 dark:border-sky-800 dark:bg-zinc-900 dark:text-sky-200"
                    )
                  ]}
                >
                  {Catalog.format_price_cents(Orders.shipping_merch_cents())} (100 g)
                </button>
              </div>

              <form
                id={"order-tracking-form-#{order.id}"}
                phx-submit="update_order_shipping"
                class="flex flex-wrap items-center gap-1.5"
              >
                <input type="hidden" name="order_id" value={order.id} />
                <input
                  id={"order-shipping-euros-#{order.id}"}
                  type="text"
                  name="shipping_euros"
                  value={:erlang.float_to_binary((order.shipping_cents || 0) / 100.0, decimals: 2)}
                  aria-label="Frais de port en euros"
                  placeholder="Port €"
                  class="w-16 rounded-lg border border-sky-200 bg-white px-2 py-1 text-[11px] font-semibold tabular-nums text-zinc-900 focus:border-sky-600 focus:outline-hidden dark:border-sky-800 dark:bg-zinc-900 dark:text-zinc-100"
                />
                <input
                  id={"order-tracking-input-#{order.id}"}
                  type="text"
                  name="tracking_number"
                  value={order.tracking_number || ""}
                  placeholder="N° de suivi (optionnel)"
                  class="w-40 rounded-lg border border-sky-200 bg-white px-2 py-1 text-[11px] text-zinc-900 placeholder-zinc-400 focus:border-sky-600 focus:outline-hidden dark:border-sky-800 dark:bg-zinc-900 dark:text-zinc-100"
                />
                <button
                  id={"save-shipping-#{order.id}"}
                  type="submit"
                  class="rounded-lg bg-sky-700 px-2.5 py-1 text-[11px] font-semibold text-white transition hover:bg-sky-600"
                >
                  Enregistrer
                </button>
              </form>
            </div>
          </div>
        <% end %>

        <%= if is_binary(order.notes) and String.trim(order.notes) != "" do %>
          <div class="flex items-center gap-2 rounded-2xl border border-amber-200/70 bg-amber-50/70 px-3 py-1.5 text-xs text-amber-900 dark:border-amber-900/50 dark:bg-amber-950/40 dark:text-amber-200">
            <.icon
              name="hero-chat-bubble-left-ellipsis"
              class="size-4 shrink-0 text-amber-600 dark:text-amber-400"
            />
            <span class="font-medium">{order.notes}</span>
          </div>
        <% end %>

        <!-- Détail des articles de la commande -->
        <% {merch_order_items, sticker_order_items} =
          Enum.split_with(order.order_items, &OrderItem.merch_item?/1) %>

        <div :if={merch_order_items != []} class="space-y-2">
          <p class="text-[10px] font-bold uppercase tracking-wider text-indigo-700 dark:text-indigo-300">
            Pièces Galerie & Merch ({length(merch_order_items)})
          </p>
          <div class="grid grid-cols-1 gap-2.5 sm:grid-cols-2 lg:grid-cols-3">
            <div
              :for={item <- merch_order_items}
              class="flex items-start gap-3 overflow-hidden rounded-2xl border border-indigo-200/80 bg-indigo-50/40 p-2.5 dark:border-indigo-900/50 dark:bg-indigo-950/20"
            >
              <% deleted? = OrderItem.deleted_product?(item) %>
              <% item_img = OrderItem.image_path(item) %>
              <% item_name = OrderItem.display_name(item) %>
              <% item_type = OrderItem.effective_product_type(item) %>
              <button
                id={"preview-order-item-#{item.id}"}
                type="button"
                phx-click="open_order_item_preview"
                phx-value-order_id={order.id}
                phx-value-item_id={item.id}
                title={
                  if(deleted?,
                    do: "Article supprimé du catalogue",
                    else: "Agrandir et comparer les tirages"
                  )
                }
                class="group relative flex size-20 shrink-0 flex-col items-center justify-center overflow-hidden rounded-xl border border-zinc-200 bg-white p-1 shadow-2xs transition hover:border-indigo-500 dark:border-zinc-700 dark:bg-zinc-900"
              >
                <%= if item_img do %>
                  <img
                    src={Catalog.thumbnail_path(item_img)}
                    onerror={"this.onerror=null;this.src='#{item_img}'"}
                    alt={item_name}
                    loading="lazy"
                    decoding="async"
                    class="h-full w-full object-contain transition group-hover:scale-105"
                  />
                  <span class="absolute bottom-1 right-1 flex size-5 items-center justify-center rounded-full bg-zinc-900/80 text-white opacity-80 transition group-hover:opacity-100">
                    <.icon name="hero-magnifying-glass-plus" class="size-3" />
                  </span>
                <% else %>
                  <.icon name="hero-photo" class="size-5 text-zinc-400" />
                  <span class="mt-0.5 text-center text-[9px] font-semibold leading-tight text-zinc-400">
                    Image non dispo
                  </span>
                <% end %>
              </button>

              <div class="min-w-0 flex-1 space-y-1">
                <div class="flex flex-wrap items-center gap-1">
                  <p class="truncate text-xs font-bold text-zinc-900 dark:text-zinc-100">
                    {item_name}
                  </p>
                  <span class="shrink-0 rounded-full bg-indigo-600 px-1.5 py-0.5 text-[9px] font-bold text-white">
                    {Sticker.product_type_label(item_type)}
                  </span>
                  <span
                    :if={deleted?}
                    class="shrink-0 rounded-full bg-zinc-200 px-1.5 py-0.5 text-[9px] font-bold text-zinc-700 dark:bg-zinc-700 dark:text-zinc-300"
                  >
                    Supprimé
                  </span>
                  <span
                    :if={item.sticker && item.sticker.preorder}
                    class="shrink-0 rounded-full bg-amber-100 px-1.5 py-0.5 text-[9px] font-bold text-amber-800 dark:bg-amber-950 dark:text-amber-300"
                  >
                    Prévente
                  </span>
                </div>

                <div
                  :if={is_binary(Map.get(item, :variant_label)) and item.variant_label != ""}
                  class="flex flex-wrap items-center gap-1"
                >
                  <span class="inline-flex items-center rounded-lg bg-violet-600 px-2 py-0.5 text-[11px] font-bold text-white shadow-2xs">
                    {item.variant_label}
                  </span>
                  <span
                    :if={item.variant && is_binary(item.variant.notes) && item.variant.notes != ""}
                    class="truncate text-[10px] italic text-zinc-600 dark:text-zinc-300"
                  >
                    {item.variant.notes}
                  </span>
                </div>

                <div class="flex flex-wrap items-center gap-1.5 text-[11px]">
                  <span class="rounded-md bg-zinc-900 px-1.5 py-0.5 text-[10px] font-bold text-white dark:bg-zinc-100 dark:text-zinc-900">
                    ×{item.quantity}
                  </span>
                  <span class="font-bold tabular-nums text-zinc-800 dark:text-zinc-200">
                    {Catalog.format_price_cents(item.unit_price_cents)}
                  </span>
                  <span
                    :if={item.sticker && item.sticker.pay_what_you_want}
                    class="rounded-full bg-emerald-100 px-1.5 py-0.5 text-[9px] font-bold text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300"
                  >
                    Prix libre
                  </span>
                  <button
                    :if={not deleted?}
                    type="button"
                    phx-click="open_admin_sticker_modal"
                    phx-value-id={item.sticker.id}
                    class="ml-auto text-[10px] font-semibold text-indigo-700 underline hover:text-indigo-500 dark:text-indigo-300"
                  >
                    Fiche
                  </button>
                </div>
              </div>
            </div>
          </div>
        </div>

        <div :if={sticker_order_items != []} class="space-y-1.5">
          <p
            :if={merch_order_items != []}
            class="text-[10px] font-bold uppercase tracking-wider text-zinc-500"
          >
            Stickers A4 ({length(sticker_order_items)})
          </p>
          <div class="grid grid-cols-1 gap-2.5 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4">
            <div
              :for={item <- sticker_order_items}
              class="flex items-center gap-2.5 overflow-hidden rounded-2xl border border-zinc-100 bg-zinc-50/60 p-2 dark:border-zinc-800 dark:bg-zinc-800/40"
            >
              <% deleted? = OrderItem.deleted_product?(item) %>
              <% item_img = OrderItem.image_path(item) %>
              <% item_name = OrderItem.display_name(item) %>
              <button
                id={"preview-order-item-#{item.id}"}
                type="button"
                phx-click="open_order_item_preview"
                phx-value-order_id={order.id}
                phx-value-item_id={item.id}
                class="flex size-11 shrink-0 items-center justify-center overflow-hidden rounded-xl bg-white p-1 drop-shadow-2xs transition hover:ring-2 hover:ring-zinc-400 dark:bg-zinc-900"
                title={if(deleted?, do: "Image non disponible", else: "Agrandir")}
              >
                <%= if item_img do %>
                  <img
                    src={Catalog.thumbnail_path(item_img)}
                    onerror={"this.onerror=null;this.src='#{item_img}'"}
                    alt={item_name}
                    loading="lazy"
                    decoding="async"
                    class="h-full w-full object-contain"
                  />
                <% else %>
                  <.icon name="hero-photo" class="size-4 text-zinc-400" />
                <% end %>
              </button>
              <div class="min-w-0 flex-1">
                <div class="flex items-center gap-1">
                  <p class="truncate text-xs font-bold text-zinc-900 dark:text-zinc-100">
                    {item_name}
                  </p>
                  <span
                    :if={deleted?}
                    class="shrink-0 rounded-full bg-zinc-200 px-1.5 py-0.5 text-[9px] font-bold text-zinc-700 dark:bg-zinc-700 dark:text-zinc-300"
                  >
                    Supprimé
                  </span>
                  <span
                    :if={item.sticker && item.sticker.custom}
                    class="shrink-0 rounded-full bg-indigo-100 px-1.5 py-0.5 text-[9px] font-bold text-indigo-800 dark:bg-indigo-950 dark:text-indigo-300"
                  >
                    Perso
                  </span>
                </div>
                <div class="mt-0.5 flex flex-wrap items-center gap-1.5">
                  <span class="rounded-md bg-zinc-900 px-1.5 py-0.5 text-[10px] font-bold text-white dark:bg-zinc-100 dark:text-zinc-900">
                    ×{item.quantity}
                  </span>
                  <span class="truncate text-[11px] font-medium text-zinc-600 dark:text-zinc-300">
                    {item_format_label(item)}
                  </span>
                  <span :if={deleted?} class="text-[10px] italic text-zinc-400">
                    · Image non dispo
                  </span>
                </div>
              </div>
            </div>
          </div>
        </div>
      </article>

      <div :if={@has_more_orders} class="flex justify-center pt-2">
        <button
          id="load-more-orders-btn"
          type="button"
          phx-click="load_more_orders"
          class="inline-flex items-center gap-2 rounded-2xl border border-zinc-200 bg-white px-5 py-2.5 text-xs font-semibold text-zinc-700 shadow-2xs transition hover:bg-zinc-50 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-200 dark:hover:bg-zinc-800"
        >
          <.icon name="hero-arrow-down" class="size-4" />
          <span>Charger plus de commandes</span>
        </button>
      </div>
    </div>

    <script :type={Phoenix.LiveView.ColocatedHook} name=".CopyShippingAddress">
      export default {
        mounted() {
          this.onClick = async () => {
            const addr = this.el.dataset.address || "";
            if (!addr) return;
            const labelEl = this.el.querySelector("[data-copy-label]");
            try {
              if (navigator.clipboard && navigator.clipboard.writeText) {
                await navigator.clipboard.writeText(addr);
              }
              if (labelEl) {
                labelEl.textContent = "Adresse copiée ✓";
                setTimeout(() => { labelEl.textContent = "Copier l'adresse"; }, 1800);
              }
            } catch (_e) {
              if (labelEl) labelEl.textContent = "Échec de copie";
            }
          };
          this.el.addEventListener("click", this.onClick);
        },
        destroyed() {
          if (this.onClick) this.el.removeEventListener("click", this.onClick);
        }
      };
    </script>
    """
  end

  attr :preview, :any, required: true

  def order_item_preview_modal(assigns) do
    ~H"""
    <% order = @preview.order %>
    <% item = @preview.item %>
    <% sticker = @preview.sticker %>
    <% item_name = OrderItem.display_name(item) %>
    <% item_img = if(sticker, do: Map.get(item, :variant_image_path) || sticker.image_path, else: nil) %>
    <% variants = if(sticker, do: Sticker.loaded_variants(sticker), else: []) %>
    <div
      id="admin-order-item-preview-modal"
      role="dialog"
      aria-modal="true"
      phx-window-keydown="close_order_item_preview"
      phx-key="escape"
      class="fixed inset-0 z-50 flex items-end justify-center sm:items-center sm:p-4"
    >
      <div
        class="fixed inset-0 bg-black/75 backdrop-blur-xs"
        phx-click="close_order_item_preview"
        aria-hidden="true"
      />

      <div class="relative z-10 max-h-[92dvh] w-full overflow-y-auto rounded-t-3xl border border-zinc-200 bg-white p-5 shadow-2xl dark:border-zinc-800 dark:bg-zinc-900 sm:max-w-3xl sm:rounded-3xl sm:p-6">
        <div class="flex items-start justify-between gap-3 border-b border-zinc-100 pb-3 dark:border-zinc-800">
          <div class="min-w-0">
            <div class="flex flex-wrap items-center gap-2">
              <span class="rounded-lg bg-zinc-900 px-2 py-0.5 font-mono text-xs font-bold text-white dark:bg-white dark:text-zinc-900">
                Commande #{order.id}
              </span>
              <span class="text-sm font-bold text-zinc-900 dark:text-zinc-50">
                {order.customer_name}
              </span>
              <span class={[
                "rounded-full px-2 py-0.5 text-[10px] font-bold",
                if(order.paid,
                  do: "bg-emerald-100 text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300",
                  else: "bg-amber-100 text-amber-800 dark:bg-amber-950 dark:text-amber-300"
                )
              ]}>
                {if order.paid, do: "Payé ✓", else: "À encaisser"}
              </span>
            </div>
            <p class="mt-1 text-xs text-zinc-500">
              {item_name}
              <span
                :if={is_nil(sticker)}
                class="ml-1 rounded-full bg-zinc-200 px-1.5 py-0.5 text-[10px] font-bold text-zinc-700 dark:bg-zinc-700 dark:text-zinc-300"
              >
                Supprimé
              </span>
              <span
                :if={is_binary(item.variant_label) and item.variant_label != ""}
                class="ml-1 rounded-md bg-violet-600 px-2 py-0.5 text-[11px] font-bold text-white"
              >
                {item.variant_label}
              </span>
              <span class="ml-1 font-semibold tabular-nums">
                · ×{item.quantity} · {Catalog.format_price_cents(item.unit_price_cents)}
              </span>
            </p>
            <p
              :if={item.variant && is_binary(item.variant.notes) && item.variant.notes != ""}
              class="mt-1 text-xs italic text-zinc-600 dark:text-zinc-300"
            >
              Note tirage : {item.variant.notes}
            </p>
          </div>

          <button
            id="close-order-item-preview-btn"
            type="button"
            phx-click="close_order_item_preview"
            aria-label="Fermer l'aperçu"
            class="rounded-xl p-1.5 text-zinc-400 hover:bg-zinc-100 hover:text-zinc-700 dark:hover:bg-zinc-800 dark:hover:text-zinc-200"
          >
            <.icon name="hero-x-mark" class="size-5" />
          </button>
        </div>

        <%= if item_img do %>
          <div class="mt-4 flex max-h-[56dvh] items-center justify-center overflow-hidden rounded-2xl border border-zinc-200/80 bg-zinc-100 p-3 dark:border-zinc-800 dark:bg-zinc-950">
            <img
              src={item_img}
              alt={item_name}
              class="max-h-[52dvh] max-w-full rounded-xl object-contain shadow-md"
            />
          </div>
        <% else %>
          <div class="mt-4 flex flex-col items-center justify-center gap-2 rounded-2xl border border-dashed border-zinc-300 bg-zinc-50 px-6 py-12 text-center dark:border-zinc-700 dark:bg-zinc-800/40">
            <.icon name="hero-photo" class="size-10 text-zinc-400" />
            <p class="text-sm font-semibold text-zinc-700 dark:text-zinc-200">
              Image non disponible
            </p>
            <p class="text-xs text-zinc-500">
              Cet article a été supprimé définitivement du catalogue.
            </p>
          </div>
        <% end %>

        <div
          :if={length(variants) > 1}
          id="order-item-series-comparison"
          class="mt-4 space-y-2 border-t border-zinc-100 pt-3 dark:border-zinc-800"
        >
          <p class="text-[11px] font-bold uppercase tracking-wider text-zinc-500">
            Comparer avec les autres tirages de la série ({length(variants)})
          </p>
          <div class="grid grid-cols-3 gap-2 sm:grid-cols-5">
            <div
              :for={v <- variants}
              class={[
                "flex flex-col items-center rounded-xl border p-1.5 text-center",
                if(v.id == item.variant_id,
                  do:
                    "border-indigo-600 bg-indigo-50/70 ring-2 ring-indigo-600/60 dark:border-indigo-400 dark:bg-indigo-950/40",
                  else:
                    "border-zinc-200 bg-zinc-50/60 opacity-75 dark:border-zinc-700 dark:bg-zinc-800/40"
                )
              ]}
            >
              <img
                src={Catalog.thumbnail_path(v.image_path)}
                onerror={"this.onerror=null;this.src='#{v.image_path}'"}
                alt={v.label}
                class="aspect-square w-full rounded-lg bg-white object-contain p-0.5 dark:bg-zinc-900"
              />
              <span class="mt-1 truncate text-[10px] font-bold text-zinc-800 dark:text-zinc-200">
                {v.label}
              </span>
              <span
                :if={v.id == item.variant_id}
                class="mt-0.5 rounded-full bg-indigo-600 px-1.5 py-0.5 text-[8px] font-bold uppercase text-white"
              >
                ← COMMANDÉ
              </span>
            </div>
          </div>
        </div>
      </div>
    </div>
    """
  end
end
