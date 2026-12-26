# clean.md — code quality audit + improvement guide

Project: Blog-App (Rails 8.1, Ruby, Devise, Pagy, FriendlyId, Stripe, Sidekiq, Solid Cache, JWT).

## Findings (problems to fix)

### 1. Duplicated search/filter logic (DRY violation)

`app/controllers/posts_controller.rb:13-21` and `app/controllers/api/v1/posts_controller.rb:13-21` duplicate identical logic:
- text search: `where("title ILIKE ? OR body ILIKE ?", "%#{query}%", "%#{query}%")`
- tag search: `query.start_with?("#")` → `joins(:tags).where(tags: { name: tag_name })`

Both index actions also duplicate visibility scoping:
- HTML: `unless user_signed_in? && current_user.admin? @posts = @posts.published.or(Post.where(user: current_user))`
- API: `@posts.where(status: :published).or(Post.where(user: @current_user))`

**Fix:** extract to model scopes / query object:

```ruby
class Post
  scope :visible_to, ->(user) { published.or(user: user) }

  scope :search_text, ->(q) { where("title ILIKE ? OR body ILIKE ?", "%#{q}%", "%#{q}%") }

  scope :search_tag, ->(name) { joins(:tags).where(tags: { name: name }) }

  scope :filter_query, ->(query) do
    if query.start_with?("#")
      search_tag.call(query[1..-1])
    else
      search_text.call(query)
    end
  end
end
```

Both controllers then call `Post.visible_to(current_user).filter_query(params[:query])` (nil-safe).

### 2. Duplicate ownership authorization

- `app/controllers/posts_controller.rb:77-83` (`authorize_owner`, `can_manage_post?`)
- `app/controllers/api/v1/posts_controller.rb:55-73` inline `if @post.user == @current_user || @current_user.admin?`

**Fix:** single policy/concern:

```ruby
class PostPolicy
  def self.authorize!(post, user)
    raise AuthorizationError unless user && (user == post.user || user.admin?)
  end
end
```

Use as `before_action :authorize_post` in both controllers.

### 3. API `show`/`update`/`destroy` N+1 / missing eager loading

`app/controllers/api/v1/posts_controller.rb:78` — `Post.find(params[:id])` no includes; views/JSON may load `post.user`, tags, comments.

**Fix:** `Post.includes(:user, :tags, comments: :user).find(params[:id])` (match `set_post` in HTML controller).

### 4. SubscriptionsController too big (one action does plan building + Stripe calls + session)

`app/controllers/subscriptions_controller.rb:7-35` (`new`) and `:38-67` (`create`) duplicate plan/price resolution (env keys, `Stripe::Price.retrieve`, amount fallback, currency, formatted price).

**Fix:** extract service, e.g. `Services::SubscriptionCheckout` or `Subscriptions::PlanResolver`:

```ruby
Plans = { monthly: ..., yearly: ... }  # resolve once
def self.plans
  { monthly: resolve_plan(:monthly), yearly: resolve_plan(:yearly) }
end
```

`create` should call `PlanResolver.for(plan:)` then a `CheckoutSessionBuilder` class for line_item/session params.

### 5. WebhooksController duplicated user lookup

`handle_subscription_change` and `handle_subscription_deletion` both do `User.find_by(stripe_customer_id: customer_id)` (lines 40-41, 51-52). **Fix:** extract `user_for_customer(customer_id)`.

### 6. Post model duplicated text extraction

`app/models/post.rb:29-54`: `reading_time`, `summary`, `plain_text_summary` each repeat `body.to_plain_text` with `rescue → legacy_body.to_s`. **Fix:** extract one private method:

```ruby
def plain_text
  body.to_plain_text
rescue StandardError
  legacy_body.to_s
end
```

Then `reading_time`/`summary`/`plain_text_summary` call `plain_text`.

### 7. Tag.popular cache key ignores limit

