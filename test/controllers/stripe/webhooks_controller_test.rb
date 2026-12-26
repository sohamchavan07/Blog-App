require "test_helper"

module Stripe
  class WebhooksControllerTest < ActionDispatch::IntegrationTest
    test "json webhook skips JWT auth and fails signature verification instead of 401" do
      post stripe_webhooks_url,
        params: { id: "evt_test" }.to_json,
        headers: {
          "CONTENT_TYPE" => "application/json",
          "ACCEPT" => "application/json",
          "HTTP_STRIPE_SIGNATURE" => "invalid"
        }

      assert_response :bad_request
      assert_equal "Invalid signature", JSON.parse(response.body)["error"]
    end
  end
end
