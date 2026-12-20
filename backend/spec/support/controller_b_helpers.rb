# Stand-ins for ActiveRecord relations in pure controller specs: query
# methods return the same double, so a controller's chain of scopes runs
# without SQL and the spec can assert on the arguments it passed.
module ControllerBHelpers
  CHAINABLE = %i[where includes order joins merge offset limit search with_attached_file select].freeze

  # A relation double yielding `records`; `find` returns `found` when given.
  def fake_relation(records = [], name: "relation", count: nil, found: nil)
    relation = double(name)
    CHAINABLE.each { |m| allow(relation).to receive(m).and_return(relation) }
    allow(relation).to receive(:map) { |&block| records.map(&block) }
    allow(relation).to receive(:each) { |&block| records.each(&block) }
    allow(relation).to receive_messages(to_a: records, count: count || records.size, size: records.size)
    allow(relation).to receive(:find).and_return(found) if found
    relation
  end

  # Routes `policy_scope(model)` to `relation` (call after permit_all!).
  def scope_returns(model, relation)
    allow(controller).to receive(:policy_scope).with(model).and_return(relation)
    relation
  end

  # Makes `serializer_class.new(record, ...)` return a double rendering `payload`.
  def stub_serializer(serializer_class, record, payload, **options)
    serializer = instance_double(serializer_class, as_json: payload)
    if options.empty?
      allow(serializer_class).to receive(:new).with(record).and_return(serializer)
    else
      allow(serializer_class).to receive(:new).with(record, **options).and_return(serializer)
    end
    serializer
  end

  def not_found! = raise(ActiveRecord::RecordNotFound)

  def uploaded_spreadsheet(name = "upload.xlsx")
    file = Tempfile.new([ "upload", ".xlsx" ])
    file.write("not really a spreadsheet")
    file.rewind
    Rack::Test::UploadedFile.new(file.path, FileDownloads::XLSX, original_filename: name)
  end
end

RSpec.configure do |config|
  config.include ControllerBHelpers, type: :controller
end
