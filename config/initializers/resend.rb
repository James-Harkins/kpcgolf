# Resend delivers transactional mail in production (Letter Opener handles development).
# The key is a Fly secret in production and absent in dev/test, where it is not needed.
Resend.api_key = ENV["RESEND_API_KEY"] if ENV["RESEND_API_KEY"].present?
