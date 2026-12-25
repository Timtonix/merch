defmodule StickerShopWeb.CustomStickerEditor do
  @moduledoc """
  Functional component rendering the interactive SVG round sticker customizer
  (`/creer`), backed by the `CustomStickerEditor` JS hook for 60 fps pan/zoom
  and client-side `@imgly/background-removal`.
  """

  use StickerShopWeb, :html

  alias StickerShop.Catalog
  alias StickerShop.Catalog.Formats
  alias StickerShop.CustomStickers

  attr :formats, :list, required: true
  attr :my_custom_stickers, :list, default: []
  attr :last_created_custom, :any, default: nil
  attr :quantities, :map, default: %{}

  def editor(assigns) do
    ~H"""
    <div class="space-y-6">
      <div class="flex flex-wrap items-center justify-between gap-3">
        <.link
          id="back-to-shop-btn"
          patch={~p"/boutique"}
          class="inline-flex items-center gap-1.5 rounded-full border border-zinc-200 bg-white px-3.5 py-1.5 text-xs font-semibold text-zinc-700 shadow-2xs transition hover:bg-zinc-50 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-200"
        >
          <.icon name="hero-arrow-left" class="size-3.5" />
          <span>Retour à la boutique</span>
        </.link>

        <span
          id="custom-retention-notice"
          class="inline-flex max-w-full items-center gap-1.5 rounded-full border border-amber-200/80 bg-amber-50/80 px-3 py-1 text-[11px] font-medium leading-snug text-amber-900 dark:border-amber-900/60 dark:bg-amber-950/40 dark:text-amber-200"
        >
          <.icon name="hero-clock" class="size-3.5 shrink-0" />
          <span>Créations privées conservées 7 jours (sauf ajout au catalogue)</span>
        </span>
      </div>

      <div
        id="custom-connection-banner"
        class="hidden items-center gap-2 rounded-2xl border border-amber-200 bg-amber-50 px-3.5 py-2.5 text-xs font-semibold text-amber-900 dark:border-amber-900/60 dark:bg-amber-950/50 dark:text-amber-200"
      >
        <.icon name="hero-wifi" class="size-4 shrink-0 text-amber-600 dark:text-amber-400" />
        <span>
          Connexion instable ou hors-ligne — ton brouillon reste sauvegardé localement.
        </span>
      </div>

      <div
        :if={@last_created_custom && @last_created_custom.sticker}
        id="custom-created-banner"
        class="flex flex-wrap items-center gap-3 rounded-2xl border border-emerald-200 bg-emerald-50/80 p-3 dark:border-emerald-900/60 dark:bg-emerald-950/40"
      >
        <img
          src={Catalog.thumbnail_path(@last_created_custom.sticker.image_path)}
          onerror={"this.onerror=null;this.src='#{@last_created_custom.sticker.image_path}'"}
          alt={@last_created_custom.sticker.name}
          class="size-14 shrink-0 rounded-xl bg-white object-contain p-1 shadow-2xs"
        />
        <div class="min-w-0 flex-1">
          <p class="text-sm font-bold text-emerald-900 dark:text-emerald-200">
            Sticker créé et ajouté au panier ✓
          </p>
          <p class="truncate text-[11px] text-emerald-800/80 dark:text-emerald-300/80">
            {@last_created_custom.sticker.name}
          </p>
        </div>
        <div class="flex flex-wrap items-center gap-2">
          <a
            id="download-created-custom-btn"
            href={@last_created_custom.sticker.image_path}
            download={CustomStickers.download_filename(@last_created_custom.sticker.name)}
            class="inline-flex items-center gap-1 rounded-xl border border-emerald-300 bg-white px-3 py-1.5 text-xs font-semibold text-emerald-800 shadow-2xs transition hover:bg-emerald-50 active:scale-95 dark:border-emerald-800 dark:bg-zinc-900 dark:text-emerald-200"
          >
            <.icon name="hero-arrow-down-tray" class="size-3.5" />
            <span>Télécharger PNG</span>
          </a>
          <button
            id="share-created-custom-btn"
            type="button"
            phx-hook=".ShareCreatedLink"
            data-share-path={~p"/s/#{@last_created_custom.public_token}"}
            data-share-title={@last_created_custom.sticker.name}
            class="inline-flex items-center gap-1 rounded-xl border border-emerald-300 bg-white px-3 py-1.5 text-xs font-semibold text-emerald-800 shadow-2xs transition hover:bg-emerald-50 active:scale-95 dark:border-emerald-800 dark:bg-zinc-900 dark:text-emerald-200"
          >
            <.icon name="hero-share" class="size-3.5" />
            <span data-share-label>Partager le lien</span>
          </button>
          <button
            id="created-open-cart-btn"
            type="button"
            phx-click="open_cart_drawer"
            class="inline-flex items-center gap-1 rounded-xl bg-emerald-700 px-3 py-1.5 text-xs font-semibold text-white shadow-2xs transition hover:bg-emerald-600 active:scale-95"
          >
            <.icon name="hero-shopping-bag" class="size-3.5" />
            <span>Voir le panier</span>
          </button>
        </div>

        <script :type={Phoenix.LiveView.ColocatedHook} name=".ShareCreatedLink">
          export default {
            mounted() {
              this.onClick = async () => {
                const rel = this.el.dataset.sharePath;
                if (!rel) return;
                const url = `${window.location.origin}${rel}`;
                const title = this.el.dataset.shareTitle || "Sticker";
                const labelEl = this.el.querySelector("[data-share-label]");
                if (matchMedia("(pointer: coarse)").matches && navigator.share) {
                  try {
                    await navigator.share({ title, url });
                    return;
                  } catch (e) {
                    if (e && e.name === "AbortError") return;
                  }
                }
                try {
                  await navigator.clipboard.writeText(url);
                  if (labelEl) {
                    labelEl.textContent = "Lien copié ✓";
                    setTimeout(() => { labelEl.textContent = "Partager le lien"; }, 1800);
                  }
                } catch (_e) {
                  if (labelEl) labelEl.textContent = rel;
                }
              };
              this.el.addEventListener("click", this.onClick);
            },
            destroyed() {
              if (this.onClick) this.el.removeEventListener("click", this.onClick);
            }
          };
        </script>
      </div>

      <section
        id="custom-sticker-editor"
        phx-hook="CustomStickerEditor"
        phx-update="ignore"
        class="rounded-3xl border border-zinc-200/80 bg-white p-4 shadow-sm sm:p-6 dark:border-zinc-800 dark:bg-zinc-900"
      >
        <div class="grid items-start gap-6 md:grid-cols-[minmax(0,22rem)_minmax(0,1fr)]">
          <!-- Colonne gauche : Aperçu SVG interactif + Zoom/Position -->
          <div class="min-w-0 space-y-4 md:sticky md:top-24">
            <div
              id="custom-svg-stage"
              phx-update="ignore"
              class="vinyl-studio-bg relative mx-auto aspect-square w-full max-w-[340px] cursor-grab overflow-hidden rounded-3xl border border-zinc-200/90 p-3 shadow-sm transition touch-none select-none active:cursor-grabbing dark:border-zinc-700"
            >
            </div>

            <div
              id="custom-stage-loader"
              class="pointer-events-none mx-auto -mt-4 hidden max-w-[340px] items-center justify-center gap-2 rounded-full bg-zinc-900/90 px-3 py-1.5 text-[11px] font-semibold text-white shadow-lg"
            >
              <span class="size-3 animate-spin rounded-full border-2 border-white/40 border-t-white" />
              <span id="custom-stage-loader-text">Traitement...</span>
            </div>

            <!-- Contrôles Zoom & Recentrer -->
            <div class="space-y-2 rounded-2xl border border-zinc-200/80 bg-zinc-50/70 p-3 dark:border-zinc-800 dark:bg-zinc-800/40">
              <div class="flex flex-wrap items-center justify-between gap-2 text-xs">
                <span class="font-semibold text-zinc-700 dark:text-zinc-200">Zoom photo</span>
                <div class="flex items-center gap-1.5">
                  <span
                    id="custom-zoom-label"
                    class="font-mono text-[11px] font-bold tabular-nums text-zinc-600 dark:text-zinc-300"
                  >
                    100%
                  </span>
                  <button
                    id="custom-reset-pos-btn"
                    type="button"
                    class="rounded-lg border border-zinc-200 bg-white px-2 py-0.5 text-[11px] font-semibold text-zinc-600 hover:bg-zinc-100 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-300"
                  >
                    Recentrer
                  </button>
                  <button
                    id="custom-reset-draft-btn"
                    type="button"
                    title="Effacer le brouillon et recommencer à zéro"
                    class="rounded-lg border border-zinc-200 bg-white px-2 py-0.5 text-[11px] font-semibold text-zinc-500 hover:bg-rose-50 hover:text-rose-600 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-400"
                  >
                    Réinitialiser
                  </button>
                </div>
              </div>

              <div class="flex items-center gap-2">
                <button
                  id="custom-zoom-dec"
                  type="button"
                  aria-label="Dézoomer"
                  class="flex size-8 shrink-0 items-center justify-center rounded-xl border border-zinc-200 bg-white text-zinc-700 hover:bg-zinc-100 active:scale-95 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-200"
                >
                  <.icon name="hero-minus" class="size-3.5" />
                </button>
                <input
                  id="custom-zoom-range"
                  type="range"
                  min="0.4"
                  max="4.0"
                  step="0.02"
                  value="1.00"
                  aria-label="Niveau de zoom"
                  class="h-2 flex-1 cursor-pointer accent-zinc-900 dark:accent-white"
                />
                <button
                  id="custom-zoom-inc"
                  type="button"
                  aria-label="Zoomer"
                  class="flex size-8 shrink-0 items-center justify-center rounded-xl border border-zinc-200 bg-white text-zinc-700 hover:bg-zinc-100 active:scale-95 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-200"
                >
                  <.icon name="hero-plus" class="size-3.5" />
                </button>
              </div>

              <div id="custom-fit-mode-controls" class="grid grid-cols-2 gap-1.5 pt-1">
                <button
                  id="custom-fit-cover-btn"
                  type="button"
                  data-fit-mode="cover"
                  disabled
                  aria-pressed="true"
                  class="inline-flex items-center justify-center gap-1.5 rounded-xl border border-zinc-900 bg-zinc-900 px-2.5 py-1.5 text-[11px] font-semibold text-white transition active:scale-[0.98] disabled:cursor-not-allowed disabled:opacity-45 dark:border-white dark:bg-white dark:text-zinc-900"
                >
                  <.icon name="hero-arrows-pointing-out" class="size-3.5" />
                  <span>Remplir le rond</span>
                </button>
                <button
                  id="custom-fit-contain-btn"
                  type="button"
                  data-fit-mode="contain"
                  disabled
                  aria-pressed="false"
                  class="inline-flex items-center justify-center gap-1.5 rounded-xl border border-zinc-200 bg-white px-2.5 py-1.5 text-[11px] font-semibold text-zinc-700 transition hover:bg-zinc-100 active:scale-[0.98] disabled:cursor-not-allowed disabled:opacity-45 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-200"
                >
                  <.icon name="hero-arrows-pointing-in" class="size-3.5" />
                  <span>Tout afficher</span>
                </button>
              </div>
            </div>
          </div>

          <!-- Colonne droite : Photo, Détourage IA, Textes courbés & Panier -->
          <div class="min-w-0 space-y-5">
            <!-- 1. Photo & Détourage navigateur -->
            <div class="space-y-2.5">
              <span class="block text-xs font-bold uppercase tracking-wider text-zinc-500">
                1. Photo centrale
              </span>

              <div class="flex flex-wrap items-center gap-2">
                <label
                  for="custom-photo-input"
                  class="inline-flex cursor-pointer items-center gap-2 rounded-2xl border border-zinc-300 bg-white px-4 py-2.5 text-xs font-semibold text-zinc-800 shadow-2xs transition hover:border-zinc-400 hover:bg-zinc-50 active:scale-[0.98] dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-100"
                >
                  <.icon name="hero-photo" class="size-4" />
                  <span>Choisir une photo</span>
                </label>
                <input
                  id="custom-photo-input"
                  type="file"
                  accept="image/png,image/jpeg,image/webp,image/heic,image/heif,.heic,.heif,.jpg,.jpeg,.png,.webp"
                  class="sr-only"
                />

                <button
                  id="custom-remove-bg-btn"
                  type="button"
                  disabled
                  class="inline-flex items-center gap-1.5 rounded-2xl border border-emerald-300 bg-emerald-50 px-3.5 py-2.5 text-xs font-semibold text-emerald-800 transition hover:bg-emerald-100 active:scale-[0.98] disabled:cursor-not-allowed disabled:opacity-45 dark:border-emerald-800 dark:bg-emerald-950/60 dark:text-emerald-200"
                >
                  <.icon name="hero-sparkles" class="size-4" />
                  <span>Détourer le sujet</span>
                </button>

                <button
                  id="custom-restore-bg-btn"
                  type="button"
                  class="hidden inline-flex items-center gap-1 rounded-2xl border border-zinc-200 bg-zinc-50 px-3 py-2 text-xs font-semibold text-zinc-700 hover:bg-zinc-100 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-200"
                >
                  <.icon name="hero-arrow-uturn-left" class="size-3.5" />
                  <span>Revenir à l'image entière</span>
                </button>

                <button
                  id="custom-bw-toggle"
                  type="button"
                  disabled
                  aria-pressed="false"
                  class="inline-flex items-center gap-1.5 rounded-2xl border border-zinc-200 bg-white px-3.5 py-2.5 text-xs font-semibold text-zinc-700 transition hover:bg-zinc-50 active:scale-[0.98] disabled:cursor-not-allowed disabled:opacity-45 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-200"
                >
                  <.icon name="hero-adjustments-horizontal" class="size-4" />
                  <span>Noir & Blanc</span>
                </button>
              </div>

              <!-- Barre de progression détourage IA WebAssembly / Conversion HEIC -->
              <div
                id="custom-bg-progress"
                class="hidden space-y-1.5 rounded-2xl border border-emerald-200 bg-emerald-50/70 p-3 dark:border-emerald-900/50 dark:bg-emerald-950/40"
              >
                <div class="flex items-center justify-between text-[11px] font-semibold text-emerald-900 dark:text-emerald-200">
                  <span id="custom-bg-progress-text">Détourage en cours...</span>
                </div>
                <div class="h-1.5 w-full overflow-hidden rounded-full bg-emerald-200/70 dark:bg-emerald-900">
                  <div
                    id="custom-bg-progress-bar"
                    class="h-full bg-emerald-600 transition-all duration-150"
                    style="width: 10%;"
                  />
                </div>
              </div>

              <!-- Réglage avancé sur photo détourée : Nettoyage bords -->
              <div id="custom-cutout-controls" class="hidden space-y-3">
                <div class="space-y-2 rounded-2xl border border-emerald-200/80 bg-emerald-50/50 p-3 dark:border-emerald-900/50 dark:bg-emerald-950/25">
                  <div class="flex items-center justify-between gap-2">
                    <label
                      for="custom-cutout-cleanup"
                      class="text-xs font-semibold text-zinc-700 dark:text-zinc-200"
                    >
                      Nettoyage ombres & bords
                    </label>
                    <span
                      id="custom-cutout-cleanup-label"
                      class="font-mono text-[11px] font-bold tabular-nums text-emerald-700 dark:text-emerald-300"
                    >
                      130
                    </span>
                  </div>
                  <input
                    id="custom-cutout-cleanup"
                    type="range"
                    min="40"
                    max="220"
                    step="5"
                    value="130"
                    class="h-2 w-full cursor-pointer accent-emerald-600"
                  />
                </div>
              </div>

              <!-- Ombre couleur (disponible sur image détourée par l'IA ou PNG/WebP déjà transparent) -->
              <div
                id="custom-drop-shadow-section"
                class="hidden space-y-2.5 rounded-2xl border border-zinc-200/80 bg-zinc-50/70 p-3 dark:border-zinc-800 dark:bg-zinc-800/40"
              >
                <div class="flex flex-wrap items-center justify-between gap-2">
                  <button
                    id="custom-drop-shadow-toggle"
                    type="button"
                    aria-pressed="false"
                    class="inline-flex items-center gap-1.5 rounded-xl border border-zinc-200 bg-white px-3 py-1.5 text-xs font-semibold text-zinc-700 transition active:scale-[0.98]"
                  >
                    <.icon name="hero-square-2-stack" class="size-3.5" />
                    <span>Ombre couleur</span>
                  </button>
                  <span class="text-[11px] text-zinc-500 dark:text-zinc-400">
                    Sur image détourée ou PNG transparent
                  </span>
                </div>

                <div id="custom-drop-shadow-options" class="hidden space-y-2.5 pt-1">
                  <div class="flex flex-wrap items-center gap-2">
                    <span class="text-[11px] font-semibold text-zinc-600 dark:text-zinc-300">
                      Couleur :
                    </span>
                    <button
                      :for={
                        {hex, title} <- [
                          {"#ff0000", "Rouge vif"},
                          {"#000000", "Noir"},
                          {"#facc15", "Jaune"},
                          {"#2563eb", "Bleu"},
                          {"#ec4899", "Rose"},
                          {"#16a34a", "Vert"},
                          {"#8c50fc", "Violet"}
                        ]
                      }
                      type="button"
                      data-drop-swatch={hex}
                      title={title}
                      aria-label={"Ombre #{title}"}
                      class="size-6 rounded-full border border-zinc-300 shadow-2xs transition hover:scale-110 dark:border-zinc-600"
                      style={"background-color: #{hex};"}
                    />
                    <input
                      id="custom-drop-shadow-color"
                      type="color"
                      value="#ff0000"
                      aria-label="Couleur personnalisée de l'ombre"
                      class="size-6 cursor-pointer rounded border-0 bg-transparent p-0"
                    />
                  </div>

                  <div class="flex flex-wrap items-center justify-between gap-2">
                    <div class="flex items-center gap-1">
                      <span class="mr-1 text-[11px] font-semibold text-zinc-600 dark:text-zinc-300">
                        Direction :
                      </span>
                      <button
                        :for={
                          {dir, label} <- [
                            {"ne", "↗"},
                            {"se", "↘"},
                            {"sw", "↙"},
                            {"nw", "↖"}
                          ]
                        }
                        type="button"
                        data-drop-dir={dir}
                        class="flex size-7 items-center justify-center rounded-lg border text-xs font-bold transition"
                      >
                        {label}
                      </button>
                    </div>

                    <div class="flex items-center gap-2">
                      <label
                        for="custom-drop-distance"
                        class="text-[11px] font-semibold text-zinc-600 dark:text-zinc-300"
                      >
                        Décalage
                      </label>
                      <input
                        id="custom-drop-distance"
                        type="range"
                        min="6"
                        max="36"
                        step="2"
                        value="22"
                        class="h-2 w-24 cursor-pointer accent-rose-600"
                      />
                      <span
                        id="custom-drop-distance-label"
                        class="font-mono text-[10px] font-bold tabular-nums text-zinc-500"
                      >
                        22 px
                      </span>
                    </div>
                  </div>
                </div>
              </div>

              <%!-- Couleur de fond du disque central --%>
              <div
                id="custom-bg-color-section"
                class="hidden space-y-2 rounded-2xl border border-zinc-200/80 bg-zinc-50/70 p-3 dark:border-zinc-800 dark:bg-zinc-800/40"
              >
                <span class="block text-xs font-semibold text-zinc-700 dark:text-zinc-200">
                  Couleur de fond du disque :
                </span>
                <div class="flex flex-wrap items-center gap-2">
                  <button
                    :for={
                      {hex, title} <- [
                        {"#ffffff", "Blanc"},
                        {"#18181b", "Noir"},
                        {"#dc2626", "Rouge"},
                        {"#facc15", "Jaune"},
                        {"#ec4899", "Rose"},
                        {"#2563eb", "Bleu"},
                        {"#16a34a", "Vert"}
                      ]
                    }
                    type="button"
                    data-bg-swatch={hex}
                    title={title}
                    aria-label={"Fond #{title}"}
                    class="size-7 rounded-full border border-zinc-300 shadow-2xs transition hover:scale-110 dark:border-zinc-600"
                    style={"background-color: #{hex};"}
                  />
                  <label
                    for="custom-inner-bg-picker"
                    class="inline-flex cursor-pointer items-center gap-1.5 rounded-full border border-zinc-200 bg-white px-2.5 py-1 text-[11px] font-medium text-zinc-600 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-300"
                  >
                    <span>Autre</span>
                    <input
                      id="custom-inner-bg-picker"
                      type="color"
                      value="#ffffff"
                      class="size-6 cursor-pointer border-0 bg-transparent p-0"
                    />
                  </label>
                </div>
              </div>
            </div>

            <!-- 2. Textes -->
            <div class="space-y-3 border-t border-zinc-100 pt-4 dark:border-zinc-800">
              <span class="block text-xs font-bold uppercase tracking-wider text-zinc-500">
                2. Textes
              </span>

              <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
                <div>
                  <label
                    for="custom-top-text"
                    class="block text-xs font-semibold text-zinc-700 dark:text-zinc-300"
                  >
                    Texte du haut
                  </label>
                  <input
                    id="custom-top-text"
                    type="text"
                    maxlength="36"
                    placeholder="ex: VOTRE STICKER"
                    class="mt-1 block w-full rounded-xl border border-zinc-300 bg-white px-3 py-2 text-sm font-semibold text-zinc-900 shadow-2xs focus:border-zinc-900 focus:outline-hidden dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-100"
                  />
                </div>

                <div>
                  <label
                    for="custom-bottom-text"
                    class="block text-xs font-semibold text-zinc-700 dark:text-zinc-300"
                  >
                    Texte du bas
                  </label>
                  <input
                    id="custom-bottom-text"
                    type="text"
                    maxlength="36"
                    placeholder="ex: ANTIFASCISTE"
                    class="mt-1 block w-full rounded-xl border border-zinc-300 bg-white px-3 py-2 text-sm font-semibold text-zinc-900 shadow-2xs focus:border-zinc-900 focus:outline-hidden dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-100"
                  />
                </div>
              </div>

              <div id="custom-text-sliders" class="space-y-3">
                <div class="grid grid-cols-[5.5rem_minmax(0,1fr)_3.25rem] items-center gap-2 sm:grid-cols-[6.5rem_minmax(0,1fr)_3.75rem] sm:gap-3">
                  <label
                    for="custom-font-size"
                    class="text-xs font-semibold text-zinc-600 dark:text-zinc-400"
                  >
                    Taille
                  </label>
                  <input
                    id="custom-font-size"
                    type="range"
                    min="40"
                    max="92"
                    step="2"
                    value="76"
                    class="h-2 w-full min-w-0 cursor-pointer accent-zinc-900 dark:accent-white"
                  />
                  <span
                    id="custom-font-size-label"
                    class="text-right font-mono text-[11px] font-bold tabular-nums text-zinc-500"
                  >
                    76 px
                  </span>
                </div>

                <div class="grid grid-cols-[5.5rem_minmax(0,1fr)_3.25rem] items-center gap-2 sm:grid-cols-[6.5rem_minmax(0,1fr)_3.75rem] sm:gap-3">
                  <label
                    for="custom-letter-spacing"
                    class="text-xs font-semibold text-zinc-600 dark:text-zinc-400"
                  >
                    Espacement
                  </label>
                  <input
                    id="custom-letter-spacing"
                    type="range"
                    min="0"
                    max="500"
                    step="10"
                    value="330"
                    class="h-2 w-full min-w-0 cursor-pointer accent-zinc-900 dark:accent-white"
                  />
                  <span
                    id="custom-letter-spacing-label"
                    class="text-right font-mono text-[11px] font-bold tabular-nums text-zinc-500"
                  >
                    330
                  </span>
                </div>

                <div class="grid grid-cols-[5.5rem_minmax(0,1fr)_3.25rem] items-center gap-2 sm:grid-cols-[6.5rem_minmax(0,1fr)_3.75rem] sm:gap-3">
                  <label
                    for="custom-text-boldness"
                    class="text-xs font-semibold text-zinc-600 dark:text-zinc-400"
                  >
                    Épaisseur
                  </label>
                  <input
                    id="custom-text-boldness"
                    type="range"
                    min="0"
                    max="8"
                    step="1"
                    value="1"
                    class="h-2 w-full min-w-0 cursor-pointer accent-zinc-900 dark:accent-white"
                  />
                  <span
                    id="custom-text-boldness-label"
                    class="text-right text-[11px] font-bold text-zinc-500"
                  >
                    Normal
                  </span>
                </div>
              </div>

              <div class="grid grid-cols-3 gap-2">
                <button
                  type="button"
                  data-text-style="white"
                  class="rounded-xl border px-2.5 py-2 text-xs font-bold transition active:scale-[0.98]"
                >
                  Blanc
                </button>
                <button
                  type="button"
                  data-text-style="rainbow"
                  class="rounded-xl border px-2.5 py-2 text-xs font-bold transition active:scale-[0.98]"
                >
                  Arc-en-ciel
                </button>
                <button
                  type="button"
                  data-text-style="outline"
                  class="rounded-xl border px-2.5 py-2 text-xs font-bold transition active:scale-[0.98]"
                >
                  Bordure
                </button>
              </div>

              <div
                id="custom-text-outline-options"
                class="hidden space-y-2.5 rounded-2xl border border-zinc-200/80 bg-zinc-50/70 p-3 dark:border-zinc-800 dark:bg-zinc-800/40"
              >
                <div class="flex flex-wrap items-center gap-2">
                  <span class="text-[11px] font-semibold text-zinc-600 dark:text-zinc-300">
                    Couleur bordure :
                  </span>
                  <button
                    id="custom-text-outline-rainbow"
                    type="button"
                    data-outline-mode="rainbow"
                    style="background: linear-gradient(90deg, #fc3030, #fc741c, #fcdc58, #00bc60, #38b4fc, #8c50fc);"
                    class="inline-flex items-center gap-1 rounded-full border border-zinc-300 px-2.5 py-1 text-[10px] font-bold text-white shadow-2xs transition hover:scale-105"
                  >
                    Multicolore
                  </button>
                  <button
                    :for={
                      {hex, title} <- [
                        {"#ef4444", "Rouge"},
                        {"#ec4899", "Rose"},
                        {"#f97316", "Orange"},
                        {"#facc15", "Jaune"},
                        {"#22c55e", "Vert"},
                        {"#3b82f6", "Bleu"},
                        {"#8b5cf6", "Violet"}
                      ]
                    }
                    type="button"
                    data-outline-swatch={hex}
                    title={title}
                    aria-label={"Bordure #{title}"}
                    class="size-6 rounded-full border border-zinc-300 shadow-2xs transition hover:scale-110 dark:border-zinc-600"
                    style={"background-color: #{hex};"}
                  />
                  <label
                    for="custom-text-outline-color"
                    class="inline-flex cursor-pointer items-center gap-1.5 rounded-full border border-zinc-200 bg-white px-2.5 py-1 text-[10px] font-medium text-zinc-600 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-300"
                  >
                    <span>Autre</span>
                    <input
                      id="custom-text-outline-color"
                      type="color"
                      value="#ef4444"
                      aria-label="Couleur personnalisée de la bordure"
                      class="size-7 cursor-pointer rounded-full border-0 bg-transparent p-0"
                    />
                  </label>
                </div>

                <div class="grid grid-cols-[5.5rem_minmax(0,1fr)_3.25rem] items-center gap-2 sm:grid-cols-[6.5rem_minmax(0,1fr)_3.75rem] sm:gap-3">
                  <label
                    for="custom-text-outline-width"
                    class="text-xs font-semibold text-zinc-600 dark:text-zinc-400"
                  >
                    Épaisseur bord.
                  </label>
                  <input
                    id="custom-text-outline-width"
                    type="range"
                    min="2"
                    max="20"
                    step="1"
                    value="8"
                    class="h-2 w-full min-w-0 cursor-pointer accent-zinc-900 dark:accent-white"
                  />
                  <span
                    id="custom-text-outline-width-label"
                    class="text-right font-mono text-[11px] font-bold tabular-nums text-zinc-500"
                  >
                    8 px
                  </span>
                </div>
              </div>
            </div>

            <!-- 3. Format, Quantité & Ajout au panier -->
            <div class="space-y-3 border-t border-zinc-100 pt-4 dark:border-zinc-800">
              <span class="block text-xs font-bold uppercase tracking-wider text-zinc-500">
                3. Taille & ajout au panier
              </span>

              <div class="grid grid-cols-2 gap-2 sm:grid-cols-3">
                <button
                  :for={fmt <- @formats}
                  type="button"
                  data-custom-format={fmt.id}
                  class="flex flex-col rounded-xl border px-3 py-2 text-left transition active:scale-[0.98]"
                >
                  <span class="text-xs font-bold leading-tight">
                    {Map.get(fmt, :short_label, fmt.label)}
                  </span>
                  <span class="mt-0.5 text-[11px] tabular-nums opacity-80">
                    {fmt.dimensions_label} · {Catalog.format_price_cents(
                      Formats.price_for(20, fmt.id)
                    )}
                  </span>
                </button>
                <button
                  type="button"
                  data-custom-format="custom"
                  class="flex flex-col rounded-xl border px-3 py-2 text-left transition active:scale-[0.98]"
                >
                  <span class="text-xs font-bold leading-tight">
                    Sur-mesure
                  </span>
                  <span
                    id="custom-format-custom-subtitle"
                    class="mt-0.5 text-[11px] tabular-nums opacity-80"
                  >
                    8×8 cm · 0,30 €
                  </span>
                </button>
              </div>

              <div
                id="custom-editor-size-panel"
                class="hidden space-y-2 rounded-2xl border border-zinc-200/80 bg-zinc-50/70 p-3 dark:border-zinc-800 dark:bg-zinc-800/40"
              >
                <div class="flex items-center justify-between text-xs">
                  <label
                    for="custom-editor-size-mm"
                    class="font-semibold text-zinc-700 dark:text-zinc-200"
                  >
                    Diamètre personnalisé
                  </label>
                  <div class="flex items-center gap-2 font-mono text-[11px] font-bold tabular-nums">
                    <span id="custom-editor-size-label" class="text-zinc-900 dark:text-zinc-100">
                      8×8 cm
                    </span>
                    <span class="text-zinc-400">·</span>
                    <span id="custom-editor-size-price" class="text-emerald-700 dark:text-emerald-300">
                      0,30 €
                    </span>
                  </div>
                </div>
                <input
                  id="custom-editor-size-mm"
                  type="range"
                  min="20"
                  max="190"
                  step="5"
                  value="80"
                  class="h-2 w-full cursor-pointer accent-zinc-900 dark:accent-white"
                />
              </div>

              <p
                id="custom-editor-error"
                class="hidden rounded-xl border border-rose-200 bg-rose-50 px-3 py-2 text-xs font-semibold text-rose-700 dark:border-rose-900 dark:bg-rose-950/50 dark:text-rose-300"
              >
              </p>

              <div class="flex flex-wrap items-center gap-3 pt-1">
                <div class="inline-flex items-center gap-2 rounded-2xl border border-zinc-200 bg-zinc-50 px-2 py-1 dark:border-zinc-700 dark:bg-zinc-800">
                  <button
                    id="custom-qty-dec"
                    type="button"
                    aria-label="Diminuer la quantité"
                    class="flex size-8 items-center justify-center rounded-xl bg-white text-zinc-700 shadow-2xs hover:bg-zinc-100 active:scale-95 dark:bg-zinc-900 dark:text-zinc-200"
                  >
                    <.icon name="hero-minus" class="size-3.5" />
                  </button>
                  <span
                    id="custom-qty-value"
                    class="min-w-7 text-center text-sm font-bold tabular-nums text-zinc-900 dark:text-zinc-100"
                  >
                    1
                  </span>
                  <button
                    id="custom-qty-inc"
                    type="button"
                    aria-label="Augmenter la quantité"
                    class="flex size-8 items-center justify-center rounded-xl bg-white text-zinc-700 shadow-2xs hover:bg-zinc-100 active:scale-95 dark:bg-zinc-900 dark:text-zinc-200"
                  >
                    <.icon name="hero-plus" class="size-3.5" />
                  </button>
                </div>

                <button
                  id="custom-add-to-cart-btn"
                  type="button"
                  disabled
                  class="inline-flex w-full min-w-0 items-center justify-center gap-2 rounded-2xl bg-zinc-900 px-4 py-3 text-sm font-semibold text-white shadow-sm transition hover:bg-zinc-700 active:scale-[0.98] disabled:cursor-not-allowed disabled:opacity-45 sm:w-auto sm:flex-1 dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-200"
                >
                  <.icon name="hero-shopping-bag" class="size-4" />
                  <span data-submit-label>Créer & ajouter au panier (0,20 €)</span>
                </button>
              </div>

              <button
                id="custom-download-png-btn"
                type="button"
                disabled
                class="inline-flex w-full items-center justify-center gap-2 rounded-2xl border border-zinc-300 bg-white px-4 py-2.5 text-xs font-semibold text-zinc-800 shadow-2xs transition hover:bg-zinc-50 active:scale-[0.98] disabled:cursor-not-allowed disabled:opacity-45 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-100 dark:hover:bg-zinc-800"
              >
                <.icon name="hero-arrow-down-tray" class="size-4" />
                <span data-download-label>Télécharger en PNG (HD)</span>
              </button>
            </div>
          </div>
        </div>
      </section>

      <.my_creations_strip my_custom_stickers={@my_custom_stickers} quantities={@quantities} />
    </div>
    """
  end

  attr :my_custom_stickers, :list, default: []
  attr :quantities, :map, default: %{}

  def my_creations_strip(assigns) do
    ~H"""
    <section
      :if={@my_custom_stickers != []}
      id="my-custom-stickers"
      class="space-y-2.5 rounded-3xl border border-zinc-200/80 bg-white/90 p-4 shadow-2xs dark:border-zinc-800 dark:bg-zinc-900/90"
    >
      <div class="flex items-center justify-between gap-2">
        <div class="flex items-center gap-2">
          <span class="inline-flex size-6 items-center justify-center rounded-lg bg-indigo-600 text-white">
            <.icon name="hero-sparkles" class="size-3.5" />
          </span>
          <h2 class="text-sm font-bold text-zinc-900 dark:text-zinc-50">
            Mes créations ({length(@my_custom_stickers)})
          </h2>
        </div>
      </div>

      <div class="grid grid-cols-3 gap-2.5 sm:grid-cols-5 md:grid-cols-6">
        <%= for cs <- @my_custom_stickers, cs.sticker != nil do %>
          <% sticker = cs.sticker %>
          <% total_qty =
            Enum.reduce(@quantities, 0, fn
              {{sid, _fmt}, qty}, acc when sid == sticker.id and qty > 0 -> acc + qty
              _, acc -> acc
            end) %>
          <button
            id={"custom-creation-tile-#{sticker.id}"}
            type="button"
            phx-click="open_sticker_modal"
            phx-value-id={sticker.id}
            class={[
              "group flex flex-col overflow-hidden rounded-2xl border bg-white text-left transition hover:-translate-y-0.5 hover:shadow-md dark:bg-zinc-900",
              if(total_qty > 0,
                do: "border-emerald-500 ring-2 ring-emerald-500/70",
                else: "border-zinc-200/80 dark:border-zinc-800"
              )
            ]}
          >
            <div class="vinyl-studio-bg relative flex aspect-square w-full items-center justify-center p-2">
              <%= cond do %>
                <% cs.publish_status == "pending" -> %>
                  <span class="absolute left-1.5 top-1.5 rounded-full bg-amber-500 px-1.5 py-0.5 text-[9px] font-bold uppercase text-white">
                    En attente
                  </span>
                <% cs.publish_status == "approved" -> %>
                  <span class="absolute left-1.5 top-1.5 rounded-full bg-emerald-600 px-1.5 py-0.5 text-[9px] font-bold uppercase text-white">
                    Publié ✓
                  </span>
                <% true -> %>
                  <% days_left = StickerShop.CustomStickers.days_remaining(cs) %>
                  <span class="absolute left-1.5 top-1.5 rounded-full bg-indigo-600 px-1.5 py-0.5 text-[9px] font-bold uppercase text-white">
                    Perso · {days_left}j
                  </span>
              <% end %>
              <span
                :if={total_qty > 0}
                class="absolute right-1.5 top-1.5 rounded-full bg-emerald-600 px-1.5 py-0.5 text-[10px] font-bold tabular-nums text-white"
              >
                ×{total_qty}
              </span>
              <img
                src={Catalog.thumbnail_path(sticker.image_path)}
                onerror={"this.onerror=null;this.src='#{sticker.image_path}'"}
                alt={sticker.name}
                loading="lazy"
                class="max-h-full max-w-full object-contain drop-shadow-sm"
              />
            </div>
            <div class="px-2 py-1.5">
              <p class="truncate text-[11px] font-semibold text-zinc-900 dark:text-zinc-100">
                {sticker.name}
              </p>
              <p class="truncate text-[10px] tabular-nums text-zinc-500">
                dès {Catalog.format_price_cents(Formats.min_price_for_sticker(sticker))}
              </p>
            </div>
          </button>
        <% end %>
      </div>
    </section>
    """
  end
end
