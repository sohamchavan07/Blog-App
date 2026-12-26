class ApplicationController < ActionController::Base
  include Pagy::Backend
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern
  before_action :authorize_request, if: -> { request.format.json? }
  before_action :configure_permitted_parameters, if: :devise_controller?

  def encode_token(payload)
    JwtService.encode(payload)
  end

  def decode_token(token)
    JwtService.decode(token)
  end

  def authorize_request
    header = request.headers["Authorization"]
    return render json: { error: "Missing token" }, status: :unauthorized if header.blank?

    token = extract_bearer_token(header)
    return render json: { error: "Unauthorized" }, status: :unauthorized if token.blank?

    decoded = decode_token(token)
    @current_user = User.find(decoded["user_id"])
  rescue JWT::DecodeError, ActiveRecord::RecordNotFound
    render json: { error: "Unauthorized" }, status: :unauthorized
  end

  protected

  def extract_bearer_token(header)
    scheme, token = header.strip.split(/\s+/, 2)
    return nil unless scheme&.casecmp?("Bearer") && token.present?

    token
  end

  def configure_permitted_parameters
    devise_parameter_sanitizer.permit(:account_update, keys: [ :name, :full_name, :bio, :twitter_handle, :linkedin_url, :github_username, :avatar_url ])
  end
end
