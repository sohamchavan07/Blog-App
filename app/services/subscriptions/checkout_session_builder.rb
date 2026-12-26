module Subscriptions
  class CheckoutSessionBuilder
    def initialize(plan:, user:, success_url:, cancel_url:)
      @plan = plan
      @user = user
      @success_url = success_url
      @cancel_url = cancel_url
    end

    def build_params
      params = {
        payment_method_types: [ "card" ],
        line_items: [ line_item ],
        mode: "subscription",
        success_url: @success_url,
        cancel_url: @cancel_url
      }

      if customer_id.present?
        params[:customer] = customer_id
      else
        params[:customer_email] = @user.email
      end

      params
    end

    def customer_id
      if @user.respond_to?(:stripe_customer_id)
        @user.stripe_customer_id
      elsif @user.has_attribute?(:stripe_customer_id)
        @user[:stripe_customer_id]
      end
    end

    private

    def line_item
      if @plan[:id].present?
        { price: @plan[:id], quantity: 1 }
      else
        {
          price_data: {
            currency: @plan[:currency],
            unit_amount: @plan[:amount_cents],
            recurring: { interval: @plan[:interval] },
            product_data: { name: @plan[:product_name] }
          },
          quantity: 1
        }
      end
    end
  end
end
