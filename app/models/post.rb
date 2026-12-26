class Post < ApplicationRecord
  extend FriendlyId
  friendly_id :title, use: :slugged

  belongs_to :user
  has_many :comments, -> { order(created_at: :asc) }, dependent: :destroy
  has_many :taggings, dependent: :destroy
  has_many :tags, through: :taggings
  has_one_attached :cover_image
  has_rich_text :body

  attribute :status, :integer, default: 0
  attribute :slug, :string
  attribute :views_count, :integer, default: 0
  attribute :legacy_body, :text
  attribute :premium, :boolean, default: false


  enum :status, { draft: 0, published: 1 }, default: :draft

  scope :visible_to, ->(user) do
    return all if user&.admin?

    user ? published.or(where(user: user)) : published
  end

  scope :search_text, ->(q) do
    pattern = "%#{q}%"
    left_joins(:rich_text_body).where(
      "posts.title ILIKE :q OR posts.legacy_body ILIKE :q OR action_text_rich_texts.body ILIKE :q",
      q: pattern
    )
  end

  scope :search_tag, ->(name) { joins(:tags).where(tags: { name: name }) }

  scope :filter_query, ->(query) do
    return all if query.blank?

    if query.start_with?("#")
      search_tag(query[1..-1])
    else
      search_text(query)
    end
  end

  after_initialize :set_defaults, if: :new_record?

  validates :title, presence: true
  validates :title, length: { maximum: 200 }
  validates :body, presence: true
  validates :slug, uniqueness: true, allow_blank: true

  def reading_time
    words_per_minute = 200
    words = plain_text.to_s.split.size
    [ 1, (words.to_f / words_per_minute).ceil ].max
  end

  def summary
    plain_text.presence || legacy_body.to_s
  end

  def plain_text_summary
    plain_text
  end

  def tag_list
    tags.map(&:name).join(", ")
  end

  def tag_list=(names)
    parsed_names = Array(names).flat_map { |entry| entry.to_s.split(",") }.map(&:strip).reject(&:blank?).uniq

    ActiveRecord::Base.transaction do
      self.tags = parsed_names.map do |name|
        Tag.find_or_create_by!(name: name)
      end
    end
  end

  private

  def plain_text
    body.to_plain_text
  rescue StandardError
    legacy_body.to_s
  end

  def set_defaults
    self.views_count ||= 0
  end
end
