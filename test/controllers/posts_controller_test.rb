require "test_helper"

class PostsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:one)
    @other = users(:two)
    @admin = User.create!(name: "Admin", email: "admin_posts@example.com", password: "password123", admin: true)
    @draft = Post.create!(title: "Secret Draft", body: "<p>Hidden content</p>", user: @owner, status: :draft)
    @published = Post.create!(title: "Public Searchable", body: "<p>Visible body token</p>", user: @owner, status: :published)
  end

  test "guest cannot view draft post" do
    get post_url(@draft)
    assert_response :not_found
  end

  test "non-owner cannot view draft post" do
    sign_in @other
    get post_url(@draft)
    assert_response :not_found
  end

  test "owner can view own draft post" do
    sign_in @owner
    get post_url(@draft)
    assert_response :success
  end

  test "admin can view draft post" do
    sign_in @admin
    get post_url(@draft)
    assert_response :success
  end

  test "guest can view published post" do
    get post_url(@published)
    assert_response :success
  end

  test "non-owner cannot edit published post" do
    sign_in @other
    get edit_post_url(@published)
    assert_redirected_to posts_path
    assert_equal "Not authorized", flash[:alert]
  end

  test "index text search matches title and action text body" do
    get posts_url, params: { query: "Visible body token" }
    assert_response :success
    assert_includes response.body, @published.title
    refute_includes response.body, @draft.title
  end
end
