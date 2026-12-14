defmodule StickerShop.Security.PasswordHasherTest do
  use StickerShop.DataCase, async: true

  @moduletag :phase3

  alias StickerShop.Catalog
  alias StickerShop.Catalog.Category
  alias StickerShop.Security.PasswordHasher

  test "hash/1 generates salted pbkdf2$v1 hashes and verify/2 validates them" do
    h1 = PasswordHasher.hash("monsecret42")
    h2 = PasswordHasher.hash("monsecret42")

    assert String.starts_with?(h1, "pbkdf2$v1$")
    assert h1 != h2
    assert PasswordHasher.verify("monsecret42", h1)
    refute PasswordHasher.verify("wrong", h1)
    refute PasswordHasher.verify("", h1)
    refute PasswordHasher.verify("monsecret42", nil)
  end

  test "verify/2 remains backwards compatible with legacy plaintext passwords" do
    assert PasswordHasher.verify("legacy123", "legacy123")
    refute PasswordHasher.verify("wrong", "legacy123")
  end

  test "Category hashes protected passwords on save and verifies them cleanly" do
    {:ok, cat} = Catalog.create_category(%{name: "Collectif Secret", password: "moncode"})

    assert String.starts_with?(cat.password, "pbkdf2$v1$")
    assert Category.protected?(cat)
    assert Category.valid_password?(cat, "moncode")
    refute Category.valid_password?(cat, "mauvais")
  end
end
