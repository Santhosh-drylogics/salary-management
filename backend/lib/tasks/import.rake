# frozen_string_literal: true

namespace :import do
  desc "Import employees + compensation from the template .xlsx. DRY_RUN=1 (default) or COMMIT=1; ACTOR=email"
  task :legacy, [ :file ] => :environment do |_, args|
    file = args[:file] or abort "usage: bin/rails 'import:legacy[path/to/file.xlsx]' [COMMIT=1] [ACTOR=hradmin@example.com]"
    actor = User.find_by!(email: ENV.fetch("ACTOR", "hradmin@example.com"))
    commit = ENV["COMMIT"] == "1"
    result = Current.set(user: actor) { Imports::EmployeeImport.call(actor:, file_path: file, commit:) }
    puts "#{commit ? 'COMMIT' : 'DRY RUN'}: #{result.rows} rows, #{result.created} created, #{result.errors.size} errors"
    next if result.errors.empty?

    report = file.sub(/\.xlsx\z/i, "") + "-errors.xlsx"
    package = Axlsx::Package.new
    package.workbook.add_worksheet(name: "Errors") do |ws|
      ws.add_row %w[row field message]
      result.errors.each { |e| ws.add_row [ e.row, e.field, e.message ], types: %i[integer string string] }
    end
    package.serialize(report)
    puts "Error report: #{report}"
    exit 1
  end
end
