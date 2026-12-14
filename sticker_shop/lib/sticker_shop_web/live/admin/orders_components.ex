defmodule StickerShopWeb.Admin.OrdersComponents do
  @moduledoc false
  use StickerShopWeb, :html

  import StickerShopWeb.Admin.FormParsers

  alias StickerShop.Catalog
  alias StickerShop.Catalog.Sticker
  alias StickerShop.Orders

  attr :admin_order_search, :any, required: true
  attr :all_orders_count, :any, required: true
  attr :cancelled_orders_count, :any, required: true
  attr :cost_summary, :any, required: true
  attr :estimated_pages, :any, required: true
  attr :filtered_orders, :any, required: true
  attr :fulfilled_orders_count, :any, required: true
  attr :has_more_orders, :any, required: true
  attr :paid_orders_count, :any, required: true
  attr :payment_summary, :any, required: true
  attr :pending_orders_count, :any, required: true
  attr :pending_stickers_count, :any, required: true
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
              data-confirm={"Marquer les #{@pending_orders_count} commandes comme imprimées et envoyer les emails aux clients ?"}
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
          placeholder="Rechercher nom, email ou #ID..."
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
                  {status_label(order.status)}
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
              Marquer imprimée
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
              Marquer livrée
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
                  id={"download-order-#{order.id}-pdf-btn"}
                  href={~p"/admin/print-sheet/pdf?order_id=#{order.id}"}
                  class="flex w-full items-center gap-2 rounded-xl px-2.5 py-2 font-medium text-zinc-700 hover:bg-zinc-100 dark:text-zinc-200 dark:hover:bg-zinc-800"
                >
                  <.icon name="hero-arrow-down-tray" class="size-3.5" />
                  <span>Télécharger PDF</span>
                </.link>
                <.link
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
                    if order.status in [:printed, :fulfilled],
                      do: "printed",
                      else: "confirmation"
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
        <div class="grid grid-cols-1 gap-2.5 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4">
          <div
            :for={item <- order.order_items}
            class="flex items-center gap-2.5 overflow-hidden rounded-2xl border border-zinc-100 bg-zinc-50/60 p-2 dark:border-zinc-800 dark:bg-zinc-800/40"
          >
            <% item_img = Map.get(item, :variant_image_path) || item.sticker.image_path %>
            <img
              src={Catalog.thumbnail_path(item_img)}
              onerror={"this.onerror=null;this.src='#{item_img}'"}
              alt={item.sticker.name}
              loading="lazy"
              decoding="async"
              class="size-11 shrink-0 rounded-xl bg-white p-1 object-contain drop-shadow-2xs dark:bg-zinc-900"
            />
            <div class="min-w-0 flex-1">
              <div class="flex items-center gap-1">
                <p class="truncate text-xs font-bold text-zinc-900 dark:text-zinc-100">
                  {item.sticker.name}
                </p>
                <span
                  :if={is_binary(Map.get(item, :variant_label)) and item.variant_label != ""}
                  class="shrink-0 rounded-full bg-violet-100 px-1.5 py-0.5 text-[9px] font-bold text-violet-800 dark:bg-violet-950 dark:text-violet-300"
                >
                  {item.variant_label}
                </span>
                <span
                  :if={item.sticker.custom}
                  class="shrink-0 rounded-full bg-indigo-100 px-1.5 py-0.5 text-[9px] font-bold text-indigo-800 dark:bg-indigo-950 dark:text-indigo-300"
                >
                  Perso
                </span>
                <span
                  :if={Sticker.merch_item?(item.sticker)}
                  class="shrink-0 rounded-full bg-zinc-200 px-1.5 py-0.5 text-[9px] font-bold text-zinc-800 dark:bg-zinc-700 dark:text-zinc-200"
                >
                  {Sticker.product_type_label(item.sticker.product_type)}
                </span>
                <span
                  :if={item.sticker.preorder}
                  class="shrink-0 rounded-full bg-amber-100 px-1.5 py-0.5 text-[9px] font-bold text-amber-800 dark:bg-amber-950 dark:text-amber-300"
                >
                  Prévente
                </span>
              </div>
              <div class="mt-0.5 flex flex-wrap items-center gap-1.5">
                <span class="rounded-md bg-zinc-900 px-1.5 py-0.5 text-[10px] font-bold text-white dark:bg-zinc-100 dark:text-zinc-900">
                  ×{item.quantity}
                </span>
                <span class="truncate text-[11px] font-medium text-zinc-600 dark:text-zinc-300">
                  {item_format_label(item)}
                </span>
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
    """
  end
end
