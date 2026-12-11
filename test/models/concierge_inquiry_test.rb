require "test_helper"

class ConciergeInquiryTest < ActiveSupport::TestCase
  def build_inquiry(**attrs)
    ConciergeInquiry.new({ name: "Phil Leotardo", email: "phil@example.com", message: "Run our trip?" }.merge(attrs))
  end

  test "a new lead defaults to the new stage" do
    inquiry = build_inquiry
    assert inquiry.save
    assert_equal "new", inquiry.status
    assert inquiry.stage_new?
    assert inquiry.open?
  end

  test "status_changed_at is stamped at submission" do
    inquiry = build_inquiry
    inquiry.save!
    assert_not_nil inquiry.status_changed_at
    assert_in_delta Time.current, inquiry.status_changed_at, 5
  end

  test "changing status restamps status_changed_at" do
    inquiry = build_inquiry
    inquiry.save!
    inquiry.update_column(:status_changed_at, 3.days.ago)

    inquiry.update!(status: "contacted")
    assert inquiry.stage_contacted?
    assert_in_delta Time.current, inquiry.status_changed_at, 5
  end

  test "saving without a status change leaves status_changed_at alone" do
    inquiry = build_inquiry
    inquiry.save!
    original = 3.days.ago
    inquiry.update_column(:status_changed_at, original)

    inquiry.update!(notes: "Called them, waiting to hear back.")
    assert_in_delta original, inquiry.reload.status_changed_at, 1
  end

  test "stage bang methods and scopes work" do
    inquiry = build_inquiry
    inquiry.save!
    inquiry.stage_won!
    assert inquiry.stage_won?
    assert_not inquiry.open?
    assert_includes ConciergeInquiry.stage_won, inquiry
  end

  test "won and lost are closed, not open" do
    assert_not build_inquiry(status: "won").open?
    assert_not build_inquiry(status: "lost").open?
    assert build_inquiry(status: "quoted").open?
  end

  test "notes persist" do
    inquiry = build_inquiry
    inquiry.update!(notes: "Wants late-April dates for 24 golfers.")
    assert_equal "Wants late-April dates for 24 golfers.", inquiry.reload.notes
  end

  test "an invalid status is rejected" do
    assert_raises(ArgumentError) { build_inquiry(status: "pending") }
  end

  test "the real scope still hides reserved-domain leads" do
    real = ConciergeInquiry.create!(name: "Real", email: "real@example.com", message: "Hi")
    test_lead = ConciergeInquiry.create!(name: "Test", email: "fake@dimeo.test", message: "Hi")

    assert_includes ConciergeInquiry.real, real
    assert_not_includes ConciergeInquiry.real, test_lead
  end
end
