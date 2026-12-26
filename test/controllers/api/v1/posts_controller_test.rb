require "test_helper"

module Api
  module V1
    class PostsControllerTest < ActionDispatch::IntegrationTest
      setup do
        @owner = users(:one)
        @other = users(:two)
        @draft = Post.create!(title: "API Draft", body: "<p>Secret api body</p>", user: @owner, status: :draft)
        @published = Post.create!(title: "API Published", body: "<p>Searchable api body</p>", user: @owner, status: :published)
        @owner_headers = auth_headers(@owner)
        @other_headers = auth_headers(@other)
      end

      test "rejects missing or malformed Authorization header" do
        get api_v1_posts_url, as: :json
        assert_response :unauthorized

        get api_v1_posts_url, headers: { "Authorization" => "Basic abc123" }, as: :json
        assert_response :unauthorized
      end

      test "rejects expired JWT" do
        expired = JwtService.encode({ user_id: @owner.id, exp: 1.hour.ago.to_i })
        get api_v1_posts_url, headers: { "Authorization" => "Bearer #{expired}" }, as: :json
        assert_response :unauthorized
      end

      test "non-owner cannot view draft post via API" do
        get api_v1_post_url(@draft), headers: @other_headers, as: :json
        assert_response :not_found
      end

      test "owner can view draft post via API" do
        get api_v1_post_url(@draft), headers: @owner_headers, as: :json
        assert_response :success
      end

      test "non-owner cannot update or destroy published post via API" do
        patch api_v1_post_url(@published), params: { post: { title: "Hacked" } }, headers: @other_headers, as: :json
        assert_response :forbidden

        delete api_v1_post_url(@published), headers: @other_headers, as: :json
        assert_response :forbidden
      end

      test "index text search works via API" do
        get api_v1_posts_url, params: { query: "Searchable api body" }, headers: @other_headers, as: :json
        assert_response :success
        ids = JSON.parse(response.body).fetch("posts").map { |p| p["id"] }
        assert_includes ids, @published.id
        refute_includes ids, @draft.id
      end

      private

      def auth_headers(user)
        { "Authorization" => "Bearer #{JwtService.encode({ user_id: user.id })}" }
      end
    end
  end
end
