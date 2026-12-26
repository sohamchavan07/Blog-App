require "test_helper"

class PostTest < ActiveSupport::TestCase
  setup do
    @post = posts(:one)
  end

  test "reading_time returns 1 for empty body" do
    assert_equal 1, @post.reading_time
  end

  test "reading_time returns 1 for short body" do
    @post.body = ActionText::RichText.new(body: "hello world")
    assert_equal 1, @post.reading_time
  end

  test "reading_time returns 3 for 401 words" do
    words = "word " * 401
    @post.body = ActionText::RichText.new(body: words)
    assert_equal 3, @post.reading_time
  end

  test "summary returns empty string when both body and legacy_body are blank" do
    assert_equal "", @post.summary
  end

  test "summary returns plain text from body when present" do
    @post.body = ActionText::RichText.new(body: "<p>Hello <b>world</b></p>")
    assert_equal "Hello world", @post.summary
  end

  test "plain_text_summary returns empty string when body is blank" do
    assert_equal "", @post.plain_text_summary
  end

  test "plain_text_summary strips HTML from body" do
    @post.body = ActionText::RichText.new(body: "<p>Plain <b>text</b></p>")
    assert_equal "Plain text", @post.plain_text_summary
  end

  test "tag_list returns joined tag names" do
    assert_equal "TagOne", @post.tag_list
  end

  test "tag_list= creates tags from comma-separated names" do
    @post.tag_list = "ruby, rails"
    @post.save!(validate: false)
    assert_equal 2, @post.tags.count
    tag_names = @post.tags.pluck(:name)
    assert_includes tag_names, "ruby"
    assert_includes tag_names, "rails"
  end

  test "tag_list= strips whitespace from names" do
    @post.tag_list = "  ruby  , rails "
    @post.save!(validate: false)
    tag_names = @post.tags.pluck(:name)
    assert_includes tag_names, "ruby"
    assert_includes tag_names, "rails"
  end

  test "tag_list= reuses existing tags" do
    Tag.create(name: "existing")
    @post.tag_list = "existing, new"
    @post.save!(validate: false)
    assert_equal 1, Tag.where(name: "existing").count
    assert_equal 2, @post.tags.count
  end

  test "tag_list= replaces existing tags" do
    @post.tag_list = "ruby"
    @post.tag_list = "rails"
    @post.save!(validate: false)
    assert_equal 1, @post.tags.count
    assert_includes @post.tags.pluck(:name), "rails"
  end

  test "set_defaults sets views_count to 0 on new record" do
    new_post = Post.new
    assert_equal 0, new_post.views_count
  end

  test "validates title presence" do
    new_post = Post.new(title: nil)
    refute new_post.valid?
    assert new_post.errors[:title].any?
  end

  test "validates title length" do
    new_post = Post.new(title: "a" * 201)
    refute new_post.valid?
    assert new_post.errors[:title].any?
  end

  test "validates body presence" do
    new_post = Post.new(title: "Title", body: nil)
    refute new_post.valid?
    assert new_post.errors[:body].any?
  end

  test "visible_to scopes drafts to owner and admin" do
    owner = users(:one)
    other = users(:two)
    admin = User.create!(name: "Admin", email: "admin_vis@example.com", password: "password123", admin: true)
    draft_post = Post.create!(title: "Owner Draft", body: "<p>Secret</p>", user: owner, status: :draft)
    published_post = Post.create!(title: "Public Post", body: "<p>Hello</p>", user: owner, status: :published)

    assert_includes Post.visible_to(nil), published_post
    refute_includes Post.visible_to(nil), draft_post

    assert_includes Post.visible_to(owner), published_post
    assert_includes Post.visible_to(owner), draft_post

    assert_includes Post.visible_to(other), published_post
    refute_includes Post.visible_to(other), draft_post

    assert_includes Post.visible_to(admin), published_post
    assert_includes Post.visible_to(admin), draft_post
  end

  test "filter_query searches title, action text body, legacy_body, and tags" do
    user = users(:one)
    title_post = Post.create!(title: "UniqueTitleToken", body: "<p>alpha</p>", user: user, status: :published)
    body_post = Post.create!(title: "Plain Title", body: "<p>UniqueBodyToken</p>", user: user, status: :published)
    legacy_post = Post.create!(title: "Legacy Title", body: "<p>beta</p>", legacy_body: "UniqueLegacyToken", user: user, status: :published)
    tag = Tag.create!(name: "uniquetagtoken")
    tag_post = Post.create!(title: "Tagged Title", body: "<p>gamma</p>", user: user, status: :published, tags: [ tag ])

    base = Post.includes(:user, :tags).with_attached_cover_image.with_rich_text_body.visible_to(nil)

    assert_includes base.filter_query("uniquetitletoken"), title_post
    assert_includes base.filter_query("uniquebodytoken"), body_post
    assert_includes base.filter_query("uniquelegacytoken"), legacy_post
    assert_includes base.filter_query("#uniquetagtoken"), tag_post
    assert_includes base.filter_query(""), title_post
  end
end
