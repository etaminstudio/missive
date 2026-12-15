module Missive
  # Postmark's validation of addresses: mailbox and domain character sets,
  # and no leading, trailing or consecutive dots in the local part. Postmark
  # also refuses domains without a dot ("user@ai"), and a single refused
  # address fails a whole bulk request, so a dotted domain is required here
  # too, along with the RFC 5321 lengths.
  #
  # Emails are expected normalized (stripped, downcased).
  module EmailFormat
    DOMAIN = /\A((\.)?[a-zA-Z0-9-])+\z/
    MAILBOX = /\A[a-z0-9.!#$%&'`*+\-\/=^_{}|~]+\z/

    module_function

    def valid?(email)
      email = email.to_s
      local, at, domain = email.rpartition("@")
      return false if at.empty? || local.empty? || domain.empty?
      return false unless domain.include?(".") && domain.match?(DOMAIN)
      return false unless local.match?(MAILBOX)
      return false if local.start_with?(".") || local.end_with?(".") || local.include?("..")

      local.length <= 64 && email.length <= 254
    end
  end
end
