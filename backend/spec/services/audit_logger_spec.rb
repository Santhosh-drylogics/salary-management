require "rails_helper"

RSpec.describe AuditLogger do
  let(:actor) { create(:user) }
  let(:employee) { create(:employee) }

  describe ".log" do
    it "writes an allowed entry with the request context and logs it under the AUDIT tag" do
      Current.request_id = "req-1"
      Current.ip_address = "10.0.0.1"
      allow(Rails.logger).to receive(:info)

      entry = described_class.log(action: "employee.update", actor:, resource: employee, metadata: { a: 1, b: nil })

      expect(entry).to be_persisted
      expect(entry).to have_attributes(user: actor, action: "employee.update", outcome: "allowed", resource_type: "Employee",
                                       resource_id: employee.id, ip_address: "10.0.0.1")
      expect(entry.metadata).to eq("a" => 1, "request_id" => "req-1")
      expect(Rails.logger).to have_received(:info)
        .with("[AUDIT] outcome=allowed action=employee.update user_id=#{actor.id} resource=Employee##{employee.id}")
    end

    it "defaults the actor to Current.user and allows no resource and no request id" do
      Current.user = actor
      entry = described_class.log(action: "import.employees.dry_run")
      expect(entry).to have_attributes(user: actor, resource_type: nil, resource_id: nil, ip_address: nil)
      expect(entry.metadata).to eq({})
    end

    it "logs a nil actor as user_id=nil" do
      allow(Rails.logger).to receive(:info)
      described_class.log(action: "session.failed", actor: nil)
      expect(Rails.logger).to have_received(:info).with("[AUDIT] outcome=allowed action=session.failed user_id=nil resource=#nil")
    end
  end

  describe ".denied" do
    it "writes a denied entry" do
      entry = described_class.denied(action: "compensation.approve", actor:, resource: employee, metadata: { query: "approve?" })
      expect(entry).to have_attributes(outcome: "denied", user: actor, resource_id: employee.id)
      expect(entry.metadata).to eq("query" => "approve?")
    end

    it "defaults the actor to Current.user" do
      Current.user = actor
      expect(described_class.denied(action: "x").user).to eq(actor)
    end
  end
end
