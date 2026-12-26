module Subscriptions
  class PlanResolver
    CONFIG = {
      monthly: {
        price_env: "STRIPE_MONTHLY_PRICE_ID",
        amount_envs: %w[STRIPE_MONTHLY_AMOUNT_CENTS STRIPE_MONTHLY_AMOUNT],
        default_amount: 500,
        interval: "month",
        product_name_env: "STRIPE_MONTHLY_PRODUCT_NAME",
        default_product_name: "Monthly Subscription"
      },
      yearly: {
        price_env: "STRIPE_YEARLY_PRICE_ID",
        amount_envs: %w[STRIPE_YEARLY_AMOUNT_CENTS STRIPE_YEARLY_AMOUNT],
        default_amount: 5000,
        interval: "year",
        product_name_env: "STRIPE_YEARLY_PRODUCT_NAME",
        default_product_name: "Yearly Subscription"
      }
    }.freeze

    def self.all
      CONFIG.keys.index_with { |key| resolve(key) }
    end

    def self.for(plan_key)
      key = plan_key.to_s == "yearly" ? :yearly : :monthly
      resolve(key)
    end

    def self.resolve(key)
      config = CONFIG.fetch(key)
      plan = {
        key: key,
        id: nil,
        amount_cents: nil,
        currency: ENV["STRIPE_CURRENCY"].presence || "usd",
        interval: config[:interval],
        product_name: ENV[config[:product_name_env]].presence || config[:default_product_name]
      }

      env_price = ENV[config[:price_env]]
      if env_price.present? && env_price.start_with?("price_")
        begin
          price = Stripe::Price.retrieve(env_price)
          plan[:id] = env_price
          plan[:amount_cents] = price.unit_amount
          plan[:currency] = price.currency
        rescue StandardError
          plan[:id] = nil
        end
      end

      if plan[:amount_cents].nil?
        env_amount = config[:amount_envs].lazy.map { |name| ENV[name] }.find(&:present?)
        plan[:amount_cents] = (env_amount || config[:default_amount]).to_i
      end

      plan[:formatted_price] = format("$%d", (plan[:amount_cents] / 100).to_i)
      if key == :yearly
        plan[:monthly_equivalent] = format("$%d", (plan[:amount_cents] / 1200).to_i)
      end

      plan
    end

    private_class_method :resolve
  end
end
