# frozen_string_literal: true

module StatutoryRuleSets
  # Flat list of changed JSON paths: [{ path:, from:, to: }].
  def self.diff(before, after, path = "")
    keys = (before.is_a?(Hash) ? before.keys : []) | (after.is_a?(Hash) ? after.keys : [])
    return (before == after ? [] : [ { path: path.presence || "/", from: before, to: after } ]) unless before.is_a?(Hash) && after.is_a?(Hash)

    keys.flat_map { |k| diff(before[k], after[k], "#{path}/#{k}") }
  end
end
