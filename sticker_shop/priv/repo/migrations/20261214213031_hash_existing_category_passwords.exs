defmodule StickerShop.Repo.Migrations.HashExistingCategoryPasswords do
  use Ecto.Migration

  alias StickerShop.Security.PasswordHasher

  def up do
    %{rows: rows} =
      repo().query!(
        "SELECT id, password FROM categories WHERE password IS NOT NULL AND password != ''"
      )

    for [id, pwd] <- rows do
      trimmed = String.trim(pwd)

      if trimmed != "" and not PasswordHasher.hashed?(trimmed) do
        hashed = PasswordHasher.hash(trimmed)
        repo().query!("UPDATE categories SET password = $1 WHERE id = $2", [hashed, id])
      end
    end
  end

  def down do
    :ok
  end
end
