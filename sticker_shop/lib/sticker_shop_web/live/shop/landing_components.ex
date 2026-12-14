defmodule StickerShopWeb.Shop.LandingComponents do
  @moduledoc false
  use StickerShopWeb, :html

  import StickerShopWeb.Shop.Helpers

  alias StickerShop.Catalog

  attr :all_merch, :any, required: true
  attr :category_counts, :any, required: true
  attr :landing_preview_stickers, :any, required: true

  def landing_hero(assigns) do
    ~H"""
    <section
      id="landing-hero"
      class="mx-auto max-w-4xl space-y-8 py-4 sm:py-10"
    >
      <div class="rounded-3xl border border-zinc-200/80 bg-white p-4 text-center shadow-sm sm:p-10 dark:border-zinc-800 dark:bg-zinc-900">
        <img
          src={~p"/images/hero_logo.png"}
          alt="Stickers Antifascistes"
          class="mx-auto size-24 rounded-3xl object-contain drop-shadow-sm sm:size-28"
        />

        <h1 class="mt-5 text-3xl font-bold tracking-tight text-zinc-900 dark:text-zinc-50 sm:text-4xl">
          Stickers Antifascistes
        </h1>
        <p class="mx-auto mt-3 max-w-xl text-sm leading-relaxed text-zinc-600 dark:text-zinc-400 sm:text-base">
          Stickers vinyle haute définition imprimés à la demande dès 0,15 €. Commande dans le catalogue ou crée ton propre sticker rond en direct.
        </p>

        <div
          :if={@landing_preview_stickers != []}
          class="mt-6 flex flex-wrap items-center justify-center gap-2.5 py-1 sm:gap-3"
        >
          <img
            :for={sticker <- @landing_preview_stickers}
            src={Catalog.thumbnail_path(sticker.image_path)}
            onerror={"this.onerror=null;this.src='#{sticker.image_path}'"}
            alt={sticker.name}
            class="vinyl-studio-bg size-14 rounded-2xl border border-zinc-200/80 object-contain p-1.5 shadow-2xs sm:size-16 dark:border-zinc-700"
          />
        </div>

        <div class="mt-8 grid grid-cols-1 gap-4 sm:grid-cols-3">
          <.link
            id="landing-shop-cta"
            patch={~p"/boutique"}
            class="group flex flex-col items-start justify-between gap-4 rounded-3xl border border-zinc-900 bg-zinc-900 p-5 text-left text-white shadow-md transition hover:-translate-y-0.5 hover:bg-zinc-800 hover:shadow-lg active:scale-[0.99] sm:p-6 dark:border-white dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-100"
          >
            <div class="flex w-full items-center justify-between">
              <span class="flex size-11 items-center justify-center rounded-2xl bg-white/15 dark:bg-zinc-900/10">
                <.icon name="hero-squares-2x2" class="size-6" />
              </span>
              <.icon
                name="hero-arrow-right"
                class="size-5 opacity-70 transition group-hover:translate-x-1 group-hover:opacity-100"
              />
            </div>
            <div>
              <span class="block text-lg font-bold tracking-tight">
                Commandez vos stickers
              </span>
              <span class="mt-1 block text-xs opacity-80 sm:text-sm">
                {category_count(@category_counts, "all")} visuels disponibles · formats standards & sur-mesure
              </span>
            </div>
          </.link>

          <.link
            id="landing-gallery-cta"
            patch={~p"/galerie"}
            class="group flex flex-col items-start justify-between gap-4 rounded-3xl border-2 border-indigo-400/80 bg-indigo-50/70 p-5 text-left text-zinc-900 shadow-sm transition hover:-translate-y-0.5 hover:bg-indigo-100/80 hover:shadow-md active:scale-[0.99] sm:p-6 dark:border-indigo-700 dark:bg-indigo-950/50 dark:text-zinc-50 dark:hover:bg-indigo-950/80"
          >
            <div class="flex w-full items-center justify-between">
              <span class="flex size-11 items-center justify-center rounded-2xl bg-indigo-600 text-white shadow-2xs">
                <.icon name="hero-photo" class="size-6" />
              </span>
              <.icon
                name="hero-arrow-right"
                class="size-5 text-indigo-700 opacity-70 transition group-hover:translate-x-1 group-hover:opacity-100 dark:text-indigo-300"
              />
            </div>
            <div>
              <span class="block text-lg font-bold tracking-tight">
                Galerie & Merch
              </span>
              <span class="mt-1 block text-xs text-zinc-600 dark:text-zinc-300 sm:text-sm">
                {length(@all_merch)} pièce(s) · affiches, linogravures, séries limitées & préventes
              </span>
            </div>
          </.link>

          <.link
            id="landing-create-cta"
            patch={~p"/creer"}
            class="group flex flex-col items-start justify-between gap-4 rounded-3xl border-2 border-emerald-500/80 bg-emerald-50/70 p-5 text-left text-zinc-900 shadow-sm transition hover:-translate-y-0.5 hover:bg-emerald-100/80 hover:shadow-md active:scale-[0.99] sm:p-6 dark:border-emerald-700 dark:bg-emerald-950/50 dark:text-zinc-50 dark:hover:bg-emerald-950/80"
          >
            <div class="flex w-full items-center justify-between">
              <span class="flex size-11 items-center justify-center rounded-2xl bg-emerald-600 text-white shadow-2xs">
                <.icon name="hero-sparkles" class="size-6" />
              </span>
              <.icon
                name="hero-arrow-right"
                class="size-5 text-emerald-700 opacity-70 transition group-hover:translate-x-1 group-hover:opacity-100 dark:text-emerald-300"
              />
            </div>
            <div>
              <span class="block text-lg font-bold tracking-tight">
                Créez vos stickers
              </span>
              <span class="mt-1 block text-xs text-zinc-600 dark:text-zinc-300 sm:text-sm">
                Photo, détourage IA & texte courbé · dès 0,15 €
              </span>
            </div>
          </.link>
        </div>
      </div>
    </section>
    """
  end
end
