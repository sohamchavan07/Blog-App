class JwtService
  def self.encode(payload)
    JWT.encode(payload, secret_key)
  end

  def self.decode(token)
    JWT.decode(token, secret_key)[0]
  end

  def self.secret_key
    ENV["SECRET_KEY_BASE"]
  end

  private_class_method :secret_key
end
