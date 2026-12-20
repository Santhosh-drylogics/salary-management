# frozen_string_literal: true

module Api
  module V1
    class DepartmentsController < BaseController
      include ReferenceCrud
      reference_data Department, permit: %i[name code]
    end
  end
end
