defmodule StickerShop.Orders.OrderNotifier do
  @moduledoc """
  Envoi des emails transactionnels liés aux commandes :
  1. Récapitulatif automatique de commande + moyens de paiement possibles (Cash, Wero, RIB sur demande).
  2. Notification lorsque les stickers ont été imprimés et sont prêts à être récupérés.
  """

  import Swoosh.Email
  require Logger

  alias StickerShop.Catalog
  alias StickerShop.Catalog.Formats
  alias StickerShop.Mailer
  alias StickerShop.Orders
  alias StickerShop.Orders.{Order, OrderItem}
  alias StickerShop.Repo

  @default_pickup_instructions "Tes stickers sont prêts à l'atelier ! Contacte-moi ou passe me voir pour les récupérer."
  @default_merch_pickup_instructions "Ta commande est prête à l'atelier ! Contacte-moi ou passe me voir pour la récupérer."

  @doc """
  Retourne les informations configurées pour le paiement et la récupération.
  """
  def config_info do
    configured = Application.get_env(:sticker_shop, :order_notifications, [])

    %{
      from_name:
        Keyword.get(configured, :from_name) ||
          System.get_env("MAILER_FROM_NAME") ||
          "Atelier Stickers",
      from_email:
        Keyword.get(configured, :from_email) ||
          System.get_env("MAILER_FROM_EMAIL") ||
          System.get_env("SMTP_USER") ||
          "commandes@stickers.local",
      reply_to:
        Keyword.get(configured, :reply_to) ||
          System.get_env("MAILER_REPLY_TO") ||
          System.get_env("SMTP_USER"),
      wero_phone:
        Keyword.get(configured, :wero_phone) ||
          System.get_env("PAYMENT_WERO_PHONE"),
      pickup_instructions:
        Keyword.get(configured, :pickup_instructions) ||
          System.get_env("PICKUP_INSTRUCTIONS") ||
          @default_pickup_instructions
    }
  end

  @doc """
  Envoie l'email automatique de récapitulatif de commande avec les moyens de paiement possibles.
  """
  def deliver_order_confirmation(%Order{} = order) do
    order = Repo.preload(order, order_items: [:sticker, :variant])
    info = config_info()
    content_type = Orders.order_content_type(order)

    subject_str =
      case content_type do
        :merch_only -> "Récapitulatif de ta commande ##{order.id} · Galerie & Merch"
        :mixed -> "Récapitulatif de ta commande ##{order.id} · Timtomerch"
        _ -> "Récapitulatif de ta commande ##{order.id} · Stickers"
      end

    email =
      new()
      |> to({order.customer_name, order.customer_email})
      |> from({info.from_name, info.from_email})
      |> maybe_put_reply_to(info.reply_to)
      |> subject(subject_str)
      |> html_body(confirmation_html(order, info, content_type))
      |> text_body(confirmation_text(order, info, content_type))

    deliver_safely(email, "confirmation commande ##{order.id}")
  end

  @doc """
  Envoie l'email automatique lorsque les stickers de la commande ont été imprimés.
  """
  def deliver_order_printed(%Order{} = order) do
    order = Repo.preload(order, order_items: [:sticker, :variant])
    info = config_info()
    content_type = Orders.order_content_type(order)

    subject_str =
      cond do
        Order.postal?(order) and content_type == :stickers_only ->
          "Tes stickers sont imprimés et bientôt postés ! (Commande ##{order.id})"

        Order.postal?(order) ->
          "Ta commande est prête pour l'envoi ! (Commande ##{order.id})"

        content_type == :stickers_only ->
          "Tes stickers sont imprimés ! (Commande ##{order.id})"

        true ->
          "Ta commande est prête ! (Commande ##{order.id})"
      end

    email =
      new()
      |> to({order.customer_name, order.customer_email})
      |> from({info.from_name, info.from_email})
      |> maybe_put_reply_to(info.reply_to)
      |> subject(subject_str)
      |> html_body(printed_html(order, info, content_type))
      |> text_body(printed_text(order, info, content_type))

    deliver_safely(email, "impression commande ##{order.id}")
  end

  @doc """
  Envoie l'email automatique lorsqu'une commande postale a été expédiée.
  """
  def deliver_order_shipped(%Order{} = order) do
    order = Repo.preload(order, order_items: [:sticker, :variant])
    info = config_info()

    email =
      new()
      |> to({order.customer_name, order.customer_email})
      |> from({info.from_name, info.from_email})
      |> maybe_put_reply_to(info.reply_to)
      |> subject("Ta commande ##{order.id} a été expédiée ! ✉️")
      |> html_body(shipped_html(order))
      |> text_body(shipped_text(order))

    deliver_safely(email, "expédition commande ##{order.id}")
  end

  defp maybe_put_reply_to(email, nil), do: email
  defp maybe_put_reply_to(email, ""), do: email
  defp maybe_put_reply_to(email, reply_to), do: reply_to(email, reply_to)

  defp deliver_safely(email, context) do
    mailer_cfg = Application.get_env(:sticker_shop, StickerShop.Mailer, [])
    adapter = Keyword.get(mailer_cfg, :adapter)
    local_enabled = Application.get_env(:swoosh, :local, true)

    if adapter == Swoosh.Adapters.Local and local_enabled == false do
      reason = "SMTP_HOST n'est pas configuré dans les variables d'environnement du serveur"
      Logger.error("[Mailer] Échec d'envoi (#{context}) : #{reason}")
      {:error, reason}
    else
      Logger.info("[Mailer] Envoi de l'email (#{context}) via #{inspect(adapter)}...")

      case Mailer.deliver(email) do
        {:ok, metadata} ->
          Logger.info("[Mailer] Email envoyé avec succès (#{context})")
          {:ok, metadata}

        {:error, reason} ->
          Logger.error("[Mailer] Échec d'envoi de l'email (#{context}) : #{inspect(reason)}")
          {:error, reason}
      end
    end
  rescue
    exception ->
      Logger.error(
        "[Mailer] Exception lors de l'envoi de l'email (#{context}) : #{inspect(exception)}"
      )

      {:error, exception}
  catch
    kind, reason ->
      Logger.error(
        "[Mailer] Crash (#{kind}) lors de l'envoi de l'email (#{context}) : #{inspect(reason)}"
      )

      {:error, {kind, reason}}
  end

  defp confirmation_html(order, info, content_type) do
    total_formatted = Catalog.format_price_cents(order.total_cents)
    items_html = render_items_rows_html(order.order_items)

    {brand_header, item_col_label, cash_detail, footer_line} =
      cond do
        Order.postal?(order) and content_type == :merch_only ->
          {
            "Atelier Timtomerch · Confirmation",
            "Article & Détails",
            nil,
            "✉️ Tu recevras un mail dès que ta commande sera prête, puis lors de son expédition postale !"
          }

        Order.postal?(order) ->
          {
            "Atelier Stickers · Confirmation",
            if(content_type == :stickers_only, do: "Sticker & Format", else: "Article & Détails"),
            nil,
            "✉️ Tu recevras un mail dès que ta commande sera prête, puis lors de son expédition postale !"
          }

        content_type == :merch_only ->
          {
            "Atelier Timtomerch · Confirmation",
            "Article & Détails",
            "directement lors de la remise en main propre.",
            "Tu recevras un nouveau mail dès que ta commande sera prête à être récupérée !"
          }

        content_type == :mixed ->
          {
            "Atelier Timtomerch · Confirmation",
            "Article & Détails",
            "directement lors de la remise en main propre.",
            "Tu recevras un nouveau mail dès que tes stickers seront imprimés et ta commande prête !"
          }

        true ->
          {
            "Atelier Stickers · Confirmation",
            "Sticker & Format",
            "directement lors de la remise en main propre des stickers.",
            "🖨️ Tu recevras un nouveau mail dès que tes stickers auront été imprimés et seront prêts à être récupérés !"
          }
      end

    cash_item_html =
      if cash_detail do
        "<li><strong>Espèces (Cash) :</strong> #{cash_detail}</li>"
      else
        ""
      end

    wero_detail =
      if is_binary(info.wero_phone) and String.trim(info.wero_phone) != "" do
        "au <strong>#{escape_html(info.wero_phone)}</strong>"
      else
        "via numéro de téléphone"
      end

    notes_section =
      if is_binary(order.notes) and String.trim(order.notes) != "" do
        """
        <div style="margin-top: 16px; padding: 12px 16px; background-color: #f4f4f5; border-radius: 12px; font-size: 13px; color: #3f3f46;">
          <strong>Ta note / préférence :</strong> #{escape_html(order.notes)}
        </div>
        """
      else
        ""
      end

    """
    <!DOCTYPE html>
    <html lang="fr">
    <head>
      <meta charset="utf-8">
      <title>Commande ##{order.id}</title>
    </head>
    <body style="margin: 0; padding: 24px 12px; background-color: #f4f4f5; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif; color: #18181b;">
      <div style="max-width: 600px; margin: 0 auto; background-color: #ffffff; border-radius: 20px; overflow: hidden; border: 1px solid #e4e4e7;">
        <div style="background-color: #18181b; color: #ffffff; padding: 24px 28px;">
          <p style="margin: 0; font-size: 11px; text-transform: uppercase; letter-spacing: 0.15em; color: #a1a1aa;">
            #{brand_header}
          </p>
          <h1 style="margin: 6px 0 0 0; font-size: 22px; font-weight: 700;">
            Merci #{escape_html(order.customer_name)} !
          </h1>
          <p style="margin: 6px 0 0 0; font-size: 14px; color: #d4d4d8;">
            Ta commande <strong>##{order.id}</strong> est bien enregistrée.
          </p>
        </div>

        <div style="padding: 24px 28px;">
          <h2 style="margin: 0 0 12px 0; font-size: 15px; font-weight: 700; text-transform: uppercase; letter-spacing: 0.05em; color: #52525b;">
            Récapitulatif de ta commande
          </h2>

          <table style="width: 100%; border-collapse: collapse; font-size: 14px;">
            <thead>
              <tr style="border-bottom: 1px solid #e4e4e7; text-align: left; color: #71717a; font-size: 12px;">
                <th style="padding: 8px 0;">#{item_col_label}</th>
                <th style="padding: 8px 8px; text-align: center;">Qté</th>
                <th style="padding: 8px 0; text-align: right;">Total</th>
              </tr>
            </thead>
            <tbody>
              #{items_html}
            </tbody>
            <tfoot>
              #{discount_rows_html(order)}
              #{shipping_row_html(order)}
              <tr>
                <td colspan="2" style="padding: 14px 0 4px 0; font-weight: 700; font-size: 16px;">Total à régler</td>
                <td style="padding: 14px 0 4px 0; font-weight: 800; font-size: 18px; text-align: right; color: #18181b;">#{total_formatted}</td>
              </tr>
            </tfoot>
          </table>

          #{shipping_address_html(order)}
          #{notes_section}

          <div style="margin-top: 24px; padding: 18px 20px; background-color: #fafafa; border: 1px solid #e4e4e7; border-radius: 16px;">
            <h3 style="margin: 0 0 10px 0; font-size: 15px; font-weight: 700; color: #18181b;">
              💳 Moyens de paiement possibles
            </h3>
            <p style="margin: 0 0 12px 0; font-size: 13px; color: #52525b; line-height: 1.5;">
              Pour régler ta commande de <strong>#{total_formatted}</strong>, tu peux utiliser l'un des moyens suivants (n'oublie pas d'indiquer <strong>Commande ##{order.id}</strong>) :
            </p>
            <ul style="margin: 0; padding-left: 18px; font-size: 13px; color: #27272a; line-height: 1.7;">
              #{cash_item_html}
              <li><strong>Wero :</strong> paiement mobile instantané #{wero_detail}.</li>
              <li><strong>Virement bancaire (RIB) :</strong> sur demande — je t'envoie mon RIB directement (il suffit de répondre à ce mail ou de me le demander).</li>
            </ul>
          </div>

          <p style="margin: 20px 0 0 0; font-size: 13px; color: #71717a; line-height: 1.5;">
            #{footer_line}
          </p>
        </div>
      </div>
    </body>
    </html>
    """
  end

  defp confirmation_text(order, info, content_type) do
    total_formatted = Catalog.format_price_cents(order.total_cents)
    items_text = render_items_text(order.order_items)

    cash_line =
      if content_type == :stickers_only,
        do: "directement lors de la remise en main propre des stickers.",
        else: "directement lors de la remise en main propre."

    cash_payment_line =
      if Order.postal?(order) do
        ""
      else
        "- Espèces (Cash) : #{cash_line}\n"
      end

    ready_line =
      cond do
        Order.postal?(order) ->
          "Tu recevras un mail dès que ta commande sera prête, puis lors de son expédition postale !"

        content_type == :merch_only ->
          "Tu recevras un second email dès que ta commande sera prête !"

        content_type == :mixed ->
          "Tu recevras un second email dès que tes stickers seront imprimés et ta commande prête !"

        true ->
          "Tu recevras un second email dès que tes stickers seront imprimés !"
      end

    wero_detail =
      if is_binary(info.wero_phone) and String.trim(info.wero_phone) != "" do
        " (#{info.wero_phone})"
      else
        ""
      end

    notes_text =
      if is_binary(order.notes) and String.trim(order.notes) != "" do
        "\nTa note / préférence : #{order.notes}\n"
      else
        ""
      end

    """
    Bonjour #{order.customer_name},

    Merci pour ta commande ##{order.id} ! Elle a bien été enregistrée et transmise à l'atelier.

    RÉCAPITULATIF DE TA COMMANDE ##{order.id}
    ----------------------------------------
    #{items_text}
    ----------------------------------------
    #{discount_rows_text(order)}#{shipping_row_text(order)}TOTAL À RÉGLER : #{total_formatted}
    #{shipping_address_text(order)}#{notes_text}
    MOYENS DE PAIEMENT POSSIBLES :
    #{cash_payment_line}- Wero : paiement mobile instantané#{wero_detail} (indique "Commande ##{order.id}").
    - Virement bancaire (RIB) : sur demande, je t'envoie mon RIB moi-même (réponds simplement à ce mail).

    #{ready_line}
    """
  end

  defp printed_html(order, info, content_type) do
    total_formatted = Catalog.format_price_cents(order.total_cents)
    items_html = render_items_rows_html(order.order_items)

    {brand_header, hero_title, item_col_label, pickup_text} =
      cond do
        Order.postal?(order) ->
          {
            "Atelier · Préparation d'envoi postal",
            if(content_type == :stickers_only,
              do: "Tes stickers sont imprimés ! 🎉",
              else: "Ta commande est prête pour l'envoi ! 🎉"
            ),
            if(content_type == :stickers_only, do: "Sticker & Format", else: "Article & Détails"),
            "Ta commande est prête et va bientôt être postée à l'adresse enregistrée. Tu recevras un email de confirmation dès son expédition !"
          }

        content_type == :stickers_only ->
          {
            "Atelier Stickers · Impression terminée",
            "Tes stickers sont imprimés ! 🎉",
            "Sticker & Format",
            info.pickup_instructions
          }

        true ->
          pickup =
            if info.pickup_instructions == @default_pickup_instructions,
              do: @default_merch_pickup_instructions,
              else: info.pickup_instructions

          {
            "Atelier Timtomerch · Commande prête",
            "Ta commande est prête ! 🎉",
            "Article & Détails",
            pickup
          }
      end

    printed_cash_html =
      if Order.postal?(order) do
        ""
      else
        "<li><strong>Espèces (Cash) :</strong> lors de la remise en main propre.</li>"
      end

    wero_detail =
      if is_binary(info.wero_phone) and String.trim(info.wero_phone) != "" do
        "au <strong>#{escape_html(info.wero_phone)}</strong>"
      else
        "via numéro de téléphone"
      end

    """
    <!DOCTYPE html>
    <html lang="fr">
    <head>
      <meta charset="utf-8">
      <title>#{hero_title} Commande ##{order.id}</title>
    </head>
    <body style="margin: 0; padding: 24px 12px; background-color: #f4f4f5; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif; color: #18181b;">
      <div style="max-width: 600px; margin: 0 auto; background-color: #ffffff; border-radius: 20px; overflow: hidden; border: 1px solid #e4e4e7;">
        <div style="background-color: #065f46; color: #ffffff; padding: 24px 28px;">
          <p style="margin: 0; font-size: 11px; text-transform: uppercase; letter-spacing: 0.15em; color: #a7f3d0;">
            #{brand_header}
          </p>
          <h1 style="margin: 6px 0 0 0; font-size: 22px; font-weight: 700;">
            #{hero_title}
          </h1>
          <p style="margin: 6px 0 0 0; font-size: 14px; color: #d1fae5;">
            Commande <strong>##{order.id}</strong> pour #{escape_html(order.customer_name)}
          </p>
        </div>

        <div style="padding: 24px 28px;">
          <div style="margin-bottom: 22px; padding: 16px 18px; background-color: #ecfdf5; border: 1px solid #a7f3d0; border-radius: 14px; color: #065f46; font-size: 14px; line-height: 1.5;">
            <strong>Bonne nouvelle !</strong><br>
            #{escape_html(pickup_text)}
          </div>

          <h2 style="margin: 0 0 12px 0; font-size: 14px; font-weight: 700; text-transform: uppercase; letter-spacing: 0.05em; color: #52525b;">
            Contenu de ta commande ##{order.id}
          </h2>

          <table style="width: 100%; border-collapse: collapse; font-size: 14px;">
            <thead>
              <tr style="border-bottom: 1px solid #e4e4e7; text-align: left; color: #71717a; font-size: 12px;">
                <th style="padding: 8px 0;">#{item_col_label}</th>
                <th style="padding: 8px 8px; text-align: center;">Qté</th>
                <th style="padding: 8px 0; text-align: right;">Total</th>
              </tr>
            </thead>
            <tbody>
              #{items_html}
            </tbody>
            <tfoot>
              #{discount_rows_html(order)}
              #{shipping_row_html(order)}
              <tr>
                <td colspan="2" style="padding: 14px 0 4px 0; font-weight: 700; font-size: 15px;">Montant total</td>
                <td style="padding: 14px 0 4px 0; font-weight: 800; font-size: 17px; text-align: right; color: #18181b;">#{total_formatted}</td>
              </tr>
            </tfoot>
          </table>

          #{shipping_address_html(order)}

          <div style="margin-top: 22px; padding: 16px 18px; background-color: #fafafa; border: 1px solid #e4e4e7; border-radius: 14px; font-size: 13px; color: #3f3f46; line-height: 1.6;">
            <strong>Rappel des moyens de paiement (si ce n'est pas déjà réglé) :</strong>
            <ul style="margin: 6px 0 0 0; padding-left: 18px;">
              #{printed_cash_html}
              <li><strong>Wero :</strong> paiement mobile #{wero_detail}.</li>
              <li><strong>Virement (RIB) :</strong> sur demande (je te l'envoie moi-même).</li>
            </ul>
          </div>
        </div>
      </div>
    </body>
    </html>
    """
  end

  defp printed_text(order, info, content_type) do
    total_formatted = Catalog.format_price_cents(order.total_cents)
    items_text = render_items_text(order.order_items)

    {intro_line, pickup_text} =
      cond do
        Order.postal?(order) ->
          {
            "Bonne nouvelle : ta commande ##{order.id} est prête pour l'envoi postal !",
            "Elle va bientôt être postée à l'adresse enregistrée. Tu recevras un email de confirmation dès son expédition."
          }

        content_type == :stickers_only ->
          {
            "Bonne nouvelle : les stickers de ta commande ##{order.id} ont été imprimés !",
            info.pickup_instructions
          }

        true ->
          pickup =
            if info.pickup_instructions == @default_pickup_instructions,
              do: @default_merch_pickup_instructions,
              else: info.pickup_instructions

          {"Bonne nouvelle : ta commande ##{order.id} est prête !", pickup}
      end

    printed_cash_line =
      if Order.postal?(order), do: "", else: "- Espèces (Cash) à la remise en main propre\n"

    """
    Bonjour #{order.customer_name},

    #{intro_line}

    #{pickup_text}

    RAPPEL DE TA COMMANDE ##{order.id}
    ----------------------------------------
    #{items_text}
    ----------------------------------------
    #{discount_rows_text(order)}#{shipping_row_text(order)}TOTAL : #{total_formatted}
    #{shipping_address_text(order)}
    Rappel paiement (si pas encore réglé) :
    #{printed_cash_line}- Wero
    - Virement (RIB envoyé sur demande)

    À très vite !
    """
  end

  defp shipped_html(order) do
    total_formatted = Catalog.format_price_cents(order.total_cents)
    items_html = render_items_rows_html(order.order_items)

    tracking_html =
      if is_binary(order.tracking_number) and String.trim(order.tracking_number) != "" do
        """
        <div style="margin-bottom: 20px; padding: 14px 18px; background-color: #eff6ff; border: 1px solid #bfdbfe; border-radius: 14px; color: #1e3a8a; font-size: 14px;">
          <strong>Numéro de suivi :</strong>
          <span style="font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-weight: 700;">#{escape_html(order.tracking_number)}</span>
        </div>
        """
      else
        ""
      end

    """
    <!DOCTYPE html>
    <html lang="fr">
    <head>
      <meta charset="utf-8">
      <title>Commande ##{order.id} expédiée</title>
    </head>
    <body style="margin: 0; padding: 24px 12px; background-color: #f4f4f5; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif; color: #18181b;">
      <div style="max-width: 600px; margin: 0 auto; background-color: #ffffff; border-radius: 20px; overflow: hidden; border: 1px solid #e4e4e7;">
        <div style="background-color: #1d4ed8; color: #ffffff; padding: 24px 28px;">
          <p style="margin: 0; font-size: 11px; text-transform: uppercase; letter-spacing: 0.15em; color: #bfdbfe;">
            Atelier · Expédition postale
          </p>
          <h1 style="margin: 6px 0 0 0; font-size: 22px; font-weight: 700;">
            Ta commande est en route ! ✉️
          </h1>
          <p style="margin: 6px 0 0 0; font-size: 14px; color: #dbeafe;">
            Commande <strong>##{order.id}</strong> pour #{escape_html(order.customer_name)}
          </p>
        </div>

        <div style="padding: 24px 28px;">
          <div style="margin-bottom: 20px; padding: 16px 18px; background-color: #eff6ff; border: 1px solid #bfdbfe; border-radius: 14px; color: #1e40af; font-size: 14px; line-height: 1.5;">
            Ton enveloppe a été postée ! Elle devrait arriver prochainement dans ta boîte aux lettres.
          </div>

          #{tracking_html}
          #{shipping_address_html(order)}

          <h2 style="margin: 20px 0 12px 0; font-size: 14px; font-weight: 700; text-transform: uppercase; letter-spacing: 0.05em; color: #52525b;">
            Contenu de ta commande ##{order.id}
          </h2>

          <table style="width: 100%; border-collapse: collapse; font-size: 14px;">
            <thead>
              <tr style="border-bottom: 1px solid #e4e4e7; text-align: left; color: #71717a; font-size: 12px;">
                <th style="padding: 8px 0;">Article</th>
                <th style="padding: 8px 8px; text-align: center;">Qté</th>
                <th style="padding: 8px 0; text-align: right;">Total</th>
              </tr>
            </thead>
            <tbody>
              #{items_html}
            </tbody>
            <tfoot>
              #{discount_rows_html(order)}
              #{shipping_row_html(order)}
              <tr>
                <td colspan="2" style="padding: 14px 0 4px 0; font-weight: 700; font-size: 15px;">Montant total</td>
                <td style="padding: 14px 0 4px 0; font-weight: 800; font-size: 17px; text-align: right; color: #18181b;">#{total_formatted}</td>
              </tr>
            </tfoot>
          </table>

          <p style="margin: 20px 0 0 0; font-size: 13px; color: #71717a; line-height: 1.5;">
            Merci beaucoup pour ton soutien ! N'hésite pas à répondre à ce mail si tu as la moindre question.
          </p>
        </div>
      </div>
    </body>
    </html>
    """
  end

  defp shipped_text(order) do
    total_formatted = Catalog.format_price_cents(order.total_cents)
    items_text = render_items_text(order.order_items)

    tracking_text =
      if is_binary(order.tracking_number) and String.trim(order.tracking_number) != "" do
        "\nNUMÉRO DE SUIVI : #{order.tracking_number}\n"
      else
        ""
      end

    """
    Bonjour #{order.customer_name},

    Bonne nouvelle : ta commande ##{order.id} a été expédiée par voie postale !
    #{tracking_text}#{shipping_address_text(order)}
    CONTENU DE TA COMMANDE ##{order.id}
    ----------------------------------------
    #{items_text}
    ----------------------------------------
    #{discount_rows_text(order)}#{shipping_row_text(order)}TOTAL : #{total_formatted}

    Merci beaucoup pour ton soutien !
    """
  end

  defp render_items_rows_html(order_items) do
    Enum.map_join(order_items, "\n", fn item ->
      {label, dims} = item_format_info(item)
      sticker_name = OrderItem.display_name(item)
      unit_price = Catalog.format_price_cents(item.unit_price_cents)
      line_total = Catalog.format_price_cents(item.quantity * item.unit_price_cents)

      preorder_tag =
        if item.sticker && Map.get(item.sticker, :preorder, false),
          do: " · Prévente",
          else: ""

      pwyw_tag =
        if item.sticker && Map.get(item.sticker, :pay_what_you_want, false),
          do: " · Prix libre",
          else: ""

      variant_suffix =
        if is_binary(item.variant_label) and item.variant_label != "",
          do: " — #{item.variant_label}",
          else: ""

      dims_part =
        if is_binary(dims) and dims != "" and dims != "Édition atelier",
          do: " (#{escape_html(dims)})",
          else: ""

      """
      <tr style="border-bottom: 1px solid #f4f4f5;">
        <td style="padding: 10px 0;">
          <div style="font-weight: 600; color: #18181b;">#{escape_html(sticker_name)}#{escape_html(variant_suffix)}</div>
          <div style="font-size: 12px; color: #71717a;">#{escape_html(label)}#{dims_part}#{preorder_tag}#{pwyw_tag} · #{unit_price} / u</div>
        </td>
        <td style="padding: 10px 8px; text-align: center; font-weight: 600; color: #3f3f46;">
          ×#{item.quantity}
        </td>
        <td style="padding: 10px 0; text-align: right; font-weight: 700; color: #18181b;">
          #{line_total}
        </td>
      </tr>
      """
    end)
  end

  defp render_items_text(order_items) do
    Enum.map_join(order_items, "\n", fn item ->
      {label, dims} = item_format_info(item)
      sticker_name = OrderItem.display_name(item)
      unit_price = Catalog.format_price_cents(item.unit_price_cents)
      line_total = Catalog.format_price_cents(item.quantity * item.unit_price_cents)

      preorder_tag =
        if item.sticker && Map.get(item.sticker, :preorder, false),
          do: " · Prévente",
          else: ""

      variant_suffix =
        if is_binary(item.variant_label) and item.variant_label != "",
          do: " — #{item.variant_label}",
          else: ""

      "- #{item.quantity}x #{sticker_name}#{variant_suffix} [#{label} #{dims}#{preorder_tag}] (#{unit_price}/u) = #{line_total}"
    end)
  end

  defp item_format_info(item) do
    cond do
      item.sticker && StickerShop.Catalog.Sticker.merch_item?(item.sticker) ->
        fmt = Formats.get_for_sticker(item.sticker, item.format || Formats.default_id())
        {fmt.label, fmt.dimensions_label}

      OrderItem.merch_item?(item) ->
        label = if OrderItem.effective_product_type(item) == "art", do: "Pièce", else: "Article"
        {label, ""}

      true ->
        format = Formats.get(item.format || Formats.default_id())

        dims =
          if is_integer(item.width_mm) and is_integer(item.height_mm) and
               item.width_mm > 0 and item.height_mm > 0 do
            Formats.format_dimensions_label(item.width_mm, item.height_mm)
          else
            format.dimensions_label
          end

        {format.label, dims}
    end
  end

  defp discount_rows_html(%Order{discount_cents: discount_cents} = order)
       when is_integer(discount_cents) and discount_cents > 0 do
    subtotal_cents =
      if is_integer(order.subtotal_cents) and order.subtotal_cents > 0 do
        order.subtotal_cents
      else
        order.total_cents + discount_cents
      end

    promo_name =
      if is_binary(order.promo_code) and String.trim(order.promo_code) != "" do
        order.promo_code
      else
        "Promo"
      end

    """
    <tr>
      <td colspan="2" style="padding: 10px 0 2px 0; font-size: 13px; color: #52525b;">Sous-total</td>
      <td style="padding: 10px 0 2px 0; font-size: 13px; text-align: right; color: #52525b;">#{Catalog.format_price_cents(subtotal_cents)}</td>
    </tr>
    <tr>
      <td colspan="2" style="padding: 4px 0 8px 0; font-weight: 600; font-size: 13px; color: #059669;">Réduction (#{escape_html(promo_name)})</td>
      <td style="padding: 4px 0 8px 0; font-weight: 700; font-size: 13px; text-align: right; color: #059669;">-#{Catalog.format_price_cents(discount_cents)}</td>
    </tr>
    """
  end

  defp discount_rows_html(_order), do: ""

  defp discount_rows_text(%Order{discount_cents: discount_cents} = order)
       when is_integer(discount_cents) and discount_cents > 0 do
    subtotal_cents =
      if is_integer(order.subtotal_cents) and order.subtotal_cents > 0 do
        order.subtotal_cents
      else
        order.total_cents + discount_cents
      end

    promo_name =
      if is_binary(order.promo_code) and String.trim(order.promo_code) != "" do
        order.promo_code
      else
        "Promo"
      end

    "SOUS-TOTAL : #{Catalog.format_price_cents(subtotal_cents)}\nRÉDUCTION (#{promo_name}) : -#{Catalog.format_price_cents(discount_cents)}\n"
  end

  defp discount_rows_text(_order), do: ""

  defp shipping_row_html(%Order{} = order) do
    if Order.postal?(order) do
      stickers_price = Catalog.format_price_cents(Orders.shipping_stickers_cents())
      merch_price = Catalog.format_price_cents(Orders.shipping_merch_cents())

      """
      <tr>
        <td colspan="2" style="padding: 6px 0 4px 0; font-size: 13px; color: #52525b;">
          Frais de port (Envoi postal · indicatif selon poids)
          <div style="font-size: 11px; color: #71717a;">Lettre simple #{stickers_price} (≤ 20 g) · #{merch_price} (≤ 100 g)</div>
        </td>
        <td style="padding: 6px 0 4px 0; font-size: 13px; font-weight: 600; text-align: right; color: #18181b;">#{Catalog.format_price_cents(order.shipping_cents || 0)}</td>
      </tr>
      """
    else
      ""
    end
  end

  defp shipping_row_text(%Order{} = order) do
    if Order.postal?(order) do
      stickers_price = Catalog.format_price_cents(Orders.shipping_stickers_cents())
      merch_price = Catalog.format_price_cents(Orders.shipping_merch_cents())

      "FRAIS DE PORT (indicatif : #{stickers_price} ≤ 20g / #{merch_price} ≤ 100g) : #{Catalog.format_price_cents(order.shipping_cents || 0)}\n"
    else
      ""
    end
  end

  defp shipping_address_html(%Order{} = order) do
    case Order.formatted_shipping_address(order) do
      nil ->
        ""

      addr ->
        formatted = addr |> escape_html() |> String.replace("\n", "<br>")

        """
        <div style="margin-top: 16px; padding: 14px 18px; background-color: #f4f4f5; border: 1px solid #e4e4e7; border-radius: 12px; font-size: 13px; color: #27272a; line-height: 1.5;">
          <strong style="display: block; margin-bottom: 4px; color: #18181b;">📮 Adresse de livraison postale :</strong>
          #{formatted}
        </div>
        """
    end
  end

  defp shipping_address_text(%Order{} = order) do
    case Order.formatted_shipping_address(order) do
      nil -> ""
      addr -> "\nADRESSE DE LIVRAISON POSTALE :\n#{addr}\n"
    end
  end

  defp escape_html(nil), do: ""

  defp escape_html(text) when is_binary(text) do
    text
    |> Phoenix.HTML.html_escape()
    |> Phoenix.HTML.safe_to_string()
  end
end
