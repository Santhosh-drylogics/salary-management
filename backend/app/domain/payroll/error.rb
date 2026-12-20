# frozen_string_literal: true

module Payroll
  # Raised for a calculation that cannot be completed (bad structure for the
  # CTC, not employed in the period…). The message is shown to HR.
  class Error < StandardError; end
end
