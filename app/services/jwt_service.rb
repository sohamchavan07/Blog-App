class JwtService
  ALGORITHM = "HS256".freeze
  DEFAULT_EXPIRATION = 24.hours

  def self.encode(payload, expires_in: DEFAULT_EXPIRATION)
    data = payload.dup
    data[:exp] = (Time.current + expires_in).to_i unless data.key?(:exp) || data.key?("exp")
    JWT.encode(data, secret_key, ALGORITHM)
  end

  def self.decode(token)
    JWT.decode(token, secret_key, true, algorithms: [ ALGORITHM ])[0]
  end

  def self.secret_key
    ENV["SECRET_KEY_BASE"].presence || Rails.application.secret_key_base
  end

  private_class_method :secret_key
end
