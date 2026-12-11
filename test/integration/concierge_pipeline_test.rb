require "test_helper"

# The /platform concierge pipeline UI: leads grouped by stage, each with an inline stage
# select and a notes field. Operator-gated (reuses the platform allowlist).
class ConciergePipelineTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @operator = Account.create!(first_name: "Op", email: "operator@kpc.golf", password: @pw)
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "leads render grouped into pipeline stages in pipeline order" do
    ConciergeInquiry.create!(name: "Freshy", email: "fresh@example.com", message: "Hi", status: "new")
    ConciergeInquiry.create!(name: "Closer", email: "won@example.com", message: "Booked", status: "won")

    login(@operator)
    get platform_concierge_inquiries_path
    assert_response :success

    assert_select "h2", text: "new"
    assert_select "h2", text: "won"
    assert_match "Freshy", response.body
    assert_match "Closer", response.body
    # new comes before won in the pipeline.
    assert_operator response.body.index("Freshy"), :<, response.body.index("Closer")
  end

  test "within a stage leads are newest first" do
    old = ConciergeInquiry.create!(name: "OldLead", email: "old@example.com", message: "Hi", created_at: 3.days.ago)
    recent = ConciergeInquiry.create!(name: "NewLead", email: "new@example.com", message: "Hi")

    login(@operator)
    get platform_concierge_inquiries_path
    assert_operator response.body.index(recent.name), :<, response.body.index(old.name)
  end

  test "each lead has a stage select and notes field posting to update" do
    lead = ConciergeInquiry.create!(name: "Phil", email: "phil@example.com", message: "Run it?")
    login(@operator)
    get platform_concierge_inquiries_path

    assert_select "form[action=?][method=post]", platform_concierge_inquiry_path(lead) do
      assert_select "select[name=?]", "concierge_inquiry[status]"
      assert_select "textarea[name=?]", "concierge_inquiry[notes]"
    end
  end

  test "saved notes prefill the field" do
    ConciergeInquiry.create!(name: "Phil", email: "phil@example.com", message: "Run it?", notes: "Called 12/8.")
    login(@operator)
    get platform_concierge_inquiries_path
    assert_select "textarea", text: /Called 12\/8\./
  end

  test "reserved-domain test leads never appear in the pipeline" do
    ConciergeInquiry.create!(name: "FakeLead", email: "fake@dimeo.test", message: "demo")
    login(@operator)
    get platform_concierge_inquiries_path
    assert_no_match "FakeLead", response.body
  end
end
