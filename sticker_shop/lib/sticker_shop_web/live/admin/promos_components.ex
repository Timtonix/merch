defmodule StickerShopWeb.Admin.PromosComponents do
  @moduledoc false
  use StickerShopWeb, :html

  import StickerShopWeb.Admin.FormParsers

  alias StickerShop.Catalog

  attr :all_tags, :any, required: true
  attr :new_promo_form, :any, required: true
  attr :promo_selected_sticker_ids, :any, required: true
  attr :promo_tiers, :any, required: true
  attr :promotions, :any, required: true
  attr :stickers, :any, required: true

  def promos_tab(assigns) do
    ~H"""
    <!-- Onglet Promos, Tarifs dégressifs & Codes -->
    <div class="grid items-start gap-8 lg:grid-cols-[26rem_minmax(0,1fr)]">
      <aside
        id="promo-creator-card"
        class="min-w-0 rounded-3xl border border-zinc-200/80 bg-white p-6 shadow-sm dark:border-zinc-800 dark:bg-zinc-900"
      >
        <div class="flex items-center gap-2">
          <span class="flex size-7 items-center justify-center rounded-lg bg-emerald-600 text-white">
            <.icon name="hero-ticket" class="size-4" />
          </span>
          <h2 class="text-lg font-semibold tracking-tight text-zinc-900 dark:text-zinc-50">
            Nouvelle offre promo
          </h2>
        </div>
        <p class="mt-1 text-xs text-zinc-500">
          Crée un code promo à saisir dans le panier ou un tarif dégressif automatique selon le nombre de stickers commandés.
        </p>

        <% auto_apply? = @new_promo_form[:auto_apply].value in [true, "true"] %>
        <% scope_type = @new_promo_form[:scope_type].value || "tag" %>

        <.form
          for={@new_promo_form}
          id="new-promo-form"
          phx-change="validate_promo"
          phx-submit="save_promo"
          class="mt-5 space-y-4"
        >
          <.input
            field={@new_promo_form[:name]}
            type="text"
            label="Nom de l'offre"
            placeholder="ex: Tarif Militant dégressif, Code Soirée..."
            required
          />

          <div class="rounded-2xl border border-zinc-200/80 bg-zinc-50/70 p-3 dark:border-zinc-800 dark:bg-zinc-800/40">
            <.input
              field={@new_promo_form[:auto_apply]}
              type="checkbox"
              label="Application automatique (sans code promo à taper)"
            />

            <%= if not auto_apply? do %>
              <div class="mt-2.5">
                <.input
                  field={@new_promo_form[:code]}
                  type="text"
                  label="Code promo (majuscules)"
                  placeholder="ex: MILITANT, PROMO20..."
                  required
                />
              </div>
            <% end %>
          </div>

          <.input
            field={@new_promo_form[:scope_type]}
            type="select"
            label="Stickers concernés"
            options={[
              {"Par tag (ex: #militant)", "tag"},
              {"Sélection manuelle de stickers", "stickers"},
              {"Toute la boutique", "all"}
            ]}
          />

          <%= if scope_type == "tag" do %>
            <div class="space-y-2">
              <.input
                field={@new_promo_form[:target_tag]}
                type="text"
                label="Tag ciblé"
                placeholder="ex: militant"
                required
              />
              <%= if @all_tags != [] do %>
                <div class="flex flex-wrap items-center gap-1">
                  <span class="text-[10px] font-medium text-zinc-400">Tags du catalogue :</span>
                  <button
                    :for={tag <- @all_tags}
                    type="button"
                    phx-click="select_promo_tag"
                    phx-value-tag={tag}
                    class={[
                      "rounded-full px-2 py-0.5 text-[10px] font-semibold transition",
                      if(@new_promo_form[:target_tag].value == tag,
                        do: "bg-zinc-900 text-white dark:bg-white dark:text-zinc-900",
                        else:
                          "border border-zinc-200 bg-zinc-50 text-zinc-600 hover:bg-zinc-100 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-300"
                      )
                    ]}
                  >
                    #{tag}
                  </button>
                </div>
              <% end %>
            </div>
          <% end %>

          <%= if scope_type == "stickers" do %>
            <div class="space-y-2">
              <div class="flex items-center justify-between">
                <span class="text-xs font-medium text-zinc-700 dark:text-zinc-300">
                  Choisis les stickers éligibles :
                </span>
                <span class="text-[11px] font-bold text-emerald-700 dark:text-emerald-400">
                  {length(@promo_selected_sticker_ids)} sélectionné(s)
                </span>
              </div>

              <div
                id="promo-sticker-picker"
                class="grid max-h-52 grid-cols-3 gap-2 overflow-y-auto rounded-2xl border border-zinc-200 bg-zinc-50/70 p-2 dark:border-zinc-700 dark:bg-zinc-800/40"
              >
                <button
                  :for={s <- @stickers}
                  id={"promo-pick-sticker-#{s.id}"}
                  type="button"
                  phx-click="toggle_promo_sticker"
                  phx-value-id={s.id}
                  class={[
                    "flex flex-col items-center gap-1 rounded-xl border p-1.5 text-center transition",
                    if(s.id in @promo_selected_sticker_ids,
                      do:
                        "border-emerald-500 bg-emerald-50 ring-2 ring-emerald-500/40 dark:bg-emerald-950/60",
                      else:
                        "border-zinc-200 bg-white hover:border-zinc-300 dark:border-zinc-700 dark:bg-zinc-900"
                    )
                  ]}
                >
                  <img
                    src={Catalog.thumbnail_path(s.image_path)}
                    onerror={"this.onerror=null;this.src='#{s.image_path}'"}
                    alt={s.name}
                    class="size-10 object-contain"
                  />
                  <span class="w-full truncate text-[10px] font-semibold text-zinc-800 dark:text-zinc-200">
                    {s.name}
                  </span>
                </button>
              </div>
            </div>
          <% end %>

          <!-- Éditeur dynamique des paliers quantité -> réduction % -->
          <div
            id="promo-tiers-builder"
            class="space-y-2.5 rounded-2xl border border-zinc-200/80 bg-zinc-50/70 p-3.5 dark:border-zinc-800 dark:bg-zinc-800/40"
          >
            <div class="flex flex-wrap items-center justify-between gap-2">
              <span class="text-xs font-bold text-zinc-800 dark:text-zinc-200">
                Paliers de remise
              </span>
              <div class="flex items-center gap-1.5">
                <button
                  id="preset-progressive-tiers-btn"
                  type="button"
                  phx-click="apply_progressive_preset"
                  class="rounded-lg border border-emerald-200 bg-emerald-50 px-2 py-1 text-[10px] font-bold text-emerald-800 hover:bg-emerald-100 dark:border-emerald-800 dark:bg-emerald-950 dark:text-emerald-300"
                >
                  Dégressif 5 / 10 / 20
                </button>
                <button
                  id="add-promo-tier-btn"
                  type="button"
                  phx-click="add_promo_tier"
                  class="rounded-lg border border-zinc-200 bg-white px-2 py-1 text-[10px] font-bold text-zinc-700 hover:bg-zinc-100 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-200"
                >
                  + Palier
                </button>
              </div>
            </div>

            <div class="space-y-2">
              <div
                :for={{tier, idx} <- Enum.with_index(@promo_tiers)}
                id={"promo-tier-row-#{idx}"}
                class="flex flex-wrap items-center gap-1.5 text-xs"
              >
                <span class="shrink-0 text-[11px] font-medium text-zinc-500">Dès</span>
                <input
                  id={"promo-tier-qty-#{idx}"}
                  type="number"
                  name={"new_promo[tiers][#{idx}][min_qty]"}
                  value={tier["min_qty"]}
                  min="1"
                  required
                  class="w-16 rounded-lg border border-zinc-200 bg-white px-2 py-1 text-center text-xs font-semibold text-zinc-900 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-100"
                />
                <span class="shrink-0 text-[11px] font-medium text-zinc-500">u → -</span>
                <input
                  id={"promo-tier-pct-#{idx}"}
                  type="number"
                  name={"new_promo[tiers][#{idx}][discount_percent]"}
                  value={tier["discount_percent"]}
                  min="1"
                  max="100"
                  required
                  class="w-16 rounded-lg border border-zinc-200 bg-white px-2 py-1 text-center text-xs font-semibold text-zinc-900 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-100"
                />
                <span class="shrink-0 text-[11px] font-bold text-zinc-700 dark:text-zinc-300">
                  %
                </span>
                <button
                  :if={length(@promo_tiers) > 1}
                  id={"remove-promo-tier-#{idx}"}
                  type="button"
                  phx-click="remove_promo_tier"
                  phx-value-index={idx}
                  class="ml-auto rounded-lg p-1 text-zinc-400 hover:bg-rose-50 hover:text-rose-600 dark:hover:bg-rose-950/40"
                  title="Supprimer ce palier"
                >
                  <.icon name="hero-x-mark" class="size-3.5" />
                </button>
              </div>
            </div>
            <p class="text-[10px] leading-relaxed text-zinc-500">
              Les quantités sont cumulées entre tous les stickers ciblés dans le panier. 1 seul palier dès « 1 u » = remise fixe classique.
            </p>
          </div>

          <button
            id="save-promo-btn"
            type="submit"
            class="w-full rounded-xl bg-zinc-900 px-4 py-2.5 text-sm font-semibold text-white shadow transition hover:bg-zinc-700 dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-200"
          >
            Enregistrer l'offre promo
          </button>
        </.form>
      </aside>

      <section class="space-y-4">
        <div>
          <h2 class="text-lg font-semibold tracking-tight text-zinc-900 dark:text-zinc-50">
            Offres & codes actifs ({length(@promotions)})
          </h2>
          <p class="text-xs text-zinc-500">
            Si plusieurs offres s'appliquent à un même sticker dans le panier, la meilleure réduction est retenue automatiquement.
          </p>
        </div>

        <div id="admin-promos-list" class="space-y-3">
          <div
            :if={@promotions == []}
            id="admin-promos-empty"
            class="rounded-3xl border border-dashed border-zinc-300 px-6 py-12 text-center text-sm text-zinc-500 dark:border-zinc-800"
          >
            Aucune offre ou code promo configuré pour le moment.
          </div>

          <article
            :for={promo <- @promotions}
            id={"admin-promo-#{promo.id}"}
            class={[
              "flex flex-col justify-between gap-4 rounded-3xl border bg-white p-5 shadow-2xs transition sm:flex-row sm:items-center dark:bg-zinc-900",
              if(promo.active,
                do: "border-zinc-200/80 dark:border-zinc-800",
                else: "border-zinc-200/60 opacity-65 dark:border-zinc-800/60"
              )
            ]}
          >
            <div class="space-y-2 min-w-0">
              <div class="flex flex-wrap items-center gap-2">
                <h3 class="text-base font-bold text-zinc-900 dark:text-zinc-50">
                  {promo.name}
                </h3>
                <%= if promo.auto_apply do %>
                  <span class="rounded-full bg-emerald-100 px-2.5 py-0.5 text-[10px] font-bold uppercase tracking-wider text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300">
                    Automatique
                  </span>
                <% else %>
                  <span class="rounded-full bg-indigo-100 px-2.5 py-0.5 font-mono text-[11px] font-bold text-indigo-800 dark:bg-indigo-950 dark:text-indigo-300">
                    CODE : {promo.code}
                  </span>
                <% end %>

                <span class={[
                  "rounded-full px-2 py-0.5 text-[10px] font-bold",
                  if(promo.active,
                    do: "bg-zinc-900 text-white dark:bg-white dark:text-zinc-900",
                    else: "bg-zinc-200 text-zinc-600 dark:bg-zinc-800 dark:text-zinc-400"
                  )
                ]}>
                  {if promo.active, do: "Actif", else: "Inactif"}
                </span>
              </div>

              <p class="text-xs text-zinc-600 dark:text-zinc-400">
                <strong>Cible :</strong>
                {promo_scope_description(promo, @stickers)}
                <span class="text-zinc-400">
                  ({promo_matching_stickers_count(promo, @stickers)} sticker(s) dans le catalogue)
                </span>
              </p>

              <div class="flex flex-wrap items-center gap-1.5 pt-0.5">
                <span
                  :for={tier_label <- format_tiers_summary(promo.tiers)}
                  class="rounded-lg border border-zinc-200 bg-zinc-50 px-2 py-0.5 text-[11px] font-bold tabular-nums text-zinc-800 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-200"
                >
                  {tier_label}
                </span>
              </div>
            </div>

            <div class="flex shrink-0 items-center gap-2">
              <button
                id={"toggle-promo-#{promo.id}"}
                type="button"
                phx-click="toggle_promo"
                phx-value-id={promo.id}
                class="rounded-xl border border-zinc-200 px-3 py-1.5 text-xs font-semibold text-zinc-700 transition hover:bg-zinc-50 dark:border-zinc-700 dark:text-zinc-200 dark:hover:bg-zinc-800"
              >
                {if promo.active, do: "Désactiver", else: "Activer"}
              </button>
              <button
                id={"delete-promo-#{promo.id}"}
                type="button"
                phx-click="delete_promo"
                phx-value-id={promo.id}
                data-confirm={"Supprimer l'offre « #{promo.name} » ?"}
                class="rounded-xl border border-zinc-200 p-2 text-zinc-400 transition hover:border-rose-200 hover:bg-rose-50 hover:text-rose-600 dark:border-zinc-700 dark:hover:bg-rose-950/40"
                title="Supprimer"
              >
                <.icon name="hero-trash" class="size-4" />
              </button>
            </div>
          </article>
        </div>
      </section>
    </div>
    """
  end
end
