require "test_helper"

class LegacyHostRedirectTest < ActionDispatch::IntegrationTest
  test "kitchenpassclassic.com 301s to kpc.golf" do
    get "http://kitchenpassclassic.com/"
    assert_response :moved_permanently
    assert_equal "https://kpc.golf", response.headers["Location"]
  end

  test "www.kitchenpassclassic.com 301s to kpc.golf regardless of path" do
    get "http://www.kitchenpassclassic.com/the-kpc-model"
    assert_response :moved_permanently
    assert_equal "https://kpc.golf", response.headers["Location"]
  end

  test "a normal host is not redirected" do
    get "http://www.example.com/"
    assert_response :success
  end
end
