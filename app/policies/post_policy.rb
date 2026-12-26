class PostPolicy
  def self.authorize!(post, user)
    raise AuthorizationError.new("Not authorized") unless user && (user == post.user || user.admin?)
  end

  def self.visible?(user)
    user.present?
  end
end