`app/models/tag.rb:7-11` — `Rails.cache.fetch("popular_tags", ...)` fixed key; `popular(5)` and `popular(20)` share cache entry.

**Fix:** include limit in key: `fetch("popular_tags_#{limit}")`.

### 8. `tag_list=` creates tags one-by-one without transaction; duplicated parsing logic

`app/models/post.rb:56-64` — `names.split(",").map { |n| Tag.where(name: n.strip).first_or_create! }`. **Fix:** wrap in `ActiveRecord::Base.transaction`, handle nil/blank array, use `Tag.find_or_create_by!(name: n.strip)`.

### 9. Subscription success flow trusts client redirect (provisional update)

`app/controllers/subscriptions_controller.rb:107-113` sets `subscription_status: "active"` from Checkout session before webhook.

**Fix:** remove provisional update; rely on webhook only (source of truth).

### 10. `authorize_request` token parsing fragile

`app/controllers/application_controller.rb:17-19` — `header.split(" ").last`. **Fix:** parse `Bearer` explicitly:

```ruby
token = header&.split(" ")[-1]
token = token[7..] if token&.start_with?("Bearer ")
```

Also JWT encode/decode could move to `app/services/JwtService.rb`.

### 11. Search DB performance (ILIKE)

`where("title ILIKE ? OR body ILIKE ?")` with leading wildcard — no index (need `pg_trgm` + GIN index, or use `LIKE '%..%'` with trigram; for small tables fine).

**Fix:** add pg_trgm extension + indexes in migration if search becomes hot:

```sql
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE INDEX idx_posts_title_trgm ON posts USING gin (title gin_trgm_ops);
```

### 12. Etager/stale logic uses relation as etag source

`app/controllers/posts_controller.rb:26-28` — `stale?(etag: @posts, last_modified: @posts.maximum(:updated_at))`. Passing relation as etag is unstable (relation inspect changes as filters/pagination applied). **Fix:** compute last_modified once, use `@posts.maximum(:updated_at)` only; or use `fresh_when`/`etag` helper with explicit values.

## Improvement plan (make code clean, DRY, controllers, modes, db queries)

1. **Models first.** Put scopes/queries on models (`Post.visible_to`, `Post.search`, `Tag.popular(limit)` cache-key fix). Controllers become thin: fetch, filter, paginate, render.
2. **Controllers:** one concern per cross-cutting behavior (`Authentication`, `Authorization`, `Pagination`, `JsonRendering`). Extract service objects for Stripe/Sidekiq work (`Subscriptions::Checkout`, `ProcessImageJob` already service-like). Keep controllers for HTTP concerns only.
3. **Modes / state:** `Post.status` enum (draft/published) with explicit state transitions via `Services::PublishPost`; enforce draft visibility in one place (`Post.visible_to`), never duplicate scoping logic in controllers.
4. **DB queries:** eager load in list/show paths; avoid N+1 in views (posts index, post show, comments); add `pg_trgm` for text search; add missing indexes (search columns, slug already indexed); `Tag.popular` join already indexed.
5. **DRY sweep:** dedupe subscription plan/price resolution, webhook user lookup, post text extraction, API/HTML post serialization (`as_json` shape should be one shared method, e.g. `PostSerializer` or `Post.as_json(include: ...)`).
6. **Auth:** single authorization policy for posts (owner or admin), JWT token parsing clean, webhook signature verification kept strict, don't trust client-provided subscription status.
7. **Tests:** add model scope tests, controller authorization tests, search filter tests for both HTML and API paths.

## Suggested new files

- `app/models/post.rb` — scopes: `visible_to`, `filter_query`, `search_text`, `search_tag`
- `app/services/subscriptions/checkout.rb` (or `app/services/subscription_checkout.rb`)
- `app/services/jwt_service.rb`
- `app/policies/post_policy.rb`
- `app/controllers/concerns/` — `Authenticate`, `AuthorizePost`, `Pagination`
- `app/serializers/post_serializer.rb`
