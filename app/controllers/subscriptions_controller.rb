class SubscriptionsController < ApplicationController
  before_action :authenticate_user!

  def new
    @plans = Subscriptions::PlanResolver.all
  end

  def create
    plan = Subscriptions::PlanResolver.for(params[:plan])
    builder = Subscriptions::CheckoutSessionBuilder.new(
      plan: plan,
      user: current_user,
      success_url: "#{success_subscriptions_url}?session_id={CHECKOUT_SESSION_ID}",
      cancel_url: cancel_subscriptions_url
    )

    session = Stripe::Checkout::Session.create(builder.build_params)
    persist_stripe_customer_id(builder.customer_id, session.customer)

    redirect_to session.url, allow_other_host: true, status: :see_other
  end

  def success
    redirect_to root_path, notice: "Thank you for subscribing!"
  end

  def cancel
    redirect_to root_path, alert: "Subscription cancelled."
  end

  private

  def persist_stripe_customer_id(existing_customer_id, new_customer_id)
    return if existing_customer_id.present? || new_customer_id.blank?
    return unless current_user.respond_to?(:stripe_customer_id=) || current_user.has_attribute?(:stripe_customer_id)

    current_user.update(stripe_customer_id: new_customer_id)
  rescue NoMethodError, ActiveModel::UnknownAttributeError
    # attribute doesn't exist or can't be written to; ignore in that case
  end
end
