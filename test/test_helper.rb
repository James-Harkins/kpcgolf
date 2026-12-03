ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...

    # Minitest 6 dropped its stub helper, so this is our own: swap a method on `obj` for the
    # duration of the block, then restore it. `result` is returned as-is, or called with the
    # real arguments when it's a lambda (so a stub can capture args or raise).
    def stub_method(obj, name, result)
      original = obj.method(name)
      obj.define_singleton_method(name) do |*args, **kwargs|
        result.respond_to?(:call) ? result.call(*args, **kwargs) : result
      end
      yield
    ensure
      obj.singleton_class.send(:remove_method, name)
      obj.define_singleton_method(name, original)
    end
  end
end
