class User < ApplicationRecord
  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable,
         :omniauthable, omniauth_providers: [ :google_oauth2 ]

  has_many :posts
  has_many :comments

  attribute :bio, :text
  attribute :twitter_handle, :string
  attribute :linkedin_url, :string
  attribute :github_username, :string
  attribute :avatar_url, :string
  attribute :full_name, :string

  has_one_attached :avatar


  def self.from_omniauth(auth)
    user = find_by(provider: auth.provider, uid: auth.uid)
    return user if user

    email = auth.info.email&.downcase&.strip
    email_verified = auth.dig(:extra, :raw_info, :email_verified) == true

    if email.present? && email_verified
      existing_user = find_by(email: email)
      if existing_user && existing_user.provider.blank? && existing_user.uid.blank?
        existing_user.update(
          provider: auth.provider,
          uid: auth.uid,
          full_name: existing_user.full_name.presence || auth.info.name,
          avatar_url: existing_user.avatar_url.presence || auth.info.image
        )
        return existing_user
      end
    end

    create do |u|
      u.provider = auth.provider
      u.uid = auth.uid
      u.email = email
      u.password = Devise.friendly_token[0, 20]
      u.full_name = auth.info.name
      u.avatar_url = auth.info.image
    end
  end

  def admin?
    admin
  end

  def premium?
    %w[active trialing].include?(subscription_status.to_s)
  end
end
