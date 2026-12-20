require "rails_helper"

RSpec.describe ApplicationService do
  let(:service_class) do
    Class.new(described_class) do
      def self.name = "Demo::Service"

      def initialize(actor:, record:, query: :update?, message: nil)
        @actor = actor
        @record = record
        @query = query
        @message = message
      end

      def call
        return deny!(action: "demo.deny", actor: @actor, record: @record, metadata: { why: "x" }, message: @message) if @message

        authorize!(@actor, @record, @query, action: "demo.act")
        :done
      end
    end
  end
  let(:actor) { create(:user) }
  let(:record) { create(:employee) }
  let(:policy) { instance_double(EmployeePolicy) }

  before do
    allow(Pundit).to receive(:policy!).with(actor, record).and_return(policy)
    allow(AuditLogger).to receive(:denied)
  end

  describe ".call" do
    it "instantiates with the given arguments and runs #call" do
      allow(policy).to receive(:update?).and_return(true)
      expect(service_class.call(actor:, record:)).to eq(:done)
      expect(AuditLogger).not_to have_received(:denied)
    end
  end

  describe "#authorize!" do
    it "audits the denial with the query and service name, then raises the audited error" do
      allow(policy).to receive(:update?).and_return(false)
      expect { service_class.call(actor:, record:) }.to raise_error(ApplicationService::AuditedNotAuthorizedError) { |e|
        expect(e).to be_a(Pundit::NotAuthorizedError)
        expect(e.query).to eq(:update?)
        expect(e.record).to eq(record)
        expect(e.policy).to eq(policy)
      }
      expect(AuditLogger).to have_received(:denied)
        .with(action: "demo.act", actor:, resource: record, metadata: { query: "update?", source: "Demo::Service" })
    end
  end

  describe "#deny!" do
    it "uses the custom message and leaves the resource out when the record is not persisted" do
      unsaved = Employee.new
      expect { service_class.call(actor:, record: unsaved, message: "cannot do that") }
        .to raise_error(ApplicationService::AuditedNotAuthorizedError, "cannot do that")
      expect(AuditLogger).to have_received(:denied)
        .with(action: "demo.deny", actor:, resource: nil, metadata: { why: "x", source: "Demo::Service" })
    end

    it "leaves the resource out for a class or symbol record" do
      expect { service_class.call(actor:, record: :import, message: "no") }.to raise_error(ApplicationService::AuditedNotAuthorizedError)
      expect(AuditLogger).to have_received(:denied).with(hash_including(resource: nil))
    end
  end

  it "defines Invalid as a plain business-rule error" do
    expect(ApplicationService::Invalid.new("bad")).to be_a(StandardError).and have_attributes(message: "bad")
  end
end
