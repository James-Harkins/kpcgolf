# Reserved test domains (RFC 6761: .test, .example, .invalid, .localhost). Addresses on these
# TLDs are undeliverable by definition, so they only ever belong to test/demo data (the
# Sopranos demo clubs all use .test). This module is the single source of truth for two
# behaviors: never delivering mail to such an address, and treating the records behind them as
# test data that stays out of the platform operator views. Real club use is unaffected: those
# accounts have real domains, and a demo club is still fully usable when you auth in as its user.
module ReservedDomain
  TLDS = %w[test example invalid localhost].freeze

  # A Postgres (~*) pattern matching an email whose domain's final label is a reserved TLD,
  # e.g. anyone@dimeo.test, but not anyone@example.com. Shared by the `real` model scopes.
  SQL_PATTERN = "@([^@]*\\.)?(#{TLDS.join('|')})$".freeze

  def self.reserved?(address)
    tld = address.to_s.split("@").last.to_s.downcase.split(".").last
    TLDS.include?(tld)
  end

  # ActionMailer interceptor hook: strip reserved recipients from every field, then cancel the
  # delivery entirely if nothing deliverable is left.
  def self.delivering_email(message)
    %i[to cc bcc].each do |field|
      addresses = Array(message.public_send(field))
      kept = addresses.reject { |address| reserved?(address) }
      message.public_send("#{field}=", kept) if kept.length != addresses.length
    end

    if Array(message.to).empty? && Array(message.cc).empty? && Array(message.bcc).empty?
      message.perform_deliveries = false
    end
  end
end

# Registered only in production: dev still previews every email in Letter Opener, and the test
# suite's captured deliveries are unaffected.
ActionMailer::Base.register_interceptor(ReservedDomain) if Rails.env.production?
