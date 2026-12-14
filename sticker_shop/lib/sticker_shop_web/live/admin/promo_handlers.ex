defmodule StickerShopWeb.Admin.PromoHandlers do
  @moduledoc false

  import Phoenix.Component
  import Phoenix.LiveView
  import StickerShopWeb.Admin.FormParsers

  alias StickerShop.Promotions

  def handle_event("validate_promo", %{"new_promo" => params}, socket) do
    tiers = extract_tiers_from_params(params["tiers"], socket.assigns.promo_tiers)

    {:noreply,
     socket
     |> assign(:promo_tiers, tiers)
     |> assign_new_promo_form(params)}
  end

  def handle_event("add_promo_tier", _params, socket) do
    tiers = socket.assigns.promo_tiers

    last_qty =
      tiers
      |> Enum.map(fn t ->
        case Integer.parse(to_string(Map.get(t, "min_qty", "0"))) do
          {n, ""} -> n
          _ -> 0
        end
      end)
      |> Enum.max(fn -> 0 end)

    new_tier = %{
      "min_qty" => Integer.to_string(max(1, last_qty + 5)),
      "discount_percent" => "20"
    }

    {:noreply, assign(socket, :promo_tiers, tiers ++ [new_tier])}
  end

  def handle_event("remove_promo_tier", %{"index" => raw_idx}, socket) do
    tiers = socket.assigns.promo_tiers

    case Integer.parse(raw_idx) do
      {idx, ""} when length(tiers) > 1 ->
        {:noreply, assign(socket, :promo_tiers, List.delete_at(tiers, idx))}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("apply_progressive_preset", _params, socket) do
    preset = [
      %{"min_qty" => "5", "discount_percent" => "20"},
      %{"min_qty" => "10", "discount_percent" => "35"},
      %{"min_qty" => "20", "discount_percent" => "50"}
    ]

    {:noreply, assign(socket, :promo_tiers, preset)}
  end

  def handle_event("select_promo_tag", %{"tag" => tag}, socket) do
    params =
      socket.assigns.new_promo_form.params
      |> Map.put("scope_type", "tag")
      |> Map.put("target_tag", tag)

    {:noreply, assign_new_promo_form(socket, params)}
  end

  def handle_event("toggle_promo_sticker", %{"id" => raw_id}, socket) do
    case Integer.parse(raw_id) do
      {id, ""} ->
        ids = socket.assigns.promo_selected_sticker_ids

        updated =
          if id in ids do
            List.delete(ids, id)
          else
            ids ++ [id]
          end

        {:noreply, assign(socket, :promo_selected_sticker_ids, updated)}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("save_promo", %{"new_promo" => params}, socket) do
    tiers = extract_tiers_from_params(params["tiers"], socket.assigns.promo_tiers)
    auto_apply = params["auto_apply"] == "true"

    attrs = %{
      name: params["name"],
      code: if(auto_apply, do: nil, else: params["code"]),
      auto_apply: auto_apply,
      scope_type: params["scope_type"] || "tag",
      target_tag: params["target_tag"],
      target_sticker_ids: socket.assigns.promo_selected_sticker_ids,
      tiers: tiers,
      active: true
    }

    case Promotions.create_promotion(attrs) do
      {:ok, promo} ->
        kind_label = if promo.auto_apply, do: "Automatique", else: "Code #{promo.code}"

        {:noreply,
         socket
         |> put_flash(:info, "Offre « #{promo.name} » (#{kind_label}) créée !")
         |> assign(:promotions, Promotions.list_promotions())
         |> assign(:promo_tiers, [%{"min_qty" => "1", "discount_percent" => "20"}])
         |> assign(:promo_selected_sticker_ids, [])
         |> assign_new_promo_form(%{})}

      {:error, changeset} ->
        msg =
          changeset
          |> Ecto.Changeset.traverse_errors(fn {m, _} -> m end)
          |> Enum.map(fn {k, v} -> "#{k}: #{Enum.join(v, ", ")}" end)
          |> Enum.join(" · ")

        {:noreply,
         socket
         |> put_flash(:error, "Impossible de créer l'offre (#{msg}).")
         |> assign(:promo_tiers, tiers)
         |> assign_new_promo_form(params)}
    end
  end

  def handle_event("toggle_promo", %{"id" => raw_id}, socket) do
    with {id, ""} <- Integer.parse(raw_id),
         promo when not is_nil(promo) <- Promotions.get_promotion(id),
         {:ok, updated} <- Promotions.toggle_promotion_active(promo) do
      status = if updated.active, do: "activée", else: "désactivée"

      {:noreply,
       socket
       |> put_flash(:info, "Offre « #{updated.name} » #{status}.")
       |> assign(:promotions, Promotions.list_promotions())}
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Impossible de modifier cette offre.")}
    end
  end

  def handle_event("delete_promo", %{"id" => raw_id}, socket) do
    with {id, ""} <- Integer.parse(raw_id),
         promo when not is_nil(promo) <- Promotions.get_promotion(id),
         {:ok, deleted} <- Promotions.delete_promotion(promo) do
      {:noreply,
       socket
       |> put_flash(:info, "Offre « #{deleted.name} » supprimée.")
       |> assign(:promotions, Promotions.list_promotions())}
    else
      _ ->
        {:noreply, put_flash(socket, :error, "Offre introuvable.")}
    end
  end

  def assign_new_promo_form(socket, params) do
    default_params = %{
      "name" => "",
      "code" => "",
      "auto_apply" => "false",
      "scope_type" => "tag",
      "target_tag" => ""
    }

    form_params = Map.merge(default_params, params)
    assign(socket, :new_promo_form, to_form(form_params, as: :new_promo))
  end
end
