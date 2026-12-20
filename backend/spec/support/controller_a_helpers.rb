# A chainable stand-in for an ActiveRecord relation in pure controller specs:
# query methods return the double itself, so a controller's scope chain runs
# without SQL, and enumeration yields `records`. Expectations on the query
# methods (`expect(rel).to receive(:where).with(...)`) still work.
module ControllerAHelpers
  CHAIN_METHODS = %i[includes order where offset limit ordered].freeze

  def chain_double(records = [], count: records.size)
    relation = double("relation")
    CHAIN_METHODS.each { |m| allow(relation).to receive(m).and_return(relation) }
    allow(relation).to receive(:map) { |&block| records.map(&block) }
    allow(relation).to receive(:count).and_return(count)
    relation
  end

  # A record carrying validation errors, for RecordInvalid / failed destroy paths.
  def with_errors(record, **errors)
    errors.each { |attribute, message| record.errors.add(attribute, message) }
    record
  end
end

RSpec.configure do |config|
  config.include ControllerAHelpers, type: :controller
end
