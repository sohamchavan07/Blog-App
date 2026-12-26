require "test_helper"

class JwtServiceTest < ActiveSupport::TestCase
  test "encode adds exp claim and decode returns payload" do
    token = JwtService.encode({ user_id: 42 })
    decoded = JwtService.decode(token)

    assert_equal 42, decoded["user_id"]
    assert decoded["exp"].present?
    assert decoded["exp"] > Time.current.to_i
  end

  test "decode rejects expired tokens" do
    token = JwtService.encode({ user_id: 42, exp: 1.minute.ago.to_i })

    assert_raises(JWT::ExpiredSignature) do
      JwtService.decode(token)
    end
  end

  test "decode rejects unsigned none-algorithm tokens" do
    token = JWT.encode({ user_id: 42 }, nil, "none")

    assert_raises(JWT::DecodeError) do
      JwtService.decode(token)
    end
  end
end
