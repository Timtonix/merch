defmodule StickerShop.Promotions do
  @moduledoc """
  Manages promo codes and automatic progressive volume discounts (`Promotion`),
  and evaluates cart totals with cumulative quantities across eligible stickers.
  """

  import Ecto.Query, warn: false
  alias StickerShop.Catalog
  alias StickerShop.Promotions.Promotion
  alias StickerShop.Repo

  def list_promotions do
    Repo.all(
      from p in Promotion,
        order_by: [desc: p.active, desc: p.inserted_at, desc: p.id]
    )
  end

  def list_active_promotions do
    Repo.all(
      from p in Promotion,
        where: p.active == true,
        order_by: [desc: p.inserted_at, desc: p.id]
    )
  end

  def get_promotion!(id), do: Repo.get!(Promotion, id)

  def get_promotion(id), do: Repo.get(Promotion, id)

  def get_active_by_code(raw_code) do
    case Promotion.normalize_code(raw_code) do
      nil ->
        nil

      code ->
        Repo.one(
          from p in Promotion,
            where: p.active == true and p.auto_apply == false and p.code == ^code
        )
    end
  end

  def create_promotion(attrs) do
    case %Promotion{}
         |> Promotion.changeset(attrs)
         |> Repo.insert() do
      {:ok, promo} ->
        Catalog.broadcast_catalog_updated()
        {:ok, promo}

      error ->
        error
    end
  end

  def update_promotion(%Promotion{} = promo, attrs) do
    case promo
         |> Promotion.changeset(attrs)
         |> Repo.update() do
      {:ok, updated} ->
        Catalog.broadcast_catalog_updated()
        {:ok, updated}

      error ->
        error
    end
  end

  def toggle_promotion_active(%Promotion{} = promo) do
    update_promotion(promo, %{active: !promo.active})
  end

  def delete_promotion(%Promotion{} = promo) do
    case Repo.delete(promo) do
      {:ok, deleted} ->
        Catalog.broadcast_catalog_updated()
        {:ok, deleted}

      error ->
        error
    end
  end

  @doc """
  Returns active automatic (`auto_apply: true`) promotions applying to `sticker`.
  """
  def auto_promotions_for_sticker(promotions, sticker) when is_list(promotions) do
    Enum.filter(promotions, fn promo ->
      promo.active and promo.auto_apply and Promotion.applies_to_sticker?(promo, sticker)
    end)
  end

  @doc """
  Evaluates cart lines against active promotions and an optional promo code.

  For each candidate promotion (all active `auto_apply: true` promotions plus the
  matching active code promo if any), eligible sticker quantities are summed across
  all matching cart lines so customers can mix stickers carrying the same tag.
  When multiple promotions apply to the same line, the highest percentage wins.
  """
  def evaluate_cart(lines, active_promotions, entered_code \\ nil) when is_list(lines) do
    normalized_code = Promotion.normalize_code(entered_code)

    code_promo =
      if normalized_code do
        Enum.find(active_promotions, fn p ->
          p.active and not p.auto_apply and p.code == normalized_code
        end)
      else
        nil
      end

    code_status =
      cond do
        is_nil(normalized_code) -> :none
        code_promo != nil -> :valid
        true -> :invalid
      end

    auto_promos = Enum.filter(active_promotions, &(&1.active and &1.auto_apply))
    candidate_promos = auto_promos ++ if(code_promo, do: [code_promo], else: [])

    promo_stats =
      Enum.map(candidate_promos, fn promo ->
        eligible_qty =
          Enum.reduce(lines, 0, fn line, acc ->
            if Promotion.applies_to_sticker?(promo, line.sticker) do
              acc + line.quantity
            else
              acc
            end
          end)

        current_tier = Promotion.active_tier(promo, eligible_qty)
        discount_percent = if current_tier, do: current_tier["discount_percent"], else: 0
        next_tier = Promotion.next_tier(promo, eligible_qty)

        %{
          promo: promo,
          eligible_qty: eligible_qty,
          current_tier: current_tier,
          discount_percent: discount_percent,
          next_tier: next_tier
        }
      end)

    evaluated_lines =
      Enum.map(lines, fn line ->
        line_subtotal_cents = line.quantity * line.unit_price_cents

        best_stat =
          promo_stats
          |> Enum.filter(fn stat ->
            stat.discount_percent > 0 and Promotion.applies_to_sticker?(stat.promo, line.sticker)
          end)
          |> Enum.max_by(
            fn stat ->
              code_tiebreaker = if code_promo && stat.promo.id == code_promo.id, do: 1, else: 0
              {stat.discount_percent, code_tiebreaker}
            end,
            fn -> nil end
          )

        discount_percent = if best_stat, do: best_stat.discount_percent, else: 0
        line_discount_cents = round(line_subtotal_cents * discount_percent / 100)
        line_total_cents = max(0, line_subtotal_cents - line_discount_cents)

        Map.merge(line, %{
          line_subtotal_cents: line_subtotal_cents,
          discount_percent: discount_percent,
          line_discount_cents: line_discount_cents,
          line_total_cents: line_total_cents,
          applied_promo_id: if(best_stat, do: best_stat.promo.id, else: nil),
          applied_promo_name: if(best_stat, do: best_stat.promo.name, else: nil)
        })
      end)

    subtotal_cents = Enum.reduce(evaluated_lines, 0, &(&1.line_subtotal_cents + &2))
    discount_cents = Enum.reduce(evaluated_lines, 0, &(&1.line_discount_cents + &2))
    total_cents = max(0, subtotal_cents - discount_cents)

    applied_promo_ids =
      evaluated_lines
      |> Enum.map(& &1.applied_promo_id)
      |> Enum.reject(&is_nil/1)
      |> MapSet.new()

    applied_promos =
      candidate_promos
      |> Enum.filter(&MapSet.member?(applied_promo_ids, &1.id))

    promo_label = build_promo_label(discount_cents, applied_promos, code_promo)

    upsell_hints =
      promo_stats
      |> Enum.filter(fn stat ->
        stat.next_tier != nil and
          (stat.eligible_qty > 0 or (code_promo != nil and stat.promo.id == code_promo.id))
      end)
      |> Enum.map(fn stat ->
        %{
          promo: stat.promo,
          current_qty: stat.eligible_qty,
          missing_qty: stat.next_tier["min_qty"] - stat.eligible_qty,
          next_discount_percent: stat.next_tier["discount_percent"]
        }
      end)

    eligible_qty_by_promo_id = Map.new(promo_stats, &{&1.promo.id, &1.eligible_qty})

    %{
      lines: evaluated_lines,
      subtotal_cents: subtotal_cents,
      discount_cents: discount_cents,
      total_cents: total_cents,
      promo_label: promo_label,
      applied_promos: applied_promos,
      code_status: code_status,
      code_promo: code_promo,
      upsell_hints: upsell_hints,
      eligible_qty_by_promo_id: eligible_qty_by_promo_id
    }
  end

  defp build_promo_label(0, _applied_promos, _code_promo), do: nil
  defp build_promo_label(_discount_cents, [], _code_promo), do: nil

  defp build_promo_label(_discount_cents, applied_promos, code_promo) do
    if code_promo && Enum.any?(applied_promos, &(&1.id == code_promo.id)) do
      other_names =
        applied_promos
        |> Enum.reject(&(&1.id == code_promo.id))
        |> Enum.map(& &1.name)

      ([code_promo.code] ++ other_names)
      |> Enum.join(" + ")
    else
      applied_promos
      |> Enum.map(& &1.name)
      |> Enum.join(" + ")
    end
  end
end
