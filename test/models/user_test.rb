require "test_helper"

class UserTest < ActiveSupport::TestCase
  def build_auth(email:, uid: "123456", provider: "google_oauth2", name: "Google User", image: "https://example.com/avatar.png", email_verified: true)
    OmniAuth::AuthHash.new(
      provider: provider,
      uid: uid,
      info: {
        email: email,
        name: name,
        image: image
      },
      extra: {
        raw_info: {
          email_verified: email_verified
        }
      }
    )
  end

  test "from_omniauth creates a new user when no matching user exists" do
    auth = build_auth(email: "NewUser@Example.com", uid: "google-new-1")

    assert_difference "User.count", 1 do
      user = User.from_omniauth(auth)
      assert user.persisted?
      assert_equal "newuser@example.com", user.email
      assert_equal "google_oauth2", user.provider
      assert_equal "google-new-1", user.uid
      assert_equal "Google User", user.full_name
      assert_equal "https://example.com/avatar.png", user.avatar_url
    end
  end

  test "from_omniauth returns existing user matched by provider and uid" do
    existing = users(:one)
    existing.update!(provider: "google_oauth2", uid: "google-existing-1")
    auth = build_auth(email: "different@example.com", uid: "google-existing-1")

    assert_no_difference "User.count" do
      user = User.from_omniauth(auth)
      assert_equal existing.id, user.id
    end
  end

  test "from_omniauth links existing email/password user when email is verified" do
    existing = users(:one)
    existing.update!(full_name: "Existing Name", avatar_url: nil)
    auth = build_auth(email: "  USER1@EXAMPLE.COM  ", uid: "google-linked-1", name: "Google Name", image: "https://example.com/new.png", email_verified: true)

    assert_no_difference "User.count" do
      user = User.from_omniauth(auth)
      assert user.persisted?
      assert_equal existing.id, user.id
      assert_equal "google_oauth2", user.provider
      assert_equal "google-linked-1", user.uid
      assert_equal "Existing Name", user.full_name
      assert_equal "https://example.com/new.png", user.avatar_url
    end
  end

  test "from_omniauth does not link existing user when email is not verified" do
    auth = build_auth(email: users(:one).email, uid: "google-unverified-1", email_verified: false)

    assert_no_difference "User.count" do
      user = User.from_omniauth(auth)
      assert_not user.persisted?
      assert_includes user.errors[:email], "has already been taken"
      assert_nil users(:one).reload.provider
    end
  end

  test "from_omniauth does not overwrite existing user linked to another provider or uid" do
    existing = users(:one)
    existing.update!(provider: "google_oauth2", uid: "original-uid")
    auth = build_auth(email: existing.email, uid: "other-uid", email_verified: true)

    assert_no_difference "User.count" do
      user = User.from_omniauth(auth)
      assert_not user.persisted?
      assert_includes user.errors[:email], "has already been taken"
      assert_equal "original-uid", existing.reload.uid
    end
  end
end
