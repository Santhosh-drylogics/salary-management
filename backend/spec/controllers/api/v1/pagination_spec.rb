require "rails_helper"

RSpec.describe Api::V1::Pagination do
  let(:host_class) do
    Class.new do
      include Api::V1::Pagination
      attr_reader :params

      def initialize(params) = @params = ActionController::Parameters.new(params)
      def page_of(relation, **opts) = paginate(relation, **opts)
    end
  end
  let(:page_relation) { double("page") }
  let(:relation) { double("relation", count: 230) }

  before { allow(relation).to receive_message_chain(:offset, :limit).and_return(page_relation) }

  def paginate(params, **opts) = host_class.new(params).page_of(relation, **opts)

  it "returns the requested page and its meta" do
    records, meta = paginate({ page: "3", per_page: "20" })
    expect(records).to be(page_relation)
    expect(relation).to have_received(:offset).with(40)
    expect(relation.offset(40)).to have_received(:limit).with(20)
    expect(meta).to eq(page: 3, per_page: 20, total: 230)
  end

  it "defaults to page 1 and the action's page size" do
    expect(paginate({}).last).to include(page: 1, per_page: 25)
    expect(paginate({}, default_per_page: 50).last).to include(per_page: 50)
  end

  it "clamps page to at least 1 and per_page to 1..#{described_class::MAX_PER_PAGE}" do
    expect(paginate({ page: "0", per_page: "0" }).last).to include(page: 1, per_page: 1)
    expect(paginate({ per_page: "500" }).last).to include(per_page: 100)
    expect(paginate({ page: "-4" }).last).to include(page: 1)
  end
end
