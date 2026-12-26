class PostsController < ApplicationController
  before_action :authenticate_user!, except: %i[index show]
  before_action :set_post, only: %i[show edit update destroy]
  before_action :authorize_post, only: %i[edit update destroy]

  def index
    @posts = Post.includes(:user, :tags).with_attached_cover_image.with_rich_text_body.order(created_at: :desc)

    @posts = @posts.visible_to(current_user)
    @posts = @posts.filter_query(params[:query]) if params[:query].present?

    @pagy, @posts = pagy(@posts)

    # HTTP Caching: Only for public users and non-queried requests
    if params[:query].blank? && !user_signed_in?
      last_modified = @posts.maximum(:updated_at)
      nil if stale?(etag: [ @pagy.page, last_modified ], last_modified: last_modified, public: true)
    end
  end

  def show
    # Increment views but don't touch updated_at to maintain cache integrity
    @post.increment!(:views_count, touch: false)

    # Include current user and manage permission in ETag so cached responses don't leak across users
    can_manage = user_signed_in? && (@post.user == current_user || current_user.admin?)
    stale?(etag: [ @post, current_user&.id, can_manage ], last_modified: @post.updated_at, public: @post.published? && !user_signed_in?)
  end

  def new
    @post = current_user.posts.new
  end

  def edit
    # Authorization handled by before_action :authorize_post
  end

  def create
    @post = current_user.posts.new(post_params)
    if @post.save
      ProcessImageJob.perform_later(@post.id) if post_params[:cover_image].present?
      redirect_to @post, notice: "Post was successfully created."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def update
    if @post.update(post_params)
      ProcessImageJob.perform_later(@post.id) if post_params[:cover_image].present?
      redirect_to @post, notice: "Post was successfully updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @post.destroy
    redirect_to posts_path, notice: "Post was successfully destroyed.", status: :see_other
  end

  private

  def set_post
    @post = Post.visible_to(current_user)
                .includes(:user, :tags, comments: :user)
                .with_attached_cover_image
                .with_rich_text_body
                .friendly
                .find(params[:id])
  end

  def authorize_post
    PostPolicy.authorize!(@post, current_user)
  rescue AuthorizationError
    redirect_to posts_path, alert: "Not authorized"
  end

  def post_params
    params.require(:post).permit(:title, :body, :tag_list, :cover_image, :status, :premium)
  end
end
