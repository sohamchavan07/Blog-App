class AddPgTrgmIndexToPostsTitle < ActiveRecord::Migration[8.0]
  def up
    enable_extension "pg_trgm" unless extension_enabled?("pg_trgm")
    unless index_exists?(:posts, :title, name: "idx_posts_title_trgm")
      add_index :posts, :title, using: :gin, opclass: :gin_trgm_ops, name: "idx_posts_title_trgm"
    end
  end

  def down
    remove_index :posts, name: "idx_posts_title_trgm" if index_exists?(:posts, :title, name: "idx_posts_title_trgm")
  end
end
